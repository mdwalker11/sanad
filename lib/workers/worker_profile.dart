class WorkerProfileException implements Exception {
  const WorkerProfileException(this.message);
  final String message;

  @override
  String toString() => message;
}

class WorkerProfileDraft {
  WorkerProfileDraft({
    required this.userId,
    required this.bio,
    required this.yearsExperience,
    required this.gender,
    required this.hasTools,
    required this.hasTransport,
  }) {
    if (userId.trim().isEmpty || bio.trim().isEmpty) {
      throw ArgumentError('بيانات ملف العامل ناقصة');
    }
    if (yearsExperience < 0) {
      throw ArgumentError('سنوات الخبرة غير صالحة');
    }
  }

  /// إعادة فتح ملف محفوظ: يقرأ صف قاعدة البيانات بقيم افتراضية آمنة
  /// لأي عمود ناقص حتى لا تنهار الواجهة على بيانات قديمة ناقصة.
  factory WorkerProfileDraft.fromRow(Map<String, dynamic> row) {
    return WorkerProfileDraft._(
      userId: (row['user_id'] ?? '').toString(),
      bio: (row['bio'] as String?) ?? '',
      yearsExperience: (row['years_experience'] as num?)?.toInt() ?? 0,
      gender: (row['gender'] as String?) ?? 'male',
      hasTools: (row['has_tools'] as bool?) ?? false,
      hasTransport: (row['has_transport'] as bool?) ?? false,
    );
  }

  WorkerProfileDraft._({
    required this.userId,
    required this.bio,
    required this.yearsExperience,
    required this.gender,
    required this.hasTools,
    required this.hasTransport,
  });

  final String userId;
  final String bio;
  final int yearsExperience;
  final String gender;
  final bool hasTools;
  final bool hasTransport;

  Map<String, dynamic> toInsertMap() => {
    'user_id': userId,
    'bio': bio.trim(),
    'years_experience': yearsExperience,
    'gender': gender,
    'has_tools': hasTools,
    'has_transport': hasTransport,
    'verification_status': 'pending',
  };
}
