import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/services/attendance_service.dart';
import '../../../core/services/branch_service.dart';

class CheckinLocationResult {
  final String name;
  final double userLat;
  final double userLng;
  final double accuracyMeters;
  final bool isFakeGps;
  final double? realLat;
  final double? realLng;
  final String? fakeAppPackage;
  final String? fakeAppName;

  /// Wilayah titik yang dipilih, dikirim balik ke server saat absen.
  final String? branchId;

  const CheckinLocationResult({
    required this.name,
    required this.userLat,
    required this.userLng,
    required this.accuracyMeters,
    this.isFakeGps = false,
    this.realLat,
    this.realLng,
    this.fakeAppPackage,
    this.fakeAppName,
    this.branchId,
  });
}

/// Satu titik lokasi absensi (cabang/gudang) dari /attendance/locations.
class AbsenLocation {
  final String id;
  final String name;
  final String type;
  final String? address;
  final double lat;
  final double lng;

  /// Radius absensi titik ini (meter), ditentukan server.
  final double radius;

  /// Wilayah titik ini; null pada server yang belum mengenal wilayah.
  final String? branchId;

  const AbsenLocation({
    required this.id,
    required this.name,
    required this.type,
    required this.lat,
    required this.lng,
    this.address,
    this.radius = defaultRadius,
    this.branchId,
  });

  static const double defaultRadius = 30;

  factory AbsenLocation.fromJson(Map<String, dynamic> json) => AbsenLocation(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? 'Titik Absen',
        type: json['type']?.toString() ?? 'gudang',
        address: json['address']?.toString(),
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
        radius: (json['radius'] as num?)?.toDouble() ?? defaultRadius,
        branchId: json['branch_id']?.toString(),
      );
}

/// Halaman peta pilih lokasi absen:
/// - Peta OSM + marker titik gudang/workshop dari API
/// - Posisi kita (GPS + WiFi + BTS fused, fallback coarse, live stream)
/// - Lingkaran radius absensi di sekitar tiap titik
/// - Titik dalam radius muncul di daftar bawah, user memilih lokasinya
class CheckinMapPage extends StatefulWidget {
  final String shiftName;

  const CheckinMapPage({super.key, required this.shiftName});

  @override
  State<CheckinMapPage> createState() => _CheckinMapPageState();
}

class _CheckinMapPageState extends State<CheckinMapPage> {
  final MapController _mapController = MapController();
  StreamSubscription<Position>? _positionStream;
  static const _distance = Distance();

  static const _defaultCenter = LatLng(-6.9175, 107.6191); // Fallback Bandung
  static const double _initialZoom = 16.5;

  LatLng _center = _defaultCenter;
  Position? _userPosition;
  bool _isLocating = true;
  String? _locationError;

  List<AbsenLocation> _locations = [];
  bool _loadingLocations = false;
  String? _locationsError;
  AbsenLocation? _selectedLocation;

  /// Penjelasan bila titik absen bukan di wilayah aktif.
  String? _placeNote;

  /// Titik absensi yang radiusnya mencakup posisi user + jaraknya (m),
  /// terurut dari yang terdekat.
  List<MapEntry<AbsenLocation, double>> get _inRadius {
    final pos = _userPosition;
    if (pos == null) return const [];
    final result = <MapEntry<AbsenLocation, double>>[];
    for (final loc in _locations) {
      final d = _distance.distance(
        LatLng(pos.latitude, pos.longitude),
        LatLng(loc.lat, loc.lng),
      );
      if (d <= loc.radius) result.add(MapEntry(loc, d));
    }
    result.sort((a, b) => a.value.compareTo(b.value));
    return result;
  }

  @override
  void initState() {
    super.initState();
    _initLocation();
    _loadLocations();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    super.dispose();
  }

