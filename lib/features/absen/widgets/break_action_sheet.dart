import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../models/attendance_shift_model.dart';
import '../utils/attendance_validator.dart';
import '../../../core/theme/app_colors.dart';

class BreakActionSheet extends StatefulWidget {
  final AttendanceShiftModel shift;
  final Future<void> Function() onStartBreak;
  final Future<void> Function() onFinishBreak;

  const BreakActionSheet({
    super.key,
    required this.shift,
    required this.onStartBreak,
    required this.onFinishBreak,
  });

  static Future<void> show(
    BuildContext context, {
    required AttendanceShiftModel shift,
    required Future<void> Function() onStartBreak,
    required Future<void> Function() onFinishBreak,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BreakActionSheet(
        shift: shift,
        onStartBreak: onStartBreak,
        onFinishBreak: onFinishBreak,
      ),
    );
  }

  @override
  State<BreakActionSheet> createState() => _BreakActionSheetState();
}

class _BreakActionSheetState extends State<BreakActionSheet> {
  Timer? _timer;
  Duration _breakDuration = Duration.zero;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _updateBreakDuration();
    if (widget.shift.isBreakActive) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) _updateBreakDuration();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _updateBreakDuration() {
    final startTimeStr = widget.shift.breakRecord?.startTime;
    if (startTimeStr != null) {
      final start = DateTime.tryParse(startTimeStr);
      if (start != null) {
        final now = AttendanceValidator.getNowInEmployeeTimezone(widget.shift.employeeTimezone);
        if (now.isAfter(start)) {
          setState(() {
            _breakDuration = now.difference(start);
          });
        }
      }
    }
  }

  Future<void> _handleAction() async {
    setState(() => _isLoading = true);
    try {
      if (widget.shift.isBreakActive) {
        await widget.onFinishBreak();
      } else {
        await widget.onStartBreak();
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memproses istirahat: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBreakActive = widget.shift.isBreakActive;
    final hasFinished = widget.shift.hasFinishedBreak;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Handle Bar
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 18),

            // Icon Header
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isBreakActive
                    ? const Color(0xFFFEE2E2)
                    : (hasFinished ? const Color(0xFFE2E8F0) : const Color(0xFFEFF6FF)),
              ),
              child: Icon(
                Icons.coffee_rounded,
                size: 28,
                color: isBreakActive
                    ? const Color(0xFFEF4444)
                    : (hasFinished ? AppColors.textSecondary : const Color(0xFF2563EB)),
              ),
            ),
            const SizedBox(height: 14),

            // Title
            Text(
              isBreakActive
                  ? 'Sedang Istirahat'
                  : (hasFinished ? 'Istirahat Selesai' : 'Mulai Istirahat Shift'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),

            // Subtitle / Schedule
            Text(
              'Jadwal: ${widget.shift.displayBreakSchedule} (${widget.shift.shiftName})',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),

            if (isBreakActive) ...[
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFECDD3)),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Durasi Istirahat Berjalan',
                      style: TextStyle(fontSize: 11, color: Color(0xFFBE123C), fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AttendanceValidator.formatDuration(_breakDuration),
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFE11D48),
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (hasFinished) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF10B981)),
                    const SizedBox(width: 6),
                    Text(
                      'Anda sudah menyelesaikan 1 kali istirahat pada shift ini.',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),

            // Action Button
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton(
                onPressed: (hasFinished || _isLoading) ? null : _handleAction,
                style: ElevatedButton.styleFrom(
                  backgroundColor: isBreakActive ? const Color(0xFFEF4444) : const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                  disabledBackgroundColor: Colors.grey.shade300,
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        isBreakActive
                            ? 'Selesai Istirahat'
                            : (hasFinished ? 'Istirahat Sudah Selesai' : 'Mulai Istirahat Sekarang'),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
