import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// اختبار محتوى migration 017 — الحمايات المطلوبة لوثائق العامل
/// والمطابقة الآمنة. يفشل إذا نقص أي حماية (دورة TDD الأصلية).
void main() {
  final sql = File(
    'backend/migrations/017_worker_verification_dispatch.sql',
  ).readAsStringSync();
  final lower = sql.toLowerCase();

  test('worker documents are scoped to the owning worker', () {
    expect(lower, contains('on public.worker_documents for insert'));
    expect(lower, contains('with check (worker_id = auth.uid())'));
    expect(lower, contains('on public.worker_documents for select'));
    expect(lower, contains('worker_id = auth.uid()'));
  });

  test('operators can review documents but workers cannot tamper', () {
    expect(lower, contains('on public.worker_documents for update'));
    expect(lower, contains('is_operator()'));
    expect(lower, contains('worker_documents_tamper_guard'));
    expect(lower, contains('guard_worker_document_update'));
    // الأعمدة المحمية: المالك، المسار، النوع، الحالة، بيانات المراجعة.
    expect(
      lower,
      contains('new.storage_path is distinct from old.storage_path'),
    );
    expect(
      lower,
      contains('new.document_type is distinct from old.document_type'),
    );
    expect(lower, contains('new.status is distinct from old.status'));
  });

  test('eligible dispatch only returns approved, active, matching workers', () {
    expect(lower, contains('get_eligible_workers_for_order'));
    // معتمد فقط.
    expect(lower, contains("verification_status = 'approved'"));
    // حالة متاحة.
    expect(lower, contains("p.status = 'active'"));
    // الخدمة المطلوبة.
    expect(lower, contains('worker_services'));
    // منطقة العميل عند توفرها.
    expect(lower, contains('worker_areas'));
    expect(lower, contains('customer_addresses'));
    // الترتيب حسب التقييم ثم الخبرة.
    expect(
      lower,
      contains('order by wp.rating desc, wp.years_experience desc'),
    );
    // الحماية: مشرف أو Operator فقط.
    expect(lower, contains('raise exception'));
  });

  test('worker document storage paths get their own policies', () {
    // مسارات وثائق العامل (worker_id/type/file) لا تمر عبر سياسات
    // وسائط الطلب — لها سياساتها الخاصة قراءةً ورفعاً.
    expect(lower, contains('sanad media worker documents read'));
    expect(lower, contains('sanad media worker documents upload'));
    expect(
      lower,
      contains(
        "(storage.foldername(name))[2] in ('identity', 'qualification', 'license')",
      ),
    );
    // فهارس البحث.
    expect(lower, contains('worker_documents_worker_idx'));
    expect(lower, contains('worker_documents_status_idx'));
  });
}
