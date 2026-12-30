import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Potong foto sebatas lingkaran pratinjau: persegi di tengah selebar sisi
/// pendeknya. Server menolak foto yang memuat wajah lain, jadi orang di luar
/// lingkaran tidak boleh ikut terkirim. Null = foto tidak bisa dibaca.
Uint8List? cropPhotoToCircle(Uint8List bytes) {
  final photo = _decodeOrientedPhoto(bytes);
  if (photo == null) return null;
  final side = min(photo.width, photo.height);
  final cropped = img.copyCrop(
    photo,
    x: (photo.width - side) ~/ 2,
    y: (photo.height - side) ~/ 2,
    width: side,
    height: side,
  );
  return img.encodeJpg(cropped, quality: 92);
}

/// Jaga seluruh frame sebagai bukti bila pemeriksaan wajah menolak selfie.
Uint8List? prepareAttendancePhoto(Uint8List bytes) {
  final photo = _decodeOrientedPhoto(bytes);
  if (photo == null) return null;
  const maxSide = 640;
  final resized = max(photo.width, photo.height) <= maxSide
      ? photo
      : img.copyResize(
          photo,
          width: photo.width >= photo.height ? maxSide : null,
          height: photo.height > photo.width ? maxSide : null,
          interpolation: img.Interpolation.average,
        );
  return img.encodeJpg(resized, quality: 92);
}

img.Image? _decodeOrientedPhoto(Uint8List bytes) {
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    return null;
  }
  if (decoded == null) return null;
  return img.bakeOrientation(decoded);
}
