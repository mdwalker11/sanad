/// رسالة واحدة في محادثة الطلب بين العميل ومقدم الخدمة المعيّن.
class OrderMessage {
  const OrderMessage({
    required this.id,
    required this.orderId,
    required this.senderId,
    this.text,
    this.mediaPath,
    required this.createdAt,
    this.readAt,
  });

  factory OrderMessage.fromRow(Map<String, dynamic> row) {
    DateTime? parse(Object? value) => value is DateTime
        ? value
        : (value is String ? DateTime.tryParse(value) : null);
    final createdAt = parse(row['created_at']);
    if (createdAt == null) {
      throw const OrderMessageException('بيانات الرسالة غير صالحة');
    }
    return OrderMessage(
      id: (row['id'] ?? '').toString(),
      orderId: (row['order_id'] ?? '').toString(),
      senderId: (row['sender_id'] ?? '').toString(),
      text: row['text'] as String?,
      mediaPath: row['media_path'] as String?,
      createdAt: createdAt,
      readAt: parse(row['read_at']),
    );
  }

  final String id;
  final String orderId;
  final String senderId;
  final String? text;
  final String? mediaPath;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get hasMedia => mediaPath != null && mediaPath!.trim().isNotEmpty;
  bool get isRead => readAt != null;
}

class OrderMessageException implements Exception {
  const OrderMessageException(this.message);
  final String message;

  @override
  String toString() => 'OrderMessageException: $message';
}

/// يتحقق من صلاحية الرسالة قبل الإرسال: نص أو وسائط على الأقل.
class OrderMessageComposer {
  const OrderMessageComposer({this.maxTextLength = 2000});

  final int maxTextLength;

  /// يعيد رسالة خطأ عربية إن كانت الرسالة غير صالحة، أو null إذا صلحت.
  String? validate({String? text, String? mediaPath}) {
    final trimmed = (text ?? '').trim();
    final hasMedia = mediaPath != null && mediaPath.trim().isNotEmpty;
    if (trimmed.isEmpty && !hasMedia) {
      return 'لا يمكن إرسال رسالة فارغة';
    }
    if (trimmed.length > maxTextLength) {
      return 'الرسالة أطول من الحد المسموح';
    }
    return null;
  }

  /// بيانات رسالة نصية جاهزة للإدخال في الجدول.
  Map<String, dynamic> textDraft({
    required String orderId,
    required String senderId,
    required String text,
  }) {
    final problem = validate(text: text);
    if (problem != null) throw OrderMessageException(problem);
    if (orderId.trim().isEmpty || senderId.trim().isEmpty) {
      throw const OrderMessageException('بيانات الرسالة ناقصة');
    }
    return {'order_id': orderId, 'sender_id': senderId, 'text': text.trim()};
  }
}

/// عقد مصدر بيانات المحادثة — مقيد بالعميل والطلب حتى تبقى الواجهة
/// قابلة للاختبار دون اتصال حقيقي، وRLS يفرض القيد نفسه في الخادم.
abstract class OrderMessageDataSource {
  Future<List<OrderMessage>> loadMessages({
    required String orderId,
    required String customerId,
  });

  Future<OrderMessage> sendText({
    required String orderId,
    required String customerId,
    required String text,
  });

  Future<void> markOtherPartyMessagesRead({
    required String orderId,
    required String customerId,
  });
}
