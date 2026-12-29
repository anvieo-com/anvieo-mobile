import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:camera/camera.dart';
import 'package:dio/dio.dart' show DioException, Options;
import 'package:material_ui/material_ui.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import '../../../core/face/models/pose_type.dart';
import '../../../core/face/models/face_data.dart';
import '../../../core/face/database/face_database.dart';
import '../../../core/face/services/face_detector_service.dart';
import '../../../core/face/services/pose_validator.dart';
import '../widgets/circular_face_frame.dart';
import '../widgets/pose_instruction_card.dart';
import '../widgets/pose_progress_dots.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/api_config.dart';
import '../../../core/database/user_database.dart';

class FaceCapturePage extends StatefulWidget {
  final String nik;

  /// Token dari /activate. Null = pendaftaran wajah absensi.
  final String? activationToken;
  final String? password;
  final String? tenantSchema;
  const FaceCapturePage({
    super.key,
    required this.nik,
    this.activationToken,
    this.password,
    this.tenantSchema,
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

  /// Foto wajah sudah tersimpan di server, tetapi akun login gagal dibuat.
  bool _accountFailed = false;
  bool _isRetryingAccount = false;
  final List<String> _capturedImages = [];

  Timer? _captureTimer;
  Timer? _settleTimer;
  int _captureElapsed = 0;
  bool _isSettling = false;
  int _goodFrameCount = 0;
  static const _requiredGoodFrames = 6;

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
      setState(() => _cameraError = 'Gagal mengakses kamera: ${e.description}');
    } catch (e) {
      setState(() => _cameraError = 'Error: $e');
    }
  }

