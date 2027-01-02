import 'dart:math';
import 'package:material_ui/material_ui.dart';

enum FrameState {
  scanning,
  wrongPose,
  goodPose,
  captured,
}

class CircularFaceFrame extends StatefulWidget {
  final Widget? cameraPreview;
  final FrameState frameState;
  final double holdProgress;

  /// Gelapkan area di luar lingkaran.
  final bool dimSurroundings;

  const CircularFaceFrame({
    super.key,
    this.cameraPreview,
    this.frameState = FrameState.scanning,
    this.holdProgress = 0.0,
    this.dimSurroundings = true,
  });

  @override
  State<CircularFaceFrame> createState() => _CircularFaceFrameState();
}

class _CircularFaceFrameState extends State<CircularFaceFrame>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Color get _borderColor {
    switch (widget.frameState) {
      case FrameState.scanning:
        return const Color(0xFF2563EB);
      case FrameState.wrongPose:
        return const Color(0xFFF59E0B);
      case FrameState.goodPose:
        return const Color(0xFF22C55E);
      case FrameState.captured:
        return const Color(0xFF22C55E);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final frameSize = max(
          0.0,
          min(constraints.maxWidth * 0.72, constraints.maxHeight - 16),
        );

        return SizedBox(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (widget.cameraPreview != null)
                ClipOval(
                  child: SizedBox(
                    width: frameSize,
                    height: frameSize,
                    child: widget.cameraPreview,
                  ),
                )
              else
                _buildPlaceholder(frameSize),
              if (widget.dimSurroundings)
                _buildVignetteOverlay(constraints, frameSize),
              _buildCircleBorder(frameSize),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPlaceholder(double frameSize) {
    return Container(
      width: frameSize,
      height: frameSize,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Color(0xFF1A2634),
      ),
      child: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.face_rounded, size: 48, color: Colors.white24),
            SizedBox(height: 8),
            Text('Kamera tidak tersedia', style: TextStyle(color: Colors.white38, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildVignetteOverlay(BoxConstraints constraints, double frameSize) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        return CustomPaint(
          size: Size(constraints.maxWidth, constraints.maxHeight),
          painter: _VignettePainter(
            holeRadius: frameSize / 2,
            overlayColor: Colors.black.withValues(alpha: 0.7),
          ),
        );
      },
    );
  }

  Widget _buildCircleBorder(double frameSize) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        final pulseScale = widget.frameState == FrameState.scanning
            ? 1.0 + (_pulseController.value * 0.015)
            : 1.0;

        final glowRadius = widget.frameState == FrameState.goodPose
            ? 8.0 + (_pulseController.value * 6.0)
            : 0.0;

        return Transform.scale(
          scale: pulseScale,
          child: CustomPaint(
            size: Size(frameSize + 6, frameSize + 6),
            painter: _CircleBorderPainter(
              borderColor: _borderColor,
              borderWidth: 3.0,
              progress: widget.holdProgress,
              glowRadius: glowRadius,
            ),
          ),
        );
      },
    );
  }
}

class _VignettePainter extends CustomPainter {
  final double holeRadius;
  final Color overlayColor;

  _VignettePainter({required this.holeRadius, required this.overlayColor});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final path = Path()
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: center, radius: holeRadius))
      ..fillType = PathFillType.evenOdd;

    canvas.drawPath(path, Paint()..color = overlayColor);
  }

  @override
  bool shouldRepaint(covariant _VignettePainter old) => false;
}

class _CircleBorderPainter extends CustomPainter {
  final Color borderColor;
  final double borderWidth;
  final double progress;
  final double glowRadius;

  _CircleBorderPainter({
    required this.borderColor,
    required this.borderWidth,
    required this.progress,
    required this.glowRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - borderWidth) / 2;

    if (glowRadius > 0) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = borderColor.withValues(alpha: 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = glowRadius * 2
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowRadius),
      );
    }

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth,
    );

    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -pi / 2,
        2 * pi * progress,
        false,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = borderWidth + 1
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CircleBorderPainter old) =>
      old.progress != progress || old.borderColor != borderColor;
}
