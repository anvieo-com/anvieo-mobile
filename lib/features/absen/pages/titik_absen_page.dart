import 'dart:async';
import 'dart:math' show max;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/api/api_config.dart';
import '../../../core/api/api_models.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/database/user_database.dart';
import '../../../core/services/address_service.dart';
import '../../../core/services/attendance_service.dart';
import 'checkin_map_page.dart' show AbsenLocation, AttendancePointMarker;

/// Halaman Titik Absen: peta OSM full-screen dengan pin marker di tengah.
/// Geser peta untuk memilih titik, lalu tekan tombol pengajuan untuk
/// mengajukan titik lokasi absensi baru (masuk ke Portal untuk disetujui).
/// Titik absen semua cabang di wilayah karyawan ikut ditampilkan sebagai marker.
class TitikAbsenPage extends StatefulWidget {
  const TitikAbsenPage({super.key});

  @override
  State<TitikAbsenPage> createState() => _TitikAbsenPageState();
}

class _TitikAbsenPageState extends State<TitikAbsenPage> {
  final MapController _mapController = MapController();
  StreamSubscription<Position>? _positionStream;

  static const _defaultCenter = LatLng(-6.9175, 107.6191); // Fallback Bandung
  static const double _initialZoom = 18.5; // radius 20 meter dan bangunannya terlihat jelas

  LatLng _center = _defaultCenter;
  Position? _userPosition;
  bool _isLocating = true;
  bool _isChecking = false;
  String? _locationError;

  List<AbsenLocation> _points = [];
  bool _isLoadingPoints = true;
  String? _pointsError;
  String? _shownPointId; // titik yang sedang dibuka lewat kartu; null = belum ada

  /// Terisi selama peta satelit (bawaan) tampil; layar peta menutupnya saat pindah ke normal.
  NetworkTileProvider? _satelliteTiles = _openSatelliteTiles();
  static NetworkTileProvider _openSatelliteTiles() =>
      NetworkTileProvider(cachingProvider: const DisabledMapCachingProvider());
  bool get _satellite => _satelliteTiles != null;

  @override
  void initState() {
    super.initState();
    _initLocation();
    _loadPoints();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    super.dispose();
  }

  /// Titik absen semua cabang di wilayah karyawan ini, termasuk cabangnya sendiri.
  Future<void> _loadPoints() async {
    setState(() {
      _isLoadingPoints = true;
      _pointsError = null;
    });
    List<AbsenLocation>? points;
    var error = '';
    try {
      final result = await attendanceService.getAttendanceLocations(region: true);
      error = result.message;
      if (result.success && result.data is Map) {
        points = [
          for (final item in (result.data as Map)['items'] as List? ?? const [])
            AbsenLocation.fromJson(Map<String, dynamic>.from(item as Map)),
        ];
      }
    } catch (e) {
      error = '';
      debugPrint('[TITIK ABSEN] Daftar titik tidak terbaca: ${e.runtimeType}');
    }
    if (!mounted) return;
    setState(() {
      _points = points ?? _points;
      _pointsError = points != null
          ? null
          : error.isEmpty
              ? 'Titik absen cabang gagal dimuat.'
              : error;
      _isLoadingPoints = false;
    });
  }

