import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/orders/order_message.dart';

void main() {
  test('composer rejects empty messages and keeps Arabic errors', () {
    const composer = OrderMessageComposer();
    expect(composer.validate(text: ''), 'لا يمكن إرسال رسالة فارغة');
    expect(composer.validate(text: '   '), 'لا يمكن إرسال رسالة فارغة');
    expect(
      composer.validate(text: null, mediaPath: null),
      'لا يمكن إرسال رسالة فارغة',
    );
    // نص أو وسائط على الأقل تكفي.
    expect(composer.validate(text: 'مرحباً'), isNull);
    expect(composer.validate(text: '', mediaPath: 'o1/1.jpg'), isNull);
    expect(composer.validate(text: 'x' * 2001), 'الرسالة أطول من الحد المسموح');
  });

  test('text draft is scoped to the order and sender', () {
    const composer = OrderMessageComposer();
    final draft = composer.textDraft(
      orderId: 'order-1',
      senderId: 'customer-1',
      text: '  مرحباً  ',
    );
    expect(draft, {
      'order_id': 'order-1',
      'sender_id': 'customer-1',
      'text': 'مرحباً',
    });
    expect(
      () => composer.textDraft(
        orderId: 'order-1',
        senderId: 'customer-1',
        text: '   ',
      ),
      throwsA(isA<OrderMessageException>()),
    );
    expect(
      () => composer.textDraft(
        orderId: '',
        senderId: 'customer-1',
        text: 'مرحباً',
      ),
      throwsA(isA<OrderMessageException>()),
    );
  });

  test('message rows parse with dates, media, and read state', () {
    final message = OrderMessage.fromRow({
      'id': 'm1',
      'order_id': 'o1',
      'sender_id': 'c1',
      'text': 'تم الوصول',
      'media_path': null,
      'created_at': '2026-10-08T13:30:00Z',
      'read_at': '2026-10-08T13:31:00Z',
    });
    expect(message.id, 'm1');
    expect(message.orderId, 'o1');
    expect(message.senderId, 'c1');
    expect(message.text, 'تم الوصول');
    expect(message.hasMedia, isFalse);
    expect(message.isRead, isTrue);
    expect(message.createdAt.year, 2026);

    final withMedia = OrderMessage.fromRow({
      'id': 'm2',
      'order_id': 'o1',
      'sender_id': 'w1',
      'text': null,
      'media_path': 'w1/o1/1.jpg',
      'created_at': DateTime(2026, 10, 8),
      'read_at': null,
    });
    expect(withMedia.hasMedia, isTrue);
    expect(withMedia.isRead, isFalse);

    expect(
      () => OrderMessage.fromRow({'id': 'm3', 'created_at': null}),
      throwsA(isA<OrderMessageException>()),
    );
  });
}
