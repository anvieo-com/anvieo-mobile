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

  /// Jenis dari master API yang menandai requires_photo juga ikut
  /// mewajibkan foto bukti (mis. Sakit/Dinas/Lembur lewat menu Ijin).
  final Map<String, bool> _masterRequiresPhoto = {};
  List<String> _masterTypes = const [];
  bool get _needsEvidence =>
      _fixedEvidenceType ||
      (_selectedType != null && (_masterRequiresPhoto[_selectedType] ?? false));

  static const _ijinTypes = ['Late', 'Early Out', 'Personal', 'Keluar'];
  static const _cutiTypes = ['Annual', 'Sick', 'Maternity', 'Paternity', 'Personal'];

  /// Jam default per jenis: dari jam berapa sampai jam berapa.
  static const _defaultTimes = <String, List<String>>{
    'Late': ['08:00', '17:00'],
    'Early Out': ['08:00', '15:00'],
    'Personal': ['08:00', '12:00'],
    'Keluar': ['08:00', '12:00'],
    'Sakit': ['08:00', '17:00'],
    'Dinas': ['08:00', '17:00'],
    'Lembur': ['17:00', '20:00'],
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

  String _formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  List<String> get _currentTypes {
    if (_isCuti) return _cutiTypes;
    return _masterTypes.isNotEmpty ? _masterTypes : _ijinTypes;
  }

  void _applyTimeDefaults() {
    if (_startTimeController.text.isNotEmpty && _endTimeController.text.isNotEmpty) return;
    final defaults = _defaultTimes[_selectedType] ?? ['08:00', '17:00'];
    _startTimeController.text = defaults[0];
    _endTimeController.text = defaults[1];
  }

  Future<void> _loadMasterTypes() async {
    final result = await pengajuanService.getListTipeIjin();
    if (!mounted || !result.success || result.data == null) return;
    final raw = (result.data as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final names = raw
        .map((e) => e['name']?.toString())
        .whereType<String>()
        .toList();
    if (!mounted || names.isEmpty) return;
    setState(() {
      _masterTypes = names;
      for (final item in raw) {
        _masterRequiresPhoto[item['name']?.toString() ?? ''] = item['requires_photo'] == true;
      }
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
        total += (item['total_days'] as num?)?.toInt() ?? 0;
        used += ((item['used_days'] as num?)?.toInt() ?? 0) + ((item['carry_forward_used'] as num?)?.toInt() ?? 0);
        remaining += ((item['remaining_days'] as num?)?.toInt() ?? 0) + ((item['carry_forward_days'] as num?)?.toInt() ?? 0);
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
        title: _isCuti ? 'Pilih Tipe Cuti' : 'Pilih Tipe ${widget.type}',
        options: _currentTypes,
        selected: _selectedType,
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
        body: SafeArea(
          top: true,
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _isEdit ? 'Ubah ${widget.type}' : 'Pengajuan ${widget.type}',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_isCuti) ...[
                          _buildQuotaInfo(),
                          const SizedBox(height: 12),
                        ],
                        _buildTypeField(),
                        const SizedBox(height: 12),
                        _buildDateFields(),
                        const SizedBox(height: 12),
                        CustomTextField(
                          controller: _reasonController,
                          label: 'Alasan / Keperluan',
                          hint: 'Jelaskan alasan pengajuan',
                          prefixIcon: Icons.edit_note_rounded,
                          validator: (v) => v == null || v.isEmpty ? 'Wajib diisi' : null,
                        ),
                        const SizedBox(height: 12),
                        CustomTextField(
                          controller: _notesController,
                          label: 'Catatan (Opsional)',
                          hint: 'Tambahkan catatan',
                          prefixIcon: Icons.notes_rounded,
                        ),
                        if (_isPermissionForm) ...[
                          const SizedBox(height: 16),
                          _buildPhotoSection(),
                          const SizedBox(height: 16),
                          _buildLocationSection(),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(
              top: BorderSide(color: AppColors.border.withValues(alpha: 0.5), width: 1),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: _isCuti && _quotaExhausted
                ? _buildQuotaHabisBanner()
                : Row(
                    children: [
                      Expanded(
                        child: CustomButton(
                          text: 'Kembali',
                          isOutlined: true,
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: CustomButton(
                          text: _isEdit ? 'Simpan' : 'Submit',
                          isLoading: _isLoading,
                          onPressed: _submit,
                        ),
                      ),
                    ],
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
            Text('Memuat saldo cuti...', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ],
        ),
      );
    }

    final items = [
      {'label': 'Total Cuti', 'value': '${_totalQuota ?? 0} hari', 'color': AppColors.primary},
      {'label': 'Terpakai', 'value': '${_usedDays ?? 0} hari', 'color': AppColors.warning},
      {'label': 'Sisa ${DateTime.now().year}', 'value': '${_remainingDays ?? 0} hari', 'color': (_remainingDays ?? 0) > 0 ? AppColors.success : AppColors.error},
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet_rounded, size: 14, color: AppColors.primary),
              const SizedBox(width: 6),
              Text('Saldo Cuti ${DateTime.now().year}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: items
                .map((s) => Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s['label'] as String, style: const TextStyle(fontSize: 9, color: AppColors.textSecondary)),
                          const SizedBox(height: 2),
                          Text(
                            s['value'] as String,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: s['color'] as Color),
                          ),
                        ],
                      ),
                    ))
                .toList(),
          ),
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

  /// Select2-style: tappable field membuka bottom sheet dengan pencarian.
  Widget _buildTypeField() {
    if (_fixedEvidenceType) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Jenis Pengajuan', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textPrimary)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
            ),
            child: Row(
              children: [
                Icon(_typeIcon(widget.type), color: AppColors.primary, size: 18),
                const SizedBox(width: 10),
                Text(widget.type, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_isCuti ? 'Tipe Cuti' : 'Tipe ${widget.type}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textPrimary)),
        const SizedBox(height: 6),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _openTypeSelector,
          child: InputDecorator(
            decoration: InputDecoration(
              prefixIcon: Icon(
                _isCuti ? Icons.event_busy_rounded : Icons.assignment_rounded,
                color: AppColors.textHint,
                size: 18,
              ),
              suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textHint, size: 20),
              hintText: 'Cari & pilih tipe...',
            ),
            child: Text(
              _selectedType ?? '',
              style: TextStyle(
                fontSize: 13,
                color: _selectedType != null ? AppColors.textPrimary : AppColors.textHint,
              ),
            ),
          ),
        ),
        if (_selectedType == null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 2),
            child: Text('Wajib dipilih', style: TextStyle(fontSize: 10, color: AppColors.error.withValues(alpha: 0.9))),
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

  Widget _buildDateFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CustomTextField(
          controller: _dateController,
          label: _isCuti ? 'Tanggal Mulai' : 'Tanggal',
          hint: 'Pilih tanggal',
          prefixIcon: Icons.calendar_today_rounded,
          suffixIcon: const Icon(Icons.arrow_drop_down_rounded, color: AppColors.textHint),
          readOnly: true,
          onTap: () => _pickDate(_dateController),
          validator: (v) => v == null || v.isEmpty ? 'Wajib diisi' : null,
        ),
        if (_isCuti) ...[
          const SizedBox(height: 12),
          CustomTextField(
            controller: _endDateController,
            label: 'Tanggal Selesai',
            hint: 'Pilih tanggal',
            prefixIcon: Icons.event_rounded,
            suffixIcon: const Icon(Icons.arrow_drop_down_rounded, color: AppColors.textHint),
            readOnly: true,
            onTap: () => _pickDate(_endDateController),
            validator: (v) => v == null || v.isEmpty ? 'Wajib diisi' : null,
          ),
          if (_overQuota) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Pengajuan ${_selectedDays()} hari melebihi sisa kuota cuti ($_remainingDays hari). Kurangi durasi cuti.',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.error),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
        if (_isPermissionForm) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CustomTextField(
                  controller: _startTimeController,
                  label: 'Jam Mulai',
                  hint: '08:00',
                  prefixIcon: Icons.access_time_rounded,
                  suffixIcon: const Icon(Icons.arrow_drop_down_rounded, color: AppColors.textHint),
                  readOnly: true,
                  onTap: () => _pickTime(_startTimeController, '08:00'),
                  maxLength: 5,
                  validator: (v) => v == null || v.isEmpty ? 'Wajib diisi' : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CustomTextField(
                  controller: _endTimeController,
                  label: 'Jam Selesai',
                  hint: '17:00',
                  prefixIcon: Icons.access_time_filled_rounded,
                  suffixIcon: const Icon(Icons.arrow_drop_down_rounded, color: AppColors.textHint),
                  readOnly: true,
                  onTap: () => _pickTime(_endTimeController, '17:00'),
                  maxLength: 5,
                  validator: (v) => v == null || v.isEmpty ? 'Wajib diisi' : null,
                ),
              ),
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
        Row(
          children: [
            const Text('Foto Bukti', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textPrimary)),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: (_needsEvidence ? AppColors.error : AppColors.textHint).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _needsEvidence ? 'Wajib' : 'Opsional',
                style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: _needsEvidence ? AppColors.error : AppColors.textHint),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: _showPhotoSourceSheet,
          child: Container(
            width: double.infinity,
            height: 160,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _photoBytes != null ? AppColors.success : AppColors.border,
                width: _photoBytes != null ? 1.5 : 1,
              ),
            ),
            child: _isProcessingPhoto
                ? const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary), SizedBox(height: 8), Text('Memproses foto...', style: TextStyle(fontSize: 11, color: AppColors.textHint))]))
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
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_a_photo_rounded, size: 32, color: AppColors.textHint),
                          const SizedBox(height: 8),
                          Text(
                            'Ambil foto / pilih dari galeri',
                            style: TextStyle(fontSize: 12, color: AppColors.textHint),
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: position != null ? AppColors.success.withValues(alpha: 0.06) : AppColors.warning.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: position != null ? AppColors.success.withValues(alpha: 0.3) : AppColors.warning.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            position != null ? Icons.location_on_rounded : Icons.location_off_rounded,
            color: position != null ? AppColors.success : AppColors.warning,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  position != null
                      ? '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}'
                      : (_locationError ?? 'Mengambil titik koordinat...'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: position != null ? AppColors.success : AppColors.warning,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  position != null ? 'Titik koordinat laporan terdeteksi' : 'Koordinat diperlukan untuk laporan',
                  style: const TextStyle(fontSize: 9, color: AppColors.textHint),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 18),
            color: AppColors.textHint,
            onPressed: _capturePosition,
          ),
        ],
      ),
    );
  }

  // ── Submit ───────────────────────────────────────────────────────

  Future<void> _submit() async {
    if (_isPermissionForm && _selectedType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: const Text('Pilih tipe pengajuan terlebih dahulu'), backgroundColor: AppColors.error),
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;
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

      final photoBase64 = _photoBytes != null ? base64Encode(_photoBytes!) : null;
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

/// Bottom sheet pilihan tipe dengan pencarian (seperti Select2).
class _TypeSelectorSheet extends StatefulWidget {
  final String title;
  final List<String> options;
  final String? selected;
  final Map<String, bool> requiresPhoto;
  final ValueChanged<String> onSelected;

  const _TypeSelectorSheet({
    required this.title,
    required this.options,
    required this.selected,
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
        .where((o) => o.toLowerCase().contains(_query.toLowerCase()))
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
                        child: Text('Tipe tidak ditemukan', style: TextStyle(fontSize: 12, color: AppColors.textHint)),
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
                            title: Text(option, style: TextStyle(fontSize: 13, fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500, color: isSelected ? AppColors.primary : AppColors.textPrimary)),
                            subtitle: needsPhoto ? const Text('Wajib foto bukti', style: TextStyle(fontSize: 10, color: AppColors.warning)) : null,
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
