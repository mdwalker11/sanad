import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'worker_document.dart';

/// الحد الأقصى لحجم وثيقة العامل: 10 ميجابايت.
const int kWorkerDocumentMaxBytes = 10 * 1024 * 1024;

/// الأنواع المسموح رفعها لوثائق العامل.
const Set<String> kWorkerDocumentAllowedExtensions = {
  'jpg',
  'jpeg',
  'png',
  'pdf',
};

void validateWorkerDocumentFile(Uint8List bytes, String extension) {
  if (bytes.isEmpty) {
    throw const WorkerDocumentException('الملف فارغ');
  }
  final ext = extension.replaceAll('.', '').toLowerCase();
  if (!kWorkerDocumentAllowedExtensions.contains(ext)) {
    throw const WorkerDocumentException(
      'نوع الملف غير مدعوم، المسموح: JPG أو PNG أو PDF',
    );
  }
  if (bytes.length > kWorkerDocumentMaxBytes) {
    throw const WorkerDocumentException(
      'حجم الملف يتجاوز الحد الأقصى 10 ميجابايت',
    );
  }
}

/// مسار وثيقة العامل داخل bucket `sanad-media`:
/// `worker_id/document_type/timestamp.extension`
String workerDocumentUploadPath({
  required String workerId,
  required WorkerDocumentType type,
  required String extension,
  required int timestamp,
}) {
  final ext = extension.replaceAll('.', '').toLowerCase();
  if (workerId.trim().isEmpty || ext.isEmpty) {
    throw const WorkerDocumentException('بيانات الوثيقة ناقصة');
  }
  return '$workerId/${type.slug}/$timestamp.$ext';
}

class WorkerDocumentPickResult {
  const WorkerDocumentPickResult({
    required this.bytes,
    required this.extension,
  });

  final Uint8List bytes;
  final String extension;
}

/// اختيار ملف من الجهاز — عقد قابل للاستبدال في الاختبارات.
abstract class WorkerDocumentPicker {
  Future<WorkerDocumentPickResult?> pick();
}

/// Implements [WorkerDocumentPicker] with the file_picker plugin.
class DeviceWorkerDocumentPicker implements WorkerDocumentPicker {
  const DeviceWorkerDocumentPicker();

  @override
  Future<WorkerDocumentPickResult?> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: kWorkerDocumentAllowedExtensions.toList(),
      withData: true,
    );
    final files = result?.files ?? const <PlatformFile>[];
    if (files.isEmpty) return null;
    final file = files.first;
    final bytes = file.bytes;
    if (bytes == null) return null;
    return WorkerDocumentPickResult(
      bytes: bytes,
      extension: file.extension ?? '',
    );
  }
}

/// منفذ التخزين — قابل للاستبدال في الاختبارات.
abstract class WorkerDocumentStorage {
  Future<void> upload(String path, Uint8List bytes);
  Future<void> remove(String path);
}

/// منفذ جدول الوثائق — قابل للاستبدال في الاختبارات.
abstract class WorkerDocumentRecords {
  Future<void> insert({
    required String workerId,
    required WorkerDocumentType type,
    required String storagePath,
  });
}

/// عقد رفع الوثيقة — يسمح للواجهة والاختبارات بالعمل دون الخدمة الحقيقية.
abstract class WorkerDocumentUploader {
  Future<String> uploadDocument({
    required String workerId,
    required WorkerDocumentType type,
    required Uint8List bytes,
    required String extension,
    int? timestamp,
  });
}

/// يرفع الوثيقة على مرحلتين — التخزين ثم السجل — ويحذف الملف تلقائياً
/// إذا فشل إدخال السجل حتى لا تبقى وثيقة بلا بيانات مسجلة.
class WorkerDocumentUploadService implements WorkerDocumentUploader {
  const WorkerDocumentUploadService({
    required this.storage,
    required this.records,
  });

  final WorkerDocumentStorage storage;
  final WorkerDocumentRecords records;

  @override
  Future<String> uploadDocument({
    required String workerId,
    required WorkerDocumentType type,
    required Uint8List bytes,
    required String extension,
    int? timestamp,
  }) async {
    validateWorkerDocumentFile(bytes, extension);
    final path = workerDocumentUploadPath(
      workerId: workerId,
      type: type,
      extension: extension,
      timestamp: timestamp ?? DateTime.now().microsecondsSinceEpoch,
    );
    // المرحلة الأولى: الملف في التخزين الخاص.
    await storage.upload(path, bytes);
    // المرحلة الثانية: سجل worker_documents بحالة بانتظار المراجعة.
    try {
      await records.insert(workerId: workerId, type: type, storagePath: path);
    } catch (_) {
      // فشل إدخال السجل: نظّف الملف حتى لا تبقى وثيقة يتيمة في التخزين.
      try {
        await storage.remove(path);
      } catch (_) {
        // التنظيف بأفضل جهد — الخطأ الأصلي هو الأهم.
      }
      rethrow;
    }
    return path;
  }
}

/// التنفيذ الحقيقي فوق Supabase Storage.
class SupabaseWorkerDocumentStorage implements WorkerDocumentStorage {
  const SupabaseWorkerDocumentStorage(this.client);

  final SupabaseClient client;

  @override
  Future<void> upload(String path, Uint8List bytes) {
    return client.storage.from('sanad-media').uploadBinary(path, bytes);
  }

  @override
  Future<void> remove(String path) {
    return client.storage.from('sanad-media').remove([path]);
  }
}

/// عقد تحميل وثائق العامل لواجهة قسم الوثائق.
abstract class WorkerDocumentsSource {
  Future<List<WorkerDocument>> loadDocuments(String workerId);
}

/// التنفيذ الحقيقي فوق جدول worker_documents.
class SupabaseWorkerDocumentRecords
    implements WorkerDocumentRecords, WorkerDocumentsSource {
  const SupabaseWorkerDocumentRecords(this.client);

  final SupabaseClient client;

  @override
  Future<void> insert({
    required String workerId,
    required WorkerDocumentType type,
    required String storagePath,
  }) async {
    await client.from('worker_documents').insert({
      'worker_id': workerId,
      'document_type': type.slug,
      'storage_path': storagePath,
      'status': 'pending',
    });
  }

  /// يحمّل وثائق العامل — أحدث سجل لكل نوع يفوز في التجميع.
  @override
  Future<List<WorkerDocument>> loadDocuments(String workerId) async {
    final rows = await client
        .from('worker_documents')
        .select()
        .eq('worker_id', workerId)
        .order('created_at');
    return rows
        .map((row) => WorkerDocument.fromRow(Map<String, dynamic>.from(row)))
        .toList();
  }
}
