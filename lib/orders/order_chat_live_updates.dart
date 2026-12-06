import 'package:supabase_flutter/supabase_flutter.dart';

import 'order_message.dart';

/// تحديثات حية لرسائل محادثة الطلب.
///
/// عقد مستقل حتى تبقى الصفحة قابلة للاختبار دون اتصال؛ التنفيذ الفعلي
/// [SupabaseOrderChatLiveUpdates] يشترك في إدراج الرسائل لطلب واحد فقط.
abstract class OrderChatLiveUpdates {
  /// يشترك في الرسائل الجديدة للطلب [orderId] ويُسلّم كل واحدة إلى [onMessage].
  /// الاستدعاء الثاني يلغي الاشتراك السابق.
  void subscribe({
    required String orderId,
    required void Function(OrderMessage message) onMessage,
  });

  /// يلغي الاشتراك الحالي — يستدعى عند مغادرة الصفحة.
  void cancel();
}

/// تنفيذ Supabase Realtime: اشتراك مفلتر بعمود الطلب في جدول order_messages.
///
/// الصفوف تخضع لـ RLS فلا تصل إلا الرسائل المصرح بها، والاشتراك محدود
/// بطلب واحد ويُزال فور مغادرة الصفحة.
class SupabaseOrderChatLiveUpdates implements OrderChatLiveUpdates {
  SupabaseOrderChatLiveUpdates({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  RealtimeChannel? _channel;

  @override
  void subscribe({
    required String orderId,
    required void Function(OrderMessage message) onMessage,
  }) {
    cancel();
    final channel = _client.realtime.channel('order_chat:$orderId');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'order_messages',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'order_id',
        value: orderId,
      ),
      callback: (payload) {
        try {
          onMessage(OrderMessage.fromRow(payload.newRecord));
        } catch (_) {
          // صف لا يطابق بنية الرسالة — نتجاهله بأمان.
        }
      },
    );
    channel.subscribe();
    _channel = channel;
  }

  @override
  void cancel() {
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      _client.realtime.removeChannel(channel);
    }
  }
}