  /// Titik di wilayah dan jaraknya, dari yang terdekat ke GPS. Bukan dari pin, karena pin
  /// ikut pindah saat titik dibuka dan urutannya akan berubah.
  List<(AbsenLocation, double)> get _pointsByDistance {
    final gps = _userPosition;
    final from = gps == null ? _defaultCenter : LatLng(gps.latitude, gps.longitude);
    return [
      for (final point in _points) (point, const Distance().distance(from, LatLng(point.lat, point.lng))),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
  }

  /// Buka titik satu per satu dari dekat; memuat semuanya sekaligus membuat peta terlalu jauh.
  void _showNextPoint() {
    final points = _pointsByDistance;
    final next = points[(points.indexWhere((item) => item.$1.id == _shownPointId) + 1) % points.length].$1;
    final position = LatLng(next.lat, next.lng);
    setState(() {
      _shownPointId = next.id;
      _center = position;
    });
    _mapController.move(position, _initialZoom);
  }

  Future<void> _initLocation() async {
    if (mounted) {
      setState(() {
        _isLocating = true;
        _locationError = null;
      });
    }

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) setState(() => _locationError = 'Layanan lokasi tidak aktif. Aktifkan GPS Anda.');
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) setState(() => _locationError = 'Izin lokasi ditolak. Aktifkan izin lokasi di pengaturan aplikasi.');
        return;
      }

      // 1) Posisi cepat dari cache provider (GPS/WiFi/BTS terakhir) agar
      //    peta langsung menunjuk posisi kita tanpa menunggu first fix.
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) _applyPosition(last, moveMap: true);
      } catch (_) {}

      // 2) Posisi akurat: high (GPS + WiFi/BTS via fused provider), fallback
      //    medium/low (coarse via jaringan) bila GPS lambat fix.
      Position? best;
      for (final accuracy in [LocationAccuracy.high, LocationAccuracy.medium, LocationAccuracy.low]) {
        try {
          final p = await Geolocator.getCurrentPosition(
            locationSettings: LocationSettings(
              accuracy: accuracy,
              timeLimit: const Duration(seconds: 12),
            ),
          );
          best = p;
          _applyPosition(p, moveMap: true);
          break;
        } catch (_) {
          continue;
        }
      }

      if (best == null && _userPosition == null) {
        if (mounted) {
          setState(() => _locationError = 'Gagal mengambil lokasi. Pastikan GPS aktif lalu coba lagi.');
        }
        return;
      }

      // 3) Stream update berkelanjutan: akurasi terus membaik selama halaman
      //    terbuka (fused GPS + WiFi + BTS), marker & info ikut terupdate.
      _positionStream?.cancel();
      _positionStream = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 3,
        ),
      ).listen(
        (p) => _applyPosition(p, moveMap: false),
        onError: (_) {},
      );
    } catch (e) {
      if (mounted) setState(() => _locationError = 'Gagal mengambil lokasi: $e');
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  void _applyPosition(Position pos, {required bool moveMap}) {
    if (!mounted) return;
    setState(() {
      _userPosition = pos;
      _locationError = null;
      // Pembaruan GPS tidak boleh menggeser titik yang sudah dipilih lewat pin.
      if (moveMap) _center = LatLng(pos.latitude, pos.longitude);
    });
    try {
      if (moveMap) {
        _mapController.move(LatLng(pos.latitude, pos.longitude), _initialZoom);
      }
    } catch (_) {}
  }

  void _recenterToUser() {
    if (_userPosition == null) return;
    final position = LatLng(_userPosition!.latitude, _userPosition!.longitude);
    setState(() {
      _shownPointId = null;
      _center = position;
    });
    _mapController.move(position, _initialZoom);
  }

  Future<void> _openRequestForm() async {
    final point = _center;
    setState(() => _isChecking = true);
    final check = await attendanceService.checkLocation(lat: point.latitude, lng: point.longitude);
    if (!mounted) return;
    setState(() => _isChecking = false);
    // Kegagalan lain (mis. server belum punya pengecekan ini) tidak menahan formulir;
    // server tetap memeriksa lagi saat pengajuan dikirim.
    if (isPointTaken(check)) {
      await showPointTakenWarning(context, check.message);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TitikAbsenRequestFormPage(
          lat: point.latitude,
          lng: point.longitude,
          gpsAccuracy: _userPosition?.accuracy,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Peta OSM full screen
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: _initialZoom,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture) setState(() => _center = camera.center);
              },
            ),
            children: [
              // Citra sama dengan peta portal. Esri tidak mengizinkan salinannya disimpan.
              if (_satellite)
                TileLayer(
                  key: const ValueKey('satelit'),
                  urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/'
                      'World_Imagery/MapServer/tile/{z}/{y}/{x}?blankTile=false',
                  userAgentPackageName: 'com.envieo.ess',
                  maxNativeZoom: 18,
                  tileProvider: _satelliteTiles,
                )
              else
                TileLayer(
                  key: const ValueKey('normal'),
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.envieo.ess',
                  tileProvider: _CachedTileProvider(),
                ),
              CircleLayer(
                circles: [
                  for (final point in _points)
                    CircleMarker(
                      point: LatLng(point.lat, point.lng),
                      radius: point.radius,
                      useRadiusInMeter: true,
                      color: const Color(0xFF2563EB).withValues(alpha: 0.10),
                      borderColor: const Color(0xFF2563EB).withValues(alpha: 0.55),
                      borderStrokeWidth: 2,
                    ),
                ],
              ),
              MarkerLayer(
                markers: [
                  for (final point in _points)
                    Marker(
                      point: LatLng(point.lat, point.lng),
                      width: 150,
                      height: 58,
                      alignment: Alignment.topCenter,
                      child: AttendancePointMarker(name: point.name, type: point.type, highlighted: true),
                    ),
                ],
              ),
              if (_userPosition != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: LatLng(_userPosition!.latitude, _userPosition!.longitude),
                      width: 44,
                      height: 44,
                      child: const _UserLocationDot(),
                    ),
                  ],
                ),
              SafeArea(
                // Di atas tombol lokasi, supaya sumber peta tetap bisa dibuka.
                minimum: const EdgeInsets.only(bottom: 110),
                child: ExpandableAttributionLayer(
                  customButtonTooltipTextBuilder: (isExpanded) =>
                      isExpanded ? 'Sembunyikan atribusi' : 'Tampilkan atribusi',
                  expandedBuilder: (_) => Text(
                    _satellite ? 'Citra © Esri, Maxar, Earthstar Geographics' : '© OpenStreetMap contributors',
                  ),
                ),
              ),
            ],
          ),

          // Pin marker di tengah peta (titik panduan posisi)
          IgnorePointer(
            child: Center(
              child: Transform.translate(
                offset: const Offset(0, -30),
                child: const _CenterPin(),
              ),
            ),
          ),

          // Panel atas: kotak koordinat + info sinyal GPS
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Align(
                alignment: Alignment.topCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _locationInfoCard(),
                    const SizedBox(height: 6),
                    _nearestPointCard(),
                    const SizedBox(height: 10),
                    Align(alignment: Alignment.centerRight, child: _mapTypeButtons()),
                  ],
                ),
              ),
            ),
          ),

          // Footer: [back chevron] [tombol pengajuan] [recenter lokasi]
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surface.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        child: Text(
                          'Geser peta agar pin tepat di titik yang diinginkan',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        // Tombol back chevron — samping kiri tombol pengajuan
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            border: Border.all(color: AppColors.border),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.chevron_left_rounded, size: 26, color: AppColors.textPrimary),
                            tooltip: 'Kembali',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _isChecking ? null : _openRequestForm,
                            icon: const Icon(Icons.add_location_alt_rounded, size: 18),
                            label: Text(
                              _isChecking ? 'Memeriksa titik...' : 'Pengajuan Titik Absen',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Tombol arahkan ke titik kita (recenter GPS) — kanan tombol pengajuan
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            border: Border.all(color: AppColors.border),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: IconButton(
                            onPressed: _recenterToUser,
                            icon: const Icon(Icons.my_location_rounded, size: 20, color: AppColors.textPrimary),
                            tooltip: 'Arahkan ke titik saya',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Overlay loading / error lokasi
          if (_isLocating || _locationError != null) ...[
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(color: Colors.black.withValues(alpha: _isLocating ? 0.15 : 0.5)),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: _isLocating
                    ? const CircularProgressIndicator(color: AppColors.primary)
                    : _locationErrorPanel(),
              ),
            ),
          ],
        ],
      ),
    );
  }
  Widget _locationErrorPanel() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.location_disabled_rounded, size: 44, color: Colors.white),
        const SizedBox(height: 10),
        Text(
          _locationError ?? '',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: Colors.white, height: 1.4),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: () {
            setState(() {
              _isLocating = true;
              _locationError = null;
            });
            _initLocation();
          },
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Coba lagi'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
          ),
        ),
        if (_locationError?.contains('izin') == true || _locationError?.contains('aktif') == true)
          TextButton.icon(
            onPressed: () => Geolocator.openAppSettings(),
            icon: const Icon(Icons.settings_rounded, size: 16, color: Colors.white),
            label: const Text('Buka Pengaturan', style: TextStyle(color: Colors.white, fontSize: 12)),
          ),
      ],
    );
  }

  /// Kotak info lokasi ringkas — tampil di bagian ATAS peta.
  /// Satu baris: koordinat + akurasi, dengan badge sinyal di kanan.
  Widget _locationInfoCard() {
    final pos = _userPosition;
    final quality = _signalQuality(pos?.accuracy);
    final qualityColor = _signalColor(quality);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Row(
        children: [
          const Icon(Icons.gps_fixed_rounded, size: 14, color: AppColors.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              pos != null
                  ? '${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}'
                  : 'Mengambil lokasi...',
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (pos?.isMocked == true) ...[
            const SizedBox(width: 6),
            const Text(
              'Fake GPS!',
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFFDC2626)),
            ),
            const SizedBox(width: 6),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: qualityColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 5, height: 5,
                  decoration: BoxDecoration(color: qualityColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 3),
                Text(
                  _isLocating && pos == null
                      ? 'Mencari...'
                      : '±${(pos?.accuracy ?? 0).toStringAsFixed(0)} m',
                  style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: qualityColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _setSatellite(bool satellite) => setState(() {
        _satelliteTiles = satellite ? _openSatelliteTiles() : null;
      });

  /// Pilihan peta normal atau satelit, cukup ikon; yang aktif berwarna.
  Widget _mapTypeButtons() {
    Widget button(IconData icon, String label, bool satellite) {
      final active = _satellite == satellite;
      return IconButton(
        tooltip: label,
        isSelected: active,
        onPressed: active ? () {} : () => _setSatellite(satellite),
        icon: Icon(icon, size: 20, color: active ? Colors.white : AppColors.textSecondary),
        style: IconButton.styleFrom(
          fixedSize: const Size.square(44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: active ? AppColors.primary : Colors.transparent,
          shape: const RoundedRectangleBorder(),
        ),
      );
    }

    return Material(
      color: AppColors.surface,
      elevation: 3,
      shadowColor: Colors.black38,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(Icons.map_outlined, 'Peta normal', false),
          button(Icons.satellite_alt_rounded, 'Peta satelit', true),
        ],
      ),
    );
  }

  /// Titik absen yang paling dekat. Ketuk untuk membukanya di peta, ketuk lagi untuk
  /// titik berikutnya, karena titik yang jauh berada di luar area yang terlihat.
  Widget _nearestPointCard() {
    final points = _pointsByDistance;
    final shown = points.indexWhere((item) => item.$1.id == _shownPointId);
    final nearest = points.isEmpty ? null : points[max(shown, 0)];
    final (icon, text, onTap) = switch (nearest) {
      (final point, final meters) => (Icons.apartment_rounded, '${point.name} • ${_distanceLabel(meters)}', _showNextPoint),
      null when _isLoadingPoints => (Icons.hourglass_top_rounded, 'Memuat titik absen cabang...', null),
      null when _pointsError != null => (Icons.refresh_rounded, '$_pointsError Ketuk untuk coba lagi.', _loadPoints),
      null => (Icons.info_outline_rounded, 'Belum ada titik absen di wilayah Anda.', null),
    };
    return Material(
      color: AppColors.surface.withValues(alpha: 0.95),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: AppColors.border.withValues(alpha: 0.7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              Icon(icon, size: 16, color: const Color(0xFF2563EB)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
              ),
              if (nearest != null) ...[
                const SizedBox(width: 8),
                Text(
                  points.length == 1
                      ? 'Lihat'
                      : shown < 0
                          ? 'Lihat ${points.length} titik'
                          : '${shown + 1}/${points.length} Berikutnya',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF2563EB)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _distanceLabel(double meters) => meters < 1000
      ? '${meters.round()} m'
      : '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

  Map<String, String> _signalQuality(double? accuracy) {
    if (accuracy == null) return {'label': 'Mencari'};
    if (accuracy <= 10) return {'label': 'Baik'};
    if (accuracy <= 25) return {'label': 'Cukup'};
    return {'label': 'Lemah'};
  }

  Color _signalColor(Map<String, String> quality) {
    switch (quality['label']) {
      case 'Baik':
        return const Color(0xFF22C55E);
      case 'Cukup':
        return const Color(0xFFF59E0B);
      case 'Mencari':
        return AppColors.textHint;
      default:
        return const Color(0xFFDC2626);
    }
  }
}

/// Server menolak karena sudah ada titik absensi dalam radius 20 meter.
bool isPointTaken(ApiResponse response) => !response.success && response.code == 409;

Future<void> showPointTakenWarning(BuildContext context, String message) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Color(0xFFF59E0B), size: 22),
          SizedBox(width: 8),
          Expanded(
            child: Text('Titik Absensi Sudah Ada', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      content: Text(message, style: const TextStyle(fontSize: 13, height: 1.4)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Pilih titik lain', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
}

// ── Widget kecil ─────────────────────────────────────────────────────

/// Pin marker di tengah peta.
class _CenterPin extends StatelessWidget {
  const _CenterPin();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.location_on_rounded, size: 46, color: AppColors.error),
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.3),
            shape: BoxShape.circle,
          ),
        ),
      ],
    );
  }
}

