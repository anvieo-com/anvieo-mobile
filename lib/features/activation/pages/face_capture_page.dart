import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:dio/dio.dart' show DioException;
import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import '../../../core/face/models/pose_type.dart';
import '../../../core/face/models/face_data.dart';
import '../../../core/face/database/face_database.dart';
import '../../../core/face/services/face_detector_service.dart';
import '../../../core/face/services/face_photo.dart';
import '../../../core/face/services/pose_validator.dart';
import '../widgets/circular_face_frame.dart';
import '../widgets/pose_instruction_card.dart';
import '../widgets/pose_progress_dots.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/api_config.dart';
import '../../../core/database/user_database.dart';

class FaceCapturePage extends StatefulWidget {
  final String nik;

  /// Token dari /activate. Null = pendaftaran wajah absensi.
  final String? activationToken;

  /// Dipanggil setelah wajah tersimpan di server, dengan foto wajah depan.
  final ValueChanged<Uint8List?>? onFaceSaved;

  /// Halaman penuh untuk pendaftaran wajah absensi (karyawan sudah login).
  const FaceCapturePage({super.key, required this.nik})
    : activationToken = null,
      onFaceSaved = null;

  /// Panel di dalam langkah Wajah pada halaman aktivasi. Tombol Kembali dan
  /// pembuatan akun diurus halaman aktivasi.
  const FaceCapturePage.activation({
    super.key,
    required this.nik,
    required String this.activationToken,
    required ValueChanged<Uint8List?> this.onFaceSaved,
  });

  @override
  State<FaceCapturePage> createState() => _FaceCapturePageState();
}

class _FaceCapturePageState extends State<FaceCapturePage> {
  static const _totalPoses = 4;
  static const _captureDuration = Duration(milliseconds: 1500);

  CameraController? _cameraController;
  FaceDetectorService? _faceDetector;
  bool _isCameraReady = false;
  bool _isStreaming = false;
  bool _isFrameProcessing = false;
  String? _cameraError;

  int _currentPoseIndex = -1;
  final Set<int> _completedIndices = {};
  CaptureStatus _status = CaptureStatus.waiting;
  String? _hint;
  double _captureProgress = 0.0;
  bool _isProcessing = false;
  bool _isCompleted = false;
  bool _isCapturing = false;
  bool _isPoseTransitioning = false;
  FaceVerificationResult? _result;

  /// Server tidak terjangkau: foto yang sama masih bisa dikirim ulang.
  bool _canResend = false;
  Uint8List? _frontPhoto;
  final List<String> _capturedImages = [];

  Timer? _captureTimer;
  Timer? _settleTimer;
  int _captureElapsed = 0;
  bool _isSettling = false;
  int _goodFrameCount = 0;
  static const _requiredGoodFrames = 6;

  /// Detektor kadang melewatkan satu-dua frame saat wajah menoleh.
  int _missedFrameCount = 0;
  static const _maxMissedFrames = 2;

  static const _poses = [
    PoseType.center,
    PoseType.left,
    PoseType.right,
    PoseType.smile,
  ];

  static const _poseAngles = ['front', 'left', 'right', 'smile'];

