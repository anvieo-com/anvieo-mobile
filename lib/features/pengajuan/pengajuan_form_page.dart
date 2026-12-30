import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/custom_text_field.dart';
import '../../core/widgets/custom_button.dart';
import '../../core/services/pengajuan_service.dart';
import 'models/pengajuan_models.dart';
import 'request_labels.dart';

class PengajuanFormPage extends StatefulWidget {
  final String type;
  final dynamic editItem;

  const PengajuanFormPage({super.key, required this.type, this.editItem});

  @override
  State<PengajuanFormPage> createState() => _PengajuanFormPageState();
}

class _PengajuanFormPageState extends State<PengajuanFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _dateController = TextEditingController();
  final _endDateController = TextEditingController();
  final _startTimeController = TextEditingController();
  final _endTimeController = TextEditingController();
  final _reasonController = TextEditingController();
  final _notesController = TextEditingController();
  String? _selectedType;
  bool _isLoading = false;
  bool get _isEdit => widget.editItem != null;

  static const _permissionTypes = ['Ijin', 'Sakit', 'Dinas', 'Lembur'];
  bool get _isPermissionForm => _permissionTypes.contains(widget.type);
  bool get _isIjin => widget.type == 'Ijin';
  bool get _isCuti => widget.type == 'Cuti';

  /// Sakit / Dinas / Lembur: jenis terkunci sesuai menu yang dipilih
  /// dan wajib melampirkan foto sebagai bukti.
  bool get _fixedEvidenceType =>
      widget.type == 'Sakit' || widget.type == 'Dinas' || widget.type == 'Lembur';

  /// Pilihan jenis ijin hanya dari master di portal (Human Resource > Cuti & Perizinan > Tipe
  /// Izin), termasuk jenis mana yang mewajibkan foto bukti.
  final Map<String, bool> _masterRequiresPhoto = {};
  final Map<String, String> _masterCodes = {};
  List<String> _masterTypes = const [];
  bool _typesLoading = false;
  String? _typesError;
  bool get _needsEvidence =>
      _fixedEvidenceType ||
      (_selectedType != null && (_masterRequiresPhoto[_selectedType] ?? false));

  static const _cutiTypes = ['Annual', 'Sick', 'Maternity', 'Paternity', 'Personal'];

  /// Jam usulan menurut kode jenis di master; jenis lain memakai 08:00–17:00.
  static const _defaultTimes = <String, List<String>>{
    'early_out': ['08:00', '15:00'],
    'pulang_awal': ['08:00', '15:00'],
    'personal': ['08:00', '12:00'],
    'keperluan_pribadi': ['08:00', '12:00'],
    'keluar': ['08:00', '12:00'],
    'keluar_kantor': ['08:00', '12:00'],
    'lembur': ['17:00', '20:00'],
  };

  Uint8List? _photoBytes;
  bool _isProcessingPhoto = false;
  Position? _position;
  String? _locationError;

  int? _totalQuota;
  int? _usedDays;
  int? _remainingDays;
  bool _quotaLoaded = false;

  int? get _remaining => _remainingDays;
  bool get _quotaExhausted => _quotaLoaded && (_remaining ?? 0) <= 0;

  int? _selectedDays() {
    final start = DateTime.tryParse(_dateController.text.trim());
    final end = DateTime.tryParse(_endDateController.text.trim());
    if (start == null || end == null) return null;
    if (end.isBefore(start)) return null;
    return end.difference(start).inDays + 1;
  }

  bool get _overQuota {
    final days = _selectedDays();
    if (days == null || !_quotaLoaded || _remaining == null) return false;
    return days > _remaining!;
  }

  @override
  void initState() {
    super.initState();
    if (_fixedEvidenceType) _selectedType = widget.type;
    if (_isEdit) {
      if (_isPermissionForm && widget.editItem is IjinModel) {
        final item = widget.editItem as IjinModel;
        _selectedType = item.permissionType;
        _dateController.text = item.date;
        _startTimeController.text = item.startTime ?? '';
        _endTimeController.text = item.endTime ?? '';
        _reasonController.text = item.reason;
      } else if (_isCuti && widget.editItem is CutiModel) {
        final item = widget.editItem as CutiModel;
        _selectedType = item.leaveType;
        _dateController.text = item.startDate;
        _endDateController.text = item.endDate;
        _reasonController.text = item.reason;
      }
    }
    if (_isPermissionForm) {
      _applyTimeDefaults();
      if (_dateController.text.isEmpty) {
        _dateController.text = _formatDate(DateTime.now());
      }
    }
    if (_isIjin) _loadMasterTypes();
    if (_isCuti) _loadCutiBalance();
    if (_isPermissionForm) _capturePosition();
  }

  @override
  void dispose() {
    _dateController.dispose();
    _endDateController.dispose();
    _startTimeController.dispose();
    _endTimeController.dispose();
    _reasonController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  /// Nama dari master ditulis apa adanya supaya sama dengan di portal.
  String _typeLabel(String code) => _isCuti
      ? leaveTypeLabel(code)
      : _masterTypes.contains(code)
          ? code
          : permissionTypeLabel(code);

  String _formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  List<String> get _currentTypes => _isCuti ? _cutiTypes : _masterTypes;

  void _applyTimeDefaults() {
    if (_startTimeController.text.isNotEmpty && _endTimeController.text.isNotEmpty) return;
    final code = _masterCodes[_selectedType] ?? _selectedType?.toLowerCase();
    final defaults = _defaultTimes[code] ?? ['08:00', '17:00'];
    _startTimeController.text = defaults[0];
    _endTimeController.text = defaults[1];
  }

  Future<void> _loadMasterTypes() async {
    setState(() {
      _typesLoading = true;
      _typesError = null;
    });
    final result = await pengajuanService.getListTipeIjin();
    if (!mounted) return;
    final data = result.data;
    setState(() {
      _typesLoading = false;
      if (!result.success || data is! List) {
        _typesError = result.message.isEmpty ? 'Jenis ijin gagal dimuat.' : result.message;
        return;
      }
      _masterRequiresPhoto.clear();
      _masterCodes.clear();
      for (final item in data.whereType<Map<String, dynamic>>()) {
        final name = item['name']?.toString() ?? '';
        if (name.isEmpty) continue;
        _masterRequiresPhoto[name] = item['requires_photo'] == true;
        _masterCodes[name] = item['code']?.toString().toLowerCase() ?? '';
      }
      _masterTypes = _masterRequiresPhoto.keys.toList();
      // Jenis yang dipilih bisa saja baru dihapus dari master.
      if (!_isEdit && !_masterTypes.contains(_selectedType)) _selectedType = null;
    });
    if (_needsEvidence && _position == null && _locationError == null) _capturePosition();
  }

  Future<void> _loadCutiBalance() async {
    final result = await pengajuanService.getLeaveBalance(year: DateTime.now().year);
    if (!mounted) return;
    int total = 0, used = 0, remaining = 0;
    if (result.success && result.data is Map<String, dynamic>) {
      final items = (result.data['items'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>();
      for (final item in items) {
        total += ((item['total_days'] as num?)?.toInt() ?? 0) + ((item['carry_forward_days'] as num?)?.toInt() ?? 0);
        used += ((item['used_days'] as num?)?.toInt() ?? 0) + ((item['carry_forward_used'] as num?)?.toInt() ?? 0);
        // Sisa dari server sudah termasuk sisa tahun lalu.
        remaining += (item['remaining_days'] as num?)?.toInt() ?? 0;
      }
    }
    setState(() {
      _totalQuota = total;
      _usedDays = used;
      _remainingDays = remaining;
      _quotaLoaded = true;
    });
  }

  // ── Pickers ──────────────────────────────────────────────────────

  Future<void> _pickDate(TextEditingController controller) async {
    FocusScope.of(context).unfocus();
    final initial = DateTime.tryParse(controller.text.trim()) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(data: Theme.of(context), child: child!),
    );
    if (picked != null) {
      setState(() => controller.text = _formatDate(picked));
    }
  }

  Future<void> _pickTime(TextEditingController controller, String fallback) async {
    FocusScope.of(context).unfocus();
    final parts = (controller.text.trim().isNotEmpty ? controller.text.trim() : fallback).split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 8,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      setState(() {
        controller.text =
            '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      });
    }
  }

  void _openTypeSelector() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _TypeSelectorSheet(
        title: _isCuti ? 'Pilih Jenis Cuti' : 'Pilih Jenis ${widget.type}',
        options: _currentTypes,
        selected: _selectedType,
        labelOf: _typeLabel,
        requiresPhoto: _masterRequiresPhoto,
        onSelected: (value) {
          setState(() {
            _selectedType = value;
            _startTimeController.clear();
            _endTimeController.clear();
            _applyTimeDefaults();
          });
          if (_needsEvidence && _position == null && _locationError == null) {
            _capturePosition();
          }
        },
      ),
    );
  }

  // ── Location ─────────────────────────────────────────────────────

  Future<void> _capturePosition() async {
    setState(() => _locationError = null);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => _locationError = 'Layanan lokasi tidak aktif');
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() => _locationError = 'Izin lokasi ditolak');
          return;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        setState(() => _locationError = 'Izin lokasi diblokir permanen');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (mounted) setState(() => _position = position);
    } catch (e) {
      if (mounted) setState(() => _locationError = 'Gagal mengambil lokasi');
    }
  }

  // ── Photo ────────────────────────────────────────────────────────

  Future<void> _pickPhoto(ImageSource source) async {
    FocusScope.of(context).unfocus();
    if (_isProcessingPhoto) return;
    setState(() => _isProcessingPhoto = true);
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 65,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (mounted) {
        setState(() => _photoBytes = bytes);
      }
    } catch (_) {}
    finally {
      if (mounted) {
        FocusScope.of(context).unfocus();
        setState(() => _isProcessingPhoto = false);
      }
    }
  }

  void _showPhotoSourceSheet() {
    FocusScope.of(context).unfocus();
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Container(
                width: 36, height: 36,
                decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.photo_camera_rounded, color: AppColors.primary, size: 18),
              ),
              title: const Text('Kamera', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(context);
                _pickPhoto(ImageSource.camera);
              },
            ),
            ListTile(
              leading: Container(
                width: 36, height: 36,
                decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.photo_library_rounded, color: AppColors.accent, size: 18),
              ),
              title: const Text('Galeri', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(context);
                _pickPhoto(ImageSource.gallery);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────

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
          title: Text(_isEdit ? 'Ubah ${widget.type}' : 'Pengajuan ${widget.type}'),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isCuti) ...[
                  _buildQuotaInfo(),
                  const SizedBox(height: 16),
                ],
                _buildTypeField(),
                const SizedBox(height: 16),
                _buildDateFields(),
                const SizedBox(height: 16),
                CustomTextField(
                  controller: _reasonController,
                  label: 'Alasan / Keperluan',
                  hint: 'Jelaskan alasan pengajuan',
                  maxLines: 3,
                  validator: (v) => v == null || v.trim().isEmpty ? 'Isi alasan pengajuan' : null,
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  controller: _notesController,
                  label: 'Catatan (opsional)',
                  hint: 'Tambahkan catatan',
                ),
                if (_isPermissionForm) ...[
                  const SizedBox(height: 16),
                  if (_needsEvidence) ...[_buildPhotoSection(), const SizedBox(height: 16)],
                  _buildLocationSection(),
                ],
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
              child: _isCuti && _quotaExhausted
                  ? _buildQuotaHabisBanner()
                  : CustomButton(
                      text: _isEdit ? 'Simpan Perubahan' : 'Kirim Pengajuan',
                      isLoading: _isLoading,
                      onPressed: _submit,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuotaInfo() {
    if (!_quotaLoaded) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
        ),
        child: const Row(
          children: [
            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary)),
            SizedBox(width: 10),
            Expanded(
              child: Text('Memuat saldo cuti...', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ),
          ],
        ),
      );
    }

    final remaining = _remainingDays ?? 0;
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
            'Saldo Cuti ${DateTime.now().year}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _quotaItem('Total', _totalQuota ?? 0, AppColors.textPrimary),
              _quotaItem('Terpakai', _usedDays ?? 0, AppColors.textPrimary),
              _quotaItem('Sisa', remaining, remaining > 0 ? AppColors.success : AppColors.error),
            ],
          ),
        ],
      ),
    );
  }

  Widget _quotaItem(String label, int days, Color color) {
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

  Widget _buildQuotaHabisBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.block_rounded, color: AppColors.error, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _isEdit
                  ? 'Kuota cuti tahun ini sudah habis. Pengajuan tidak dapat diubah.'
                  : 'Kuota cuti tahun ini sudah habis. Anda tidak dapat mengajukan cuti lagi.',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.error),
            ),
          ),
        ],
      ),
    );
  }

  /// Ketuk untuk memilih jenis. Dinas, Sakit, dan Lembur jenisnya sudah terkunci
  /// oleh menu yang dibuka.
  Widget _buildTypeField() {
    final noChoices = _isIjin && _masterTypes.isEmpty;
    final field = _PickerField(
      label: _isCuti ? 'Jenis Cuti' : 'Jenis Pengajuan',
      hint: noChoices && _typesLoading ? 'Memuat jenis...' : 'Pilih jenis',
      icon: _isCuti ? Icons.event_busy_rounded : _typeIcon(widget.type),
      text: _selectedType == null ? '' : _typeLabel(_selectedType!),
      onTap: _fixedEvidenceType || noChoices ? null : _openTypeSelector,
      validator: () => _selectedType == null && !noChoices ? 'Pilih jenis pengajuan' : null,
    );
    if (!noChoices || _typesLoading) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field,
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                _typesError ?? 'Belum ada jenis ijin yang aktif. Hubungi HR.',
                style: const TextStyle(fontSize: 12, color: AppColors.error),
              ),
            ),
            TextButton(onPressed: _loadMasterTypes, child: const Text('Coba lagi')),
          ],
        ),
      ],
    );
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'Sakit':
        return Icons.local_hospital_rounded;
      case 'Dinas':
        return Icons.flight_takeoff_rounded;
      case 'Lembur':
        return Icons.access_time_filled_rounded;
      default:
        return Icons.assignment_rounded;
    }
  }

  Widget _dateField(String label, TextEditingController controller, {String? Function()? check}) {
    return _PickerField(
      label: label,
      hint: 'Pilih tanggal',
      icon: Icons.calendar_today_rounded,
      text: controller.text.isEmpty ? '' : requestDate(controller.text),
      onTap: () => _pickDate(controller),
      validator: () => controller.text.isEmpty ? 'Pilih tanggal' : check?.call(),
    );
  }

  Widget _timeField(String label, TextEditingController controller, String fallback) {
    return _PickerField(
      label: label,
      hint: fallback,
      icon: Icons.access_time_rounded,
      text: controller.text,
      onTap: () => _pickTime(controller, fallback),
      validator: () => controller.text.isEmpty ? 'Pilih jam' : null,
    );
  }

  Widget _buildDateFields() {
    final days = _selectedDays();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _dateField(_isCuti ? 'Tanggal Mulai' : 'Tanggal', _dateController),
        if (_isCuti) ...[
          const SizedBox(height: 16),
          _dateField(
            'Tanggal Selesai',
            _endDateController,
            check: () => _dateController.text.isNotEmpty && days == null
                ? 'Tanggal selesai lebih awal dari tanggal mulai'
                : null,
          ),
          if (days != null) ...[
            const SizedBox(height: 8),
            Text(
              _overQuota
                  ? 'Lama cuti $days hari, melebihi sisa saldo $_remainingDays hari. Kurangi lamanya.'
                  : 'Lama cuti $days hari',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _overQuota ? AppColors.error : AppColors.textSecondary,
              ),
            ),
          ],
        ],
        if (_isPermissionForm) ...[
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _timeField('Jam Mulai', _startTimeController, '08:00')),
              const SizedBox(width: 12),
              Expanded(child: _timeField('Jam Selesai', _endTimeController, '17:00')),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildPhotoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Foto Bukti (wajib)',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textPrimary),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: _showPhotoSourceSheet,
          child: Container(
            width: double.infinity,
            height: _photoBytes == null ? null : 180,
            constraints: const BoxConstraints(minHeight: 112),
            alignment: _photoBytes == null ? Alignment.center : null,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _photoBytes != null ? AppColors.success : AppColors.border,
                width: _photoBytes != null ? 1.5 : 1,
              ),
            ),
            child: _isProcessingPhoto
                ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary), SizedBox(height: 8), Text('Memproses foto...', style: TextStyle(fontSize: 11, color: AppColors.textHint))]))
                : _photoBytes != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.memory(_photoBytes!, fit: BoxFit.cover),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: GestureDetector(
                                onTap: () => setState(() {
                                  _photoBytes = null;
                                }),
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                  child: const Icon(Icons.close_rounded, color: Colors.white, size: 16),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.add_a_photo_outlined, size: 26, color: AppColors.textSecondary),
                          const SizedBox(height: 8),
                          const Text(
                            'Ambil foto atau pilih dari galeri',
                            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
          ),
        ),
      ],
    );
  }

  Widget _buildLocationSection() {
    final position = _position;
    final color = position != null
        ? AppColors.success
        : _locationError != null
            ? AppColors.error
            : AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(position != null ? Icons.location_on_rounded : Icons.location_searching_rounded, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  position != null ? 'Lokasi tercatat' : (_locationError ?? 'Mengambil lokasi...'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  position != null
                      ? '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}'
                      : 'Lokasi ikut dikirim bersama pengajuan',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 20),
            tooltip: 'Ambil ulang lokasi',
            color: AppColors.textSecondary,
            onPressed: _capturePosition,
          ),
        ],
      ),
    );
  }

  // ── Submit ───────────────────────────────────────────────────────

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jenis ijin belum bisa dipilih. Muat ulang daftarnya dulu.'), backgroundColor: AppColors.error),
      );
      return;
    }
    if (_isCuti) {
      if (_quotaExhausted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kuota cuti tahun ini sudah habis, pengajuan tidak dapat dilanjutkan'), backgroundColor: AppColors.error),
        );
        return;
      }
      final days = _selectedDays();
      if (!_quotaExhausted && days != null && _remaining != null && days > _remaining!) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Durasi cuti $days hari melebihi sisa kuota ($_remainingDays hari)'), backgroundColor: AppColors.error),
        );
        return;
      }
    }
    if (_needsEvidence && _photoBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto bukti wajib dilampirkan'), backgroundColor: AppColors.error),
      );
      return;
    }
    setState(() => _isLoading = true);

    try {
      dynamic result;

      // Foto untuk jenis yang dipilih sebelumnya tidak ikut terkirim.
      final photoBase64 = _needsEvidence && _photoBytes != null ? base64Encode(_photoBytes!) : null;
      final lat = _position?.latitude;
      final lng = _position?.longitude;
      final notes = _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null;
      final startTime = _isPermissionForm ? _startTimeController.text.trim() : null;
      final endTime = _isPermissionForm ? _endTimeController.text.trim() : null;

      if (_isPermissionForm) {
        if (_isEdit && widget.editItem is IjinModel) {
          final item = widget.editItem as IjinModel;
          result = await pengajuanService.updateIjin(
            id: item.id,
            permissionType: _selectedType!,
            date: _dateController.text.trim(),
            reason: _reasonController.text.trim(),
            attachmentPhoto: photoBase64,
            latitude: lat,
            longitude: lng,
            startTime: startTime,
            endTime: endTime,
          );
        } else {
          result = await pengajuanService.createIjin(
            permissionType: _selectedType!,
            date: _dateController.text.trim(),
            reason: _reasonController.text.trim(),
            notes: notes,
            attachmentPhoto: photoBase64,
            latitude: lat,
            longitude: lng,
            startTime: startTime,
            endTime: endTime,
          );
        }
      } else {
        if (_isEdit && widget.editItem is CutiModel) {
          final item = widget.editItem as CutiModel;
          result = await pengajuanService.updateCuti(
            id: item.id,
            leaveType: _selectedType!,
            startDate: _dateController.text.trim(),
            endDate: _endDateController.text.trim(),
            reason: _reasonController.text.trim(),
          );
        } else {
          result = await pengajuanService.createCuti(
            leaveType: _selectedType!,
            startDate: _dateController.text.trim(),
            endDate: _endDateController.text.trim(),
            reason: _reasonController.text.trim(),
            notes: notes,
          );
        }
      }

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (result.success) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message),
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.message), backgroundColor: AppColors.error),
        );
        // Ditolak karena master baru saja berubah: ambil pilihan terbaru.
        if (_isIjin && result.code == 422) _loadMasterTypes();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Terjadi kesalahan: $e'), backgroundColor: AppColors.error),
      );
    }
  }
}