  // ── Lokasi: GPS+WiFi+BTS (fused high) → coarse fallback → live stream ──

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
        if (mounted) {
          setState(() => _locationError = 'Izin lokasi ditolak. Aktifkan izin lokasi di pengaturan aplikasi.');
        }
        return;
      }

      // 1) Posisi cepat dari cache provider (GPS/WiFi/BTS terakhir).
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) _applyPosition(last, moveMap: true);
      } catch (_) {}

      // 2) Posisi akurat: high (fused GPS+WiFi+BTS seperti Google Maps),
      //    fallback medium/low (coarse via jaringan) bila GPS lambat fix.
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

      // 3) Live stream: akurasi terus membaik, marker/radius/list terupdate.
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
      _center = LatLng(pos.latitude, pos.longitude);
    });
    if (moveMap) _recenterToUser();
  }

  void _recenterToUser() {
    final pos = _userPosition;
    if (pos == null) return;
    try {
      _mapController.move(
        LatLng(pos.latitude, pos.longitude),
        _initialZoom,
      );
    } catch (_) {}
  }

  // ── Data titik absensi dari API /attendance/locations ──

  Future<void> _loadLocations() async {
    if (mounted) {
      setState(() {
        _loadingLocations = true;
        _locationsError = null;
      });
    }
    try {
      final res = await attendanceService.getAttendanceLocations();
      if (!mounted) return;
      if (res.success && res.data is Map<String, dynamic>) {
        final data = res.data as Map<String, dynamic>;
        final items = data['items'];
        final access = await branchService.load();
        if (!mounted) return;
        setState(() {
          _placeNote = access.attendanceNote(
            data['branch_id']?.toString(),
            locked: data['locked_by_attendance'] == true,
          );
          _locations = (items is List ? items : [])
              .whereType<Map>()
              .map((e) => AbsenLocation.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          _loadingLocations = false;
        });
      } else {
        setState(() {
          _locationsError = res.message;
          _loadingLocations = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _locationsError = 'Gagal memuat titik absensi';
          _loadingLocations = false;
        });
      }
    }
  }

  void _selectLocation(AbsenLocation loc) {
    setState(() => _selectedLocation = loc);
  }

  /// Lanjut ke halaman selfie absen: kembalikan posisi GPS user ASLI saat
  /// check-in (bukan koordinat titik gudang) + info fake GPS bila ada.
  void _continueToSelfie() {
    final loc = _selectedLocation;
    final pos = _userPosition;
    if (loc == null || pos == null) return;
    Navigator.pop(
      context,
      CheckinLocationResult(
        name: loc.name,
        userLat: pos.latitude,
        userLng: pos.longitude,
        accuracyMeters: pos.accuracy,
        isFakeGps: pos.isMocked,
        branchId: loc.branchId,
        realLat: pos.isMocked == true ? null : pos.latitude,
        realLng: pos.isMocked == true ? null : pos.longitude,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: _initialZoom,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.envieo.ess',
                tileProvider: _CachedTileProvider(),
              ),
              // Lingkaran akurasi GPS aktual
              if (_userPosition != null)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: LatLng(_userPosition!.latitude, _userPosition!.longitude),
                      radius: _userPosition!.accuracy,
                      useRadiusInMeter: true,
                      color: Colors.black12,
                      borderColor: Colors.white38,
                      borderStrokeWidth: 1.5,
                    ),
                  ],
                ),
              // Lingkaran radius absensi di sekitar tiap titik
              CircleLayer(
                circles: [
                  for (final loc in _locations)
                    CircleMarker(
                      point: LatLng(loc.lat, loc.lng),
                      radius: loc.radius,
                      useRadiusInMeter: true,
                      color: const Color(0xFF2563EB).withValues(alpha: 0.10),
                      borderColor: const Color(0xFF2563EB).withValues(alpha: 0.55),
                      borderStrokeWidth: 2,
                    ),
                ],
              ),
              // Marker titik absensi (gudang/workshop)
              MarkerLayer(
                markers: [
                  for (final loc in _locations)
                    Marker(
                      point: LatLng(loc.lat, loc.lng),
                      width: 150,
                      height: 58,
                      alignment: Alignment.topCenter,
                      child: _LocationMarkerLabel(
                        name: loc.name,
                        type: loc.type,
                        inRadius: _userPosition != null &&
                            _distance.distance(
                                  LatLng(_userPosition!.latitude, _userPosition!.longitude),
                                  LatLng(loc.lat, loc.lng),
                                ) <=
                                loc.radius,
                      ),
                    ),
                ],
              ),
              // Posisi kita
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
                child: ExpandableAttributionLayer(
                  customButtonTooltipTextBuilder: (isExpanded) =>
                      isExpanded ? 'Sembunyikan atribusi' : 'Tampilkan atribusi',
                  expandedBuilder: (_) => const Text('© OpenStreetMap contributors'),
                ),
              ),
            ],
          ),

          // Panel atas: kotak koordinat + akurasi + badge fake GPS
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: _locationInfoCard(),
            ),
          ),

          // Panel bawah: daftar titik dalam radius
          Align(
            alignment: Alignment.bottomCenter,
            child: _bottomPanel(),
          ),

          // Overlay loading / error lokasi
          if ((_isLocating && _userPosition == null) || _locationError != null)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  color: Colors.black.withValues(alpha: _isLocating ? 0.15 : 0.5),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(32),
                  child: _isLocating && _userPosition == null
                      ? const CircularProgressIndicator(color: AppColors.primary)
                      : _locationErrorPanel(),
                ),
              ),
            ),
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
          onPressed: _initLocation,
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

  /// Kotak info lokasi: koordinat + akurasi + badge Fake GPS + kualitas sinyal.
  Widget _locationInfoCard() {
    final pos = _userPosition;
    final quality = _signalQuality(pos?.accuracy);

    return Container(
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
              color: _signalColor(quality).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _isLocating && pos == null ? 'Mencari...' : '±${(pos?.accuracy ?? 0).toStringAsFixed(0)} m',
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w800,
                color: _signalColor(quality),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ──────────────────────────────────────────────
  // BOTTOM PANEL — daftar titik dalam radius
  // ──────────────────────────────────────────────

  Widget _bottomPanel() {
    final inRadius = _inRadius;

    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.42),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(color: Colors.black26, blurRadius: 12, offset: Offset(0, -3)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Workshop / Tempat Absen',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (_loadingLocations)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                        )
                      else
                        GestureDetector(
                          onTap: _loadLocations,
                          child: const Icon(Icons.refresh_rounded, size: 18, color: AppColors.textSecondary),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    inRadius.isNotEmpty
                        ? '${inRadius.length} titik dalam radius — pilih satu'
                        : 'Posisi Anda di luar radius titik absen',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: inRadius.isNotEmpty ? AppColors.success : AppColors.textSecondary,
                    ),
                  ),
                  if (_placeNote != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      _placeNote!,
                      style: const TextStyle(fontSize: 11, height: 1.3, color: AppColors.accent, fontWeight: FontWeight.w600),
                    ),
                  ],
                  if (_locationsError != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '$_locationsError • ketuk ↻ untuk coba lagi',
                      style: const TextStyle(fontSize: 10, color: AppColors.error),
                    ),
                  ],
                ],
              ),
            ),
            Flexible(
              child: inRadius.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                      child: Text(
                        _loadingLocations
                            ? 'Memuat titik absensi...'
                            : _locationsError != null
                                ? 'Gagal memuat titik absensi — coba lagi.'
                                : _locations.isEmpty
                                ? 'Belum ada titik absen untuk wilayah ini. Hubungi admin HR.'
                                : 'Dekati salah satu titik absensi (marker biru) hingga masuk ke lingkaran radius, lalu pilih di sini.',
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      itemCount: inRadius.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final entry = inRadius[index];
                        return _locationTile(
                          entry.key,
                          entry.value,
                          index == 0,
                        );
                      },
                    ),
            ),
            // Footer: [back chevron] [Lanjutkan] [posisi saya]
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  // Tombol back chevron — samping kiri tombol Lanjutkan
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
                      onPressed: _selectedLocation == null ? null : _continueToSelfie,
                      icon: const Icon(Icons.photo_camera_rounded, size: 18),
                      label: const Text('Lanjutkan'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: AppColors.border,
                        disabledForegroundColor: AppColors.textSecondary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Tombol arahkan ke titik kita (recenter GPS) — kanan tombol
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
            ),
          ],
        ),
      ),
    );
  }

  /// Kartu titik absen di daftar bawah. Highlight biru = terpilih
  /// (default highlight di titik terdekat sebelum ada pilihan).
  Widget _locationTile(AbsenLocation loc, double distanceMeters, bool isNearest) {
    final isSelected = _selectedLocation?.id == loc.id;
    final accent = isNearest ? const Color(0xFF2563EB) : AppColors.textSecondary;
    final highlighted = isSelected || isNearest;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _selectLocation(loc),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFF0F7FF) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF2563EB)
                  : (isNearest ? const Color(0xFF93C5FD) : AppColors.border),
              width: highlighted ? 1.5 : 0.8,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  loc.type.toLowerCase().contains('workshop')
                      ? Icons.engineering_rounded
                      : Icons.warehouse_rounded,
                  size: 18,
                  color: accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loc.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if ((loc.address ?? '').trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          loc.address!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${distanceMeters.toStringAsFixed(0)} m',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: isSelected ? const Color(0xFF2563EB) : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                isSelected ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
                size: 20,
                color: isSelected ? const Color(0xFF16A34A) : AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }



  String _signalQuality(double? accuracy) {
    if (accuracy == null) return 'Mencari';
    if (accuracy <= 10) return 'Baik';
    if (accuracy <= 25) return 'Cukup';
    return 'Lemah';
  }

  Color _signalColor(String quality) {
    switch (quality) {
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

// ── Widget kecil ─────────────────────────────────────────────────────

/// Marker titik absensi: label nama + pin. Biru = dalam radius.
class _LocationMarkerLabel extends StatelessWidget {
  final String name;
  final String type;
  final bool inRadius;

  const _LocationMarkerLabel({
    required this.name,
    required this.type,
    required this.inRadius,
  });

  @override
  Widget build(BuildContext context) {
    final accent = inRadius ? const Color(0xFF2563EB) : AppColors.textSecondary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: inRadius ? const Color(0xFF2563EB) : AppColors.border, width: 1),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 4, offset: const Offset(0, 1)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                type.toLowerCase().contains('workshop') ? Icons.engineering_rounded : Icons.warehouse_rounded,
                size: 11,
                color: accent,
              ),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: inRadius ? AppColors.textPrimary : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        Icon(
          inRadius ? Icons.location_on_rounded : Icons.location_on_outlined,
          size: 28,
          color: accent,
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
