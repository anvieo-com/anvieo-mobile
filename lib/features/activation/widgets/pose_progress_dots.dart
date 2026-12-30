import 'package:material_ui/material_ui.dart';
import '../../../core/face/models/pose_type.dart';

class PoseProgressDots extends StatelessWidget {
  final int currentIndex;
  final Set<int> completedIndices;

  static const _poses = [
    PoseType.center,
    PoseType.left,
    PoseType.right,
    PoseType.smile,
  ];

  const PoseProgressDots({
    super.key,
    required this.currentIndex,
    required this.completedIndices,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(_poses.length, (i) {
          final isCompleted = completedIndices.contains(i);
          final isCurrent = i == currentIndex;
          final pose = _poses[i];

          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: isCurrent ? 40 : 34,
                    height: isCurrent ? 40 : 34,
                    decoration: BoxDecoration(
                      color: isCompleted
                          ? const Color(0xFF22C55E)
                          : isCurrent
                              ? const Color(0xFF2563EB)
                              : Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: isCurrent ? Border.all(color: const Color(0xFF2563EB), width: 2) : null,
                      boxShadow: isCurrent
                          ? [BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: 0.4), blurRadius: 10)]
                          : isCompleted
                              ? [BoxShadow(color: const Color(0xFF22C55E).withValues(alpha: 0.3), blurRadius: 6)]
                              : null,
                    ),
                    child: Center(
                      child: isCompleted
                          ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
                          : Icon(
                              pose.iconData,
                              size: isCurrent ? 20 : 16,
                              color: isCurrent ? Colors.white : Colors.white24,
                            ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    pose.shortLabel,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                      color: isCompleted
                          ? const Color(0xFF22C55E)
                          : isCurrent
                              ? Colors.white
                              : Colors.white24,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}
