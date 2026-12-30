import 'package:material_ui/material_ui.dart';

enum PoseType {
  center,
  left,
  right,
  blink,
  smile;

  IconData get iconData {
    switch (this) {
      case PoseType.center:
        return Icons.face_rounded;
      case PoseType.left:
        return Icons.arrow_back_rounded;
      case PoseType.right:
        return Icons.arrow_forward_rounded;
      case PoseType.blink:
        return Icons.visibility_off_rounded;
      case PoseType.smile:
        return Icons.emoji_emotions_rounded;
    }
  }

  String get displayName {
    switch (this) {
      case PoseType.center:
        return 'Lihat lurus ke kamera';
      case PoseType.left:
        return 'Tengok perlahan ke kiri';
      case PoseType.right:
        return 'Tengok perlahan ke kanan';
      case PoseType.blink:
        return 'Kedipkan mata Anda';
      case PoseType.smile:
        return 'Tersenyum lebar';
    }
  }

  String get shortLabel {
    switch (this) {
      case PoseType.center:
        return 'Dpn';
      case PoseType.left:
        return 'Kiri';
      case PoseType.right:
        return 'Kanan';
      case PoseType.blink:
        return 'Kedip';
      case PoseType.smile:
        return 'Senyum';
    }
  }

  String get instruction {
    switch (this) {
      case PoseType.center:
        return 'Posisikan wajah di tengah lingkaran';
      case PoseType.left:
        return 'Tengok ke kiri perlahan';
      case PoseType.right:
        return 'Tengok ke kanan perlahan';
      case PoseType.blink:
        return 'Kedipkan mata beberapa kali';
      case PoseType.smile:
        return 'Tersenyum lebar ke kamera';
    }
  }
}
