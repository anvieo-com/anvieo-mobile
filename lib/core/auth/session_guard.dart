/// Jembatan ringan agar lapisan bawah (ApiClient) bisa memicu penanganan
/// "sesi dicabut / akun diambil alih di perangkat lain" tanpa mengimpor
/// [SessionSocketService] (mencegah siklus impor). Service mengisi
/// [onRevoked] saat start, dan mengosongkannya saat stop.
typedef SessionRevokedHandler = void Function(Map<String, dynamic>? device);

class SessionGuard {
  SessionGuard._();

  static SessionRevokedHandler? onRevoked;

  /// Dipanggil saat server menolak karena akun kini dipakai di perangkat lain
  /// (WebSocket `session_taken_over`, atau HTTP 409 dengan reason yang sama).
  static void revoked(Map<String, dynamic>? device) {
    final handler = onRevoked;
    if (handler != null) handler(device);
  }
}
