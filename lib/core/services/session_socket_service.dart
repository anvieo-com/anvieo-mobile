import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../main.dart' show appNavigatorKey;
import '../api/api_client.dart';
import '../api/api_config.dart';
import '../api/api_models.dart';
import '../auth/auth_service.dart';
import '../auth/session_guard.dart';
import '../routes/app_routes.dart';
import '../theme/app_colors.dart';

/// Menjaga koneksi WebSocket ke `/api/v1/notifications/ws` selama pengguna
/// login, dan menangani pesan `session_taken_over` (akun dipakai di perangkat
/// lain) secara real-time: tampilkan pemberitahuan lalu keluarkan ke login.
///
/// Juga menjadi handler [SessionGuard.onRevoked], sehingga bila WebSocket
/// kebetulan tidak terhubung, penolakan HTTP 409 `session_taken_over` pada
/// request berikutnya memicu penanganan yang sama.
class SessionSocketService {
  SessionSocketService._();
  static final SessionSocketService instance = SessionSocketService._();

  final _client = ApiClient.instance;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _reconnectTimer;

  /// true selama sesi aktif dan koneksi seharusnya dijaga hidup.
  bool _active = false;

  /// true selama proses keluar akibat ambil-alih, agar tidak tampil berkali-kali.
  bool _revoking = false;

  /// Mulai menjaga koneksi. Aman dipanggil berulang.
  Future<void> start() async {
    _active = true;
    _revoking = false;
    SessionGuard.onRevoked = _onRevoked;
    await _connect();
  }

  /// Hentikan koneksi (mis. saat logout atau keluar halaman utama).
  Future<void> stop() async {
    _active = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close();
    _channel = null;
    if (SessionGuard.onRevoked == _onRevoked) {
      SessionGuard.onRevoked = null;
    }
  }

  Future<void> _connect() async {
    if (!_active) return;
    if (_channel != null) return; // sudah terhubung
    _reconnectTimer?.cancel();

    final token = await _client.getAccessToken();
    if (token == null || token.isEmpty) {
      // Belum login / token hilang: jangan memaksa koneksi.
      _scheduleReconnect();
      return;
    }

    final wsBase = AppConfig.baseUrl
        .replaceFirst('https://', 'wss://')
        .replaceFirst('http://', 'ws://');
    final uri = Uri.parse('$wsBase${AppConfig.apiPrefix}/notifications/ws?token=$token');

    try {
      final channel = WebSocketChannel.connect(uri);
      await channel.ready;
      if (!_active) {
        await channel.sink.close();
        return;
      }
      _channel = channel;
      _sub = channel.stream.listen(
        _onMessage,
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
    } catch (e) {
      debugPrint('[SessionSocket] gagal konek: $e');
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _sub?.cancel();
    _sub = null;
    _channel = null;
    if (!_active || _revoking) return;
    _reconnectTimer?.cancel();
    // Jeda konservatif agar tidak menguras baterai saat server/jaringan mati.
    _reconnectTimer = Timer(const Duration(seconds: 10), _connect);
  }

  void _onMessage(dynamic raw) {
    if (raw is! String) return;
    Map<String, dynamic> msg;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      msg = decoded;
    } catch (_) {
      return;
    }

    final type = msg['type']?.toString();
    if (type == 'session_taken_over') {
      final device = msg['device'] is Map<String, dynamic>
          ? msg['device'] as Map<String, dynamic>
          : null;
      _onRevoked(device);
    } else if (type == 'ping') {
      // Balas agar koneksi tetap hidup (server juga mengirim ping periodik).
      try {
        _channel?.sink.add(jsonEncode({'type': 'pong'}));
      } catch (_) {}
    }
    // Tipe lain (connected, pong, dll) diabaikan.
  }

  /// Dipanggil saat akun diambil alih di perangkat lain — baik dari WebSocket
  /// maupun dari HTTP 409 `session_taken_over`.
  Future<void> _onRevoked(Map<String, dynamic>? device) async {
    if (_revoking) return;
    _revoking = true;

    // stop() juga mengosongkan SessionGuard.onRevoked, sehingga 409 susulan
    // saat proses logout tidak memicu penanganan ini berulang.
    await stop();

    // Bersihkan sesi lokal (token + cache SQLite). logout() menelan errornya.
    try {
      await authService.logout();
    } catch (_) {}

    final info = device != null ? BoundDeviceInfo.fromJson(device) : null;
    await _showTakenOverDialog(info);

    appNavigatorKey.currentState?.pushNamedAndRemoveUntil(
      AppRoutes.login,
      (route) => false,
    );
    _revoking = false;
  }

  Future<void> _showTakenOverDialog(BoundDeviceInfo? info) async {
    final ctx = appNavigatorKey.currentContext;
    if (ctx == null) return;

    await showDialog<void>(
      context: ctx,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.devices_other_rounded, color: AppColors.error, size: 32),
        title: const Text(
          'Sesi Berakhir',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Akun Anda sekarang digunakan di perangkat lain, sehingga sesi di perangkat ini diakhiri.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            if (info != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    _row(Icons.smartphone_rounded, 'Perangkat', info.deviceLabel),
                    if (_formatTime(info.lastSeenAt) != null) ...[
                      const SizedBox(height: 8),
                      _row(Icons.schedule_rounded, 'Waktu akses', _formatTime(info.lastSeenAt)!),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Mengerti'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.accent),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textHint, fontWeight: FontWeight.w500)),
              const SizedBox(height: 1),
              Text(value, style: const TextStyle(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ],
    );
  }

  /// ISO-8601 → "dd-MM-yyyy HH:mm" (waktu lokal). Null bila kosong/tak valid.
  static String? _formatTime(String? iso) {
    if (iso == null || iso.trim().isEmpty) return null;
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return null;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}-${two(dt.month)}-${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
  }
}
