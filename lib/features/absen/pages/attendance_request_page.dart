import 'package:material_ui/material_ui.dart';

import '../../../core/services/attendance_service.dart';

const _kindLabels = {
  'late_in': 'Terlambat check-in',
  'missed_in': 'Lupa absen masuk',
  'missed_out': 'Lupa absen pulang',
};

const _statusLabels = {
  'pending': 'Menunggu HR',
  'approved': 'Disetujui',
};

class AttendanceRequestPage extends StatefulWidget {
  const AttendanceRequestPage({super.key});

  @override
  State<AttendanceRequestPage> createState() => _AttendanceRequestPageState();
}

class _AttendanceRequestPageState extends State<AttendanceRequestPage> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  List<Map<String, dynamic>> _options = [];
  List<Map<String, dynamic>> _history = [];
  String? _day;
  String? _today;
  String _zone = '';
  int? _shift;
  String? _kind;
  DateTime? _eventDay;
  TimeOfDay? _eventTime;
  bool _loading = true;
  bool _sending = false;
  String? _optionsError;
  String? _historyError;

  Map<String, dynamic>? get _selected {
    for (final option in _options) {
      if (option['shift_id'] == _shift) return option;
    }
    return null;
  }

  List<String> get _kinds =>
      (_selected?['kinds'] as List? ?? []).whereType<String>().toList();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    await Future.wait([_loadOptions(_day), _loadHistory()]);
  }

  Future<void> _loadOptions(String? day) async {
    setState(() {
      _loading = true;
      _optionsError = null;
    });
    final result = await attendanceService.getCorrectionOptions(day);
    if (!mounted) return;
    setState(() {
      _loading = false;
      final data = result.data;
      if (result.success && data is Map<String, dynamic>) {
        _day = data['attendance_date'] as String;
        _today = data['today'] as String;
        _zone = data['timezone'] as String;
        _options = (data['options'] as List)
            .whereType<Map<String, dynamic>>()
            .toList();
        _shift = _options.isEmpty ? null : _options.first['shift_id'] as int;
        _resetKind();
      } else {
        _optionsError = result.message;
      }
    });
  }

  Future<void> _loadHistory() async {
    final result = await attendanceService.getCorrectionRequests();
    if (!mounted) return;
    setState(() {
      _historyError = result.success ? null : result.message;
      if (result.data is List) {
        _history = (result.data as List)
            .whereType<Map<String, dynamic>>()
            .toList();
      }
    });
  }

  void _resetKind() {
    final kinds = _kinds;
    _kind = kinds.isEmpty ? null : kinds.first;
    _eventDay = null;
    _eventTime = null;
  }

  static DateTime _date(String value) => DateTime.parse(value.split('T').first);
  static String _isoDate(DateTime value) =>
      value.toIso8601String().split('T').first;
  static String _clock(String value) => value.split('T').last.substring(0, 5);

  Future<void> _pickShiftDay() async {
    final today = _today == null ? DateTime.now() : _date(_today!);
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      initialDate: _day == null ? today : _date(_day!),
      lastDate: today,
    );
    if (picked != null && mounted) await _loadOptions(_isoDate(picked));
  }

  DateTime get _firstEventDay {
    final field = _kind == 'missed_in' ? 'check_in_from' : 'shift_start';
    return _date(_selected![field] as String);
  }

  DateTime get _lastEventDay {
    final field = _kind == 'missed_in' ? 'shift_end' : 'check_out_until';
    final end = _date(_selected![field] as String);
    final today = _date(_today!);
    return end.isAfter(today) ? today : end;
  }

  DateTime get _defaultEventDay {
    final shiftDay = _date(_day!);
    return shiftDay.isBefore(_firstEventDay) ? _firstEventDay : shiftDay;
  }

  Future<void> _pickEventDay() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: _firstEventDay,
      lastDate: _lastEventDay,
      initialDate: _eventDay ?? _defaultEventDay,
    );
    if (picked != null && mounted) setState(() => _eventDay = picked);
  }

  Future<void> _pickEventTime() async {
    final value = await showTimePicker(
      context: context,
      initialTime: _eventTime ?? const TimeOfDay(hour: 12, minute: 0),
    );
    if (value != null && mounted) setState(() => _eventTime = value);
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final kind = _kind!;
    final time = _eventTime;
    String? proposedTime;
    if (kind != 'late_in') {
      if (time == null) return;
      final date = _isoDate(_eventDay ?? _defaultEventDay);
      final hour = time.hour.toString().padLeft(2, '0');
      final minute = time.minute.toString().padLeft(2, '0');
      proposedTime = '${date}T$hour:$minute:00';
    }

    setState(() => _sending = true);
    final result = await attendanceService.submitCorrection(
      kind: kind,
      date: _day!,
      shiftId: _shift!,
      reason: _reason.text.trim(),
      proposedTime: proposedTime,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(result.message)));
    if (result.success) {
      _reason.clear();
      await _reload();
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Scaffold(
      appBar: AppBar(title: const Text('Keterlambatan & Lupa Absen')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _sending ? () async {} : _reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _loading || _sending ? null : _pickShiftDay,
                      icon: const Icon(Icons.event_outlined),
                      label: Text('Tanggal shift ${_day ?? ''}'),
                    ),
                    const SizedBox(height: 12),
                    if (_loading)
                      const LinearProgressIndicator()
                    else if (_optionsError case final error?)
                      Column(
                        children: [
                          Text(error),
                          TextButton(
                            onPressed: _reload,
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      )
                    else if (selected == null)
                      const Text(
                        'Tidak ada shift yang dapat diajukan pada tanggal ini. Pengajuan tersedia setelah jendela absensi terkait berakhir.',
                      )
                    else ...[
                      DropdownButtonFormField<int>(
                        key: ValueKey('shift-$_day'),
                        initialValue: _shift,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Shift'),
                        items: [
                          for (final option in _options)
                            DropdownMenuItem(
                              value: option['shift_id'] as int,
                              child: Text(
                                '${option['shift_name']} (${_clock(option['shift_start'])}–${_clock(option['shift_end'])})',
                              ),
                            ),
                        ],
                        onChanged: _sending
                            ? null
                            : (value) => setState(() {
                                _shift = value;
                                _resetKind();
                              }),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        key: ValueKey('kind-$_day-$_shift'),
                        initialValue: _kind,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Jenis pengajuan',
                        ),
                        items: [
                          for (final kind in _kinds)
                            DropdownMenuItem(
                              value: kind,
                              child: Text(_kindLabels[kind]!),
                            ),
                        ],
                        onChanged: _sending
                            ? null
                            : (value) => setState(() {
                                _kind = value;
                                _eventDay = null;
                                _eventTime = null;
                              }),
                      ),
                      if (_kind != 'late_in') ...[
                        const SizedBox(height: 12),
                        if (_firstEventDay != _lastEventDay)
                          OutlinedButton(
                            onPressed: _sending ? null : _pickEventDay,
                            child: Text(
                              'Tanggal kejadian ${_isoDate(_eventDay ?? _defaultEventDay)}',
                            ),
                          ),
                        FormField<TimeOfDay>(
                          validator: (_) =>
                              _eventTime == null ? 'Pilih jam kejadian.' : null,
                          builder: (field) => InputDecorator(
                            decoration: InputDecoration(
                              errorText: field.errorText,
                            ),
                            child: TextButton.icon(
                              onPressed: _sending ? null : _pickEventTime,
                              icon: const Icon(Icons.schedule),
                              label: Text(
                                '${_eventTime?.format(context) ?? 'Pilih jam kejadian'} ($_zone)',
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _reason,
                        enabled: !_sending,
                        minLines: 3,
                        maxLines: 5,
                        maxLength: 1000,
                        decoration: const InputDecoration(
                          labelText: 'Alasan',
                          hintText: 'Jelaskan apa yang terjadi.',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'Isi alasan pengajuan.'
                            : null,
                      ),
                      const Text(
                        'Lokasi dan waktu saat pengajuan dikirim otomatis untuk pemeriksaan HR.',
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _sending ? null : _submit,
                        child: Text(
                          _sending
                              ? 'Mengambil lokasi dan mengirim…'
                              : 'Kirim ke HR',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Riwayat pengajuan',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              if (_historyError case final error?) Text(error),
              if (_history.isEmpty && _historyError == null && !_loading)
                const Text('Belum ada pengajuan.'),
              for (final item in _history)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_kindLabels[item['kind']] ?? 'Koreksi absensi'),
                  subtitle: Text(
                    [
                      "${item['attendance_date']} · ${item['shift_name']}",
                      item['reason'] as String,
                      if (item['review_notes'] case final String notes) notes,
                    ].join('\n'),
                  ),
                  trailing: Text(_statusLabels[item['status']] ?? ''),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
