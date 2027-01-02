import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/api_config.dart';
import '../../../core/face/services/face_detector_service.dart';
import '../../../core/face/services/face_photo.dart';
import '../../activation/widgets/circular_face_frame.dart';

/// Halaman verifikasi wajah check-in:
/// 1. Kamera depan + deteksi wajah (ML Kit) di dalam lingkaran.
/// 2. Wajah stabil 1.2 detik → foto diambil.
/// 3. Server memeriksa foto dengan Garda dan memakai template lokal jika
///    Garda tidak tersedia.
/// 4. Sesuai → ceklis hijau "Sesuai" → otomatis kirim absen (pop → clock-in).
/// 5. Tidak sesuai → merah + tombol Coba Lagi.
class CheckinSelfiePage extends StatefulWidget {
  final String shiftName;
  final String locationName;
  final String workHours;
  final bool isCheckOut;
  final int? shiftId;

  const CheckinSelfiePage({
    super.key,
    required this.shiftName,
    required this.locationName,
    required this.workHours,
    required this.isCheckOut,
    this.shiftId,
  });

  @override
  State<CheckinSelfiePage> createState() => _CheckinSelfiePageState();
}

enum _SelfieState { detecting, verifying, verified, notVerified, error }

class _CheckinSelfiePageState extends State<CheckinSelfiePage> {
  CameraController? _cameraController;
  FaceDetectorService? _faceDetector;
  Timer? _holdTimer;

  bool _isCameraReady = false;
  String? _cameraError;
  bool _isStreaming = false;
  bool _frameProcessing = false;

  // Hold-to-verify: wajah harus stabil beberapa frame + 1.2 detik.
  int _goodFrameCount = 0;
  static const int _requiredGoodFrames = 6;
  double _holdProgress = 0;
  static const Duration _holdDuration = Duration(milliseconds: 1200);

  String? _hint;
  String? _errorMessage;
  double? _confidence;

  _SelfieState _state = _SelfieState.detecting;

