import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/workers/worker_document.dart';
import 'package:sanad/workers/worker_document_state.dart';

void main() {
  test('document types carry slugs and Arabic names', () {
    expect(WorkerDocumentType.identity.slug, 'identity');
    expect(WorkerDocumentType.qualification.slug, 'qualification');
    expect(WorkerDocumentType.license.slug, 'license');
    expect(WorkerDocumentType.identity.arabicName, 'الهوية الشخصية');
    expect(WorkerDocumentType.qualification.arabicName, 'المؤهل المهني');
    expect(WorkerDocumentType.license.arabicName, 'الرخصة');
    expect(workerDocumentTypeFromSlug('identity'), WorkerDocumentType.identity);
    expect(workerDocumentTypeFromSlug('unknown'), isNull);
  });

  test('database statuses map onto onboarding statuses', () {
    expect(
      workerDocumentStatusFromDb('pending'),
      WorkerDocumentStatus.pendingReview,
    );
    expect(
      workerDocumentStatusFromDb('approved'),
      WorkerDocumentStatus.approved,
    );
    expect(
      workerDocumentStatusFromDb('rejected'),
      WorkerDocumentStatus.rejected,
    );
    expect(
      workerDocumentStatusFromDb('suspended'),
      WorkerDocumentStatus.rejected,
    );
    expect(workerDocumentStatusFromDb(null), WorkerDocumentStatus.notUploaded);
    expect(WorkerDocumentStatus.notUploaded.arabicName, 'لم تُرفع بعد');
    expect(WorkerDocumentStatus.pendingReview.arabicName, 'بانتظار المراجعة');
  });

  test('document storage paths must stay under the worker folder', () {
    expect(
      () => validateWorkerDocumentPath(
        'other-worker/identity/123.jpg',
        workerId: 'worker-1',
        type: WorkerDocumentType.identity,
      ),
      throwsA(isA<WorkerDocumentException>()),
    );
    expect(
      () => validateWorkerDocumentPath(
        'worker-1/identity/123.jpg',
        workerId: 'worker-1',
        type: WorkerDocumentType.license,
      ),
      throwsA(isA<WorkerDocumentException>()),
    );
    expect(
      () => validateWorkerDocumentPath(
        'worker-1/identity',
        workerId: 'worker-1',
        type: WorkerDocumentType.identity,
      ),
      throwsA(isA<WorkerDocumentException>()),
    );
    // مسار صحيح يمر دون خطأ.
    validateWorkerDocumentPath(
      'worker-1/license/123.pdf',
      workerId: 'worker-1',
      type: WorkerDocumentType.license,
    );
  });

  test('a worker cannot submit documents for another account', () {
    expect(
      () => assertWorkerOwnsDocument(
        currentUserId: 'worker-1',
        documentWorkerId: 'worker-2',
      ),
      throwsA(isA<WorkerDocumentException>()),
    );
    assertWorkerOwnsDocument(
      currentUserId: 'worker-1',
      documentWorkerId: 'worker-1',
    );
  });

  test('onboarding state requires all three documents approved', () {
    final empty = WorkerDocumentsState.fromRows([]);
    expect(
      empty.statusOf(WorkerDocumentType.identity),
      WorkerDocumentStatus.notUploaded,
    );
    expect(empty.allApproved, isFalse);
    expect(empty.canReceiveOrders, isFalse);

    final partial = WorkerDocumentsState.fromRows([
      {
        'document_type': 'identity',
        'status': 'approved',
        'storage_path': 'w/identity/1.jpg',
      },
      {
        'document_type': 'qualification',
        'status': 'pending',
        'storage_path': 'w/qualification/2.pdf',
      },
    ]);
    expect(partial.approvedCount, 1);
    expect(partial.allApproved, isFalse);
    expect(partial.canReceiveOrders, isFalse);

    final complete = WorkerDocumentsState.fromRows([
      {'document_type': 'identity', 'status': 'approved'},
      {'document_type': 'qualification', 'status': 'approved'},
      {'document_type': 'license', 'status': 'approved'},
    ]);
    expect(complete.approvedCount, 3);
    expect(complete.allApproved, isTrue);
    expect(complete.canReceiveOrders, isTrue);
  });
}
