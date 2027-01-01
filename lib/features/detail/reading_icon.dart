import 'package:material_ui/material_ui.dart';

/// Two open pages sharing one spine, without interior lines at small sizes.
class ReadingIcon extends StatelessWidget {
  const ReadingIcon({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size.square(24), painter: _BookPainter(color));
}

class _BookPainter extends CustomPainter {
  const _BookPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final book = Path()
      ..moveTo(12, 7)
      ..quadraticBezierTo(8, 4, 2, 5)
      ..lineTo(2, 18)
      ..quadraticBezierTo(8, 17, 12, 20)
      ..quadraticBezierTo(16, 17, 22, 18)
      ..lineTo(22, 5)
      ..quadraticBezierTo(16, 4, 12, 7)
      ..lineTo(12, 20);
    canvas.drawPath(book, stroke);
  }

  @override
  bool shouldRepaint(_BookPainter oldDelegate) => color != oldDelegate.color;
}
