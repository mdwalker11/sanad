import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class MediaUploadException implements Exception {
  const MediaUploadException(this.message);
  final String message;

  @override
  String toString() => 'MediaUploadException: $message';
}

/// الحد الأقصى لحجم وسائط الطلب: 10 ميجابايت.
const int kOrderMediaMaxBytes = 10 * 1024 * 1024;

String mediaStoragePath({
  required String userId,
  required String orderId,
  required String extension,
  required int timestamp,
}) {
  final safeExtension = extension.replaceAll('.', '').toLowerCase();
  if (userId.trim().isEmpty ||
      orderId.trim().isEmpty ||
      safeExtension.isEmpty) {
    throw const MediaUploadException('بيانات الصورة ناقصة');
  }
  return '$userId/$orderId/$timestamp.$safeExtension';
}

void validateMedia(Uint8List bytes, String extension) {
  if (bytes.isEmpty) throw const MediaUploadException('الملف فارغ');
  const allowed = {'jpg', 'jpeg', 'png', 'webp'};
  if (!allowed.contains(extension.replaceAll('.', '').toLowerCase())) {
    throw const MediaUploadException('نوع الملف غير مدعوم');
  }
  if (bytes.length > kOrderMediaMaxBytes) {
    throw const MediaUploadException(
      'حجم الملف يتجاوز الحد الأقصى 10 ميجابايت',
    );
  }
}

class OrderMediaRepository {
  const OrderMediaRepository(this.client);

  final SupabaseClient client;

  Future<String> upload({
    required String orderId,
    required String userId,
    required Uint8List bytes,
    required String extension,
    String stage = 'request',
  }) async {
    validateMedia(bytes, extension);
    final path = mediaStoragePath(
      userId: userId,
      orderId: orderId,
      extension: extension,
      timestamp: DateTime.now().microsecondsSinceEpoch,
    );
    // المرحلة الأولى: الملف في التخزين — ورسالة عربية عند الفشل.
    try {
      await client.storage.from('sanad-media').uploadBinary(path, bytes);
    } catch (_) {
      throw const MediaUploadException('تعذر رفع الملف، تحقق من الاتصال');
    }
    // المرحلة الثانية: سجل order_media — وعند فشله نحذف الملف حتى لا
    // تبقى وسائط يتيمة بلا سجل.
    try {
      await client
          .from('order_media')
          .insert({
            'order_id': orderId,
            'uploaded_by': userId,
            'media_type': extension.replaceAll('.', '').toLowerCase(),
            'stage': stage,
            'storage_path': path,
          })
          .select()
          .single();
    } catch (_) {
      try {
        await client.storage.from('sanad-media').remove([path]);
      } catch (_) {
        // التنظيف بأفضل جهد — الخطأ الأصلي هو الأهم.
      }
      throw const MediaUploadException('تعذر تسجيل الوسائط، حاول مجدداً');
    }
    return path;
  }

  Future<String> signedUrl(String path) {
    return client.storage.from('sanad-media').createSignedUrl(path, 3600);
  }
}
