import 'worker_document.dart';

/// Upload progress states for the documents UI. While a document is
/// [uploading] the submit control stays disabled to prevent duplicate sends.
enum WorkerDocumentUploadStatus { ready, uploading, done, failed }

extension WorkerDocumentUploadStatusX on WorkerDocumentUploadStatus {
  String get arabicName => switch (this) {
    WorkerDocumentUploadStatus.ready => 'جاهز',
    WorkerDocumentUploadStatus.uploading => 'جارٍ الرفع',
    WorkerDocumentUploadStatus.done => 'اكتمل',
    WorkerDocumentUploadStatus.failed => 'فشل',
  };
}

/// Aggregated state of the three required documents for the onboarding UI.
class WorkerDocumentsState {
  const WorkerDocumentsState(this.documents);

  factory WorkerDocumentsState.fromRows(List<Map<String, dynamic>> rows) {
    final byType = <WorkerDocumentType, WorkerDocument>{};
    for (final row in rows) {
      final document = WorkerDocument.fromRow(row);
      byType[document.type] = document;
    }
    return WorkerDocumentsState(byType);
  }

  /// بناء الحالة من كائنات وثائق محملة مسبقاً (أحدث سجل لكل نوع يفوز).
  factory WorkerDocumentsState.fromDocuments(List<WorkerDocument> documents) {
    final byType = <WorkerDocumentType, WorkerDocument>{};
    for (final document in documents) {
      byType[document.type] = document;
    }
    return WorkerDocumentsState(byType);
  }

  static const List<WorkerDocumentType> requiredTypes =
      WorkerDocumentType.values;

  final Map<WorkerDocumentType, WorkerDocument> documents;

  WorkerDocumentStatus statusOf(WorkerDocumentType type) =>
      documents[type]?.status ?? WorkerDocumentStatus.notUploaded;

  int get approvedCount => requiredTypes
      .where((type) => statusOf(type) == WorkerDocumentStatus.approved)
      .length;

  /// A provider is only eligible for dispatch once all three documents are
  /// approved by the review team.
  bool get allApproved => approvedCount == requiredTypes.length;

  bool get canReceiveOrders => allApproved;
}
