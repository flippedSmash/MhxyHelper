import 'package:flutter/material.dart';

class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BrandPainter(),
    );
  }
}

class _BrandPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final rounded = RRect.fromRectAndRadius(
      Rect.fromLTWH(1 * s, 1 * s, 22 * s, 22 * s),
      Radius.circular(7 * s),
    );
    canvas.drawRRect(rounded, Paint()..color = const Color(0xFF1B1C19));

    final plane = Path()
      ..moveTo(6.2 * s, 5.4 * s)
      ..lineTo(16.4 * s, 10.6 * s)
      ..lineTo(11.6 * s, 12.1 * s)
      ..lineTo(9.3 * s, 16.6 * s)
      ..close();
    canvas.drawPath(plane, Paint()..color = const Color(0xFFFFFDF8));
    canvas.drawCircle(Offset(16.9 * s, 16.8 * s), 3.1 * s, Paint()..color = const Color(0xFFE24B2A));
  }

  @override
  bool shouldRepaint(covariant _BrandPainter oldDelegate) => false;
}
