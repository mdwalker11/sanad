import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/workers/worker_document.dart';
import 'package:sanad/workers/worker_document_upload.dart';
import 'package:sanad/workers/worker_documents_section.dart';

class _FakePicker implements WorkerDocumentPicker {
  _FakePicker(this.result);

  final WorkerDocumentPickResult? result;
  int pickCount = 0;

  @override
  Future<WorkerDocumentPickResult?> pick() async {
    pickCount++;
    return result;
  }
}

class _FakeUploadService implements WorkerDocumentUploader {
  _FakeUploadService({this.gate, this.error});

  final Completer<void>? gate;
  final Object? error;
  final calls = <Map<String, dynamic>>[];

  @override
  Future<String> uploadDocument({
    required String workerId,
    required WorkerDocumentType type,
    required Uint8List bytes,
    required String extension,
    int? timestamp,
  }) async {
    calls.add({'workerId': workerId, 'type': type, 'extension': extension});
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    return '$workerId/${type.slug}/1.${extension.replaceAll('.', '')}';
  }
}

class _FakeDocumentsSource implements WorkerDocumentsSource {
  _FakeDocumentsSource(this.documents);

  List<WorkerDocument> documents;
  int loadCount = 0;

  @override
  Future<List<WorkerDocument>> loadDocuments(String workerId) async {
    loadCount++;
    return List.of(documents);
  }
}

WorkerDocument _doc(WorkerDocumentType type, WorkerDocumentStatus status) =>
    WorkerDocument(
      type: type,
      status: status,
      storagePath: 'w1/${type.slug}/1',
    );

Future<void> _pumpSection(
  WidgetTester tester, {
  required WorkerDocumentPicker picker,
  required WorkerDocumentUploader service,
  required WorkerDocumentsSource source,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [
            WorkerDocumentsSection(
              integration: WorkerDocumentsIntegration(
                picker: picker,
                uploadService: service,
                source: source,
              ),
              workerId: 'w1',
            ),
          ],
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('renders the three documents with their statuses', (
    tester,
  ) async {
    final source = _FakeDocumentsSource([
      _doc(WorkerDocumentType.identity, WorkerDocumentStatus.approved),
      _doc(
        WorkerDocumentType.qualification,
        WorkerDocumentStatus.pendingReview,
      ),
    ]);
    await _pumpSection(
      tester,
      picker: _FakePicker(null),
      service: _FakeUploadService(),
      source: source,
    );
    await tester.pumpAndSettle();

    expect(find.text('الهوية الشخصية'), findsOneWidget);
    expect(find.text('المؤهل المهني'), findsOneWidget);
    expect(find.text('الرخصة'), findsOneWidget);
    expect(find.text('تمت الموافقة'), findsOneWidget);
    expect(find.text('بانتظار المراجعة'), findsOneWidget);
    expect(find.text('لم تُرفع بعد'), findsOneWidget);
    expect(find.byKey(const Key('worker_doc_upload_license')), findsOneWidget);
    expect(source.loadCount, 1);
  });

  testWidgets('uploads through the service once and blocks double taps', (
    tester,
  ) async {
    final gate = Completer<void>();
    final picker = _FakePicker(
      WorkerDocumentPickResult(bytes: Uint8List(5), extension: 'pdf'),
    );
    final service = _FakeUploadService(gate: gate);
    final source = _FakeDocumentsSource([]);
    await _pumpSection(
      tester,
      picker: picker,
      service: service,
      source: source,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('worker_doc_upload_identity')));
    await tester.pump();

    // أثناء الرفع: ضغطة ثانية لا تنشئ رفعاً إضافياً.
    await tester.tap(find.byKey(const Key('worker_doc_upload_identity')));
    await tester.pump();
    expect(service.calls.length, 1);

    gate.complete();
    await tester.pumpAndSettle();

    expect(service.calls.single['workerId'], 'w1');
    expect(service.calls.single['type'], WorkerDocumentType.identity);
    expect(picker.pickCount, 1);
    expect(find.text('تم رفع الوثيقة وإرسالها للمراجعة'), findsOneWidget);
  });

  testWidgets('upload failure shows the Arabic error', (tester) async {
    final picker = _FakePicker(
      WorkerDocumentPickResult(bytes: Uint8List(5), extension: 'jpg'),
    );
    final service = _FakeUploadService(error: Exception('network down'));
    await _pumpSection(
      tester,
      picker: picker,
      service: service,
      source: _FakeDocumentsSource([]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('worker_doc_upload_identity')));
    await tester.pumpAndSettle();

    expect(service.calls.length, 1);
    expect(find.text('تعذر رفع الوثيقة، تحقق من الاتصال'), findsOneWidget);
  });
}
