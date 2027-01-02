import 'package:material_ui/material_ui.dart';

import '../../core/services/pengajuan_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/custom_button.dart';
import '../../core/widgets/custom_text_field.dart';
import 'models/pengajuan_models.dart';
import 'request_labels.dart';
import 'widgets/picker_field.dart';

/// Formulir untuk satu jenis cuti yang sudah dipilih. Tanggalnya hanya bisa di
/// tahun kuota itu, dan lamanya tidak boleh melebihi sisa kuota. Hari kerja
/// dihitung server karena mengikuti jadwal shift dan hari libur.
class LeaveFormPage extends StatefulWidget {
  const LeaveFormPage({super.key, required this.quota});

  final LeaveQuota quota;

  @override
  State<LeaveFormPage> createState() => _LeaveFormPageState();
}

class _LeaveFormPageState extends State<LeaveFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  late LeaveQuota _quota = widget.quota;
  DateTime? _start;
  DateTime? _end;
  bool _isCounting = false;
  bool _isSending = false;

  /// Hari kerja menurut server; null bila belum atau gagal dihitung.
  int? _days;

  /// Alasan tanggal yang dipilih tidak bisa diajukan.
  String? _refusal;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  String _iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pick({required bool isStart}) async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final first = (isStart ? null : _start) ?? DateTime(_quota.year);
    final last = DateTime(_quota.year, 12, 31);
    var initial = (isStart ? _start : _end) ?? (isStart ? null : _start) ?? DateTime(now.year, now.month, now.day);
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _start = picked;
        if (_end?.isBefore(picked) ?? false) _end = null;
      } else {
        _end = picked;
      }
    });
    await _count();
  }

  Future<void> _count() async {
    final (start, end) = (_start, _end);
    setState(() {
      _days = null;
      _refusal = null;
      _isCounting = start != null && end != null;
    });
    if (start == null || end == null) return;
    final result = await pengajuanService.previewCuti(
      leaveType: _quota.name,
      startDate: _iso(start),
      endDate: _iso(end),
    );
    // Tanggalnya bisa sudah diganti selagi menunggu jawaban.
    if (!mounted || start != _start || end != _end) return;
    setState(() {
      _isCounting = false;
      final data = result.data;
      if (result.success && data is Map) {
        final answer = Map<String, dynamic>.from(data);
        _quota = LeaveQuota.fromJson(answer, year: _quota.year);
        _days = (answer['leave_days'] as num?)?.toInt();
        _refusal = answer['allowed'] == false
            ? answer['refusal']?.toString() ?? 'Lama cuti melebihi sisa kuota.'
            : null;
      } else if (result.code == 422) {
        _refusal = result.message;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _refusal != null) return;
    setState(() => _isSending = true);
    final result = await pengajuanService.createCuti(
      leaveType: _quota.name,
      startDate: _iso(_start!),
      endDate: _iso(_end!),
      reason: _reasonController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _isSending = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message.isNotEmpty ? result.message : 'Pengajuan gagal dikirim'),
        backgroundColor: result.success ? AppColors.success : AppColors.error,
      ),
    );
    if (result.success) {
      Navigator.pop(context, true);
    } else if (result.code == 422) {
      // Kuotanya berubah sejak dihitung: tampilkan angka terbaru.
      await _count();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.opaque,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            tooltip: 'Kembali',
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text('Pengajuan Cuti'),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _quotaCard(),
                const SizedBox(height: 16),
                _dateField('Tanggal Mulai', _start, isStart: true),
                const SizedBox(height: 16),
                _dateField('Tanggal Selesai', _end, isStart: false),
                if (_start != null && _end != null) ...[
                  const SizedBox(height: 8),
                  _duration(),
                ],
                const SizedBox(height: 16),
                CustomTextField(
                  controller: _reasonController,
                  label: 'Alasan / Keperluan',
                  hint: 'Jelaskan alasan pengajuan',
                  maxLines: 3,
                  maxLength: 500,
                  validator: (v) => v == null || v.trim().isEmpty ? 'Isi alasan pengajuan' : null,
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: CustomButton(
                text: 'Kirim Pengajuan',
                isLoading: _isSending,
                onPressed: _refusal != null || _isCounting ? null : _submit,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _quotaCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _quota.name,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            'Kuota ${_quota.year} • ${_quota.isPaid ? 'Dibayar' : 'Tidak dibayar'}',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _stat('Kuota', _quota.total),
              _stat('Terpakai', _quota.used),
              _stat('Sisa', _quota.remaining, color: _quota.canRequest ? AppColors.success : AppColors.error),
            ],
          ),
          if (_quota.pending > 0) ...[
            const SizedBox(height: 10),
            Text(
              '${_quota.pending} hari lain masih menunggu persetujuan dan sudah mengurangi sisa.',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stat(String label, int days, {Color color = AppColors.textPrimary}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 2),
          Text('$days hari', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }

  Widget _dateField(String label, DateTime? value, {required bool isStart}) {
    return PickerField(
      label: label,
      hint: 'Pilih tanggal di tahun ${_quota.year}',
      icon: Icons.calendar_today_rounded,
      text: value == null ? '' : requestDate(_iso(value)),
      onTap: () => _pick(isStart: isStart),
      validator: () => (isStart ? _start : _end) == null ? 'Pilih tanggal' : null,
    );
  }

  Widget _duration() {
    final days = _days;
    final String message;
    if (_isCounting) {
      message = 'Menghitung lama cuti...';
    } else if (_refusal case final refusal?) {
      message = refusal;
    } else if (days != null) {
      message = 'Lama cuti $days hari kerja. Sisa kuota setelah ini ${_quota.remaining - days} hari.';
    } else {
      message = 'Lama cuti belum bisa dihitung. Kuotanya diperiksa saat dikirim.';
    }
    return Text(
      message,
      style: TextStyle(
        fontSize: 12,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: _refusal != null ? AppColors.error : AppColors.textSecondary,
      ),
    );
  }
}
