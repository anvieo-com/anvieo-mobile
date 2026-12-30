import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// Latar halaman login: garis kotak abu tipis dengan beberapa kotak gelap
/// transparan yang muncul dan hilang di tempat acak.
///
/// Bila pengguna mematikan animasi di pengaturan perangkat, hanya garisnya
/// yang ditampilkan.
class LoginGridBackground extends StatefulWidget {
  const LoginGridBackground({super.key, required this.child});

  final Widget child;

  @override
  State<LoginGridBackground> createState() => _LoginGridBackgroundState();
}

class _LoginGridBackgroundState extends State<LoginGridBackground>
    with SingleTickerProviderStateMixin {
  final _seconds = ValueNotifier<double>(0);
  final _seed = math.Random().nextInt(1 << 20);
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      _seconds.value = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate = !MediaQuery.disableAnimationsOf(context);
    if (animate && !_ticker.isActive) {
      _ticker.start();
    } else if (!animate && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context);

    return Stack(
      children: [
        // Setinggi layar penuh, supaya pola tidak bergeser saat keyboard muncul.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.sizeOf(context).height,
          child: IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: [
                const RepaintBoundary(
                  child: CustomPaint(painter: _GridLinesPainter()),
                ),
                if (animate)
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: _GridCellsPainter(seconds: _seconds, seed: _seed),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Positioned.fill(child: widget.child),
      ],
    );
  }
}

const _cellSize = 40.0;

/// Kolom digeser agar potongan kotak di tepi kiri dan kanan sama lebar.
double _gridLeft(Size size) {
  final columns = (size.width / _cellSize).ceil();
  return (size.width - columns * _cellSize) / 2;
}

class _GridLinesPainter extends CustomPainter {
  const _GridLinesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = AppColors.textSecondary.withValues(alpha: 0.11)
      ..strokeWidth = 1;

    for (var x = _gridLeft(size); x <= size.width; x += _cellSize) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (var y = 0.0; y <= size.height; y += _cellSize) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
  }

  @override
  bool shouldRepaint(_GridLinesPainter oldDelegate) => false;
}

class _GridCellsPainter extends CustomPainter {
  _GridCellsPainter({required this.seconds, required this.seed})
    : super(repaint: seconds);

  final ValueListenable<double> seconds;
  final int seed;

  static const _maxAlpha = 0.08;

  /// Kira-kira satu dari sekian kotak yang sedang berjalan pada satu waktu.
  static const _cellsPerSlot = 14;

  @override
  void paint(Canvas canvas, Size size) {
    final columns = (size.width / _cellSize).ceil();
    final rows = (size.height / _cellSize).ceil();
    final slots = columns * rows ~/ _cellsPerSlot;
    if (slots == 0) return;

    final left = _gridLeft(size);
    final paint = Paint();

    for (var slot = 0; slot < slots; slot++) {
      // Lama dan awal tiap slot berbeda, jadi kemunculannya tidak serempak.
      final timing = math.Random(seed + slot);
      final duration = 2.8 + timing.nextDouble() * 3.2;
      final progress = seconds.value / duration + timing.nextDouble();
      final cycle = progress.floor();

      // Tempatnya diacak ulang tiap putaran, saat kotaknya tidak terlihat.
      // Tiap slot punya jatah kotak sendiri sehingga tidak saling menumpuk.
      final pick = math.Random(Object.hash(seed, slot, cycle));
      final cell = slot + slots * pick.nextInt(_cellsPerSlot);
      final strength = 0.45 + pick.nextDouble() * 0.55;

      final wave = math.sin((progress - cycle) * math.pi);
      paint.color = AppColors.primaryDark.withValues(
        alpha: _maxAlpha * strength * wave * wave,
      );
      canvas.drawRect(
        Rect.fromLTWH(
          left + (cell % columns) * _cellSize,
          (cell ~/ columns) * _cellSize,
          _cellSize,
          _cellSize,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GridCellsPainter oldDelegate) =>
      oldDelegate.seconds != seconds || oldDelegate.seed != seed;
}
