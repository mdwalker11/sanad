import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/main.dart';

void main() {
  testWidgets('unconfigured preview home fails honestly, no fake services', (
    tester,
  ) async {
    await tester.pumpWidget(const SanadApp());
    await tester.pumpAndSettle();

    expect(find.text('سند'), findsOneWidget);
    expect(find.byKey(const Key('services_load_error')), findsOneWidget);
    expect(find.byKey(const Key('services_retry')), findsOneWidget);
    // لا بيانات وهمية تخفي العطل.
    expect(find.text('تنظيف المنزل'), findsNothing);
    expect(find.text('السباكة'), findsNothing);
  });

  testWidgets('retry reloads the services future', (tester) async {
    await tester.pumpWidget(const SanadApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('services_retry')));
    await tester.pump(); // إطار الانتظار
    await tester.pump(); // اكتمال المستقبل بالخطأ مجدداً

    // ما زلنا بلا اتصال: بطاقة الخطأ باقية والزر قابل للضغط مجدداً.
    expect(find.byKey(const Key('services_load_error')), findsOneWidget);
  });
}
