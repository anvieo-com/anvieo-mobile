import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/api_config.dart';
import '../../../core/face/models/pose_type.dart';
import '../../../core/face/services/face_detector_service.dart';
import '../../activation/widgets/circular_face_frame.dart';
import '../utils/face_challenge.dart';

/// Halaman verifikasi wajah check-in:
/// 1. Server memilih gerakan acak (menoleh/senyum); ML Kit memandunya di sini.
/// 2. Tiap menoleh difoto, lalu wajah lurus 1.2 detik → selfie diambil.
/// 3. Semua foto dikirim ke /auth/face/verify: server memeriksa gerakan dan
///    keasliannya (Garda), lalu mencocokkannya dengan wajah terdaftar.
/// 4. Sesuai → ceklis hijau "Sesuai" → otomatis kirim absen (pop → clock-in).
/// 5. Tidak sesuai → merah + tombol Coba Lagi (dengan gerakan baru).
class CheckinSelfiePage extends StatefulWidget {
  final String shiftName;
  final String locationName;
  final String workHours;

  const CheckinSelfiePage({
    super.key,
    required this.shiftName,
    required this.locationName,
    required this.workHours,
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

  FaceChallenge? _challenge;
  int _stepIndex = 0;
  bool _isCapturing = false;
  final Map<PoseType, String> _turnImages = {};

  PoseType get _pose => _challenge!.steps[_stepIndex];

  // Hold-to-verify: wajah harus stabil beberapa frame + 1.2 detik.
  int _goodFrameCount = 0;
  static const int _requiredGoodFrames = 6;
  double _holdProgress = 0;
  static const Duration _selfieHold = Duration(milliseconds: 1200);
  static const Duration _gestureHold = Duration(milliseconds: 500);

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
      if (cameras.isEmpty) {
        if (mounted) setState(() => _cameraError = 'Tidak ada kamera');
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
      await _startChallenge();
    } on CameraException catch (e) {
      if (mounted) setState(() => _cameraError = 'Gagal mengakses kamera: ${e.description}');
    } catch (e) {
      if (mounted) setState(() => _cameraError = 'Error: $e');
    }
  }

  /// Minta gerakan baru, lalu mulai memindai dari langkah pertama.
  Future<void> _startChallenge() async {
    setState(() {
      _challenge = null;
      _stepIndex = 0;
      _turnImages.clear();
    });
    FaceChallenge challenge;
    try {
      final response = await ApiClient.instance.dio.post(AppConfig.faceChallenge);
      challenge = FaceChallenge.fromJson(response.data['data'] as Map);
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) {
        final data = e.response?.data;
        final message = data is Map ? data['message'] : null;
        _showError(message is String ? message : 'Gagal menghubungi server. Periksa koneksi internet Anda.');
        return;
      }
      challenge = FaceChallenge.selfieOnly;
    } catch (_) {
      _showError('Aplikasi tidak mengenali gerakan dari server. Perbarui aplikasi Anda.');
      return;
    }
    if (!mounted) return;
    setState(() => _challenge = challenge);
    _startImageStream();
  }

  void _setHint(String? value) {
    if (!mounted) return;
    if (_hint != value) setState(() => _hint = value);
  }

  bool _isFaceInsideCircle(Face face, Size imageSize) {
    final box = face.boundingBox;
    final minSize = imageSize.shortestSide * 0.08;
    return box.width > minSize && box.height > minSize;
  }

