import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/orders/customer_address.dart';
import 'package:sanad/orders/order_repository.dart';
import 'package:sanad/orders/order_request.dart';
import 'package:sanad/orders/create_order_page.dart';

class _FakeOrderSink implements OrderSink {
  final createdAddresses = <Map<String, String>>[];
  final createdOrders = <OrderRequest>[];

  @override
  Future<Map<String, dynamic>> createAddress({
    required String customerId,
    required String addressText,
  }) async {
    createdAddresses.add({
      'customer_id': customerId,
      'address_text': addressText,
    });
    return {'id': 'new-address-id', 'address_text': addressText};
  }

  @override
  Future<Map<String, dynamic>> createOrder(OrderRequest request) async {
    createdOrders.add(request);
    return {'id': 'order-id'};
  }
}

class _FakeAddressSource implements SavedAddressSource {
  _FakeAddressSource(this.addresses);

  List<CustomerAddress> addresses;

  @override
  Future<List<CustomerAddress>> loadAddresses(String customerId) async {
    return List.of(addresses);
  }
}

const _home = CustomerAddress(
  id: 'addr-1',
  customerId: 'customer-1',
  addressText: 'طرابلس - حي الأندلس',
  label: 'المنزل',
);

Future<void> _pump(
  WidgetTester tester, {
  required OrderSink sink,
  SavedAddressSource? addressSource,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: CreateOrderPage(
        serviceId: 'service-1',
        serviceName: 'السباكة',
        customerId: 'customer-1',
        repository: sink,
        addressSource: addressSource,
      ),
    ),
  );
}

void main() {
  testWidgets('choosing a saved address reuses it without creating a new one', (
    tester,
  ) async {
    final sink = _FakeOrderSink();
    await _pump(tester, sink: sink, addressSource: _FakeAddressSource([_home]));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('saved_address_picker')), findsOneWidget);
    expect(find.text('عنوان جديد'), findsOneWidget);

    await tester.tap(find.byKey(const Key('saved_address_picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المنزل — طرابلس - حي الأندلس').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      'تسريب مياه تحت الحوض',
    );
    await tester.tap(find.byKey(const Key('create_order_submit')));
    await tester.pumpAndSettle();

    // استُخدم معرف العنوان المحفوظ ولم يُنشأ عنوان جديد.
    expect(sink.createdAddresses, isEmpty);
    expect(sink.createdOrders.single.addressId, 'addr-1');
  });

  testWidgets('new address entry still creates an address', (tester) async {
    final sink = _FakeOrderSink();
    await _pump(tester, sink: sink, addressSource: _FakeAddressSource([_home]));
    await tester.pumpAndSettle();

    // العنوان الجديد هو الخيار الافتراضي: يبقى حقل الإدخال ظاهراً.
    await tester.enterText(find.byType(TextField).first, 'صيانة تكييف');
    await tester.enterText(find.byType(TextField).last, 'طرابلس -市中心');
    await tester.tap(find.byKey(const Key('create_order_submit')));
    await tester.pumpAndSettle();

    expect(sink.createdAddresses.single['address_text'], 'طرابلس -市中心');
    expect(sink.createdOrders.single.addressId, 'new-address-id');
  });

  testWidgets('another customer address cannot be used', (tester) async {
    final sink = _FakeOrderSink();
    const foreign = CustomerAddress(
      id: 'addr-9',
      customerId: 'someone-else',
      addressText: 'طرابلس - الغريشة',
    );
    await _pump(
      tester,
      sink: sink,
      addressSource: _FakeAddressSource([foreign]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('saved_address_picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('طرابلس - الغريشة').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'تنظيف عام');
    await tester.tap(find.byKey(const Key('create_order_submit')));
    await tester.pumpAndSettle();

    expect(find.text('لا يمكن استخدام عنوان عميل آخر'), findsOneWidget);
    expect(sink.createdOrders, isEmpty);
  });
}
