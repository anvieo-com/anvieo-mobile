import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

enum NavGlyph { home, performance, history, profile }

/// Ikon menu bawah, segaya dengan `MenuIcon`: garis abu-abu saat tidak aktif,
/// navy berisi dengan satu warna aksen saat aktif.
class NavIcon extends StatelessWidget {
  const NavIcon(this.glyph, {super.key, required this.active, this.size = 26});

  final NavGlyph glyph;
  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _NavIconPainter(glyph, active));
}

class _NavIconPainter extends CustomPainter {
  const _NavIconPainter(this.glyph, this.active);

  static const _extent = 28.0;
  static const _navy = AppColors.primary;

  final NavGlyph glyph;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.shortestSide / _extent);
    switch (glyph) {
      case NavGlyph.home:
        _home(canvas);
      case NavGlyph.performance:
        _performance(canvas);
      case NavGlyph.history:
        _history(canvas);
      case NavGlyph.profile:
        _profile(canvas);
    }
    canvas.restore();
  }

  void _home(Canvas canvas) {
    final house = Path()
      ..moveTo(4.5, 12.6)
      ..lineTo(12.4, 5.4)
      ..quadraticBezierTo(14, 4, 15.6, 5.4)
      ..lineTo(23.5, 12.6)
      ..lineTo(23.5, 21)
      ..quadraticBezierTo(23.5, 24, 20.5, 24)
      ..lineTo(7.5, 24)
      ..quadraticBezierTo(4.5, 24, 4.5, 21)
      ..close();
    _shape(canvas, house);
    final door = RRect.fromLTRBAndCorners(
      11, 16, 17, 24,
      topLeft: const Radius.circular(2.4),
      topRight: const Radius.circular(2.4),
    );
    canvas.drawRRect(door, active ? _fill(const Color(0xFF759BF3)) : _line());
  }

  void _performance(Canvas canvas) {
    for (final (left, top) in const [(4.5, 17.0), (11.5, 13.5), (18.5, 10.0)]) {
      _shape(canvas, Path()..addRRect(RRect.fromLTRBR(left, top, left + 5, 24, const Radius.circular(1.6))));
    }
    final trend = Path()
      ..moveTo(5, 11.5)
      ..lineTo(11, 7.2)
      ..lineTo(14.5, 9)
      ..lineTo(21, 4.4);
    canvas.drawPath(trend, active ? _line(const Color(0xFF138661), 2.2) : _line());
  }

  void _history(Canvas canvas) {
    const center = Offset(14, 14);
    if (active) {
      canvas.drawCircle(center, 10, _fill(_navy));
      canvas.drawCircle(center, 6.9, _fill(const Color(0xFFE6ECF8)));
    } else {
      // Lingkaran terbuka dengan panah mundur di kiri atas.
      canvas.drawArc(Rect.fromCircle(center: center, radius: 9.5), -pi * 0.82, pi * 1.72, false, _line());
      canvas.drawPath(
        Path()
          ..moveTo(5, 4.8)
          ..lineTo(5.3, 9.3)
          ..lineTo(9.8, 9),
        _line(),
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(14, active ? 10 : 9)
        ..lineTo(14, 14.4)
        ..lineTo(17, 16.2),
      active ? _line(const Color(0xFFE8705A), 2.2) : _line(),
    );
  }

  void _profile(Canvas canvas) {
    const head = Offset(14, 9.2);
    canvas.drawCircle(head, 4.9, active ? _fill(const Color(0xFFA48CF5)) : _line());
    _shape(
      canvas,
      Path()
        ..moveTo(5, 23)
        ..cubicTo(5, 18.6, 8.6, 16.6, 14, 16.6)
        ..cubicTo(19.4, 16.6, 23, 18.6, 23, 23)
        ..quadraticBezierTo(23, 24, 22, 24)
        ..lineTo(6, 24)
        ..quadraticBezierTo(5, 24, 5, 23)
        ..close(),
    );
  }

  void _shape(Canvas canvas, Path path) => canvas.drawPath(path, active ? _fill(_navy) : _line());

  Paint _fill(Color color) => Paint()..color = color;

  Paint _line([Color color = AppColors.textSecondary, double width = 1.9]) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  bool shouldRepaint(_NavIconPainter old) => glyph != old.glyph || active != old.active;
}