  @override
  void initState() {
    super.initState();
    _faceDetector = FaceDetectorService();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      // Halaman bisa sudah ditutup: jangan nyalakan kamera yang tidak akan dimatikan.
      if (!mounted) return;
      if (cameras.isEmpty) {
        setState(() => _cameraError = 'Tidak ada kamera');
        return;
      }

      final frontCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      _cameraController = CameraController(
        frontCamera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );

      await _cameraController!.initialize();
      if (!mounted) return;
      setState(() => _isCameraReady = true);
      _startImageStream();
    } on CameraException catch (e) {
      if (mounted) setState(() => _cameraError = 'Gagal mengakses kamera: ${e.description}');
    } catch (e) {
      if (mounted) setState(() => _cameraError = 'Error: $e');
    }
  }

  void _setHint(String? value) {
    if (!mounted) return;
    if (_hint != value) setState(() => _hint = value);
  }

  Future<void> _startImageStream() async {
    if (_isStreaming || _cameraController == null) return;
    _isStreaming = true;

    _cameraController!.startImageStream((CameraImage image) async {
      if (_frameProcessing || _state != _SelfieState.detecting) return;
      _frameProcessing = true;

      try {
        final result = await _faceDetector?.processCameraImage(
          image,
          _cameraController!.description,
        );
        if (!mounted || result == null) return;

        switch (result.status) {
          case FaceDetectionStatus.noFace:
            _resetHold();
            _setHint('Wajah tidak terdeteksi');
            break;

          case FaceDetectionStatus.multipleFaces:
            _resetHold();
            _setHint('Hanya satu wajah');
            break;

          case FaceDetectionStatus.detected:
            if (result.positionHint != null) {
              _resetHold();
              _setHint(result.positionHint);
              break;
            }
            _goodFrameCount++;
            _setHint(null);

            if (_holdTimer == null && _goodFrameCount >= _requiredGoodFrames) {
              _startHold();
            }
            break;
        }
      } finally {
        _frameProcessing = false;
      }
    });
  }

  void _startHold() {
    if (_holdTimer != null) return;
    int elapsed = 0;
    _holdTimer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      if (!mounted) return;
      elapsed += 50;
      setState(() => _holdProgress = (elapsed / _holdDuration.inMilliseconds).clamp(0.0, 1.0));
      if (elapsed >= _holdDuration.inMilliseconds) {
        _holdTimer?.cancel();
        _holdTimer = null;
        _captureAndVerify();
      }
    });
  }

  void _resetHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _goodFrameCount = 0;
    if (mounted && _holdProgress != 0) setState(() => _holdProgress = 0);
  }

  Future<void> _captureAndVerify() async {
    // Guard capture ganda: hold timer bisa terpicu lagi oleh frame yang
    // masih masuk dari image stream (stopImageStream bersifat async) —
    // state diverifikasi duluan secara sinkron agar frame berikutnya
    // langsung diabaikan oleh stream handler.
    if (_state != _SelfieState.detecting) return;

    // Kunci state SEBELUM await apa pun supaya image stream tidak lagi
    // memproses frame baru (mencegah _startHold() terpicu ulang → takePicture 2x).
    if (mounted) {
      setState(() {
        _state = _SelfieState.verifying;
        _hint = null;
      });
    }

    // Hentikan image stream — takePicture tidak boleh saat streaming.
    if (_cameraController != null && _isStreaming) {
      try {
        await _cameraController!.stopImageStream();
      } catch (_) {}
      _isStreaming = false;
      _frameProcessing = false;
    }

    if (!mounted) return;

    try {
      if (_cameraController == null || !_cameraController!.value.isInitialized) {
        _showNotVerified('Gagal mengambil foto, coba lagi.');
        return;
      }
      final xFile = await _cameraController!.takePicture();
      // Kirim seluruh frame agar tepi media tetap tersedia sebagai bukti.
      final bytes = await xFile.readAsBytes();
      try {
        await File(xFile.path).delete();
      } on FileSystemException {
        // File ada di cache kamera dan kegagalan bersih-bersih tidak membatalkan selfie.
      }
      final imageBase64 = base64Encode(
        await compute(prepareAttendancePhoto, bytes) ?? bytes,
      );
      if (!mounted) return;
      final shiftId = widget.shiftId;

      // Verifikasi wajah terhadap FACE TEMPLATE terdaftar.
      final response = await ApiClient.instance.dio.post(
        AppConfig.faceVerify,
        data: {
          'image_base64': imageBase64,
          'attendance_action': widget.isCheckOut ? 'check_out' : 'check_in',
          if (shiftId != null && shiftId > 0) 'shift_id': shiftId,
        },
      );
      final body = response.data;
      final data = body is Map ? body['data'] : null;
      final verified = body is Map && body['success'] == true && data is Map && data['verified'] == true;
      _confidence = data is Map ? (data['confidence'] as num?)?.toDouble() : null;

      if (!mounted) return;
      if (verified) {
        setState(() => _state = _SelfieState.verified);
        // Ceklis hijau "Sesuai" → langsung kirim absen: foto dikembalikan ke
        // pemanggil (home) yang langsung memanggil clock-in.
        await Future.delayed(const Duration(milliseconds: 500));
        // Bila pengguna baru saja menutup halaman, pop kedua akan menutup
        // halaman di bawahnya.
        if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
          Navigator.pop(context, 'data:image/jpeg;base64,$imageBase64');
        }
      } else {
        final message = body is Map ? body['message'] : null;
        _showNotVerified(message is String && message.isNotEmpty
            ? message
            : 'Wajah tidak cocok dengan data aktivasi.');
      }
    } catch (e) {
      String msg = 'Verifikasi wajah gagal';
      if (e is DioException) {
        final data = e.response?.data;
        final details = data is Map ? data['errors'] : null;
        if (details is Map && details['reason'] == 'face_spoof') {
          final reference = details['anomaly_id'];
          final message = data['message'] as String? ??
              'Absensi ditolak. Ambil ulang selfie wajah asli dari kamera.';
          _showNotVerified(reference is String
              ? '$message\nReferensi: $reference'
              : message);
          return;
        }
        if (data is Map && data['message'] != null) {
          msg = data['message'].toString();
        } else if (e.message != null && e.message!.isNotEmpty) {
          msg = e.message!;
        }
      } else {
        msg = 'Verifikasi wajah gagal: $e';
      }
      _showError(msg);
    }
  }

  void _showNotVerified(String message) {
    if (!mounted) return;
    setState(() {
      _state = _SelfieState.notVerified;
      _errorMessage = message;
    });
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _state = _SelfieState.error;
      _errorMessage = message;
    });
  }

  Future<void> _retry() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      await _initCamera();
      return;
    }
    setState(() {
      _state = _SelfieState.detecting;
      _holdProgress = 0;
      _goodFrameCount = 0;
      _errorMessage = null;
      _hint = null;
    });
    _startImageStream();
  }

  FrameState _frameState() {
    switch (_state) {
      case _SelfieState.detecting:
        return FrameState.scanning;
      case _SelfieState.verifying:
        return FrameState.goodPose;
      case _SelfieState.verified:
        return FrameState.captured;
      case _SelfieState.notVerified:
      case _SelfieState.error:
        return FrameState.wrongPose;
    }
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _cameraController?.dispose();
    _faceDetector?.dispose();
    super.dispose();
  }

  /// Setelah wajah cocok, absen langsung dikirim sehingga tidak bisa dibatalkan.
  bool get _canClose => _state != _SelfieState.verified;

  void _close() {
    if (_canClose && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _canClose,
      child: Scaffold(
        backgroundColor: const Color(0xFF0F1923),
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: Center(
                  child: CircularFaceFrame(
                    frameState: _frameState(),
                    holdProgress: _holdProgress,
                    cameraPreview: _isCameraReady && _cameraController != null
                        ? _buildCameraPreview()
                        : _cameraError != null
                            ? _buildCameraError()
                            : null,
                  ),
                ),
              ),
              _buildBottomSection(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.shiftName,
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${widget.locationName} • ${widget.workHours}',
                  style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _canClose ? _close : null,
            tooltip: widget.isCheckOut ? 'Batal check-out' : 'Batal check-in',
            color: Colors.white,
            disabledColor: Colors.white24,
            icon: const Icon(Icons.close_rounded, size: 24),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraPreview() {
    return ClipOval(
      child: SizedBox(
        width: 260,
        height: 260,
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: _cameraController!.value.previewSize!.height,
            height: _cameraController!.value.previewSize!.width,
            child: CameraPreview(_cameraController!),
          ),
        ),
      ),
    );
  }

  Widget _buildCameraError() {
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.videocam_off_rounded, color: Colors.white54, size: 36),
          SizedBox(height: 8),
          Text('Kamera tidak tersedia', style: TextStyle(color: Colors.white70, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _buildBottomSection() {
    switch (_state) {
      case _SelfieState.detecting:
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _hint ?? 'Jaga wajah Anda tetap di dalam lingkaran',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              const Text(
                'Verifikasi wajah berjalan otomatis — wajah dicocokkan dengan template yang terdaftar',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54, fontSize: 10.5, height: 1.4),
              ),
            ],
          ),
        );

      case _SelfieState.verifying:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF60A5FA)),
              ),
              SizedBox(height: 12),
              Text(
                'Memverifikasi wajah dengan template terdaftar...',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 11.5),
              ),
            ],
          ),
        );

      case _SelfieState.verified:
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            children: [
              Container(
                width: 60,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_circle_rounded, size: 40, color: Color(0xFF22C55E)),
              ),
              const SizedBox(height: 12),
              const Text(
                'Sesuai',
                style: TextStyle(color: Color(0xFF22C55E), fontSize: 18, fontWeight: FontWeight.w800),
              ),
              Text(
                _confidence != null ? 'Wajah cocok (${_confidence!.toStringAsFixed(1)}%)' : 'Wajah cocok dengan template terdaftar',
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
              const SizedBox(height: 10),
              const Text(
                'Mengirim absensi...',
                style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11),
              ),
            ],
          ),
        );

      case _SelfieState.notVerified:
      case _SelfieState.error:
        return _buildNotVerifiedSection();
    }
  }

  Widget _buildNotVerifiedSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: const Color(0xFFEF4444).withValues(alpha: 0.15), shape: BoxShape.circle),
            child: const Icon(Icons.face_retouching_off_rounded, size: 30, color: Color(0xFFEF4444)),
          ),
          const SizedBox(height: 12),
          Text(
            _errorMessage ?? 'Wajah tidak sesuai.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Coba Lagi'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }
}
