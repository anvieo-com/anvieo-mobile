import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import '../../../core/face/models/face_data.dart';
import '../../../core/face/models/pose_type.dart';
import '../../../core/face/services/pose_validator.dart';

/// Gerakan acak dari server (/auth/face/challenge) sebelum selfie absen, supaya foto kertas,
/// foto di layar, dan video rekaman tidak bisa dipakai.
class FaceChallenge {
  /// Null = server belum mendukung gerakan; hanya selfie depan yang diambil.
  final String? id;
  final List<PoseType> steps;

  const FaceChallenge._(this.id, this.steps);

  static const selfieOnly = FaceChallenge._(null, [PoseType.center]);

  factory FaceChallenge.fromJson(Map<dynamic, dynamic> json) {
    const known = {'left': PoseType.left, 'right': PoseType.right, 'smile': PoseType.smile};
    final poses = [
      for (final name in json['poses'] as List) known[name] ?? (throw FormatException('Gerakan tidak dikenal: $name')),
    ];
    // Selfie depan selalu terakhir: foto itulah yang dicocokkan dan dikirim sebagai bukti absen.
    return FaceChallenge._(json['challenge_id'] as String, [...poses, PoseType.center]);
  }

  static bool isTurn(PoseType pose) => pose == PoseType.left || pose == PoseType.right;

  static const _frontLimit = 10.0;

  /// Lebih dari ini, wajah di foto sering tidak terbaca lagi oleh server.
  static const _turnLimit = 35.0;

  /// Petunjuk bila [face] belum memenuhi [pose]; null = sudah benar.
  static String? hintFor(PoseType pose, Face face) {
    final yaw = face.headEulerAngleY ?? 0;
    if (pose == PoseType.center) {
      return yaw.abs() < _frontLimit ? null : 'Hadapkan wajah lurus ke kamera';
    }
    if (isTurn(pose) && yaw.abs() > _turnLimit) return 'Jangan terlalu menoleh';
    final result = PoseValidator.validate(pose, face);
    return result.status == CaptureStatus.goodPose ? null : result.hint ?? pose.instruction;
  }
}
