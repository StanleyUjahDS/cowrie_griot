import 'package:flutter/material.dart';

/// Backend-verified badge for the Griot platform owner.
class GriotOwnerBadge extends StatelessWidget {
  const GriotOwnerBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 16.0 : 24.0;
    return Semantics(
      label: 'Griot Owner',
      child: CustomPaint(
        size: Size.square(size),
        painter: _OwnerBadgePainter(),
      ),
    );
  }
}

class _OwnerBadgePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inset = size.shortestSide * .06;
    final w = size.width;
    final h = size.height;
    final shield = Path()
      ..moveTo(w / 2, inset)
      ..lineTo(w - inset, h * .25)
      ..lineTo(w - inset * 1.3, h * .58)
      ..cubicTo(w * .9, h * .78, w * .68, h * .91, w / 2, h - inset)
      ..cubicTo(w * .32, h * .91, w * .1, h * .78, inset * 1.3, h * .58)
      ..lineTo(inset, h * .25)
      ..close();
    canvas.drawPath(
      shield,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFE08A), Color(0xFFC57920), Color(0xFF8A4A0B)],
        ).createShader(rect),
    );
    canvas.drawPath(
      shield,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.shortestSide * .045
        ..color = const Color(0xFFFFF4C2),
    );
    final crown = Paint()
      ..color = const Color(0xFF5C3508)
      ..style = PaintingStyle.fill;
    final crownPath = Path()
      ..moveTo(w * .28, h * .43)
      ..lineTo(w * .36, h * .58)
      ..lineTo(w * .5, h * .46)
      ..lineTo(w * .64, h * .58)
      ..lineTo(w * .72, h * .43)
      ..lineTo(w * .66, h * .7)
      ..lineTo(w * .34, h * .7)
      ..close();
    canvas.drawPath(crownPath, crown);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
