import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';

class GardaAiSphere extends StatefulWidget {
  final VoidCallback? onTap;
  final double size;

  const GardaAiSphere({super.key, this.onTap, this.size = 76});

  @override
  State<GardaAiSphere> createState() => _GardaAiSphereState();
}

class _GardaAiSphereState extends State<GardaAiSphere> with TickerProviderStateMixin {
  late AnimationController _morph1;
  late AnimationController _morph2;
  late AnimationController _glow;
  late AnimationController _bob;
  late AnimationController _blinkAnim;

  Timer? _blinkTimer;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    _morph1 = AnimationController(vsync: this, duration: const Duration(milliseconds: 4000))..repeat();
    _morph2 = AnimationController(vsync: this, duration: const Duration(milliseconds: 3500))..repeat(reverse: true);
    _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 2500))..repeat(reverse: true);
    _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800))..repeat(reverse: true);
    _blinkAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 90));
    _scheduleBlink();
  }

  @override
  void dispose() {
    _morph1.dispose();
    _morph2.dispose();
    _glow.dispose();
    _bob.dispose();
    _blinkAnim.dispose();
    _blinkTimer?.cancel();
    super.dispose();
  }

  void _scheduleBlink() {
    _blinkTimer?.cancel();
    // Jeda antar kedipan lebih lama & natural: 4.5s s/d 8.0s
    _blinkTimer = Timer(Duration(milliseconds: 4500 + _rng.nextInt(3500)), () {
      if (!mounted) return;
      // Gerakan kedip cepat & responsif (90ms tutup + 25ms jeda + 90ms buka)
      _blinkAnim.forward().then((_) {
        if (mounted) {
          Future.delayed(const Duration(milliseconds: 25), () {
            if (mounted) {
              _blinkAnim.reverse().then((_) {
                if (mounted) _scheduleBlink();
              });
            }
          });
        }
      });
    });
  }

  BorderRadius _morphRadius(AnimationController c, {bool reverse = false}) {
    final t = reverse ? (1.0 - c.value) : c.value;
    final s = widget.size;
    return BorderRadius.only(
      topLeft: Radius.elliptical(s * _lerp(t, [0.5, 0.42, 0.58, 0.4, 0.5]), s * _lerp(t, [0.5, 0.5, 0.62, 0.45, 0.5])),
      topRight: Radius.elliptical(s * _lerp(t, [0.5, 0.58, 0.42, 0.6, 0.5]), s * _lerp(t, [0.5, 0.4, 0.5, 0.58, 0.5])),
      bottomLeft: Radius.elliptical(s * _lerp(t, [0.5, 0.38, 0.58, 0.48, 0.5]), s * _lerp(t, [0.5, 0.5, 0.38, 0.52, 0.5])),
      bottomRight: Radius.elliptical(s * _lerp(t, [0.5, 0.62, 0.42, 0.52, 0.5]), s * _lerp(t, [0.5, 0.5, 0.5, 0.42, 0.5])),
    );
  }

  double _lerp(double t, List<double> v) {
    final seg = t * (v.length - 1);
    final i = seg.floor().clamp(0, v.length - 2);
    final f = seg - i;
    return v[i] + (v[i + 1] - v[i]) * f;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    // Provide adequate vertical and horizontal headroom so the floating bobbing animation,
    // outer glow shadows, and expanding morph blobs never get clipped/cut off at the bounds.
    final horizontalHeadroom = s * 0.25;
    final topHeadroom = s * 0.25;
    final bottomHeadroom = s * 0.15;
    final totalWidth = s + (horizontalHeadroom * 2);
    final totalHeight = s + topHeadroom + bottomHeadroom;

    final content = SizedBox(
      width: totalWidth,
      height: totalHeight,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Positioned(
            top: topHeadroom,
            child: AnimatedBuilder(
              animation: _bob,
              builder: (context, child) => Transform.translate(
                offset: Offset(0, -s * 0.12 * _bob.value),
                child: child,
              ),
              child: SizedBox(
                width: s,
                height: s,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _buildGlowRing(s),
                    _buildBlobLayer(_morph2, s * 1.18, const [Color(0xFF7c3aed), Color(0xFF4c1d95), Color(0xFF1e3a5f)], 0.25, reverse: true, begin: Alignment.bottomLeft, end: Alignment.topRight),
                    _buildBlobLayer(_morph1, s * 1.1, const [Color(0xFF6d28d9), Color(0xFF4c1d95), Color(0xFF1e3a5f)], 0.5),
                    _buildSphereBody(s),
                    _buildEyes(s),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (widget.onTap != null) {
      return GestureDetector(
        onTap: () {
          _scheduleBlink();
          widget.onTap!();
        },
        child: content,
      );
    }

    return content;
  }

  Widget _buildGlowRing(double s) {
    return AnimatedBuilder(
      animation: _glow,
      builder: (_, _) {
        final glowS = s * (1.0 + 0.15 * _glow.value);
        final off = (glowS - s) / 2;
        return Positioned(
          left: -off, top: -off,
          child: Container(
            width: glowS, height: glowS,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Color.fromRGBO(88, 28, 135, 0.15 + 0.2 * _glow.value), spreadRadius: s * 0.12 * _glow.value, blurRadius: s * 0.2)],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBlobLayer(AnimationController c, double size, List<Color> colors, double opacity, {bool reverse = false, Alignment begin = Alignment.topLeft, Alignment end = Alignment.bottomRight}) {
    final off = (size - widget.size) / 2;
    return AnimatedBuilder(
      animation: c,
      builder: (_, _) {
        return Positioned(
          left: -off, top: -off,
          child: Opacity(
            opacity: opacity,
            child: Container(
              width: size, height: size,
              decoration: BoxDecoration(gradient: LinearGradient(begin: begin, end: end, colors: colors), borderRadius: _morphRadius(c, reverse: reverse)),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSphereBody(double s) {
    return AnimatedBuilder(
      animation: Listenable.merge([_morph1, _glow]),
      builder: (_, _) {
        return Container(
          width: s, height: s,
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7c3aed), Color(0xFF5b21b6), Color(0xFF4c1d95), Color(0xFF1e3a5f)], stops: [0.0, 0.35, 0.55, 1.0]),
            borderRadius: _morphRadius(_morph1),
            boxShadow: [BoxShadow(color: Color.fromRGBO(109, 40, 217, 0.3 + 0.2 * _glow.value), blurRadius: s * 0.4 * (0.5 + 0.5 * _glow.value))],
          ),
        );
      },
    );
  }

  Widget _buildEyes(double s) {
    final eyeW = s * 0.14;
    final eyeH = s * 0.24;
    final eyeGap = s * 0.08;
    final eyeCenterY = s * 0.38;

    return Positioned(
      left: 0,
      right: 0,
      top: eyeCenterY - eyeH / 2,
      child: AnimatedBuilder(
        animation: _blinkAnim,
        builder: (_, _) {
          final scaleY = (1.0 - 0.88 * _blinkAnim.value).clamp(0.1, 1.0);
          final currentH = eyeH * scaleY;
          final currentW = eyeW * (1.0 + 0.12 * _blinkAnim.value);

          return SizedBox(
            height: eyeH,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                _eye(currentW, currentH, eyeH),
                SizedBox(width: eyeGap),
                _eye(currentW, currentH, eyeH),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _eye(double w, double h, double maxH) {
    return Container(
      width: w,
      height: h.clamp(2.0, maxH),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(w * 0.4),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.6),
            blurRadius: 2,
          ),
        ],
      ),
    );
  }
}
