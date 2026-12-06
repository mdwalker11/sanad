import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/orders/order_chat_live_updates.dart';
import 'package:sanad/orders/order_chat_page.dart';
import 'package:sanad/orders/order_message.dart';

class _FakeChatSource implements OrderMessageDataSource {
  _FakeChatSource({
    List<OrderMessage>? messages,
    this.loadError,
    this.sendError,
  }) : _messages = List.of(messages ?? const []);

  List<OrderMessage> _messages;
  Object? loadError;
  final Object? sendError;

  int loadCount = 0;
  int sendCount = 0;
  int markReadCount = 0;

  @override
  Future<List<OrderMessage>> loadMessages({
    required String orderId,
    required String customerId,
  }) async {
    loadCount++;
    if (loadError != null) throw loadError!;
    return List.of(_messages);
  }

  @override
  Future<OrderMessage> sendText({
    required String orderId,
    required String customerId,
    required String text,
  }) async {
    sendCount++;
    if (sendError != null) throw sendError!;
    final message = OrderMessage(
      id: 'm$sendCount',
      orderId: orderId,
      senderId: customerId,
      text: text,
      createdAt: DateTime.now(),
    );
    _messages.add(message);
    return message;
  }

  @override
  Future<void> markOtherPartyMessagesRead({
    required String orderId,
    required String customerId,
  }) async {
    markReadCount++;
  }
}

OrderMessage _m(String id, String text, {String sender = 'customer-1'}) =>
    OrderMessage(
      id: id,
      orderId: 'order-1',
      senderId: sender,
      text: text,
      createdAt: DateTime.now(),
    );

Future<void> _pump(WidgetTester tester, _FakeChatSource source) {
  return tester.pumpWidget(
    MaterialApp(
      home: OrderChatPage(
        dataSource: source,
        orderId: 'order-1',
        customerId: 'customer-1',
      ),
    ),
  );
}

/// محاكاة الاشتراك الحي: تحتفظ بآخر onMessage لتفعيلها يدوياً في الاختبار.
class _FakeLiveUpdates implements OrderChatLiveUpdates {
  int subscribeCount = 0;
  int cancelCount = 0;
  String? lastOrderId;
  void Function(OrderMessage message)? onMessage;

  @override
  void subscribe({
    required String orderId,
    required void Function(OrderMessage message) onMessage,
  }) {
    subscribeCount++;
    lastOrderId = orderId;
    this.onMessage = onMessage;
  }

  @override
  void cancel() {
    cancelCount++;
    onMessage = null;
  }
}

void main() {
  testWidgets('renders messages and marks them read', (tester) async {
    final source = _FakeChatSource(messages: [_m('m1', 'مرحباً')]);
    await _pump(tester, source);
    await tester.pumpAndSettle();

    expect(find.text('مرحباً'), findsOneWidget);
    expect(source.loadCount, 1);
    expect(source.markReadCount, 1);
  });

  testWidgets('blocks empty and duplicate sends', (tester) async {
    final source = _FakeChatSource();
    await _pump(tester, source);
    await tester.pumpAndSettle();

    // لا رسائل بعد.
    expect(find.byKey(const Key('order_chat_empty')), findsOneWidget);

    // زر الإرسال معطّل مع الحقل الفارغ.
    final sendButton = tester.widget<FilledButton>(
      find.byKey(const Key('order_chat_send')),
    );
    expect(sendButton.onPressed, isNull);

    // إرسال أول رسالة يمر مرة واحدة.
    await tester.enterText(
      find.byKey(const Key('order_chat_input')),
      'متى ستصل؟',
    );
    await tester.tap(find.byKey(const Key('order_chat_send')));
    await tester.pump();

    // أثناء الإرسال، ضغطة ثانية لا تنشئ رسالة إضافية.
    await tester.tap(find.byKey(const Key('order_chat_send')));
    await tester.pumpAndSettle();

    expect(source.sendCount, 1);
    expect(find.text('متى ستصل؟'), findsOneWidget);
  });

  testWidgets('error state offers retry and recovers', (tester) async {
    final source = _FakeChatSource(loadError: Exception('offline'));
    await _pump(tester, source);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('order_chat_retry')), findsOneWidget);

    // بعد الإصلاح، إعادة المحاولة تعرض الرسائل.
    source.loadError = null;
    source._messages = [_m('m1', 'الاتصال عاد')];
    await tester.tap(find.byKey(const Key('order_chat_retry')));
    await tester.pumpAndSettle();

    expect(find.text('الاتصال عاد'), findsOneWidget);
    expect(source.loadCount, 2);
  });

  testWidgets('send failure surfaces an Arabic retry hint', (tester) async {
    final source = _FakeChatSource(
      messages: [_m('m1', 'أهلاً')],
      sendError: Exception('offline'),
    );
    await _pump(tester, source);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'رسالة لن تصل');
    await tester.pump();
    await tester.tap(find.byKey(const Key('order_chat_send')));
    await tester.pumpAndSettle();

    expect(source.sendCount, 1);
    expect(find.text('تعذر إرسال الرسالة، حاول مجدداً'), findsOneWidget);
  });

  testWidgets('live messages arrive without reloading', (tester) async {
    final source = _FakeChatSource(messages: [_m('m1', 'أهلاً')]);
    final live = _FakeLiveUpdates();
    await tester.pumpWidget(
      MaterialApp(
        home: OrderChatPage(
          dataSource: source,
          orderId: 'order-1',
          customerId: 'customer-1',
          liveUpdates: live,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // الاشتراك محدود بالطلب الصحيح.
    expect(live.subscribeCount, 1);
    expect(live.lastOrderId, 'order-1');

    // رسالة تصل من الطرف الآخر عبر الاشتراك الحي.
    live.onMessage?.call(_m('m2', 'وصلت الآن', sender: 'worker-9'));
    await tester.pump();

    expect(source.loadCount, 1); // لم يُعد تحميل المحادثة كاملة.
    expect(find.text('وصلت الآن'), findsOneWidget);
    expect(find.byKey(const Key('order_chat_message_1')), findsOneWidget);

    // الرسالة المعادة بإرسالها (تكرار معرف) لا تُضاف مرتين.
    live.onMessage?.call(_m('m2', 'وصلت الآن', sender: 'worker-9'));
    await tester.pump();
    expect(find.text('وصلت الآن'), findsOneWidget);
  });

  testWidgets('leaving the page cancels the subscription', (tester) async {
    final source = _FakeChatSource(messages: [_m('m1', 'أهلاً')]);
    final live = _FakeLiveUpdates();
    // ندفع المحادثة كمسار ثانٍ حتى يكون للرجوع معنى فعلي.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OrderChatPage(
                      dataSource: source,
                      orderId: 'order-1',
                      customerId: 'customer-1',
                      liveUpdates: live,
                    ),
                  ),
                ),
                child: const Text('افتح المحادثة'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح المحادثة'));
    await tester.pumpAndSettle();
    expect(live.cancelCount, 0);

    // الرجوع من الصفحة يلغي الاشتراك فوراً.
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pop();
    await tester.pumpAndSettle();

    expect(live.cancelCount, 1);
    expect(live.onMessage, isNull);
  });
}
