import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

enum MenuGlyph {
  attendance,
  late,
  location,
  permission,
  trip,
  leave,
  performance,
  more,
}

class MenuIcon extends StatelessWidget {
  const MenuIcon(this.glyph, {super.key});

  final MenuGlyph glyph;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(42),
      painter: _MenuIconPainter(glyph),
    );
  }
}

class _MenuIconPainter extends CustomPainter {
  const _MenuIconPainter(this.glyph);

  static const extent = 48.0;
  static const _navy = AppColors.primary;
  static const _lightNavy = AppColors.primaryLight;

  final MenuGlyph glyph;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / extent;
    canvas.save();
    canvas.translate(
      (size.width - extent * scale) / 2,
      (size.height - extent * scale) / 2,
    );
    canvas.scale(scale);

    switch (glyph) {
      case MenuGlyph.attendance:
        _attendance(canvas);
      case MenuGlyph.late:
        _late(canvas);
      case MenuGlyph.location:
        _location(canvas);
      case MenuGlyph.permission:
        _permission(canvas);
      case MenuGlyph.trip:
        _trip(canvas);
      case MenuGlyph.leave:
        _leave(canvas);
      case MenuGlyph.performance:
        _performance(canvas);
      case MenuGlyph.more:
        _more(canvas);
    }

