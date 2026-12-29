import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../models/garda_chat_model.dart';

class GardaAiController extends ChangeNotifier {
  static final GardaAiController _instance = GardaAiController._internal();
  factory GardaAiController() => _instance;

  GardaAiController._internal() {
    _initInitialSession();
  }

  bool _isOpen = false;
  bool get isOpen => _isOpen;

  String _currentSessionId = '';
  String get currentSessionId => _currentSessionId;

  final List<GardaChatMessage> _messages = [];
  List<GardaChatMessage> get messages => List.unmodifiable(_messages);

  bool _isTyping = false;
  bool get isTyping => _isTyping;

  void _initInitialSession() {
    _currentSessionId = DateTime.now().millisecondsSinceEpoch.toString();
    _messages.clear();
    _messages.add(
      GardaChatMessage(
        id: 'welcome_${DateTime.now().millisecondsSinceEpoch}',
        text: 'Halo! Saya Garda AI, asisten virtual cerdas ANVIEO Anda. Ada yang bisa saya bantu terkait absensi, pengajuan cuti, jadwal shift, atau perizinan hari ini?',
        isUser: false,
        timestamp: DateTime.now(),
        sessionId: _currentSessionId,
      ),
    );
  }

  void openChat() {
    _isOpen = true;
    notifyListeners();
  }

  void closeChat() {
    _isOpen = false;
    notifyListeners();
  }

  void minimizeChat() {
    _isOpen = false;
    notifyListeners();
  }

  void startNewSession() {
    _currentSessionId = DateTime.now().millisecondsSinceEpoch.toString();
    _messages.clear();
    _messages.add(
      GardaChatMessage(
        id: 'welcome_${DateTime.now().millisecondsSinceEpoch}',
        text: 'Sesi baru dimulai. Halo! Saya Garda AI, bagaimana saya bisa membantu Anda hari ini?',
        isUser: false,
        timestamp: DateTime.now(),
        sessionId: _currentSessionId,
      ),
    );
    notifyListeners();
  }

  Future<void> sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final userMsg = GardaChatMessage(
      id: 'user_${DateTime.now().millisecondsSinceEpoch}',
      text: trimmed,
      isUser: true,
      timestamp: DateTime.now(),
      sessionId: _currentSessionId,
    );

    _messages.add(userMsg);
    _isTyping = true;
    notifyListeners();

    // AI Response simulation with smart contextual answering
    await Future.delayed(const Duration(milliseconds: 900));

    final reply = _generateResponse(trimmed);

    final aiMsg = GardaChatMessage(
      id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
      text: reply,
      isUser: false,
      timestamp: DateTime.now(),
      sessionId: _currentSessionId,
    );

    _messages.add(aiMsg);
    _isTyping = false;
    notifyListeners();
  }

  String _generateResponse(String query) {
    final q = query.toLowerCase();

    if (q.contains('cuti') || q.contains('libur')) {
      return 'Untuk mengajukan cuti tahunan atau cuti khusus:\n1. Buka tab **Perijinan** pada menu bawah\n2. Klik menu **Cuti**\n3. Pilih rentang tanggal & alasan cuti\n4. Tekan tombol **Ajukan Permohonan**.';
    } else if (q.contains('ijin') || q.contains('izin') || q.contains('keluar')) {
      return 'Pengajuan Ijin Keluar/Datang Terlambat dapat dilakukan melalui menu **Ijin** di Dashboard utama atau tab **Perijinan**. Pastikan mencantumkan alasan dan persetujuan atasan langsung.';
    } else if (q.contains('absen') || q.contains('check-in') || q.contains('radius')) {
      return 'Untuk melakukan absensi:\n1. Pastikan Anda berada dalam radius titik absen lokasi kantor/gudang yang ditentukan.\n2. Tekan tombol **Check-In** pada kartu kehadiran di Home.\n3. Lakukan verifikasi wajah sesuai panduan.';
    } else if (q.contains('shift') || q.contains('jadwal')) {
      return 'Jadwal kerja Anda saat ini adalah **Shift Siang Normal** (12:00 - 13:00 Istirahat). Anda dapat melihat rincian riwayat jam kerja pada tab **Riwayat**.';
    } else if (q.contains('sakit')) {
      return 'Untuk izin sakit:\n1. Pilih menu **Sakit** pada menu cepat.\n2. Lampirkan foto Surat Keterangan Dokter (SKD).\n3. Kirim pengajuan untuk diproses HRD.';
    } else if (q.contains('lembur') || q.contains('overtime')) {
      return 'Pengajuan lembur dapat dibuat melalui menu **Lembur** sebelum jam pelaksanaan lembur dimulai, dengan persetujuan *Supervisor*.';
    } else {
      return 'Terima kasih atas pertanyaannya. Sebagai Garda AI, saya dapat membantu Anda terkait informasi ESS ANVIEO seperti:\n• Pengajuan Cuti, Izin, Sakit, & Lembur\n• Informasi jadwal kerja & absensi\n• Status persetujuan perizinan\n\nSilakan pilih topik atau ketikkan pertanyaan Anda secara spesifik.';
    }
  }
}

final gardaAiController = GardaAiController();