/// Isian yang nilainya dipilih, bukan diketik (jenis, tanggal, jam). Tanpa
/// [onTap] isinya terkunci. [validator] membaca nilai asli di halaman, karena
/// [text] hanya tulisan yang ditampilkan.
class _PickerField extends StatelessWidget {
  final String label;
  final String hint;
  final IconData icon;
  final String text;
  final VoidCallback? onTap;
  final String? Function() validator;

  const _PickerField({
    required this.label,
    required this.hint,
    required this.icon,
    required this.text,
    required this.onTap,
    required this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return FormField<void>(
      validator: (_) => validator(),
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textPrimary)),
          const SizedBox(height: 6),
          Semantics(
            button: onTap != null,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onTap,
              child: InputDecorator(
                isEmpty: text.isEmpty,
                decoration: InputDecoration(
                  hintText: hint,
                  // Pesan hilang begitu nilainya diisi, tanpa menunggu kirim ulang.
                  errorText: field.hasError ? validator() : null,
                  prefixIcon: Icon(icon, color: AppColors.textSecondary, size: 18),
                  suffixIcon: onTap == null
                      ? null
                      : const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textSecondary, size: 20),
                ),
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lembar pilihan jenis dengan pencarian.
class _TypeSelectorSheet extends StatefulWidget {
  final String title;
  final List<String> options;
  final String? selected;
  final String Function(String code) labelOf;
  final Map<String, bool> requiresPhoto;
  final ValueChanged<String> onSelected;

  const _TypeSelectorSheet({
    required this.title,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.requiresPhoto,
    required this.onSelected,
  });

  @override
  State<_TypeSelectorSheet> createState() => _TypeSelectorSheetState();
}

class _TypeSelectorSheetState extends State<_TypeSelectorSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.options
        .where((o) => widget.labelOf(o).toLowerCase().contains(_query.toLowerCase()))
        .toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.65),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(widget.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  autofocus: false,
                  onChanged: (v) => setState(() => _query = v),
                  inputFormatters: [LengthLimitingTextInputFormatter(50)],
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Ketik untuk mencari...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18, color: AppColors.textHint),
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.border.withValues(alpha: 0.25),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Flexible(
                child: filtered.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Jenis tidak ditemukan', style: TextStyle(fontSize: 12, color: AppColors.textHint)),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        itemBuilder: (context, i) {
                          final option = filtered[i];
                          final isSelected = option == widget.selected;
                          final needsPhoto = widget.requiresPhoto[option] == true;
                          return ListTile(
                            dense: true,
                            leading: Container(
                              width: 32, height: 32,
                              decoration: BoxDecoration(
                                color: (isSelected ? AppColors.primary : AppColors.accent).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(isSelected ? Icons.check_rounded : Icons.label_outline_rounded, color: isSelected ? AppColors.primary : AppColors.accent, size: 16),
                            ),
                            title: Text(widget.labelOf(option), style: TextStyle(fontSize: 13, fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500, color: isSelected ? AppColors.primary : AppColors.textPrimary)),
                            subtitle: needsPhoto ? const Text('Wajib foto bukti', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)) : null,
                            tileColor: isSelected ? AppColors.primary.withValues(alpha: 0.05) : null,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            onTap: () {
                              Navigator.pop(context);
                              widget.onSelected(option);
                            },
                          );
                        },
                      ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}
