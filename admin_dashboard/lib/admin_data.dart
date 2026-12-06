import 'package:supabase_flutter/supabase_flutter.dart';

/// عقد بيانات لوحة الإدارة — كل القراءات والإجراءات عبر RPC مدققة.
///
/// البنية الموثقة 19-23/10/2026: كل إجراء إداري يتحقق من is_operator()
/// في قاعدة البيانات ويكتب في سجل التدقيق. هذه الطبقة مجرد نافذة عليها،
/// وتُختبر فوق عقد وهمي دون اتصال.
abstract class AdminConsoleSource {
  // نظرة عامة.
  Future<Map<String, dynamic>> loadStats();

  // المستخدمون.
  Future<List<Map<String, dynamic>>> listUsers();

  Future<void> setAccountStatus(String userId, String status);

  Future<void> updateCustomerProfile(
    String userId,
    String? name,
    String? phone,
  );

  Future<void> updateWorkerProfile(String userId, String? name, String? phone);

  // العاملون.
  Future<List<Map<String, dynamic>>> listPendingWorkers();

  Future<void> setWorkerVerification(String workerId, String status);

  // الطلبات والشكاوى.
  Future<List<Map<String, dynamic>>> listOrders();

  Future<List<Map<String, dynamic>>> listComplaints();

  Future<void> resolveComplaint(
    String complaintId,
    String status,
    String resolution,
  );

  // التسويات والمدفوعات.
  Future<List<Map<String, dynamic>>> listSettlements();

  Future<void> markSettlementPaid(String settlementId, String? reference);

  Future<List<Map<String, dynamic>>> listWithdrawals(String? status);

  Future<void> payWithdrawal(String withdrawalId, String? reference);

  Future<void> rejectWithdrawal(String withdrawalId, String? reason);

  // الخدمات والمناطق والإعدادات.
  Future<List<Map<String, dynamic>>> listServices();

  Future<void> setServiceActive(String serviceId, bool active);

  Future<List<Map<String, dynamic>>> listServiceAreas();

  Future<void> upsertServiceArea({
    String? areaId,
    required String nameAr,
    String municipality,
    bool active,
  });

  Future<Map<String, dynamic>> loadSettings();

  Future<void> setSetting(String key, num value);

  // سجل التدقيق.
  Future<List<Map<String, dynamic>>> listAuditLog();
}

class SupabaseAdminConsoleSource implements AdminConsoleSource {
  SupabaseAdminConsoleSource({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  List<Map<String, dynamic>> _rows(Object response) => (response as List)
      .map((row) => Map<String, dynamic>.from(row as Map))
      .toList();

  @override
  Future<Map<String, dynamic>> loadStats() async => Map<String, dynamic>.from(
    await _client.rpc('admin_dashboard_stats') as Map,
  );

  @override
  Future<List<Map<String, dynamic>>> listUsers() async =>
      _rows(await _client.rpc('operator_list_users'));

  @override
  Future<void> setAccountStatus(String userId, String status) => _client.rpc(
    'operator_set_account_status',
    params: {'p_user_id': userId, 'p_status': status},
  );

  @override
  Future<void> updateCustomerProfile(
    String userId,
    String? name,
    String? phone,
  ) => _client.rpc(
    'operator_update_customer_profile',
    params: {'p_user_id': userId, 'p_name': name, 'p_phone': phone},
  );

  @override
  Future<void> updateWorkerProfile(
    String userId,
    String? name,
    String? phone,
  ) => _client.rpc(
    'operator_update_worker_profile',
    params: {'p_user_id': userId, 'p_name': name, 'p_phone': phone},
  );

  @override
  Future<List<Map<String, dynamic>>> listPendingWorkers() async => _rows(
    await _client
        .from('worker_profiles')
        .select()
        .eq('verification_status', 'pending'),
  );

  @override
  Future<void> setWorkerVerification(String workerId, String status) =>
      _client.rpc(
        'operator_set_worker_verification',
        params: {'p_worker_id': workerId, 'p_status': status},
      );

  @override
  Future<List<Map<String, dynamic>>> listOrders() async => _rows(
    await _client
        .from('service_orders')
        .select()
        .order('created_at', ascending: false)
        .limit(200),
  );

  @override
  Future<List<Map<String, dynamic>>> listComplaints() async => _rows(
    await _client
        .from('complaints')
        .select()
        .order('created_at', ascending: false)
        .limit(200),
  );

  @override
  Future<void> resolveComplaint(
    String complaintId,
    String status,
    String resolution,
  ) => _client.rpc(
    'operator_resolve_complaint',
    params: {
      'p_complaint_id': complaintId,
      'p_status': status,
      'p_resolution': resolution,
    },
  );

  @override
  Future<List<Map<String, dynamic>>> listSettlements() async => _rows(
    await _client
        .from('settlements')
        .select()
        .order('created_at', ascending: false)
        .limit(200),
  );

  @override
  Future<void> markSettlementPaid(String settlementId, String? reference) =>
      _client.rpc(
        'operator_mark_settlement_paid',
        params: {'p_settlement_id': settlementId, 'p_reference': reference},
      );

  @override
  Future<List<Map<String, dynamic>>> listWithdrawals(String? status) async =>
      _rows(
        await _client.rpc(
          'operator_list_withdrawals',
          params: {'p_status': status},
        ),
      );

  @override
  Future<void> payWithdrawal(String withdrawalId, String? reference) =>
      _client.rpc(
        'operator_pay_withdrawal',
        params: {'p_withdrawal_id': withdrawalId, 'p_reference': reference},
      );

  @override
  Future<void> rejectWithdrawal(String withdrawalId, String? reason) =>
      _client.rpc(
        'operator_reject_withdrawal',
        params: {'p_withdrawal_id': withdrawalId, 'p_reason': reason},
      );

  @override
  Future<List<Map<String, dynamic>>> listServices() async =>
      _rows(await _client.rpc('operator_list_services'));

  @override
  Future<void> setServiceActive(String serviceId, bool active) => _client.rpc(
    'operator_set_service_active',
    params: {'p_service_id': serviceId, 'p_active': active},
  );

  @override
  Future<List<Map<String, dynamic>>> listServiceAreas() async =>
      _rows(await _client.rpc('operator_list_service_areas'));

  @override
  Future<void> upsertServiceArea({
    String? areaId,
    required String nameAr,
    String municipality = 'طرابلس',
    bool active = true,
  }) => _client.rpc(
    'operator_upsert_service_area',
    params: {
      'p_area_id': areaId,
      'p_name_ar': nameAr,
      'p_municipality': municipality,
      'p_active': active,
    },
  );

  @override
  Future<Map<String, dynamic>> loadSettings() async =>
      Map<String, dynamic>.from(
        await _client.rpc('operator_get_settings') as Map,
      );

  @override
  Future<void> setSetting(String key, num value) => _client.rpc(
    'operator_set_setting',
    params: {'p_key': key, 'p_value': value},
  );

  @override
  Future<List<Map<String, dynamic>>> listAuditLog() async => _rows(
    await _client
        .from('admin_audit_log')
        .select()
        .order('created_at', ascending: false)
        .limit(100),
  );
}
