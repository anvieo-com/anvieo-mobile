import 'dart:ui';

import 'package:anvieo_mobile/core/face/models/face_data.dart';
import 'package:anvieo_mobile/core/face/models/pose_type.dart';
import 'package:anvieo_mobile/core/face/services/face_detector_service.dart';
import 'package:anvieo_mobile/core/face/services/face_photo.dart';
import 'package:anvieo_mobile/core/face/services/pose_validator.dart';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;

Face _face({
  Offset center = const Offset(240, 320),
  double size = 300,
  double yaw = 0,
}) => Face(
  boundingBox: Rect.fromCenter(center: center, width: size, height: size),
  landmarks: const {},
  contours: const {},
  headEulerAngleY: yaw,
);

void main() {
  // Frame tegak 480x640: lingkaran berpusat di (240, 320) dengan radius 240.
  final circle = FaceCircle(const Size(480, 640));

  group('Lingkaran', () {
    test('wajah di tengah diterima', () {
      final result = circle.select([_face()]);
      expect(result.status, FaceDetectionStatus.detected);
      expect(result.positionHint, isNull);
    });

    test('wajah di luar atau terpotong tepi lingkaran ditolak', () {
      for (final center in const [
        Offset(240, 40), // atas, di luar lingkaran
        Offset(60, 90), // pojok
        Offset(390, 320), // sebagian keluar di kanan
      ]) {
        final result = circle.select([_face(center: center)]);
        expect(result.positionHint, FaceCircle.outsideHint, reason: '$center');
      }
    });

    test('terlalu jauh dan terlalu dekat diberi petunjuk', () {
      expect(
        circle.select([_face(size: 220)]).positionHint,
        FaceCircle.tooSmallHint,
      );
      expect(
        circle.select([_face(size: 520)]).positionHint,
        FaceCircle.tooLargeHint,
      );
    });

    test('orang di luar lingkaran diabaikan', () {
      final user = _face();
      final result = circle.select([
        _face(center: const Offset(50, 60), size: 90),
        user,
      ]);
      expect(result.face, same(user));
      expect(result.positionHint, isNull);
    });

    test('dua wajah di dalam lingkaran ditolak', () {
      final result = circle.select([
        _face(center: const Offset(150, 320), size: 130),
        _face(center: const Offset(330, 320), size: 130),
      ]);
      expect(result.status, FaceDetectionStatus.multipleFaces);
    });
  });

  group('Arah menoleh', () {
    const front = CameraDescription(
      name: 'depan',
      lensDirection: CameraLensDirection.front,
      sensorOrientation: 270,
    );
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    CaptureStatus check(PoseType pose, double yaw) => PoseValidator.validate(
      pose,
      _face(yaw: yaw),
      mirrored: FaceDetectorService.isFrameMirrored(front),
    ).status;

    // Sudut positif = menoleh ke sisi kanan gambar.
    test('iPhone: gambar dicerminkan, kiri pengguna = sudut negatif', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(check(PoseType.left, -30), CaptureStatus.goodPose);
      expect(check(PoseType.left, 30), CaptureStatus.wrongPose);
      expect(check(PoseType.right, 30), CaptureStatus.goodPose);
      expect(check(PoseType.right, -30), CaptureStatus.wrongPose);
    });

    test('Android: gambar apa adanya, kiri pengguna = sudut positif', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(check(PoseType.left, 30), CaptureStatus.goodPose);
      expect(check(PoseType.left, -30), CaptureStatus.wrongPose);
      expect(check(PoseType.right, -30), CaptureStatus.goodPose);
      expect(check(PoseType.right, 30), CaptureStatus.wrongPose);
    });

    test('frame Android ditegakkan dulu, frame iPhone sudah tegak', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(
        FaceDetectorService.uprightFrameSize(const Size(720, 480), front),
        const Size(480, 720),
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(
        FaceDetectorService.uprightFrameSize(const Size(480, 640), front),
        const Size(480, 640),
      );
    });
  });

  test('Foto absensi menjaga konteks tepi frame saat diperkecil', () {
    final photo = img.Image(width: 520, height: 800);
    img.fill(photo, color: img.ColorRgb8(10, 20, 230));
    img.fillRect(
      photo,
      x1: 0,
      y1: 160,
      x2: 519,
      y2: 639,
      color: img.ColorRgb8(230, 20, 10),
    );
    final encoded = prepareAttendancePhoto(img.encodePng(photo));
    final result = img.decodeJpg(encoded!)!;
    expect(result.width, 416);
    expect(result.height, 640);
    final edge = result.getPixel(200, 20);
    final center = result.getPixel(200, 320);
    expect(edge.b, greaterThan(edge.r));
    expect(center.r, greaterThan(center.b));
  });

  test('Foto dipotong sebatas lingkaran', () {
    // Biru di pita atas dan bawah, merah di persegi tengah.
    final photo = img.Image(width: 48, height: 64);
    img.fill(photo, color: img.ColorRgb8(0, 0, 255));
    img.fillRect(
      photo,
      x1: 0,
      y1: 8,
      x2: 47,
      y2: 55,
      color: img.ColorRgb8(255, 0, 0),
    );
    final cropped = img.decodeImage(cropPhotoToCircle(img.encodePng(photo))!)!;
    expect((cropped.width, cropped.height), (48, 48));
    for (final y in [1, 24, 46]) {
      final pixel = cropped.getPixel(24, y);
      expect(pixel.r, greaterThan(200));
      expect(pixel.b, lessThan(60));
    }
    expect(cropPhotoToCircle(Uint8List.fromList([1, 2, 3])), isNull);
  });
}
