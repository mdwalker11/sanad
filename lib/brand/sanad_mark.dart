import 'package:flutter/material.dart';

/// الهوية البصرية الرسمية لسند — أعيد بناؤها 2026-12-06 من اعتماد
/// 23/10/2026: «Three Strokes Close Soft Green».
///
/// الرمز: ثلاث دعامات بنهايات مستديرة، الوسطى أطول (إيحاء السقف/البيت
/// وحركة حرف السين)، الجانبان متساويان، بتباعد قريب، بلون واحد.
/// يعمل أحادي اللون ولا يحتاج تدرجات — قوته من البنية لا من المؤثرات.
const Color kSanadPrimaryGreen = Color(0xFF4E9D80);
const Color kSanadPrimaryDeep = Color(0xFF123F31);

/// أبعاد الرمز في الصندوق المنطقي 512x512.
const double _kLogical = 512;
const double _kStroke = 88;
const double _kGap = 54;
const double _kSideHeight = 232;
const double _kMiddleHeight = 312;
const double _kBottom = 396;

/// علامة سند — ثلاث دعامات خضراء بنهايات مستديرة.
class SanadMark extends StatelessWidget {
  const SanadMark({super.key, this.size = 32, this.color = kSanadPrimaryGreen});

  /// ضلع مربع الرسم بالبكسل المنطقي.
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _SanadMarkPainter(color)),
    );
  }
}

class _SanadMarkPainter extends CustomPainter {
  const _SanadMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final scale = canvasSize.shortestSide / _kLogical;
    canvas.save();
    canvas.translate(
      (canvasSize.width - _kLogical * scale) / 2,
      (canvasSize.height - _kLogical * scale) / 2,
    );
    canvas.scale(scale);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _kStroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final totalWidth = 3 * _kStroke + 2 * _kGap;
    final left = (_kLogical - totalWidth) / 2;

    void pillar(double centerX, double height) {
      // نرسم بين سطرين مطروح منهما نصف السماكة حتى تشغل الأغطية
      // المستديرة الحدود بدقة.
      canvas.drawLine(
        Offset(centerX, _kBottom - height + _kStroke / 2),
        Offset(centerX, _kBottom - _kStroke / 2),
        paint,
      );
    }

    pillar(left + _kStroke / 2, _kSideHeight);
    pillar(left + _kStroke * 1.5 + _kGap, _kMiddleHeight);
    pillar(left + _kStroke * 2.5 + _kGap * 2, _kSideHeight);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SanadMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
