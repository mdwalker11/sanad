/// عنوان محفوظ للعميل — يظهر عند إنشاء الطلب لاختيار سريع بدل إعادة الكتابة.
class CustomerAddress {
  const CustomerAddress({
    required this.id,
    required this.customerId,
    required this.addressText,
    this.label,
    this.isDefault = false,
  });

  factory CustomerAddress.fromRow(Map<String, dynamic> row) => CustomerAddress(
    id: (row['id'] ?? '').toString(),
    customerId: (row['customer_id'] ?? '').toString(),
    addressText: (row['address_text'] ?? '').toString(),
    label: row['label'] as String?,
    isDefault: (row['is_default'] as bool?) ?? false,
  );

  final String id;
  final String customerId;
  final String addressText;
  final String? label;
  final bool isDefault;

  String get displayName {
    final prefix = (label != null && label!.trim().isNotEmpty)
        ? '$label — '
        : '';
    return '$prefix$addressText';
  }
}

class CustomerAddressException implements Exception {
  const CustomerAddressException(this.message);
  final String message;

  @override
  String toString() => 'CustomerAddressException: $message';
}

/// حماية الاختيار: لا يمكن استخدام عنوان يخص عميلاً آخر.
void assertOwnAddress({
  required String customerId,
  required CustomerAddress address,
}) {
  if (customerId.trim().isEmpty) {
    throw const CustomerAddressException('تعذر تحديد هوية العميل');
  }
  if (address.customerId != customerId) {
    throw const CustomerAddressException('لا يمكن استخدام عنوان عميل آخر');
  }
}