/// Titik lokasi GPS user di peta.
class _UserLocationDot extends StatelessWidget {
  const _UserLocationDot();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: const Color(0xFF3B82F6),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(color: const Color(0xFF3B82F6).withValues(alpha: 0.4), blurRadius: 8, spreadRadius: 3),
          ],
        ),
      ),
    );
  }
}

/// Tile OSM dengan cache disk via cached_network_image (regulasi OSM:
/// UserAgent + attribution tetap disertakan di TileLayer).
class _CachedTileProvider extends TileProvider {
  _CachedTileProvider();

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return CachedNetworkImageProvider(getTileUrl(coordinates, options));
  }
}

// ── Form Pengajuan Titik Absen ──────────────────────────────────────

/// Setelah pengajuan terkirim, halaman ini kembali ke beranda, bukan ke peta.
class TitikAbsenRequestFormPage extends StatefulWidget {
  final double lat;
  final double lng;
  final double? gpsAccuracy;

  const TitikAbsenRequestFormPage({
    super.key,
    required this.lat,
    required this.lng,
    this.gpsAccuracy,
  });

  @override
  State<TitikAbsenRequestFormPage> createState() => _TitikAbsenRequestFormPageState();
}

class _TitikAbsenRequestFormPageState extends State<TitikAbsenRequestFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _namaLokasiController = TextEditingController();
  final _alamatController = TextEditingController();
  final _picController = TextEditingController();
  final _phoneController = TextEditingController();
  final _keteranganController = TextEditingController();

  Map<String, dynamic>? _userData;
  bool _isSubmitting = false;
  bool _isFindingAddress = false;
  bool _addressNotFound = false;

  @override
  void initState() {
    super.initState();
    _loadUserData();
    _findAddress();
  }

  @override
  void dispose() {
    _namaLokasiController.dispose();
    _alamatController.dispose();
    _picController.dispose();
    _phoneController.dispose();
    _keteranganController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    final user = await UserDatabase.getUser();
    if (user != null && mounted) {
      setState(() => _userData = user);
    }
  }

  /// Isi alamat dari koordinat titik. Alamat yang diketik pengguna selama
  /// pencarian berjalan tidak ditimpa.
  Future<void> _findAddress() async {
    final before = _alamatController.text;
    setState(() {
      _isFindingAddress = true;
      _addressNotFound = false;
    });
    final address = await addressService.addressOf(widget.lat, widget.lng);
    if (!mounted) return;
    setState(() {
      _isFindingAddress = false;
      _addressNotFound = address == null;
      if (address != null && _alamatController.text == before) _alamatController.text = address;
    });
  }

  String? _unitBisnisNama() {
    final ub = _userData?['unit_bisnis'];
    if (ub is Map<String, dynamic>) return ub['nama']?.toString();
    return null;
  }

  String? _wilayahNama() {
    final w = _userData?['wilayah'];
    if (w is Map<String, dynamic>) return w['nama']?.toString();
    return null;
  }

  String? _cabangNama() {
    final c = _userData?['cabang'];
    if (c is Map<String, dynamic>) return c['nama']?.toString();
    return null;
  }


  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final unitBisnis = _userData?['unit_bisnis'];
    final wilayah = _userData?['wilayah'];
    final cabang = _userData?['cabang'];

    final result = await attendanceService.requestLocation(
      lat: widget.lat,
      lng: widget.lng,
      namaLokasi: _namaLokasiController.text.trim(),
      address: _alamatController.text.trim(),
      pic: _picController.text.trim(),
      phone: _phoneController.text.trim(),
      keterangan: _keteranganController.text.trim(),
      gpsAccuracy: widget.gpsAccuracy,
      idOrganisasi: unitBisnis is Map<String, dynamic> ? unitBisnis['id'] : null,
      idWilayah: wilayah is Map<String, dynamic> ? wilayah['id']?.toString() : null,
      idCabang: cabang is Map<String, dynamic> ? cabang['id']?.toString() : null,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (result.success) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Color(0xFF22C55E), size: 22),
              SizedBox(width: 8),
              Text('Pengajuan Terkirim', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ],
          ),
          content: Text(
            result.message.isNotEmpty
                ? result.message
                : 'Titik absensi berhasil diajukan. Menunggu persetujuan admin.',
            style: const TextStyle(fontSize: 13, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } else if (isPointTaken(result)) {
      await showPointTakenWarning(context, result.message);
      // Titiknya hanya bisa diganti di peta.
      if (mounted) Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message.isNotEmpty ? result.message : 'Gagal mengirim pengajuan'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
      setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _infoSection(
                      title: 'Titik Koordinat Terpilih',
                      icon: Icons.gps_fixed_rounded,
                      child: Row(
                        children: [
                          Expanded(flex: 8, child: _infoField('Latitude', widget.lat.toStringAsFixed(6))),
                          const SizedBox(width: 12),
                          Expanded(flex: 8, child: _infoField('Longitude', widget.lng.toStringAsFixed(6))),
                          if (widget.gpsAccuracy != null) ...[
                            const SizedBox(width: 12),
                            Expanded(flex: 5, child: _infoField('Akurasi', '±${widget.gpsAccuracy!.toStringAsFixed(0)} m')),
                          ],
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 5,
                            child: _infoField('Radius', '${AppConfig.defaultAttendanceRadius.toStringAsFixed(0)} m'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    _infoSection(
                      title: 'Data Otomatis dari Profil',
                      icon: Icons.badge_outlined,
                      child: Column(
                        children: [
                          _autoRow('Unit Bisnis', _unitBisnisNama()),
                          _autoRow('Wilayah', _wilayahNama()),
                          _autoRow('Cabang', _cabangNama()),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('Input Data', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                    const SizedBox(height: 10),
                    _textField(
                      controller: _namaLokasiController,
                      label: 'Nama Lokasi',
                      hint: 'Contoh: Gudang Cisaranten Kidul',
                      icon: Icons.location_on_outlined,
                      textCapitalization: TextCapitalization.sentences,
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Nama lokasi wajib diisi' : null,
                    ),
                    const SizedBox(height: 10),
                    _textField(
                      controller: _alamatController,
                      label: 'Alamat',
                      hint: _isFindingAddress ? 'Mencari alamat titik ini...' : 'Alamat titik absen',
                      icon: Icons.map_outlined,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: AddressService.maxLength,
                      textCapitalization: TextCapitalization.sentences,
                      helperText: _addressNotFound
                          ? 'Alamat tidak ditemukan. Isi sendiri atau cari lagi.'
                          : 'Alamat dari © OpenStreetMap, boleh diperbaiki.',
                      suffixIcon: _isFindingAddress
                          ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: SizedBox(
                                width: 16, height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : IconButton(
                              onPressed: _findAddress,
                              icon: const Icon(Icons.refresh_rounded, size: 18, color: AppColors.textHint),
                              tooltip: 'Cari alamat lagi',
                            ),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Alamat wajib diisi' : null,
                    ),
                    const SizedBox(height: 10),
                    _textField(
                      controller: _picController,
                      label: 'Nama Kontak',
                      hint: 'Nama person in charge',
                      icon: Icons.person_outline_rounded,
                      textCapitalization: TextCapitalization.words,
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Nama kontak wajib diisi' : null,
                    ),
                    const SizedBox(height: 10),
                    _textField(
                      controller: _phoneController,
                      label: 'No. Telp / WA',
                      hint: '08xxxxxxxxxx',
                      icon: Icons.phone_outlined,
                      keyboardType: TextInputType.phone,
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'No. telp / WA wajib diisi' : null,
                    ),
                    const SizedBox(height: 10),
                    _textField(
                      controller: _keteranganController,
                      label: 'Keterangan',
                      hint: 'Keterangan tambahan (opsional)',
                      icon: Icons.notes_rounded,
                      maxLines: 3,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '* wajib diisi',
                      style: TextStyle(fontSize: 9, color: AppColors.textHint),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _buildFooter(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    // Tombol back tidak lagi di header — sudah dipindah ke footer,
    // samping kiri tombol kirim pengajuan.
    return Container(
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 10, left: 16, right: 16, bottom: 8),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 0.5)),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Pengajuan Titik Absen',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border.withValues(alpha: 0.6))),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            // Tombol back chevron
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.chevron_left_rounded, size: 24, color: AppColors.textPrimary),
                tooltip: 'Kembali',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 16, height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded, size: 16),
                label: Text(
                  _isSubmitting ? 'Mengirim...' : 'Kirim Pengajuan',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.6),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoSection({required String title, required IconData icon, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: AppColors.textSecondary),
              const SizedBox(width: 6),
              Text(title, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _infoField(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 9, color: AppColors.textHint)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        ),
      ],
    );
  }

  Widget _autoRow(String label, String? value) {
    final has = value != null && value.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary))),
          Text(
            has ? value : '—',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: has ? AppColors.textPrimary : AppColors.textHint,
            ),
          ),
        ],
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    int? minLines,
    int maxLines = 1,
    int? maxLength,
    String? helperText,
    Widget? suffixIcon,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      minLines: minLines,
      maxLines: maxLines,
      maxLength: maxLength,
      textCapitalization: textCapitalization,
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        labelText: '$label *',
        hintText: hint,
        helperText: helperText,
        helperStyle: const TextStyle(fontSize: 10, color: AppColors.textHint),
        counterText: '',
        suffixIcon: suffixIcon,
        labelStyle: const TextStyle(fontSize: 12),
        hintStyle: const TextStyle(fontSize: 12, color: AppColors.textHint),
        prefixIcon: Icon(icon, size: 18, color: AppColors.textHint),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
        filled: true,
        fillColor: AppColors.surface,
      ),
    );
  }
}
