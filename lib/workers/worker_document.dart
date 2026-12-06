/// Worker verification documents required before a provider can receive
/// orders on Sanad.
enum WorkerDocumentType { identity, qualification, license }

extension WorkerDocumentTypeX on WorkerDocumentType {
  String get slug => switch (this) {
    WorkerDocumentType.identity => 'identity',
    WorkerDocumentType.qualification => 'qualification',
    WorkerDocumentType.license => 'license',
  };

  String get arabicName => switch (this) {
    WorkerDocumentType.identity => 'الهوية الشخصية',
    WorkerDocumentType.qualification => 'المؤهل المهني',
    WorkerDocumentType.license => 'الرخصة',
  };

  String get pickHint => switch (this) {
    WorkerDocumentType.identity => 'بطاقة هوية سارية وواضحة',
    WorkerDocumentType.qualification => 'شهادة أو إثبات خبرة في مجال خدمتك',
    WorkerDocumentType.license => 'رخصة مهنية إن كانت خدمتك تتطلب ذلك',
  };
}

/// Parses a document type slug coming from the database.
WorkerDocumentType? workerDocumentTypeFromSlug(String? slug) => switch (slug) {
  'identity' => WorkerDocumentType.identity,
  'qualification' => WorkerDocumentType.qualification,
  'license' => WorkerDocumentType.license,
  _ => null,
};

/// How a single document appears in the worker UI.
enum WorkerDocumentStatus { notUploaded, pendingReview, approved, rejected }

extension WorkerDocumentStatusX on WorkerDocumentStatus {
  String get arabicName => switch (this) {
    WorkerDocumentStatus.notUploaded => 'لم تُرفع بعد',
    WorkerDocumentStatus.pendingReview => 'بانتظار المراجعة',
    WorkerDocumentStatus.approved => 'تمت الموافقة',
    WorkerDocumentStatus.rejected => 'مرفوضة',
  };
}

class WorkerDocumentException implements Exception {
  const WorkerDocumentException(this.message);
  final String message;

  @override
  String toString() => 'WorkerDocumentException: $message';
}

/// Maps the database verification status onto the UI status.
/// `suspended` is surfaced as rejected so the worker sees a blocking state.
WorkerDocumentStatus workerDocumentStatusFromDb(String? dbStatus) =>
    switch (dbStatus) {
      'approved' => WorkerDocumentStatus.approved,
      'rejected' => WorkerDocumentStatus.rejected,
      'suspended' => WorkerDocumentStatus.rejected,
      'pending' => WorkerDocumentStatus.pendingReview,
      _ => WorkerDocumentStatus.notUploaded,
    };

class WorkerDocument {
  const WorkerDocument({
    required this.type,
    required this.status,
    this.storagePath,
    this.createdAt,
  });

  factory WorkerDocument.fromRow(Map<String, dynamic> row) {
    final type = workerDocumentTypeFromSlug(row['document_type'] as String?);
    if (type == null) {
      throw const WorkerDocumentException('نوع وثيقة غير معروف');
    }
    DateTime? createdAt;
    final rawCreatedAt = row['created_at'];
    if (rawCreatedAt is String) {
      createdAt = DateTime.tryParse(rawCreatedAt);
    }
    return WorkerDocument(
      type: type,
      status: workerDocumentStatusFromDb(row['status'] as String?),
      storagePath: row['storage_path'] as String?,
      createdAt: createdAt,
    );
  }

  final WorkerDocumentType type;
  final WorkerDocumentStatus status;
  final String? storagePath;
  final DateTime? createdAt;
}

/// A worker document must live under the worker's own storage folder:
/// `worker_id/document_type/file.ext`.
void validateWorkerDocumentPath(
  String path, {
  required String workerId,
  required WorkerDocumentType type,
}) {
  final segments = path.split('/');
  if (segments.length != 3) {
    throw const WorkerDocumentException('مسار الوثيقة غير صالح');
  }
  if (segments[0] != workerId) {
    throw const WorkerDocumentException(
      'لا يمكن استخدام مسار وثيقة تابعة لعامل آخر',
    );
  }
  if (segments[1] != type.slug) {
    throw const WorkerDocumentException('نوع الوثيقة لا يطابق المسار');
  }
  final file = segments[2];
  if (file.isEmpty || !file.contains('.')) {
    throw const WorkerDocumentException('مسار الوثيقة غير صالح');
  }
}

/// A worker may only submit documents under their own account.
void assertWorkerOwnsDocument({
  required String currentUserId,
  required String documentWorkerId,
}) {
  if (currentUserId.trim().isEmpty) {
    throw const WorkerDocumentException('يجب تسجيل الدخول لرفع الوثائق');
  }
  if (currentUserId != documentWorkerId) {
    throw const WorkerDocumentException('لا يمكن إرسال وثيقة باسم عامل آخر');
  }
}
