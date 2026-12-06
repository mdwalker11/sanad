import 'package:flutter/material.dart';

import 'order_chat_live_updates.dart';
import 'order_message.dart';

/// محادثة الطلب بين العميل ومقدم الخدمة المعيّن.
///
/// تعتمد على [OrderMessageDataSource] فقط حتى تختبر دون اتصال حقيقي،
/// وتُبقي كل عملية مقيدة بالعميل والطلب.
/// إن مُرّر [liveUpdates] تصل الرسائل الجديدة لحظة إدراجها (اشتراك محدود
/// بطلب واحد يُلغى عند مغادرة الصفحة).
class OrderChatPage extends StatefulWidget {
  const OrderChatPage({
    super.key,
    required this.dataSource,
    required this.orderId,
    required this.customerId,
    this.liveUpdates,
    this.title = 'محادثة الطلب',
  });

  final OrderMessageDataSource dataSource;
  final String orderId;
  final String customerId;
  final OrderChatLiveUpdates? liveUpdates;
  final String title;

  @override
  State<OrderChatPage> createState() => _OrderChatPageState();
}

class _OrderChatPageState extends State<OrderChatPage> {
  final _input = TextEditingController();
  List<OrderMessage>? _messages;
  String? _error;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
    widget.liveUpdates?.subscribe(
      orderId: widget.orderId,
      onMessage: _onLiveMessage,
    );
  }

  @override
  void dispose() {
    widget.liveUpdates?.cancel();
    _input.dispose();
    super.dispose();
  }

  /// رسالة وصلت عبر الاشتراك الحي: تُضاف إن كانت جديدة (قد تصل مرتين —
  /// مرة من إرسالنا المحلي ومرة من Realtime — فيُكرَّم التكرار بالمعرّف).
  void _onLiveMessage(OrderMessage message) {
    if (!mounted) return;
    final messages = _messages;
    if (messages == null) return; // الحمل الأول لم يكتمل — سيجلبها كاملة.
    if (messages.any((m) => m.id == message.id)) return;
    setState(() => _messages = [...messages, message]);
  }

  Future<void> _load() async {
    try {
      final messages = await widget.dataSource.loadMessages(
        orderId: widget.orderId,
        customerId: widget.customerId,
      );
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _error = null;
      });
      await widget.dataSource.markOtherPartyMessagesRead(
        orderId: widget.orderId,
        customerId: widget.customerId,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل المحادثة، تحقق من الاتصال');
      }
    }
  }

  Future<void> _send() async {
    if (_sending) return; // منع الضغط المتكرر أثناء الإرسال.
    final problem = const OrderMessageComposer().validate(text: _input.text);
    if (problem != null) return; // منع الإرسال الفارغ.
    setState(() => _sending = true);
    try {
      final sent = await widget.dataSource.sendText(
        orderId: widget.orderId,
        customerId: widget.customerId,
        text: _input.text,
      );
      if (!mounted) return;
      _input.clear();
      setState(() {
        _messages = [...?_messages, sent];
        _sending = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إرسال الرسالة، حاول مجدداً')),
        );
      }
    }
  }

  bool get _canSend =>
      !_sending &&
      const OrderMessageComposer().validate(text: _input.text) == null;

  @override
  Widget build(BuildContext context) {
    final messages = _messages;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Column(
          children: [
            Expanded(
              child: _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('تعذر تحميل المحادثة، تحقق من الاتصال'),
                          const SizedBox(height: 12),
                          FilledButton(
                            key: const Key('order_chat_retry'),
                            onPressed: _load,
                            child: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    )
                  : messages == null
                  ? const Center(
                      key: Key('order_chat_loading'),
                      child: CircularProgressIndicator(),
                    )
                  : messages.isEmpty
                  ? const Center(
                      key: Key('order_chat_empty'),
                      child: Text('لا توجد رسائل بعد'),
                    )
                  : ListView.builder(
                      key: const Key('order_chat_messages'),
                      padding: const EdgeInsets.all(12),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final message = messages[index];
                        final mine = message.senderId == widget.customerId;
                        return Align(
                          alignment: mine
                              ? AlignmentDirectional.centerStart
                              : AlignmentDirectional.centerEnd,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            constraints: BoxConstraints(
                              maxWidth:
                                  MediaQuery.of(context).size.width * 0.75,
                            ),
                            decoration: BoxDecoration(
                              color: mine
                                  ? const Color(0xFFDDF3E4)
                                  : Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              message.text ?? '',
                              key: Key('order_chat_message_$index'),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('order_chat_input'),
                        controller: _input,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: 'اكتب رسالتك…',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('order_chat_send'),
                      onPressed: _canSend ? _send : null,
                      child: _sending
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
