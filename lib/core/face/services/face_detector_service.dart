import 'dart:math';
import 'dart:ui';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class FaceDetectorService {
  FaceDetector? _detector;
  bool _isBusy = false;

  FaceDetectorService() {
    _detector = FaceDetector(
      options: FaceDetectorOptions(
        enableContours: false,
        enableLandmarks: true,
        enableClassification: true,
        enableTracking: true,
        minFaceSize: 0.1,
        performanceMode: FaceDetectorMode.fast,
      ),
    );
  }

  /// Plugin kamera iOS mencerminkan frame kamera depan; di Android frame untuk
  /// analisis apa adanya (hanya pratinjaunya yang dicerminkan).
  static bool isFrameMirrored(CameraDescription camera) =>
      defaultTargetPlatform == TargetPlatform.iOS &&
      camera.lensDirection == CameraLensDirection.front;

  /// Ukuran frame setelah ditegakkan, yaitu ruang koordinat kotak wajah.
  /// Frame iOS sudah tegak; frame Android masih mengikuti posisi sensor.
  static Size uprightFrameSize(Size frame, CameraDescription camera) =>
      defaultTargetPlatform == TargetPlatform.android &&
          camera.sensorOrientation % 180 != 0
      ? frame.flipped
      : frame;

  /// Hanya wajah di dalam lingkaran pratinjau yang diterima, lihat [FaceCircle].
  Future<FaceDetectionResult?> processCameraImage(
    CameraImage image,
    CameraDescription camera,
  ) async {
    if (_isBusy || _detector == null) return null;
    _isBusy = true;

    try {
      final inputImage = _buildInputImage(image, camera);
      if (inputImage == null) {
        _isBusy = false;
        return null;
      }

      final faces = await _detector!.processImage(inputImage);
      _isBusy = false;

      final frame = Size(image.width.toDouble(), image.height.toDouble());
      return FaceCircle(uprightFrameSize(frame, camera)).select(faces);
    } catch (e) {
      _isBusy = false;
      return null;
    }
  }

  InputImage? _buildInputImage(CameraImage image, CameraDescription camera) {
    final rotation = InputImageRotationValue.fromRawValue(camera.sensorOrientation);
    if (rotation == null) return null;

    if (image.format.group == ImageFormatGroup.nv21) {
      final bytes = _concatenatePlanes(image.planes);
      return InputImage.fromBytes(
        bytes: bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: image.planes.first.bytesPerRow,
        ),
      );
    }

    if (image.format.group == ImageFormatGroup.yuv420) {
      final bytes = _concatenatePlanes(image.planes);
      return InputImage.fromBytes(
        bytes: bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.yuv420,
          bytesPerRow: image.planes.first.bytesPerRow,
        ),
      );
    }

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;

    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Uint8List _concatenatePlanes(List<Plane> planes) {
    final allBytes = <int>[];
    for (final plane in planes) {
      allBytes.addAll(plane.bytes);
    }
    return Uint8List.fromList(allBytes);
  }

  Future<void> dispose() async {
    await _detector?.close();
    _detector = null;
  }
}

/// Lingkaran pratinjau dalam koordinat frame kamera. Pratinjau mengisi lingkaran
/// dengan `BoxFit.cover`, jadi yang terlihat adalah lingkaran di tengah frame
/// dengan garis tengah selebar sisi pendeknya.
class FaceCircle {
  final Offset center;
  final double radius;

  FaceCircle(Size uprightFrame)
    : center = uprightFrame.center(Offset.zero),
      radius = uprightFrame.shortestSide / 2;

  static const outsideHint = 'Posisikan wajah di dalam lingkaran';
  static const tooSmallHint = 'Dekatkan wajah ke kamera';
  static const tooLargeHint = 'Jauhkan wajah sedikit dari kamera';

  /// Ukuran kotak wajah terkecil terhadap garis tengah lingkaran. Kotaknya hanya
  /// dahi sampai dagu, jadi seluruh kepala terlihat lebih besar dari ini.
  static const _minFaceSize = 0.55;

  FaceDetectionResult select(List<Face> faces) {
    final inside = [
      for (final face in faces)
        if ((face.boundingBox.center - center).distance < radius) face,
    ];
    if (inside.isEmpty) {
      return faces.isEmpty
          ? FaceDetectionResult.noFace()
          : FaceDetectionResult.singleFace(
              faces.first,
              positionHint: outsideHint,
            );
    }
    if (inside.length > 1) return FaceDetectionResult.multipleFaces();
    final face = inside.single;
    return FaceDetectionResult.singleFace(
      face,
      positionHint: _positionHint(face.boundingBox),
    );
  }

  /// Null = seluruh wajah ada di dalam lingkaran dengan ukuran yang cukup.
  String? _positionHint(Rect box) {
    if (box.longestSide < radius * 2 * _minFaceSize) return tooSmallHint;
    if (_contains(box)) return null;
    // Wajah sebesar ini tetap keluar lingkaran walau digeser ke tengah.
    final centered = Rect.fromCenter(
      center: center,
      width: box.width,
      height: box.height,
    );
    return _contains(centered) ? outsideHint : tooLargeHint;
  }

  /// Wajah dianggap oval di dalam kotaknya: sudut kotak bukan bagian wajah.
  bool _contains(Rect box) {
    for (var i = 0; i < 16; i++) {
      final angle = i * pi / 8;
      final edge =
          box.center +
          Offset(cos(angle) * box.width / 2, sin(angle) * box.height / 2);
      if ((edge - center).distance > radius) return false;
    }
    return true;
  }
}

class FaceDetectionResult {
  final FaceDetectionStatus status;
  final Face? face;

  /// Petunjuk bila posisi wajah terhadap lingkaran belum pas; null = pas.
  final String? positionHint;

  FaceDetectionResult._(
    this.status, [
    this.face,
    this.positionHint,
  ]);

  factory FaceDetectionResult.noFace() =>
      FaceDetectionResult._(FaceDetectionStatus.noFace);

  factory FaceDetectionResult.multipleFaces() =>
      FaceDetectionResult._(FaceDetectionStatus.multipleFaces);

  factory FaceDetectionResult.singleFace(
    Face face, {
    String? positionHint,
  }) => FaceDetectionResult._(
    FaceDetectionStatus.detected,
    face,
    positionHint,
  );
}

enum FaceDetectionStatus { noFace, multipleFaces, detected }