    canvas.restore();
  }

  void _attendance(Canvas canvas) {
    const blue = Color(0xFF287BE8);
    final ridges = Path()
      ..moveTo(6, 21)
      ..cubicTo(9, 12, 16, 8, 24, 8)
      ..cubicTo(33, 8, 40, 14, 42, 22)
      ..moveTo(8, 32)
      ..cubicTo(11, 29, 9, 24, 13, 19)
      ..cubicTo(21, 9, 37, 14, 37, 26)
      ..cubicTo(37, 29, 39, 31, 42, 32)
      ..moveTo(12, 37)
      ..cubicTo(16, 33, 14, 28, 17, 23)
      ..cubicTo(21, 17, 31, 18, 32, 26)
      ..cubicTo(32, 31, 35, 35, 39, 36)
      ..moveTo(17, 41)
      ..cubicTo(20, 37, 20, 34, 20, 31)
      ..moveTo(23, 41)
      ..quadraticBezierTo(24, 39, 24, 37);
    canvas.drawPath(ridges, _stroke(_navy, 2.8));

    final centerRidge = Path()
      ..moveTo(21, 26)
      ..cubicTo(22, 23, 27, 23, 27, 27)
      ..cubicTo(27, 33, 29, 37, 34, 40);
    canvas.drawPath(centerRidge, _stroke(blue, 2.8));
    canvas.drawCircle(const Offset(40, 10), 2.3, _fill(blue));
  }

  void _late(Canvas canvas) {
    const coral = Color(0xFFFF8A75);
    const clock = Offset(22, 23);
    canvas.drawCircle(clock, 17, _fill(_navy));
    canvas.drawCircle(clock, 12, _fill(const Color(0xFFE6ECF8)));
    final hands = Path()
      ..moveTo(22, 15.5)
      ..lineTo(22, 23)
      ..lineTo(27, 26);
    canvas.drawPath(hands, _stroke(_navy, 2.8));

    const badge = Offset(36, 35);
    canvas.drawCircle(badge, 9, _fill(AppColors.surface));
    canvas.drawCircle(badge, 7.3, _fill(coral));
    canvas.drawLine(
      const Offset(36, 31.2),
      const Offset(36, 35.4),
      _stroke(_navy, 2),
    );
    canvas.drawCircle(const Offset(36, 38.6), 1.2, _fill(_navy));
  }

  void _location(Canvas canvas) {
    const lavender = Color(0xFFA48CF5);
    final map = Path()
      ..moveTo(8, 32)
      ..lineTo(17, 29)
      ..lineTo(31, 33)
      ..lineTo(40, 30)
      ..lineTo(44, 39)
      ..lineTo(31, 44)
      ..lineTo(17, 40)
      ..lineTo(4, 44)
      ..close();
    canvas.drawPath(map, _fill(const Color(0xFFE3DAFF)));
    final folds = Path()
      ..moveTo(17, 31)
      ..lineTo(17, 39)
      ..moveTo(31, 35)
      ..lineTo(31, 43);
    canvas.drawPath(folds, _stroke(lavender, 1.8));

    final pin = Path()
      ..moveTo(24, 36)
      ..cubicTo(21, 32, 12, 24, 12, 16)
      ..cubicTo(12, 9, 17, 4, 24, 4)
      ..cubicTo(31, 4, 36, 9, 36, 16)
      ..cubicTo(36, 24, 27, 32, 24, 36)
      ..close();
    canvas.drawPath(pin, _fill(_navy));
    canvas.drawCircle(const Offset(24, 16), 5.1, _fill(lavender));
    canvas.drawCircle(const Offset(24, 16), 2, _fill(const Color(0xFFE3DAFF)));
  }

  void _permission(Canvas canvas) {
    const mint = Color(0xFF65D9BD);
    _roundedRect(canvas, const Rect.fromLTRB(8, 9, 37, 43), 5, _navy);
    _roundedRect(canvas, const Rect.fromLTRB(15, 5, 30, 14), 3, mint);
    canvas.drawCircle(const Offset(22.5, 9.5), 1.3, _fill(_navy));

    final lines = _stroke(const Color(0xFFA6B6D2), 2);
    canvas.drawLine(const Offset(15, 20), const Offset(30, 20), lines);
    canvas.drawLine(const Offset(15, 25), const Offset(27, 25), lines);
    canvas.drawLine(const Offset(15, 30), const Offset(21, 30), lines);

    canvas.drawCircle(const Offset(36, 34), 9, _fill(AppColors.surface));
    canvas.drawCircle(const Offset(36, 34), 7.3, _fill(mint));
    _check(canvas, const Offset(36, 34));
  }

  void _trip(Canvas canvas) {
    const amber = Color(0xFFFFBF64);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(17, 8, 31, 19),
        const Radius.circular(4),
      ),
      _stroke(_navy, 3),
    );
    _roundedRect(canvas, const Rect.fromLTRB(5, 15, 43, 40), 6, _navy);
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        5,
        15,
        43,
        25,
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      ),
      _fill(_lightNavy),
    );
    _roundedRect(canvas, const Rect.fromLTRB(20, 22, 28, 29), 2.5, amber);

    final tag = Path()
      ..moveTo(34, 28)
      ..lineTo(39, 29)
      ..lineTo(45, 37)
      ..quadraticBezierTo(46, 39, 44, 40)
      ..lineTo(39, 44)
      ..quadraticBezierTo(37, 45, 36, 43)
      ..lineTo(30, 35)
      ..lineTo(30, 30)
      ..close();
    canvas.drawPath(tag, _fill(amber));
    canvas.drawCircle(const Offset(34, 32), 1.35, _fill(_navy));
  }

  void _leave(Canvas canvas) {
    const rose = Color(0xFFF59BB6);
    _roundedRect(canvas, const Rect.fromLTRB(6, 11, 42, 41), 6, _navy);
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        6,
        11,
        42,
        21,
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      ),
      _fill(_lightNavy),
    );
    final rings = _stroke(rose, 3.4);
    canvas.drawLine(const Offset(16, 7), const Offset(16, 15), rings);
    canvas.drawLine(const Offset(32, 7), const Offset(32, 15), rings);

    final day = _fill(const Color(0xFFA6B6D2));
    canvas.drawCircle(const Offset(15, 27), 1.75, day);
    canvas.drawCircle(const Offset(23, 27), 1.75, day);
    canvas.drawCircle(const Offset(15, 34), 1.75, day);
    canvas.drawCircle(const Offset(23, 34), 1.75, day);
    _roundedRect(canvas, const Rect.fromLTRB(29, 25, 45, 42), 5, rose);
    _check(canvas, const Offset(37, 33.5));
  }

  void _performance(Canvas canvas) {
    const green = Color(0xFF138661);
    _roundedRect(canvas, const Rect.fromLTRB(6, 30, 15, 42), 2.5, _lightNavy);
    _roundedRect(canvas, const Rect.fromLTRB(19, 26, 28, 42), 2.5, _navy);
    _roundedRect(canvas, const Rect.fromLTRB(32, 19, 41, 42), 2.5, _navy);

    final trend = Path()
      ..moveTo(7, 24)
      ..lineTo(17, 16)
      ..lineTo(24, 19)
      ..lineTo(40, 7)
      ..moveTo(33, 7)
      ..lineTo(40, 7)
      ..lineTo(40, 14);
    canvas.drawPath(trend, _stroke(green, 2.8));
    canvas.drawCircle(const Offset(17, 16), 2, _fill(green));
  }

  void _more(Canvas canvas) {
    _roundedRect(canvas, const Rect.fromLTRB(6, 6, 22, 22), 4.5, _navy);
    _roundedRect(canvas, const Rect.fromLTRB(6, 26, 22, 42), 4.5, _lightNavy);
    _roundedRect(canvas, const Rect.fromLTRB(26, 26, 42, 42), 4.5, _navy);
    _roundedRect(
      canvas,
      const Rect.fromLTRB(26, 6, 42, 22),
      4.5,
      const Color(0xFF759BF3),
    );
    canvas.drawCircle(const Offset(37, 11), 2, _fill(const Color(0xFFDBE7FF)));
  }

  void _check(Canvas canvas, Offset center) {
    final path = Path()
      ..moveTo(center.dx - 3.2, center.dy)
      ..lineTo(center.dx - 0.9, center.dy + 2.3)
      ..lineTo(center.dx + 3.7, center.dy - 2.6);
    canvas.drawPath(path, _stroke(_navy, 1.8));
  }

  void _roundedRect(Canvas canvas, Rect rect, double radius, Color color) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      _fill(color),
    );
  }

  Paint _fill(Color color) => Paint()..color = color;

  Paint _stroke(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  bool shouldRepaint(_MenuIconPainter oldDelegate) =>
      glyph != oldDelegate.glyph;
}
