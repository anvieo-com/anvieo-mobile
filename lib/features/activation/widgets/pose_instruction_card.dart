import 'package:material_ui/material_ui.dart';
import '../../../core/face/models/pose_type.dart';
import '../../../core/face/models/face_data.dart';

class PoseInstructionCard extends StatelessWidget {
  final PoseType? currentPose;
  final CaptureStatus? status;
  final String? hint;
  final double holdProgress;

  const PoseInstructionCard({
    super.key,
    this.currentPose,
    this.status,
    this.hint,
    this.holdProgress = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    if (currentPose == null) return const SizedBox.shrink();

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: Container(
        key: ValueKey(currentPose),
        margin: const EdgeInsets.symmetric(horizontal: 32),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _statusColor.withValues(alpha: 0.4), width: 1),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _statusColor.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(child: Icon(currentPose!.iconData, size: 22, color: _statusColor)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(currentPose!.displayName, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(_statusText, style: TextStyle(color: _statusColor, fontSize: 11)),
                ],
              ),
            ),
            _buildIndicator(),
          ],
        ),
      ),
    );
  }

  Color get _statusColor {
    switch (status) {
      case CaptureStatus.goodPose:
      case CaptureStatus.captured:
        return const Color(0xFF22C55E);
      case CaptureStatus.wrongPose:
        return const Color(0xFFF59E0B);
      case CaptureStatus.noFace:
      case CaptureStatus.multipleFaces:
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF2563EB);
    }
  }

  String get _statusText {
    switch (status) {
      case CaptureStatus.detecting:
        return 'Mendeteksi wajah...';
      case CaptureStatus.wrongPose:
        return hint ?? 'Sesuaikan posisi';
      case CaptureStatus.goodPose:
        final s = ((800 - holdProgress * 800) / 1000).ceil();
        return 'Tahan... ${s > 0 ? s : 0}s';
      case CaptureStatus.captured:
        return 'Berhasil!';
      case CaptureStatus.noFace:
        return 'Wajah tidak terdeteksi';
      case CaptureStatus.multipleFaces:
        return 'Hanya satu wajah';
      default:
        return 'Siapkan posisi Anda';
    }
  }

  Widget _buildIndicator() {
    if (status == CaptureStatus.captured) {
      return const SizedBox(
        width: 28,
        height: 28,
        child: DecoratedBox(
          decoration: BoxDecoration(color: Color(0xFF22C55E), shape: BoxShape.circle),
          child: Icon(Icons.check, color: Colors.white, size: 16),
        ),
      );
    }
    if (status == CaptureStatus.goodPose) {
      return SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(
          value: holdProgress,
          strokeWidth: 3,
          backgroundColor: Colors.white12,
          valueColor: const AlwaysStoppedAnimation(Color(0xFF22C55E)),
        ),
      );
    }
    return Icon(_statusIcon, color: _statusColor, size: 20);
  }

  IconData get _statusIcon {
    switch (status) {
      case CaptureStatus.wrongPose:
        return Icons.swap_horiz;
      case CaptureStatus.noFace:
        return Icons.face_retouching_off;
      default:
        return Icons.info_outline;
    }
  }
}
