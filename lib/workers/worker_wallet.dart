import 'package:supabase_flutter/supabase_flutter.dart';

/// محفظة العامل الداخلية — أرصدة ثلاثية وطلبات سحب.
///
/// النموذج المالي (Migration 020): دفتر قيود Append-only؛ الرصيد المتاح
/// لا يتحرر إلا بعد تسجيل تحصيل التسوية، والسحب يحجز المبلغ فور طلبه.
class WorkerWallet {
  const WorkerWallet({
    required this.available,
    required this.held,
    required this.lifetimeEarned,
    required this.lifetimePaid,
    required this.pendingWithdrawals,
  });

  final double available;
  final double held;
  final double lifetimeEarned;
  final double lifetimePaid;
  final int pendingWithdrawals;

  factory WorkerWallet.fromWalletJson(Map<String, dynamic> json) {
    double read(String key) => (json[key] as num?)?.toDouble() ?? 0;
    return WorkerWallet(
      available: read('available'),
      held: read('held'),
      lifetimeEarned: read('lifetime_earned'),
      lifetimePaid: read('lifetime_paid'),
      pendingWithdrawals: (json['pending_withdrawals'] as num?)?.toInt() ?? 0,
    );
  }
}

class WorkerWithdrawal {
  const WorkerWithdrawal({
    required this.id,
    required this.amount,
    required this.status,
    this.destinationHint,
    this.requestedAt,
  });

  final String id;
  final double amount;
  final String status;
  final String? destinationHint;
  final DateTime? requestedAt;

  factory WorkerWithdrawal.fromRow(Map<String, dynamic> row) {
    return WorkerWithdrawal(
      id: row['id'].toString(),
      amount: (row['amount'] as num?)?.toDouble() ?? 0,
      status: (row['status'] as String?) ?? 'pending',
      destinationHint: row['destination_hint'] as String?,
      requestedAt: row['requested_at'] == null
          ? null
          : DateTime.tryParse(row['requested_at'].toString()),
    );
  }

  String get statusLabel => switch (status) {
    'pending' => 'بانتظار المراجعة',
    'approved' => 'معتمد',
    'paid' => 'مصروف',
    'rejected' => 'مرفوض',
    _ => status,
  };
}

class WorkerWalletException implements Exception {
  const WorkerWalletException(this.code);

  /// 'insufficient_balance' | 'invalid_amount' | network errors.
  final String code;

  String get userMessage => switch (code) {
    'insufficient_balance' => 'الرصيد المتاح لا يكفي لهذا المبلغ',
    'invalid_amount' => 'أدخل مبلغاً صحيحاً أكبر من صفر',
    _ => 'تعذر تنفيذ العملية، تحقق من الاتصال',
  };
}

/// عقد مصدر بيانات المحفظة — يُختبر فوقه دون اتصال.
abstract class WorkerWalletSource {
  Future<WorkerWallet> loadWallet(String workerId);

  Future<List<WorkerWithdrawal>> loadWithdrawals(String workerId);

  Future<WorkerWithdrawal> requestWithdrawal({
    required String workerId,
    required double amount,
    String? destinationHint,
  });
}

/// تنفيذ Supabase: أرصدة عبر RPC وقيود السحب عبر جدول RLS.
class SupabaseWorkerWalletSource implements WorkerWalletSource {
  SupabaseWorkerWalletSource({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<WorkerWallet> loadWallet(String workerId) async {
    try {
      final json = await _client.rpc('get_worker_wallet');
      return WorkerWallet.fromWalletJson(
        Map<String, dynamic>.from(json as Map),
      );
    } catch (_) {
      throw const WorkerWalletException('network');
    }
  }

  @override
  Future<List<WorkerWithdrawal>> loadWithdrawals(String workerId) async {
    try {
      final rows = await _client
          .from('wallet_withdrawals')
          .select()
          .eq('worker_id', workerId)
          .order('requested_at', ascending: false);
      return (rows as List)
          .map(
            (row) => WorkerWithdrawal.fromRow(Map<String, dynamic>.from(row)),
          )
          .toList();
    } catch (_) {
      throw const WorkerWalletException('network');
    }
  }

  @override
  Future<WorkerWithdrawal> requestWithdrawal({
    required String workerId,
    required double amount,
    String? destinationHint,
  }) async {
    try {
      final row = await _client.rpc(
        'request_worker_withdrawal',
        params: {'p_amount': amount, 'p_destination_hint': destinationHint},
      );
      return WorkerWithdrawal.fromRow(Map<String, dynamic>.from(row as Map));
    } catch (error) {
      final text = error.toString();
      if (text.contains('insufficient_balance')) {
        throw const WorkerWalletException('insufficient_balance');
      }
      if (text.contains('invalid_amount')) {
        throw const WorkerWalletException('invalid_amount');
      }
      throw const WorkerWalletException('network');
    }
  }
}
