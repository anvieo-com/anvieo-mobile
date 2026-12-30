# Salinan google_mlkit_face_detection 1.0.3 yang ditambal

Satu-satunya perubahan dari versi pub.dev: `pixelBufferToVisionImage` di
`ios/.../MLKVisionImage+FlutterPlugin.swift` mengirim gambar kamera ke ML Kit
sebagai `CMSampleBuffer`, bukan `UIImage`.

Tanpa itu, kamera iPhone dengan iOS 26 selalu menghasilkan 0 wajah
(https://github.com/flutter-ml/google_ml_kit_flutter/issues/930). Versi 0.15.1
punya masalah yang sama. Diuji di iPhone dengan
iOS 26.6.2 lewat foto contoh dan kamera sungguhan, 29 Des 2026.

Hapus folder ini dan kembali ke versi pub.dev setelah issue itu selesai dan
kamera iPhone terbukti mendeteksi wajah.