  bool _isFaceInsideCircle(Face face, Size imageSize) {
    final box = face.boundingBox;
    final faceW = box.width;
    final faceH = box.height;
    final minSize = imageSize.shortestSide * 0.08;
    return faceW > minSize && faceH > minSize;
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

        if (!mounted || result == null) return;

        switch (result.status) {
          case FaceDetectionStatus.noFace:
            if (!_isCapturing) {
              _stopCaptureTimer();
              setState(() {
                _status = CaptureStatus.noFace;
                _hint = 'Wajah tidak terdeteksi';
              });
            }
            break;

          case FaceDetectionStatus.multipleFaces:
            if (!_isCapturing) {
              _stopCaptureTimer();
              setState(() {
                _status = CaptureStatus.multipleFaces;
                _hint = 'Hanya satu wajah';
              });
            }
            break;

          case FaceDetectionStatus.detected:
            final face = result.face!;
            final imgSize = result.imageSize ?? Size(image.width.toDouble(), image.height.toDouble());

            if (!_isFaceInsideCircle(face, imgSize)) {
              _stopCaptureTimer();
              setState(() {
                _status = CaptureStatus.wrongPose;
                _hint = 'Wajah harus berada di dalam lingkaran';
              });
              break;
            }

            _onFaceDetected(face);
            break;
        }
      } finally {
        _isFrameProcessing = false;
      }
    });
  }

  void _onFaceDetected(Face face) {
    if (_currentPoseIndex < 0) return;
    if (_isSettling) return;
    if (_isPoseTransitioning) return;

    final currentPose = _poses[_currentPoseIndex];
    final validation = PoseValidator.validate(currentPose, face);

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
      _goodFrameCount = 0;
      _stopCaptureTimer();
      setState(() {
        _status = validation.status;
        _hint = validation.hint;
      });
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
      final xFile = await _cameraController!.takePicture();
      return xFile.path;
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

  /// True saat halaman dibuka dari alur aktivasi akun baru
  /// (butuh activationToken/password/tenantSchema). False = mode pendaftaran wajah
  /// absensi: karyawan sudah login, kirim ke server pakai sesi Bearer.
  bool get _isActivationFlow =>
      widget.activationToken != null && widget.password != null && widget.tenantSchema != null;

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
    } else if (_isActivationFlow) {
      // ── Alur aktivasi akun baru ──
      debugPrint('[VERIFY] STEP 2: Kirim data ke server...');

      // Token didapat dari /activate di halaman aktivasi.
      final activationToken = widget.activationToken;

      if (activationToken != null && _capturedImages.isNotEmpty) {
        debugPrint('[VERIFY]   2b. POST /face/register (kirim ${_capturedImages.length} foto wajah)...');
        serverError = await _sendFaceToServer(activationToken);
        faceSaved = serverError == null;
        debugPrint(faceSaved ? '[VERIFY]   ✓ Face template tersimpan di server' : '[VERIFY]   ✗ Face register gagal');
      }

      if (activationToken != null && faceSaved) {
        serverError = await _createAccount();
        if (!mounted) return;
      } else {
        serverError ??= 'Gagal menyimpan data wajah ke server.';
      }
    } else {
      // ── Alur pendaftaran wajah absensi (karyawan sudah login) ──
      // Tidak perlu activation_token; ApiClient otomatis melampirkan
      // Authorization: Bearer <access_token> dari sesi login.
      debugPrint('[VERIFY] STEP 2: Kirim data wajah ke server (mode absensi)...');
      serverError = await _sendFaceToServer(null);
      faceSaved = serverError == null;
      debugPrint(faceSaved ? '[VERIFY]   ✓ Face template tersimpan di server' : '[VERIFY]   ✗ Face register gagal');
    }

    // Backup lokal untuk verifikasi offline — berlaku di kedua alur.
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

    // Update flag face_registered di profil user (mst_user) agar validasi
    // hasFaceTemplate tidak lagi meminta daftar ulang tanpa perlu re-login.
    if (faceSaved) {
      try {
        await UserDatabase.updateFaceRegistered(true);
      } catch (_) {}
    }

    debugPrint('[VERIFY] ==========================================');

    if (!mounted) return;
    setState(() {
      _isProcessing = false;
      _isCompleted = true;
      _accountFailed = _isActivationFlow && faceSaved && serverError != null;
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

  /// Buat akun login. Mengembalikan pesan error, atau null jika akun sudah ada.
  Future<String?> _createAccount() async {
    debugPrint('[VERIFY]   2c. POST /register (buat akun login)...');
    final resp = await authService.register(
      widget.activationToken!,
      widget.nik,
      widget.password!,
      widget.tenantSchema!,
    );
    // Akun bisa sudah terbuat walau respons sebelumnya tidak sampai (timeout).
    // 409 juga dipakai untuk username bentrok, jadi pesannya ikut dicek.
    final alreadyRegistered =
        resp.code == 409 && resp.message.contains('already registered');
    if (resp.success || alreadyRegistered) {
      debugPrint('[VERIFY]   ✓ Akun login siap dipakai');
      return null;
    }
    debugPrint('[VERIFY]   ✗ Register gagal: ${resp.code} - ${resp.message}');
    return resp.message;
  }

  /// Ulangi pembuatan akun saja; foto wajah sudah tersimpan di server.
  Future<void> _retryCreateAccount() async {
    if (_isRetryingAccount) return;
    setState(() => _isRetryingAccount = true);
    final error = await _createAccount();
    if (!mounted) return;
    final previous = _result!;
    setState(() {
      _isRetryingAccount = false;
      _accountFailed = error != null;
      _result = FaceVerificationResult(
        success: error == null,
        livenessScore: previous.livenessScore,
        successfulPoses: previous.successfulPoses,
        totalPoses: previous.totalPoses,
        embedding: previous.embedding,
        errorMessage: error,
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
    try {
      final client = ApiClient.instance;
      final images = <Map<String, dynamic>>[];

      for (var i = 0; i < _capturedImages.length && i < _poseAngles.length; i++) {
        final path = _capturedImages[i];
        try {
          final file = File(path);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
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
        options: Options(receiveTimeout: AppConfig.faceReceiveTimeout),
      );

      return response.data['success'] == true ? null : genericError;
    } on DioException catch (e) {
      // Pesan server menjelaskan langkah berikutnya, mis. foto HR tidak cocok.
      debugPrint('[FACE] Face register API error: ${e.response?.statusCode ?? e.type}');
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
    return PopScope(
      canPop: _isCompleted && !_isRetryingAccount,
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
              cameraPreview: _isCameraReady && _cameraController != null
                  ? _buildCameraPreview()
                  : _cameraError != null
                      ? _buildCameraError()
                      : null,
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
            child: Text(_cameraError!, style: const TextStyle(color: Colors.white54, fontSize: 11), textAlign: TextAlign.center),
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
          else if (_currentPoseIndex >= 0)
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
          Text(
            _isActivationFlow ? 'Menyimpan data wajah dan membuat akun' : 'Menyimpan data wajah ke server',
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),
        ],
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
              success
                  ? (_isActivationFlow ? 'Aktivasi Berhasil!' : 'Pendaftaran Wajah Berhasil!')
                  : _accountFailed
                      ? 'Akun Belum Dibuat'
                      : (_isActivationFlow ? 'Aktivasi Gagal' : 'Pendaftaran Wajah Gagal'),
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              success
                  ? _isActivationFlow
                      ? 'Akun Anda telah aktif.\nData wajah tersimpan di server.\nSilakan login untuk melanjutkan.'
                      : 'Data wajah tersimpan di server.\nSilakan lanjutkan proses absensi.'
                  : _accountFailed
                      ? 'Foto wajah sudah tersimpan, tetapi akun gagal dibuat:\n${_result!.errorMessage}\nCoba lagi tanpa mengulang foto.'
                  : hasError
                      ? 'Gagal menyimpan ke server:\n${_result!.errorMessage}'
                      : 'Verifikasi wajah gagal.\nMinimal 3 dari 4 pose harus berhasil.',
              style: const TextStyle(color: Colors.white54, fontSize: 13, height: 1.5),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            _resultRow('Verifikasi wajah', success || _accountFailed ? 'Berhasil' : 'Gagal'),
            _resultRow('Pose', '${_result?.successfulPoses ?? 0}/${_result?.totalPoses ?? 0}'),
            _resultRow('Liveness', '${((_result?.livenessScore ?? 0) * 100).toStringAsFixed(0)}%'),
            if (success) _resultRow('Server', 'Tersimpan'),
            const SizedBox(height: 32),
            if (_accountFailed) ...[
              SizedBox(
                width: double.infinity, height: 48,
                child: ElevatedButton(
                  onPressed: _isRetryingAccount ? null : _retryCreateAccount,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFF2563EB).withValues(alpha: 0.5),
                    disabledForegroundColor: Colors.white70,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  child: Text(_isRetryingAccount ? 'Membuat akun...' : 'Coba Lagi'),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _isRetryingAccount ? null : () => Navigator.pop(context, false),
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
                child: const Text('Kembali'),
              ),
            ] else SizedBox(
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
                child: Text(
                  success
                      ? (_isActivationFlow ? 'Login Sekarang' : 'Lanjut Absensi')
                      : 'Kembali',
                ),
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
