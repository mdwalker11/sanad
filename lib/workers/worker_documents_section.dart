import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'worker_document.dart';
import 'worker_document_state.dart';
import 'worker_document_upload.dart';

/// يجمع اعتماديات قسم الوثائق في معامل واحد قابل للحقن في الاختبارات.
class WorkerDocumentsIntegration {
  const WorkerDocumentsIntegration({
    required this.picker,
    required this.uploadService,
    required this.source,
  });

  /// التوصيلة الافتراضية للإنتاج فوق Supabase.
  factory WorkerDocumentsIntegration.supabase(SupabaseClient client) {
    final records = SupabaseWorkerDocumentRecords(client);
    return WorkerDocumentsIntegration(
      picker: DeviceWorkerDocumentPicker(),
      uploadService: WorkerDocumentUploadService(
        storage: SupabaseWorkerDocumentStorage(client),
        records: records,
      ),
      source: records,
    );
  }

  final WorkerDocumentPicker picker;
  final WorkerDocumentUploader uploadService;
  final WorkerDocumentsSource source;
}

/// قسم وثائق العامل داخل صفحة الملف: الوثائق الثلاث، حالة كل وثيقة،
/// ورفعها إلى التخزين الخاص — دون تأثر حفظ الملف نفسه.
class WorkerDocumentsSection extends StatefulWidget {
  const WorkerDocumentsSection({
    super.key,
    required this.integration,
    required this.workerId,
  });

  final WorkerDocumentsIntegration integration;
  final String workerId;

  @override
  State<WorkerDocumentsSection> createState() => _WorkerDocumentsSectionState();
}

class _WorkerDocumentsSectionState extends State<WorkerDocumentsSection> {
  WorkerDocumentsState _documents = const WorkerDocumentsState({});
  final Map<WorkerDocumentType, WorkerDocumentUploadStatus> _uploadStates = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final documents = await widget.integration.source.loadDocuments(
        widget.workerId,
      );
      if (!mounted) return;
      setState(() {
        _documents = WorkerDocumentsState.fromDocuments(documents);
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل حالة الوثائق');
      }
    }
  }

  Future<void> _upload(WorkerDocumentType type) async {
    // منع الإرسال المتكرر أثناء الرفع.
    if ((_uploadStates[type] ?? WorkerDocumentUploadStatus.ready) ==
        WorkerDocumentUploadStatus.uploading) {
      return;
    }
    try {
      final pick = await widget.integration.picker.pick();
      if (pick == null || !mounted) return;
      // الملكية: الوثيقة تُرفع باسم المستخدم الحالي فقط.
      assertWorkerOwnsDocument(
        currentUserId: widget.workerId,
        documentWorkerId: widget.workerId,
      );
      setState(() {
        _uploadStates[type] = WorkerDocumentUploadStatus.uploading;
        _error = null;
      });
      await widget.integration.uploadService.uploadDocument(
        workerId: widget.workerId,
        type: type,
        bytes: pick.bytes,
        extension: pick.extension,
      );
      if (!mounted) return;
      setState(() => _uploadStates[type] = WorkerDocumentUploadStatus.done);
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم رفع الوثيقة وإرسالها للمراجعة')),
      );
    } on WorkerDocumentException catch (error) {
      if (mounted) {
        setState(() {
          _uploadStates[type] = WorkerDocumentUploadStatus.failed;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _uploadStates[type] = WorkerDocumentUploadStatus.failed;
          _error = 'تعذر رفع الوثيقة، تحقق من الاتصال';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(
          'وثائق الاعتماد (${_documents.approvedCount}/3 معتمدة)',
          key: const Key('worker_documents_header'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        for (final type in WorkerDocumentType.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _documentCard(type),
          ),
        if (_error != null) ...[
          const SizedBox(height: 4),
          Text(
            _error!,
            key: const Key('worker_documents_error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }

  Widget _documentCard(WorkerDocumentType type) {
    final status = _documents.statusOf(type);
    final uploadState = _uploadStates[type] ?? WorkerDocumentUploadStatus.ready;
    final uploading = uploadState == WorkerDocumentUploadStatus.uploading;
    return Card(
      key: Key('worker_doc_card_${type.slug}'),
      child: ListTile(
        title: Text(type.arabicName),
        subtitle: Text('${status.arabicName} — ${type.pickHint}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _statusChip(status),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              key: Key('worker_doc_upload_${type.slug}'),
              onPressed: uploading ? null : () => _upload(type),
              icon: uploading
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file),
              label: Text(
                uploading
                    ? WorkerDocumentUploadStatus.uploading.arabicName
                    : 'رفع',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusChip(WorkerDocumentStatus status) {
    final (background, foreground) = switch (status) {
      WorkerDocumentStatus.approved => (
        Colors.green.shade100,
        Colors.green.shade800,
      ),
      WorkerDocumentStatus.pendingReview => (
        Colors.amber.shade100,
        Colors.amber.shade900,
      ),
      WorkerDocumentStatus.rejected => (
        Colors.red.shade100,
        Colors.red.shade800,
      ),
      WorkerDocumentStatus.notUploaded => (
        Colors.grey.shade200,
        Colors.grey.shade700,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.arabicName,
        key: Key('worker_doc_status_${status.name}'),
        style: TextStyle(color: foreground, fontSize: 12),
      ),
    );
  }
}
