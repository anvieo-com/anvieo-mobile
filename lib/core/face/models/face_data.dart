enum CaptureStatus {
  waiting,
  detecting,
  wrongPose,
  goodPose,
  captured,
  noFace,
  multipleFaces,
  lowQuality,
}

class PoseValidationState {
  final CaptureStatus status;
  final String? hint;
  final Duration? duration;

  const PoseValidationState({
    required this.status,
    this.hint,
    this.duration,
  });
}

class CapturedPose {
  final int poseIndex;
  final DateTime capturedAt;
  final double confidence;

  const CapturedPose({
    required this.poseIndex,
    required this.capturedAt,
    required this.confidence,
  });
}

class FaceVerificationResult {
  final bool success;
  final double livenessScore;
  final int successfulPoses;
  final int totalPoses;
  final List<double>? embedding;
  final String? errorMessage;

  const FaceVerificationResult({
    required this.success,
    required this.livenessScore,
    required this.successfulPoses,
    required this.totalPoses,
    this.embedding,
    this.errorMessage,
  });
}
