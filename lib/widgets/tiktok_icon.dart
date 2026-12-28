import 'package:material_ui/material_ui.dart';

/// Simple TikTok-style musical note icon in one color.
class TikTokIcon extends StatelessWidget {
  const TikTokIcon({
    super.key,
    this.size = 24,
    this.color = const Color(0xFF5F6B7A),
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _TikTokPainter(color)),
    );
  }
}

class _TikTokPainter extends CustomPainter {
  const _TikTokPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    canvas.save();
    canvas.scale(scale, scale);
    final paint = Paint()..color = color;
    final stem = Path()
      ..moveTo(10.0, 2.4)
      ..lineTo(12.6, 2.4)
      ..lineTo(12.6, 15.9)
      ..lineTo(10.0, 15.9)
      ..close();
    canvas.drawPath(stem, paint);
    final flag = Path()
      ..moveTo(12.6, 2.9)
      ..cubicTo(13.1, 6.2, 15.5, 8.6, 18.9, 8.9)
      ..lineTo(18.9, 12.1)
      ..cubicTo(15.7, 11.9, 13.5, 10.5, 12.6, 8.8)
      ..close();
    canvas.drawPath(flag, paint);
    canvas.drawCircle(const Offset(8.0, 16.3), 3.5, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TikTokPainter oldDelegate) =>
      oldDelegate.color != color;
}
