import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/workers/worker_wallet.dart';
import 'package:sanad/workers/worker_wallet_page.dart';

class _FakeWalletSource implements WorkerWalletSource {
  _FakeWalletSource({WorkerWallet? wallet, List<WorkerWithdrawal>? withdrawals})
    : _wallet =
          wallet ??
          const WorkerWallet(
            available: 200,
            held: 0,
            lifetimeEarned: 200,
            lifetimePaid: 0,
            pendingWithdrawals: 0,
          ),
      _withdrawals = List.of(withdrawals ?? const []);

  WorkerWallet _wallet;
  List<WorkerWithdrawal> _withdrawals;
  Object? loadError;
  Object? requestError;

  int loadCount = 0;
  int requestCount = 0;

  @override
  Future<WorkerWallet> loadWallet(String workerId) async {
    loadCount++;
    if (loadError != null) throw loadError!;
    return _wallet;
  }

  @override
  Future<List<WorkerWithdrawal>> loadWithdrawals(String workerId) async {
    if (loadError != null) throw loadError!;
    return List.of(_withdrawals);
  }

  @override
  Future<WorkerWithdrawal> requestWithdrawal({
    required String workerId,
    required double amount,
    String? destinationHint,
  }) async {
    requestCount++;
    if (requestError != null) throw requestError!;
    final withdrawal = WorkerWithdrawal(
      id: 'w$requestCount',
      amount: amount,
      status: 'pending',
      destinationHint: destinationHint,
      requestedAt: DateTime(2026, 12, 6),
    );
    _withdrawals = [withdrawal, ..._withdrawals];
    _wallet = WorkerWallet(
      available: _wallet.available - amount,
      held: _wallet.held + amount,
      lifetimeEarned: _wallet.lifetimeEarned,
      lifetimePaid: _wallet.lifetimePaid,
      pendingWithdrawals: _wallet.pendingWithdrawals + 1,
    );
    return withdrawal;
  }
}

void main() {
  test('wallet parses the documented RPC balances', () {
    final wallet = WorkerWallet.fromWalletJson({
      'available': 0,
      'held': 200,
      'lifetime_earned': 200,
      'lifetime_paid': 0,
      'pending_withdrawals': 1,
    });
    // دورة 20/10 الموثقة: بعد طلب سحب 200 من أرباح 200.
    expect(wallet.available, 0);
    expect(wallet.held, 200);
    expect(wallet.lifetimeEarned, 200);
    expect(wallet.pendingWithdrawals, 1);
  });

  test('withdrawal row maps status labels to Arabic', () {
    final row = WorkerWithdrawal.fromRow({
      'id': 'w1',
      'amount': 200,
      'status': 'paid',
      'destination_hint': 'كاش',
      'requested_at': '2026-10-20T00:10:26Z',
    });
    expect(row.statusLabel, 'مصروف');
    expect(row.amount, 200);
    expect(row.requestedAt, isNotNull);
  });

  testWidgets('wallet page shows three-tier balances', (tester) async {
    final source = _FakeWalletSource(
      wallet: const WorkerWallet(
        available: 150,
        held: 50,
        lifetimeEarned: 200,
        lifetimePaid: 0,
        pendingWithdrawals: 1,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: WorkerWalletPage(source: source, workerId: 'worker-1'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('wallet_available')), findsOneWidget);
    expect(find.text('150.00 د.ل'), findsOneWidget);
    expect(find.byKey(const Key('wallet_held')), findsOneWidget);
    expect(find.byKey(const Key('wallet_earned')), findsOneWidget);
  });

  testWidgets('requesting a withdrawal updates balances and history', (
    tester,
  ) async {
    final source = _FakeWalletSource();
    await tester.pumpWidget(
      MaterialApp(
        home: WorkerWalletPage(source: source, workerId: 'worker-1'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('wallet_amount')), '200');
    await tester.pump();
    await tester.tap(find.byKey(const Key('wallet_submit')));
    await tester.pumpAndSettle();

    expect(source.requestCount, 1);
    // المتاح نزل إلى 0 والمحجوز أصبح 200 — كما في الدورة الموثقة.
    expect(find.text('0.00 د.ل'), findsWidgets);
    expect(find.text('بانتظار المراجعة'), findsOneWidget);
  });

  testWidgets('insufficient balance surfaces the Arabic hint', (tester) async {
    final source = _FakeWalletSource()
      ..requestError = const WorkerWalletException('insufficient_balance');
    await tester.pumpWidget(
      MaterialApp(
        home: WorkerWalletPage(source: source, workerId: 'worker-1'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('wallet_amount')), '999');
    await tester.pump();
    await tester.tap(find.byKey(const Key('wallet_submit')));
    await tester.pumpAndSettle();

    expect(source.requestCount, 1);
    expect(find.text('الرصيد المتاح لا يكفي لهذا المبلغ'), findsOneWidget);
  });
}
