import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/brand/sanad_mark.dart';

void main() {
  test('brand colors match the approved 23/10 identity', () {
    // الاعتماد الموثق: Three Strokes Close Soft Green بلون #4E9D80
    // وPrimaryDeep #123F31.
    expect(kSanadPrimaryGreen, const Color(0xFF4E9D80));
    expect(kSanadPrimaryDeep, const Color(0xFF123F31));
  });

  testWidgets('SanadMark renders inside its box without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: SanadMark(size: 64))),
      ),
    );
    expect(find.byType(SanadMark), findsOneWidget);
    final box = tester.getSize(find.byType(SanadMark));
    expect(box.width, 64);
    expect(box.height, 64);
  });

  testWidgets('SanadMark paints in mono (white) for dark surfaces', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ColoredBox(
          color: kSanadPrimaryDeep,
          child: Center(child: SanadMark(size: 48, color: Colors.white)),
        ),
      ),
    );
    expect(
      find.byWidgetPredicate((w) => w is SanadMark && w.color == Colors.white),
      findsOneWidget,
    );
  });
}
