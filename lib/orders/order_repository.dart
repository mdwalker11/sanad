import 'package:supabase_flutter/supabase_flutter.dart';

import 'customer_address.dart';
import 'order_request.dart';

/// العقد الذي تعتمد عليه شاشة إنشاء الطلب.
///
/// وجوده يسمح باختبار الشاشة — بما فيها حالات الفشل والضغط المزدوج —
/// دون أي اتصال بـ Supabase.
abstract class OrderSink {
  Future<Map<String, dynamic>> createAddress({
    required String customerId,
    required String addressText,
  });

  Future<Map<String, dynamic>> createOrder(OrderRequest request);
}

/// عقد العناوين المحفوظة — يسمح باختبار اختيار العنوان دون اتصال.
abstract class SavedAddressSource {
  Future<List<CustomerAddress>> loadAddresses(String customerId);
}

class OrderRepository implements OrderSink, SavedAddressSource {
  const OrderRepository(this.client);

  final SupabaseClient client;

  @override
  Future<List<CustomerAddress>> loadAddresses(String customerId) async {
    final rows = await client
        .from('customer_addresses')
        .select()
        .eq('customer_id', customerId)
        .order('created_at', ascending: false);
    return rows
        .map((row) => CustomerAddress.fromRow(Map<String, dynamic>.from(row)))
        .toList();
  }

  @override
  Future<Map<String, dynamic>> createAddress({
    required String customerId,
    required String addressText,
  }) async {
    final row = await client
        .from('customer_addresses')
        .insert({
          'customer_id': customerId,
          'label': 'عنوان الطلب',
          'address_text': addressText.trim(),
          'is_default': false,
        })
        .select('id, address_text')
        .single();
    return Map<String, dynamic>.from(row);
  }

  @override
  Future<Map<String, dynamic>> createOrder(OrderRequest request) async {
    final row = await client
        .from('service_orders')
        .insert(request.toInsertMap())
        .select()
        .single();
    return Map<String, dynamic>.from(row);
  }

  Future<List<Map<String, dynamic>>> customerOrders(String customerId) async {
    final rows = await client
        .from('service_orders')
        .select(
          'id, order_number, description, booking_type, status, created_at, '
          'service_categories(name_ar)',
        )
        .eq('customer_id', customerId)
        .order('created_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }
}
