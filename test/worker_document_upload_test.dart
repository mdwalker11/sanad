import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/workers/worker_document.dart';
import 'package:sanad/workers/worker_document_upload.dart';

class _FakeStorage implements WorkerDocumentStorage {
  _FakeStorage({this.failUpload = false});

  final uploaded = <String, Uint8List>{};
  final removed = <String>[];
  final calls = <String>[];
  bool failUpload;

  @override
  Future<void> upload(String path, Uint8List bytes) async {
    calls.add('upload:$path');
    if (failUpload) throw Exception('storage down');
    uploaded[path] = bytes;
  }

  @override
  Future<void> remove(String path) async {
    calls.add('remove:$path');
    removed.add(path);
  }
}

class _FakeRecords implements WorkerDocumentRecords {
  _FakeRecords({this.failInsert = false});

  final inserted = <Map<String, String>>[];
  bool failInsert;

  @override
  Future<void> insert({
    required String workerId,
    required WorkerDocumentType type,
    required String storagePath,
  }) async {
    calls.add('insert:$storagePath');
    if (failInsert) throw Exception('db down');
    inserted.add({
      'worker_id': workerId,
      'document_type': type.slug,
      'storage_path': storagePath,
    });
  }

  final calls = <String>[];
}

void main() {
  test('validation rejects empty, unsupported, and oversized files', () {
    expect(
      () => validateWorkerDocumentFile(Uint8List(0), 'jpg'),
      throwsA(isA<WorkerDocumentException>()),
    );
    expect(
      () => validateWorkerDocumentFile(Uint8List(10), 'exe'),
      throwsA(isA<WorkerDocumentException>()),
    );
    expect(
      () => validateWorkerDocumentFile(
        Uint8List(kWorkerDocumentMaxBytes + 1),
        'pdf',
      ),
      throwsA(isA<WorkerDocumentException>()),
    );
    // الأنواع المسموحة بأحرف كبيرة أو نقطة تمرّ طبيعياً.
    validateWorkerDocumentFile(Uint8List(10), '.PDF');
    validateWorkerDocumentFile(Uint8List(10), 'jpg');
    validateWorkerDocumentFile(Uint8List(10), 'png');
  });

  test('upload path is scoped to the worker and document type', () {
    expect(
      workerDocumentUploadPath(
        workerId: 'w1',
        type: WorkerDocumentType.identity,
        extension: '.JPG',
        timestamp: 123,
      ),
      'w1/identity/123.jpg',
    );
    expect(
      workerDocumentUploadPath(
        workerId: 'w1',
        type: WorkerDocumentType.qualification,
        extension: 'pdf',
        timestamp: 456,
      ),
      'w1/qualification/456.pdf',
    );
    expect(
      () => workerDocumentUploadPath(
        workerId: ' ',
        type: WorkerDocumentType.license,
        extension: 'pdf',
        timestamp: 1,
      ),
      throwsA(isA<WorkerDocumentException>()),
    );
  });

  test('two-phase upload stores the file then records the row', () async {
    final storage = _FakeStorage();
    final records = _FakeRecords();
    final service = WorkerDocumentUploadService(
      storage: storage,
      records: records,
    );

    final path = await service.uploadDocument(
      workerId: 'w1',
      type: WorkerDocumentType.license,
      bytes: Uint8List(5),
      extension: 'pdf',
      timestamp: 777,
    );

    expect(path, 'w1/license/777.pdf');
    // الترتيب: التخزين أولاً ثم السجل، ولا تنظيف عند النجاح.
    expect(records.calls, ['insert:w1/license/777.pdf']);
    expect(storage.uploaded.containsKey(path), isTrue);
    expect(records.inserted.single, {
      'worker_id': 'w1',
      'document_type': 'license',
      'storage_path': path,
    });
    expect(storage.removed, isEmpty);
  });

  test('failed row insert removes the uploaded file', () async {
    final storage = _FakeStorage();
    final records = _FakeRecords(failInsert: true);
    final service = WorkerDocumentUploadService(
      storage: storage,
      records: records,
    );

    await expectLater(
      service.uploadDocument(
        workerId: 'w1',
        type: WorkerDocumentType.identity,
        bytes: Uint8List(5),
        extension: 'jpg',
        timestamp: 9,
      ),
      throwsA(isA<Exception>()),
    );

    // فشل السجل ⇒ حذف الملف من التخزين.
    expect(storage.removed, ['w1/identity/9.jpg']);
    expect(records.inserted, isEmpty);
  });

  test('storage failure aborts before touching the records', () async {
    final storage = _FakeStorage(failUpload: true);
    final records = _FakeRecords();
    final service = WorkerDocumentUploadService(
      storage: storage,
      records: records,
    );

    await expectLater(
      service.uploadDocument(
        workerId: 'w1',
        type: WorkerDocumentType.qualification,
        bytes: Uint8List(5),
        extension: 'pdf',
        timestamp: 3,
      ),
      throwsA(isA<Exception>()),
    );

    // فشل التخزين ⇒ لا سجل ولا ملف متبقٍ.
    expect(records.calls, isEmpty);
    expect(storage.removed, isEmpty);
    expect(storage.uploaded, isEmpty);
  });
}
