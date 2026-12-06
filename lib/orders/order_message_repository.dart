import 'package:supabase_flutter/supabase_flutter.dart';

import 'order_message.dart';

class OrderChatException implements Exception {
  const OrderChatException(this.message);
  final String message;

  @override
  String toString() => 'OrderChatException: $message';
}

/// مستودع Supabase حقيقي لمحادثة الطلب. كل عملية مقيدة بمعرّف العميل
/// ومعرّف الطلب، وRLS يفرض الحصر نفسه على مستوى الخادم.
class OrderMessageRepository implements OrderMessageDataSource {
  const OrderMessageRepository(this.client);

  final SupabaseClient client;

  /// يتأكد أن الطلب يعود لنفس العميل قبل أي عملية محادثة.
  Future<void> _ensureOwnOrder({
    required String orderId,
    required String customerId,
  }) async {
    final rows = await client
        .from('service_orders')
        .select('id')
        .eq('id', orderId)
        .eq('customer_id', customerId);
    if (rows.isEmpty) {
      throw const OrderChatException('لا يمكنك الوصول إلى محادثة هذا الطلب');
    }
  }

  @override
  Future<List<OrderMessage>> loadMessages({
    required String orderId,
    required String customerId,
  }) async {
    await _ensureOwnOrder(orderId: orderId, customerId: customerId);
    final rows = await client
        .from('order_messages')
        .select()
        .eq('order_id', orderId)
        .order('created_at');
    return rows
        .map((row) => OrderMessage.fromRow(Map<String, dynamic>.from(row)))
        .toList();
  }

  @override
  Future<OrderMessage> sendText({
    required String orderId,
    required String customerId,
    required String text,
  }) async {
    await _ensureOwnOrder(orderId: orderId, customerId: customerId);
    final draft = const OrderMessageComposer().textDraft(
      orderId: orderId,
      senderId: customerId,
      text: text,
    );
    final row = await client
        .from('order_messages')
        .insert(draft)
        .select()
        .single();
    return OrderMessage.fromRow(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> markOtherPartyMessagesRead({
    required String orderId,
    required String customerId,
  }) async {
    await _ensureOwnOrder(orderId: orderId, customerId: customerId);
    await client
        .from('order_messages')
        .update({'read_at': DateTime.now().toIso8601String()})
        .eq('order_id', orderId)
        .neq('sender_id', customerId)
        .filter('read_at', 'is', null);
  }
}
