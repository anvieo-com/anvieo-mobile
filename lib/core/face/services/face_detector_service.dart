import 'dart:ui';
import 'dart:typed_data';
import 'package:camera/camera.dart';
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

      if (faces.isEmpty) return FaceDetectionResult.noFace();
      if (faces.length > 1) return FaceDetectionResult.multipleFaces();

      final face = faces.first;
      final imageSize = Size(image.width.toDouble(), image.height.toDouble());

      return FaceDetectionResult.singleFace(face, imageSize: imageSize);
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

/// Validasi apakah wajah berada di dalam lingkaran frame
class FacePositionValidator {
  /// Cek apakah bounding box wajah sepenuhnya berada di dalam lingkaran
  /// [faceBox] = bounding box wajah dari ML Kit (dalam koordinat image)
  /// [circleCenter] = pusat lingkaran frame (dalam koordinat widget)
  /// [circleRadius] = radius lingkaran frame
  /// [imageSize] = ukuran gambar dari kamera
  /// [widgetSize] = ukuran widget camera preview
  static FaceInCircleResult validateInCircle({
    required Rect faceBox,
    required Offset circleCenter,
    required double circleRadius,
    required Size imageSize,
    required Size widgetSize,
  }) {
    // Scale face box dari koordinat image ke koordinat widget
    final scaleX = widgetSize.width / imageSize.width;
    final scaleY = widgetSize.height / imageSize.height;

    final scaledFace = Rect.fromLTRB(
      faceBox.left * scaleX,
      faceBox.top * scaleY,
      faceBox.right * scaleX,
      faceBox.bottom * scaleY,
    );

    // Tambahkan margin agar wajah tidak terlalu mepet ke tepi lingkaran
    final margin = circleRadius * 0.08;
    final effectiveRadius = circleRadius - margin;

    // Cek 4 corner dari bounding box wajah
    final corners = [
      scaledFace.topLeft,
      scaledFace.topRight,
      scaledFace.bottomLeft,
      scaledFace.bottomRight,
    ];

    for (final corner in corners) {
      final distance = (corner - circleCenter).distance;
      if (distance > effectiveRadius) {
        return FaceInCircleResult(
          isInside: false,
          reason: _getOutOfCircleReason(corner, circleCenter, scaledFace),
          faceRect: scaledFace,
        );
      }
    }

    // Cek apakah wajah terlalu kecil (jauh dari kamera)
    final faceSize = scaledFace.shortestSide;
    final minFaceSize = circleRadius * 0.35;
    if (faceSize < minFaceSize) {
      return FaceInCircleResult(
        isInside: false,
        reason: 'Wajah terlalu kecil, dekatkan ke kamera',
        faceRect: scaledFace,
      );
    }

    // Cek apakah wajah terlalu besar (terlalu dekat)
    final maxFaceSize = circleRadius * 1.6;
    if (faceSize > maxFaceSize) {
      return FaceInCircleResult(
        isInside: false,
        reason: 'Wajah terlalu besar, jauhkan dari kamera',
        faceRect: scaledFace,
      );
    }

    return FaceInCircleResult(
      isInside: true,
      faceRect: scaledFace,
    );
  }

  static String _getOutOfCircleReason(Offset corner, Offset center, Rect faceRect) {
    final dx = corner.dx - center.dx;
    final dy = corner.dy - center.dy;

    if (dy.abs() > dx.abs()) {
      return dy > 0
          ? 'Wajah terlalu ke bawah, angkat sedikit'
          : 'Wajah terlalu ke atas, turunkan sedikit';
    } else {
      return dx > 0
          ? 'Wajah terlalu ke kanan, geser ke kiri'
          : 'Wajah terlalu ke kiri, geser ke kanan';
    }
  }
}

class FaceInCircleResult {
  final bool isInside;
  final String? reason;
  final Rect? faceRect;

  const FaceInCircleResult({
    required this.isInside,
    this.reason,
    this.faceRect,
  });
}

class FaceDetectionResult {
  final FaceDetectionStatus status;
  final Face? face;
  final Size? imageSize;

  FaceDetectionResult._(this.status, this.face, this.imageSize);

  factory FaceDetectionResult.noFace() =>
      FaceDetectionResult._(FaceDetectionStatus.noFace, null, null);

  factory FaceDetectionResult.multipleFaces() =>
      FaceDetectionResult._(FaceDetectionStatus.multipleFaces, null, null);

  factory FaceDetectionResult.singleFace(Face face, {Size? imageSize}) =>
      FaceDetectionResult._(FaceDetectionStatus.detected, face, imageSize);
}

enum FaceDetectionStatus { noFace, multipleFaces, detected }