  Future<void> _startImageStream() async {
    if (_isStreaming || _cameraController == null) return;
    _isStreaming = true;

    _cameraController!.startImageStream((CameraImage image) async {
      if (_frameProcessing || _isCapturing || _state != _SelfieState.detecting) return;
      _frameProcessing = true;

      try {
        final result = await _faceDetector?.processCameraImage(
          image,
          _cameraController!.description,
        );
        if (!mounted || result == null || _isCapturing || _state != _SelfieState.detecting) return;

        switch (result.status) {
          case FaceDetectionStatus.noFace:
            _resetHold();
            _setHint('Wajah tidak terdeteksi');
            break;

          case FaceDetectionStatus.multipleFaces:
            _resetHold();
            _setHint('Hanya satu wajah di frame');
            break;

          case FaceDetectionStatus.detected:
            final face = result.face!;
            if (!_isFaceInsideCircle(face, Size(image.width.toDouble(), image.height.toDouble()))) {
              _resetHold();
              _setHint('Wajah harus berada di dalam lingkaran');
              break;
            }
            final hint = FaceChallenge.hintFor(_pose, face);
            if (hint != null) {
              _resetHold();
              _setHint(hint);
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
    final duration = _pose == PoseType.center ? _selfieHold : _gestureHold;
    _holdTimer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      if (!mounted) return;
      elapsed += 50;
      setState(() => _holdProgress = (elapsed / duration.inMilliseconds).clamp(0.0, 1.0));
      if (elapsed >= duration.inMilliseconds) {
        _holdTimer?.cancel();
        _holdTimer = null;
        if (_pose == PoseType.center) {
          _captureAndVerify();
        } else {
          _completeGesture();
        }
      }
    });
  }

  void _resetHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _goodFrameCount = 0;
    if (mounted && _holdProgress != 0) setState(() => _holdProgress = 0);
  }

  Future<void> _completeGesture() async {
    if (_isCapturing || _state != _SelfieState.detecting) return;
    final pose = _pose;
    if (FaceChallenge.isTurn(pose)) {
      _isCapturing = true;
      try {
        _turnImages[pose] = await _takePhoto();
      } catch (_) {
        _showError('Gagal mengambil foto, coba lagi.');
        return;
      } finally {
        _isCapturing = false;
      }
    }
    if (!mounted) return;
    _resetHold();
    setState(() {
      _stepIndex++;
      _hint = null;
    });
    _startImageStream();
  }

  /// Foto sebagai base64. Image stream dihentikan dulu: takePicture tidak boleh saat streaming.
  Future<String> _takePhoto() async {
    if (_isStreaming) {
      try {
        await _cameraController!.stopImageStream();
      } catch (_) {}
      _isStreaming = false;
      _frameProcessing = false;
    }
    await Future.delayed(const Duration(milliseconds: 300));
    final file = File((await _cameraController!.takePicture()).path);
    final image = base64Encode(await file.readAsBytes());
    await file.delete().catchError((_) => file);
    return image;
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

    try {
      final imageBase64 = await _takePhoto();

      // Verifikasi wajah terhadap FACE TEMPLATE terdaftar.
      final response = await ApiClient.instance.dio.post(
        AppConfig.faceVerify,
        data: {
          'image_base64': imageBase64,
          if (_challenge!.id != null) ...{
            'challenge_id': _challenge!.id,
            'challenge_images': [
              for (final MapEntry(:key, :value) in _turnImages.entries) {'angle': key.name, 'image_base64': value},
            ],
          },
        },
        options: Options(receiveTimeout: AppConfig.faceReceiveTimeout),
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
        await Future.delayed(const Duration(milliseconds: 1200));
        if (mounted) {
          Navigator.pop(context, 'data:image/jpeg;base64,$imageBase64');
        }
      } else {
        _showNotVerified('Wajah TIDAK sesuai dengan template yang terdaftar.');
      }
    } catch (e) {
      String msg = 'Verifikasi wajah gagal';
      if (e is DioException) {
        final data = e.response?.data;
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
    await _startChallenge();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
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
              if (_challenge != null) ...[
                Icon(_pose.iconData, color: const Color(0xFF60A5FA), size: 30),
                const SizedBox(height: 6),
              ],
              Text(
                _challenge == null ? 'Menyiapkan verifikasi...' : _hint ?? _pose.displayName,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                _challenge == null
                    ? 'Mohon tunggu sebentar'
                    : 'Langkah ${_stepIndex + 1} dari ${_challenge!.steps.length}. Ikuti gerakan dengan wajah langsung di depan kamera.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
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
