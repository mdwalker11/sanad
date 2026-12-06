import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad_admin/admin_console_page.dart';
import 'package:sanad_admin/admin_data.dart';

/// لوحة الإدارة تُختبر فوق عقد AdminConsoleSource وهمي — لا اتصال حقيقي.
class _FakeAdminSource implements AdminConsoleSource {
  final Map<String, dynamic> stats = {
    'customers': 12,
    'workers': 5,
    'workers_pending_review': 2,
    'orders_open': 3,
    'complaints_open': 1,
    'commission_revenue': 150.0,
    'settlements_due': 4,
    'settlements_paid': 1,
    'last_admin_activity': '2026-12-06T12:00:00Z',
  };

  final List<Map<String, dynamic>> users = [
    {
      'user_id': 'u1',
      'full_name': 'أحمد',
      'phone': '0912345678',
      'status': 'active',
      'roles': 'customer',
    },
  ];

  final List<Map<String, dynamic>> pendingWorkers = [
    {'user_id': 'w1', 'verification_status': 'pending'},
  ];

  final List<Map<String, dynamic>> withdrawals = [
    {'id': 'wd1', 'worker_id': 'w1', 'amount': 200.0, 'status': 'pending'},
  ];

  int approveCount = 0;
  int payCount = 0;
  num? savedCommission;

  @override
  Future<Map<String, dynamic>> loadStats() async => stats;

  @override
  Future<List<Map<String, dynamic>>> listUsers() async => users;

  @override
  Future<void> setAccountStatus(String userId, String status) async {}

  @override
  Future<void> updateCustomerProfile(
    String userId,
    String? name,
    String? phone,
  ) async {}

  @override
  Future<void> updateWorkerProfile(
    String userId,
    String? name,
    String? phone,
  ) async {}

  @override
  Future<List<Map<String, dynamic>>> listPendingWorkers() async =>
      pendingWorkers;

  @override
  Future<void> setWorkerVerification(String workerId, String status) async {
    if (status == 'approved') approveCount++;
  }

  @override
  Future<List<Map<String, dynamic>>> listOrders() async => const [];

  @override
  Future<List<Map<String, dynamic>>> listComplaints() async => const [];

  @override
  Future<void> resolveComplaint(
    String complaintId,
    String status,
    String resolution,
  ) async {}

  @override
  Future<List<Map<String, dynamic>>> listSettlements() async => const [];

  @override
  Future<void> markSettlementPaid(
    String settlementId,
    String? reference,
  ) async {}

  @override
  Future<List<Map<String, dynamic>>> listWithdrawals(String? status) async =>
      withdrawals;

  @override
  Future<void> payWithdrawal(String withdrawalId, String? reference) async {
    payCount++;
  }

  @override
  Future<void> rejectWithdrawal(String withdrawalId, String? reason) async {}

  @override
  Future<List<Map<String, dynamic>>> listServices() async => const [];

  @override
  Future<void> setServiceActive(String serviceId, bool active) async {}

  @override
  Future<List<Map<String, dynamic>>> listServiceAreas() async => const [];

  @override
  Future<void> upsertServiceArea({
    String? areaId,
    required String nameAr,
    String municipality = 'طرابلس',
    bool active = true,
  }) async {}

  @override
  Future<Map<String, dynamic>> loadSettings() async => {
    'default_commission_rate': 20,
    'settlement_due_days': 7,
    'max_media_size_mb': 10,
  };

  @override
  Future<void> setSetting(String key, num value) async {
    if (key == 'default_commission_rate') savedCommission = value;
  }

  @override
  Future<List<Map<String, dynamic>>> listAuditLog() async => const [];
}

Future<void> _pump(WidgetTester tester, _FakeAdminSource source) {
  return tester.pumpWidget(MaterialApp(home: AdminConsolePage(source: source)));
}

void main() {
  testWidgets('overview shows the documented KPIs', (tester) async {
    final source = _FakeAdminSource();
    await _pump(tester, source);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('kpi_customers')), findsOneWidget);
    expect(find.byKey(const Key('kpi_workers')), findsOneWidget);
    expect(find.byKey(const Key('kpi_pending_workers')), findsOneWidget);
    expect(find.text('12'), findsWidgets);
    expect(find.text('150.0 د.ل'), findsOneWidget);
  });

  testWidgets('worker approval goes through the audited RPC', (tester) async {
    final source = _FakeAdminSource();
    await _pump(tester, source);
    await tester.pumpAndSettle();

    // الانتقال إلى قسم العاملون (الفهرس 2).
    await tester.tap(find.byKey(const Key('admin_nav_2')));
    await tester.pumpAndSettle();

    expect(find.text('لا يوجد عاملون بانتظار المراجعة ✅'), findsNothing);
    await tester.tap(find.byKey(const Key('admin_approve_worker_0')));
    await tester.pumpAndSettle();

    expect(source.approveCount, 1);
    expect(find.text('تم اعتماد العامل وإشعاره'), findsOneWidget);
  });

  testWidgets('withdrawal payout action calls the pay RPC', (tester) async {
    final source = _FakeAdminSource();
    await _pump(tester, source);
    await tester.pumpAndSettle();

    // الانتقال إلى قسم التسويات والمدفوعات (الفهرس 5).
    expect(find.byKey(const Key('admin_nav_5')), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin_nav_5')));
    await tester.pumpAndSettle();

    // تبويب طلبات السحب.
    await tester.tap(find.text('طلبات السحب'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('admin_pay_withdrawal_0')));
    await tester.pumpAndSettle();

    expect(source.payCount, 1);
    expect(find.text('تم صرف السحب وتسجيله'), findsOneWidget);
  });

  testWidgets('logout asks for confirmation first', (tester) async {
    final source = _FakeAdminSource();
    var loggedOut = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AdminConsolePage(
          source: source,
          onLogout: () async => loggedOut = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('admin_logout_button')));
    await tester.pumpAndSettle();
    expect(loggedOut, isFalse); // نافذة التأكيد أولاً.
    expect(find.text('تسجيل الخروج؟'), findsOneWidget);

    await tester.tap(find.byKey(const Key('admin_logout_confirm')));
    await tester.pumpAndSettle();
    expect(loggedOut, isTrue);
  });
}