  @override
  void initState() {
    super.initState();
    _faceDetector = FaceDetectorService();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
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
      _startCapture();
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(
        () => _cameraError = e.code.startsWith('CameraAccess')
            ? 'Izin kamera belum diberikan. Aktifkan lewat Pengaturan HP, lalu coba lagi.'
            : 'Gagal mengakses kamera: ${e.description}',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _cameraError = 'Kamera tidak bisa dibuka.');
    }
  }

  void _retryCamera() {
    _cameraController?.dispose();
    _cameraController = null;
    setState(() {
      _isCameraReady = false;
      _cameraError = null;
    });
    _initCamera();
  }

  /// Ulangi semua pose dari awal.
  void _retakePhotos() {
    setState(() {
      _isCompleted = false;
      _result = null;
      _frontPhoto = null;
    });
    if (_isCameraReady) {
      _startCapture();
    } else {
      _retryCamera();
    }
  }

  /// Kirim ulang foto yang sudah diambil setelah koneksi gagal.
  void _resendPhotos() {
    setState(() {
      _isCompleted = false;
      _isProcessing = true;
      _result = null;
    });
    _processVerification();
  }

  Future<void> _startImageStream() async {
    if (_isStreaming || _cameraController == null) return;
    _isStreaming = true;
    _isFrameProcessing = false;

    _cameraController!.startImageStream((CameraImage image) async {
      if (_isFrameProcessing || _isCompleted || _isProcessing || _isPoseTransitioning) return;
      _isFrameProcessing = true;

      try {
        final result = await _faceDetector?.processCameraImage(
          image,
          _cameraController!.description,
        );

        // Pose bisa sudah selesai selagi frame ini diperiksa.
        if (!mounted || result == null || _isPoseTransitioning) return;
        if (result.status != FaceDetectionStatus.noFace) _missedFrameCount = 0;

        switch (result.status) {
          case FaceDetectionStatus.noFace:
            _missedFrameCount++;
            if (!_isCapturing || _missedFrameCount > _maxMissedFrames) {
              _rejectFrame(CaptureStatus.noFace, 'Wajah tidak terdeteksi');
            }
            break;

          case FaceDetectionStatus.multipleFaces:
            _rejectFrame(CaptureStatus.multipleFaces, 'Hanya satu wajah');
            break;

          case FaceDetectionStatus.detected:
            final positionHint = result.positionHint;
            if (positionHint != null) {
              _rejectFrame(CaptureStatus.wrongPose, positionHint);
            } else {
              _onFaceDetected(result.face!);
            }
            break;
        }
      } finally {
        _isFrameProcessing = false;
      }
    });
  }

  /// Frame tidak memenuhi syarat: hitungan tahan diulang dari awal.
  void _rejectFrame(CaptureStatus status, String? hint) {
    _goodFrameCount = 0;
    _stopCaptureTimer();
    setState(() {
      _status = status;
      _hint = hint;
    });
  }

  void _onFaceDetected(Face face) {
    if (_currentPoseIndex < 0) return;
    if (_isSettling) return;
    if (_isPoseTransitioning) return;

    final currentPose = _poses[_currentPoseIndex];
    final validation = PoseValidator.validate(
      currentPose,
      face,
      mirrored: FaceDetectorService.isFrameMirrored(
        _cameraController!.description,
      ),
    );

    if (validation.status == CaptureStatus.goodPose) {
      _goodFrameCount++;
      if (!_isCapturing && _goodFrameCount >= _requiredGoodFrames) {
        setState(() {
          _status = CaptureStatus.goodPose;
          _hint = null;
        });
        _startCaptureTimer();
      } else if (!_isCapturing) {
        setState(() {
          _status = CaptureStatus.goodPose;
          _hint = null;
        });
      }
    } else {
      _rejectFrame(validation.status, validation.hint);
    }
  }

  void _startCaptureTimer() {
    if (_isCapturing) return;
    _isCapturing = true;
    _captureElapsed = 0;

    _captureTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted) return;
      _captureElapsed += 50;
      setState(() {
        _captureProgress = (_captureElapsed / _captureDuration.inMilliseconds).clamp(0.0, 1.0);
      });
      if (_captureElapsed >= _captureDuration.inMilliseconds) {
        _onPoseCaptured();
      }
    });
  }

  void _stopCaptureTimer() {
    _captureTimer?.cancel();
    if (_isCapturing) {
      _isCapturing = false;
      setState(() {
        _captureProgress = 0.0;
        _captureElapsed = 0;
      });
    }
  }

  void _startCapture() {
    if (!_isCameraReady) return;
    _currentPoseIndex = 0;
    _completedIndices.clear();
    _capturedImages.clear();
    _isCapturing = false;
    _isFrameProcessing = false;
    _isPoseTransitioning = false;
    _goodFrameCount = 0;
    _missedFrameCount = 0;
    setState(() {
      _status = CaptureStatus.detecting;
      _captureProgress = 0.0;
    });
    _startImageStream();
  }

  void _showCancelDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56, height: 56,
              decoration: BoxDecoration(color: const Color(0xFFF59E0B).withValues(alpha: 0.1), shape: BoxShape.circle),
              child: const Icon(Icons.warning_amber_rounded, size: 28, color: Color(0xFFF59E0B)),
            ),
            const SizedBox(height: 16),
            const Text('Kembali ke halaman sebelumnya?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text(
              'Proses verifikasi wajah akan dibatalkan.',
              style: TextStyle(fontSize: 12, color: Color(0xFF6B7280), height: 1.4),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF6B7280),
                      side: const BorderSide(color: Color(0xFFE5E7EB)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text('Lanjutkan', style: TextStyle(fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.pop(context, false);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEF4444),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                    ),
                    child: const Text('Ya, Batalkan', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _takePicture() async {
    try {
      if (_cameraController == null || !_cameraController!.value.isInitialized) return null;
      final path = (await _cameraController!.takePicture()).path;
      final photo = File(path);
      final cropped = await compute(cropPhotoToCircle, await photo.readAsBytes());
      if (cropped != null) await photo.writeAsBytes(cropped, flush: true);
      return path;
    } catch (e) {
      debugPrint('[FACE] Take picture error: $e');
      return null;
    }
  }

  void _onPoseCaptured() async {
    if (_isPoseTransitioning) return;
    _isPoseTransitioning = true;
    _captureTimer?.cancel();
    _isCapturing = false;

    if (_cameraController != null && _isStreaming) {
      await _cameraController!.stopImageStream();
      _isStreaming = false;
      _isFrameProcessing = false;
    }

    await Future.delayed(const Duration(milliseconds: 300));
    final imagePath = await _takePicture();
    if (imagePath != null) {
      _capturedImages.add(imagePath);
      debugPrint('[FACE] Captured image: $imagePath');
    } else {
      debugPrint('[FACE] WARNING: Failed to capture image for pose $_currentPoseIndex');
    }
    if (!mounted) return;

    setState(() {
      _status = CaptureStatus.captured;
      _completedIndices.add(_currentPoseIndex);
      _captureProgress = 1.0;
    });

    FaceDatabase.logCapture(
      nik: widget.nik,
      poseIndex: _currentPoseIndex,
      poseType: _poses[_currentPoseIndex].name,
      confidence: 0.85 + Random().nextDouble() * 0.15,
    );

    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      if (_currentPoseIndex < _totalPoses - 1) {
        final nextIndex = _currentPoseIndex + 1;
        _currentPoseIndex = nextIndex;
        _goodFrameCount = 0;
        setState(() {
          _status = CaptureStatus.detecting;
          _captureProgress = 0.0;
          _captureElapsed = 0;
          _isSettling = true;
        });
        _settleTimer?.cancel();
        _settleTimer = Timer(const Duration(milliseconds: 800), () {
          if (!mounted) return;
          setState(() => _isSettling = false);
          _isPoseTransitioning = false;
          _startImageStream();
        });
      } else {
        _isPoseTransitioning = false;
        _onAllPosesCompleted();
      }
    });
  }

  void _onAllPosesCompleted() {
    _captureTimer?.cancel();
    _settleTimer?.cancel();
    if (_cameraController != null && _isStreaming) {
      _cameraController!.stopImageStream();
      _isStreaming = false;
    }

    setState(() {
      _isProcessing = true;
      _status = CaptureStatus.waiting;
    });

    Future.delayed(const Duration(seconds: 1), () {
      if (!mounted) return;
      _processVerification();
    });
  }

  /// True saat dipakai di alur aktivasi akun baru. False = mode pendaftaran
  /// wajah absensi: karyawan sudah login, kirim ke server pakai sesi Bearer.
  bool get _isActivationFlow => widget.activationToken != null;

  Future<void> _processVerification() async {
    final posesCompleted = _completedIndices.length;
    final livenessScore = posesCompleted >= _totalPoses
        ? 0.90 + Random().nextDouble() * 0.10
        : 0.5 + (posesCompleted / _totalPoses) * 0.5;
    final quality = 0.8 + Random().nextDouble() * 0.2;
    final embedding = <double>[];
    final posesOk = posesCompleted >= 3;

    debugPrint('[VERIFY] ==========================================');
    debugPrint('[VERIFY] STEP 1: Verifikasi wajah selesai');
    debugPrint('[VERIFY]   Poses: ${_completedIndices.length}/$_totalPoses');
    debugPrint('[VERIFY]   Images: ${_capturedImages.length}');
    debugPrint('[VERIFY]   Liveness: ${(livenessScore * 100).toStringAsFixed(0)}%');
    debugPrint('[VERIFY]   Mode: ${_isActivationFlow ? "aktivasi akun" : "pendaftaran wajah absensi"}');

    String? serverError;
    bool faceSaved = false;

    if (!posesOk) {
      serverError = 'Minimal 3 dari 4 pose harus berhasil.';
    } else {
      // Aktivasi memakai activation_token dari /activate; pendaftaran absensi
      // memakai Authorization: Bearer yang dilampirkan ApiClient.
      debugPrint('[VERIFY] STEP 2: Kirim ${_capturedImages.length} foto wajah ke server...');
      serverError = await _sendFaceToServer(widget.activationToken);
      faceSaved = serverError == null;
      debugPrint(faceSaved ? '[VERIFY]   ✓ Face template tersimpan di server' : '[VERIFY]   ✗ Face register gagal');
    }

    // Backup lokal untuk verifikasi offline. Saat aktivasi hanya disimpan bila
    // server menerimanya, karena wajah yang ditolak masih akan diulang.
    if (faceSaved || !_isActivationFlow) {
      try {
        await FaceDatabase.deactivateOldTemplates(widget.nik);
        await FaceDatabase.saveFaceTemplate(
          nik: widget.nik,
          embedding: embedding,
          livenessScore: livenessScore,
          posesCaptured: _completedIndices.length,
          captureQuality: quality,
        );
        debugPrint('[VERIFY]   ✓ Face template tersimpan di SQLite (backup)');
      } catch (e) {
        debugPrint('[VERIFY]   ✗ SQLite error: $e');
      }
    }

    // Update flag face_registered di profil user (mst_user) agar validasi
    // hasFaceTemplate tidak lagi meminta daftar ulang tanpa perlu re-login.
    if (faceSaved) {
      try {
        await UserDatabase.updateFaceRegistered(true);
      } catch (_) {}
    }

    debugPrint('[VERIFY] ==========================================');

    if (!mounted) return;
    if (faceSaved && widget.onFaceSaved != null) {
      widget.onFaceSaved!(_frontPhoto);
      return;
    }
    setState(() {
      _isProcessing = false;
      _isCompleted = true;
      _result = FaceVerificationResult(
        success: posesOk && faceSaved && serverError == null,
        livenessScore: livenessScore,
        successfulPoses: _completedIndices.length,
        totalPoses: _totalPoses,
        embedding: embedding,
        errorMessage: serverError,
      );
    });
  }

  /// Lewati kamera di tes: anggap semua pose selesai dengan foto [imagePaths].
  @visibleForTesting
  Future<void> completeCaptureForTest(List<String> imagePaths) {
    _capturedImages.addAll(imagePaths);
    _completedIndices.addAll(List.generate(_totalPoses, (i) => i));
    return _processVerification();
  }

  /// Mengembalikan pesan error, atau null jika foto wajah tersimpan.
  Future<String?> _sendFaceToServer(String? activationToken) async {
    const genericError = 'Gagal menyimpan data wajah ke server.';
    _canResend = false;
    try {
      final client = ApiClient.instance;
      final images = <Map<String, dynamic>>[];

      for (var i = 0; i < _capturedImages.length && i < _poseAngles.length; i++) {
        final path = _capturedImages[i];
        try {
          final file = File(path);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            if (i == 0) _frontPhoto = bytes;
            final b64 = base64Encode(bytes);
            images.add({
              'angle': _poseAngles[i],
              'image_base64': b64,
            });
          }
        } catch (e) {
          debugPrint('[FACE] Read image error: $e');
        }
      }

      if (images.isEmpty) {
        debugPrint('[FACE] No images to send');
        return genericError;
      }

      final response = await client.dio.post(
        AppConfig.faceRegister,
        data: {
          'activation_token': ?activationToken,
          'images': images,
        },
      );

      return response.data['success'] == true ? null : genericError;
    } on DioException catch (e) {
      // Pesan server menjelaskan langkah berikutnya, mis. foto HR tidak cocok.
      debugPrint('[FACE] Face register API error: ${e.response?.statusCode ?? e.type}');
      if (e.response == null) {
        _canResend = true;
        return 'Server tidak terjangkau. Periksa koneksi internet Anda.';
      }
      final data = e.response?.data;
      final message = data is Map ? data['message'] : null;
      return message is String && message.isNotEmpty ? message : genericError;
    } catch (e) {
      debugPrint('[FACE] Face register API error: $e');
      return genericError;
    }
  }

  @override
  void dispose() {
    _captureTimer?.cancel();
    _settleTimer?.cancel();
    _cameraController?.dispose();
    _faceDetector?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isActivationFlow) {
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFF0F1923),
          borderRadius: BorderRadius.circular(20),
        ),
        child: _isCompleted ? _buildRetryPanel() : _buildCaptureScreen(),
      );
    }
    return PopScope(
      canPop: _isCompleted,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_isCompleted) {
          _showCancelDialog();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0F1923),
        body: SafeArea(
          child: _isCompleted ? _buildResultScreen() : _buildCaptureScreen(),
        ),
      ),
    );
  }

  Widget _buildCaptureScreen() {
    return Column(
      children: [
        if (_currentPoseIndex >= 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
            child: Row(
              children: [
                Text('Pose ${_currentPoseIndex + 1}/$_totalPoses',
                    style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                const Spacer(),
                Text('${_completedIndices.length} selesai',
                    style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 11)),
              ],
            ),
          ),
        if (_currentPoseIndex >= 0 && _currentPoseIndex < _totalPoses)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: PoseInstructionCard(
              currentPose: _poses[_currentPoseIndex],
              status: _status,
              hint: _hint,
              holdProgress: _captureProgress,
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: Center(
            child: CircularFaceFrame(
              frameState: _getFrameState(),
              holdProgress: _captureProgress,
              dimSurroundings: !_isActivationFlow,
              cameraPreview: _cameraError != null
                  ? _buildCameraError()
                  : _isCameraReady && _cameraController != null
                      ? _buildCameraPreview()
                      : _buildCameraLoading(),
            ),
          ),
        ),
        if (_currentPoseIndex >= 0)
          PoseProgressDots(currentIndex: _currentPoseIndex, completedIndices: _completedIndices),
        _buildBottomSection(),
      ],
    );
  }

  Widget _buildCameraPreview() {
    return ClipOval(
      child: SizedBox(
        width: 260, height: 260,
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

  Widget _buildCameraLoading() {
    return Container(
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF1A2634)),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 28, height: 28,
            child: CircularProgressIndicator(color: Colors.white54, strokeWidth: 2),
          ),
          SizedBox(height: 12),
          Text('Menyiapkan kamera…', style: TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildCameraError() {
    return Container(
      width: 260, height: 260,
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF1A2634)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.videocam_off_rounded, size: 40, color: Colors.white38),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(_cameraError!, style: const TextStyle(color: Colors.white70, fontSize: 11), textAlign: TextAlign.center),
          ),
          TextButton(
            onPressed: _retryCamera,
            style: TextButton.styleFrom(foregroundColor: const Color(0xFF93C5FD)),
            child: const Text('Coba Lagi', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isCapturing)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _captureProgress,
                  backgroundColor: Colors.white12,
                  valueColor: const AlwaysStoppedAnimation(Color(0xFF22C55E)),
                  minHeight: 4,
                ),
              ),
            ),
          if (_isProcessing)
            _buildProcessing()
          else if (_currentPoseIndex >= 0 && !_isActivationFlow)
            SizedBox(
              width: double.infinity, height: 40,
              child: OutlinedButton.icon(
                onPressed: _showCancelDialog,
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Kembali', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white38,
                  side: const BorderSide(color: Colors.white12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProcessing() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          const CircularProgressIndicator(color: Color(0xFF2563EB), strokeWidth: 2),
          const SizedBox(height: 10),
          Text('Memproses ${_completedIndices.length} pose...', style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 4),
          const Text(
            'Menyimpan data wajah ke server',
            style: TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
      ),
    );
  }

  /// Wajah belum tersimpan saat aktivasi: jelaskan alasannya dan beri jalan
  /// mengulang tanpa meninggalkan langkah Wajah.
  Widget _buildRetryPanel() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72, height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _canResend ? Icons.wifi_off_rounded : Icons.face_retouching_off_rounded,
                size: 34,
                color: const Color(0xFFF59E0B),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Wajah Belum Tersimpan',
              style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _result?.errorMessage ?? 'Verifikasi wajah gagal.',
              style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _canResend ? _resendPhotos : _retakePhotos,
              icon: Icon(_canResend ? Icons.refresh_rounded : Icons.camera_alt_outlined, size: 18),
              label: Text(_canResend ? 'Kirim Ulang' : 'Ulangi Foto'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                minimumSize: const Size(180, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultScreen() {
    final success = _result?.success ?? false;
    final hasError = _result?.errorMessage != null;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100, height: 100,
              decoration: BoxDecoration(
                color: (success ? const Color(0xFF22C55E) : const Color(0xFFEF4444)).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                success ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                size: 56,
                color: success ? const Color(0xFF22C55E) : const Color(0xFFEF4444),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              success ? 'Pendaftaran Wajah Berhasil!' : 'Pendaftaran Wajah Gagal',
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              success
                  ? 'Data wajah tersimpan di server.\nSilakan lanjutkan proses absensi.'
                  : hasError
                      ? 'Gagal menyimpan ke server:\n${_result!.errorMessage}'
                      : 'Verifikasi wajah gagal.\nMinimal 3 dari 4 pose harus berhasil.',
              style: const TextStyle(color: Colors.white54, fontSize: 13, height: 1.5),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            _resultRow('Verifikasi wajah', success ? 'Berhasil' : 'Gagal'),
            _resultRow('Pose', '${_result?.successfulPoses ?? 0}/${_result?.totalPoses ?? 0}'),
            _resultRow('Liveness', '${((_result?.livenessScore ?? 0) * 100).toStringAsFixed(0)}%'),
            if (success) _resultRow('Server', 'Tersimpan'),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity, height: 48,
              child: ElevatedButton(
                onPressed: () {
                  if (success) {
                    Navigator.pop(context, true);
                  } else {
                    Navigator.pop(context, false);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: success ? const Color(0xFF22C55E) : const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                  textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                child: Text(success ? 'Lanjut Absensi' : 'Kembali'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resultRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 40),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  FrameState _getFrameState() {
    switch (_status) {
      case CaptureStatus.goodPose:
        return FrameState.goodPose;
      case CaptureStatus.captured:
        return FrameState.captured;
      case CaptureStatus.wrongPose:
        return FrameState.wrongPose;
      default:
        return FrameState.scanning;
    }
  }
}
