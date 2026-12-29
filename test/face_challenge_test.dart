import 'dart:ui';

import 'package:anvieo_mobile/core/face/models/pose_type.dart';
import 'package:anvieo_mobile/features/absen/utils/face_challenge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

Face _face({double yaw = 0, double smile = 0}) => Face(
      boundingBox: const Rect.fromLTWH(0, 0, 100, 100),
      landmarks: const <FaceLandmarkType, FaceLandmark?>{},
      contours: const <FaceContourType, FaceContour?>{},
      headEulerAngleY: yaw,
      smilingProbability: smile,
    );

void main() {
  test('selfie depan selalu langkah terakhir', () {
    final challenge = FaceChallenge.fromJson({
      'challenge_id': 'abc',
      'poses': ['smile', 'left'],
    });
    expect(challenge.id, 'abc');
    expect(challenge.steps, [PoseType.smile, PoseType.left, PoseType.center]);
  });

  test('gerakan yang tidak dikenal ditolak, bukan dilewati', () {
    expect(() => FaceChallenge.fromJson({'challenge_id': 'a', 'poses': ['nod']}), throwsFormatException);
  });

  test('petunjuk mengikuti gerakan yang diminta', () {
    expect(FaceChallenge.hintFor(PoseType.left, _face(yaw: 25)), isNull);
    expect(FaceChallenge.hintFor(PoseType.right, _face(yaw: -25)), isNull);
    expect(FaceChallenge.hintFor(PoseType.right, _face(yaw: 25)), isNotNull);
    expect(FaceChallenge.hintFor(PoseType.left, _face()), isNotNull);
    expect(FaceChallenge.hintFor(PoseType.left, _face(yaw: 50)), 'Jangan terlalu menoleh');
    expect(FaceChallenge.hintFor(PoseType.smile, _face(smile: 0.9)), isNull);
    expect(FaceChallenge.hintFor(PoseType.smile, _face(smile: 0.1)), isNotNull);
    expect(FaceChallenge.hintFor(PoseType.center, _face(yaw: 5)), isNull);
    expect(FaceChallenge.hintFor(PoseType.center, _face(yaw: 20)), isNotNull);
  });
}
