import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/orders/customer_address.dart';

void main() {
  test('address rows parse with label and default flags', () {
    final home = CustomerAddress.fromRow({
      'id': 'a1',
      'customer_id': 'c1',
      'address_text': 'طرابلس - حي الأندلس',
      'label': 'المنزل',
      'is_default': true,
    });
    expect(home.id, 'a1');
    expect(home.customerId, 'c1');
    expect(home.displayName, 'المنزل — طرابلس - حي الأندلس');
    expect(home.isDefault, isTrue);

    final unlabeled = CustomerAddress.fromRow({
      'id': 'a2',
      'customer_id': 'c1',
      'address_text': 'طرابلس - المدينة',
    });
    expect(unlabeled.isDefault, isFalse);
    expect(unlabeled.displayName, 'طرابلس - المدينة');
  });

  test('a customer can only use their own saved address', () {
    const own = CustomerAddress(
      id: 'a1',
      customerId: 'c1',
      addressText: 'طرابلس',
    );
    assertOwnAddress(customerId: 'c1', address: own);

    const foreign = CustomerAddress(
      id: 'a2',
      customerId: 'c2',
      addressText: 'طرابلس',
    );
    expect(
      () => assertOwnAddress(customerId: 'c1', address: foreign),
      throwsA(isA<CustomerAddressException>()),
    );
    expect(
      () => assertOwnAddress(customerId: '', address: own),
      throwsA(isA<CustomerAddressException>()),
    );
  });
}
