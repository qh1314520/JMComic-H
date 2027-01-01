import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../ui/theme/app_palette.dart';

/// A paper plane and overlapping cloud banks behind the book.
class AboutSky extends CustomPainter {
  const AboutSky({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    const sky = Rect.fromLTWH(0, 0, 400, 320);
    canvas.save();
    canvas.scale(size.width / 400, size.height / 320);
    final base = dark ? AppPalette.dark.canvas : AppPalette.light.canvas;
    final paint = Paint();
    paint.shader = ui.Gradient.linear(
      Offset.zero,
      sky.bottomLeft,
      [
        dark ? const Color(0xFF0E1C38) : const Color(0xFFDDEEFF),
        dark ? const Color(0xFF183563) : const Color(0xFFB9DDFF),
        base,
      ],
      const [0, .46, 1],
    );
    canvas.drawRect(sky, paint);
    final cloud = dark ? const Color(0xFF416CB1) : Colors.white;
    void layer(Path edge, double top, double opacity) {
      paint.shader = ui.Gradient.linear(Offset(0, top), sky.bottomLeft, [
        cloud.withValues(alpha: opacity),
        base,
      ]);
      canvas.drawPath(
        edge
          ..lineTo(400, 320)
          ..lineTo(0, 320)
          ..close(),
        paint,
      );
    }

    layer(
      Path()
        ..moveTo(0, 131)
        ..cubicTo(17, 122, 44, 138, 47, 160)
        ..cubicTo(66, 153, 85, 165, 88, 184)
        ..cubicTo(121, 179, 140, 224, 199, 222)
        ..cubicTo(274, 222, 282, 162, 324, 173)
        ..cubicTo(326, 145, 346, 131, 371, 136)
        ..quadraticBezierTo(378, 114, 400, 110),
      120,
      dark ? .24 : .52,
    );
    layer(
      Path()
        ..moveTo(0, 179)
        ..quadraticBezierTo(13, 171, 31, 178)
        ..cubicTo(47, 146, 98, 156, 100, 194)
        ..cubicTo(124, 188, 141, 211, 140, 224)
        ..quadraticBezierTo(215, 258, 278, 212)
        ..cubicTo(285, 188, 305, 184, 321, 189)
        ..cubicTo(330, 163, 369, 158, 378, 179)
        ..quadraticBezierTo(393, 175, 400, 181),
      161,
      dark ? .33 : .84,
    );
    layer(
      Path()
        ..moveTo(0, 207)
        ..cubicTo(38, 190, 66, 234, 124, 233)
        ..cubicTo(206, 224, 265, 247, 332, 224)
        ..quadraticBezierTo(356, 191, 400, 202),
      203,
      dark ? .25 : 1,
    );
    paint.shader = null;

    // Keep the small details square on both narrow screens and tablets.
    canvas.scale(400 / size.width, 320 / size.height);
    canvas.translate(size.width / 2, size.height * .52);
    final scale = (size.width / 400).clamp(.62, 1.24);
    canvas.scale(scale);
    final ink = dark ? const Color(0xFFA2CFFF) : const Color(0xFF468AE8);
    paint.color = ink.withValues(alpha: .68);
    final trail = Path()
      ..moveTo(205, -94)
      ..cubicTo(162, -89, 183, -23, 151, -32)
      ..cubicTo(131, -38, 170, -64, 143, -19)
      ..quadraticBezierTo(134, -6, 120, -3);
    final track = trail.computeMetrics().first;
    for (double d = 0; d < track.length; d += 5) {
      canvas.drawCircle(track.getTangentForOffset(d)!.position, .9, paint);
    }
    canvas.save();
    canvas.translate(94, 7);
    canvas.rotate(-.38);
    paint.color = ink;
    canvas.drawPath(
      Path()
        ..lineTo(36, -14)
        ..lineTo(28, 2)
        ..lineTo(37, 13)
        ..close(),
      paint,
    );
    paint.color = dark ? const Color(0xFF5F96E9) : const Color(0xFF2565C9);
    canvas.drawPath(
      Path()
        ..lineTo(28, 2)
        ..lineTo(25, 10)
        ..close(),
      paint,
    );
    paint.color = dark ? const Color(0xFFDAEAFF) : Colors.white;
    canvas.drawPath(
      Path()
        ..lineTo(36, -14)
        ..lineTo(22, -2)
        ..close(),
      paint,
    );
    canvas.restore();

    for (final (x, y, radius, color) in [
      (-102.0, -30.0, 9.0, Colors.white),
      (-83.0, -45.0, 4.0, ink),
      (-126.0, 5.0, 3.0, ink),
      (79.0, -51.0, 6.0, Colors.white),
      (67.0, 30.0, 4.0, ink),
    ]) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(radius * .78, radius);
      paint.color = color;
      canvas.drawPath(
        Path()
          ..moveTo(0, -1)
          ..quadraticBezierTo(.1, -.1, 1, 0)
          ..quadraticBezierTo(.1, .1, 0, 1)
          ..quadraticBezierTo(-.1, .1, -1, 0)
          ..quadraticBezierTo(-.1, -.1, 0, -1),
        paint,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(AboutSky oldDelegate) => oldDelegate.dark != dark;
}
