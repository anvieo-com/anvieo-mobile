import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import '../models/pose_type.dart';
import '../models/face_data.dart';

class PoseValidator {
  static const _centerThreshold = 10.0;
  static const _turnThreshold = 18.0;
  static const _smileThreshold = 0.70;

  static bool _blinkWasOpen = false;
  static int _blinkClosedFrames = 0;
  static const _blinkClosedFramesRequired = 3;

  /// [mirrored] = frame kamera dicerminkan, lihat
  /// `FaceDetectorService.isFrameMirrored`. Kiri dan kanan selalu dari sudut
  /// pandang pengguna, sama dengan panah di layar.
  static PoseValidationState validate(
    PoseType pose,
    Face face, {
    required bool mirrored,
  }) {
    // Sudut positif = menoleh ke sisi kanan gambar. Itu kiri pengguna di gambar
    // apa adanya, dan kanan pengguna di gambar yang dicerminkan.
    final yaw = face.headEulerAngleY ?? 0;
    final leftTurn = mirrored ? -yaw : yaw;
    switch (pose) {
      case PoseType.center:
        return _validateCenter(face);
      case PoseType.left:
        return _validateLeft(leftTurn);
      case PoseType.right:
        return _validateRight(leftTurn);
      case PoseType.blink:
        return _validateBlink(face);
      case PoseType.smile:
        return _validateSmile(face);
    }
  }

  static void resetBlinkState() {
    _blinkWasOpen = false;
    _blinkClosedFrames = 0;
  }

  static PoseValidationState _validateCenter(Face face) {
    final headY = face.headEulerAngleY ?? 0;
    final headX = face.headEulerAngleX ?? 0;

    if (headY.abs() < _centerThreshold && headX.abs() < _centerThreshold) {
      return const PoseValidationState(status: CaptureStatus.goodPose);
    }

    String hint;
    if (headY > _centerThreshold) {
      hint = 'Hadapkan wajah lurus ke kamera';
    } else if (headY < -_centerThreshold) {
      hint = 'Hadapkan wajah lurus ke kamera';
    } else if (headX > _centerThreshold) {
      hint = 'Turunkan wajah sedikit';
    } else {
      hint = 'Angkat wajah sedikit';
    }

    return PoseValidationState(status: CaptureStatus.wrongPose, hint: hint);
  }

  static PoseValidationState _validateLeft(double leftTurn) {
    if (leftTurn > _turnThreshold) {
      return const PoseValidationState(status: CaptureStatus.goodPose);
    }

    return PoseValidationState(
      status: CaptureStatus.wrongPose,
      hint: leftTurn > 5 ? 'Tengok lebih ke kiri' : 'Tengok perlahan ke kiri',
    );
  }

  static PoseValidationState _validateRight(double leftTurn) {
    if (leftTurn < -_turnThreshold) {
      return const PoseValidationState(status: CaptureStatus.goodPose);
    }

    return PoseValidationState(
      status: CaptureStatus.wrongPose,
      hint: leftTurn < -5 ? 'Tengok lebih ke kanan' : 'Tengok perlahan ke kanan',
    );
  }

  static PoseValidationState _validateBlink(Face face) {
    final leftEye = face.leftEyeOpenProbability;
    final rightEye = face.rightEyeOpenProbability;

    if (leftEye == null || rightEye == null) {
      return const PoseValidationState(
        status: CaptureStatus.wrongPose,
        hint: 'Pastikan mata terlihat jelas',
      );
    }

    final avgOpen = (leftEye + rightEye) / 2;

    if (avgOpen > 0.5) {
      _blinkWasOpen = true;
      _blinkClosedFrames = 0;
    }

    if (_blinkWasOpen && avgOpen < 0.15) {
      _blinkClosedFrames++;
    }

    if (_blinkClosedFrames >= _blinkClosedFramesRequired) {
      return const PoseValidationState(status: CaptureStatus.goodPose);
    }

    return PoseValidationState(
      status: CaptureStatus.wrongPose,
      hint: _blinkWasOpen ? 'Kedipkan mata Anda' : 'Buka mata lebar-lebar dulu',
    );
  }

  static PoseValidationState _validateSmile(Face face) {
    final smileProb = face.smilingProbability;

    if (smileProb == null) {
      return const PoseValidationState(
        status: CaptureStatus.wrongPose,
        hint: 'Tersenyumlah ke kamera',
      );
    }

    if (smileProb > _smileThreshold) {
      return const PoseValidationState(status: CaptureStatus.goodPose);
    }

    return PoseValidationState(
      status: CaptureStatus.wrongPose,
      hint: smileProb > 0.4 ? 'Senyum lebih lebar' : 'Tersenyumlah',
    );
  }
}
