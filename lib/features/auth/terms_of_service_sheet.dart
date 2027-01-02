import 'package:material_ui/material_ui.dart';

import 'legal_document_sheet.dart';

class TermsOfServiceSheet {
  static const title = 'Ketentuan Layanan';

  static Future<void> show(BuildContext context) {
    return LegalDocumentSheet.show(
      context,
      const LegalDocumentSheet(
        title: title,
        introduction:
            'Anvieo ESS adalah aplikasi layanan mandiri karyawan. '
            'Ketentuan ini berlaku saat Anda menggunakan akun organisasi untuk '
            'mengakses fitur seperti presensi, jadwal kerja, pengajuan izin dan cuti, '
            'serta informasi kinerja.',
        sections: [
          (
            heading: 'Akun dan akses',
            body:
                'Gunakan akun dan data karyawan milik Anda sendiri. Fitur yang '
                'tersedia mengikuti peran dan pengaturan organisasi Anda. Jaga '
                'kerahasiaan kata sandi dan kode verifikasi. Keluar dari akun setelah '
                'menggunakan perangkat bersama dan segera hubungi HR atau admin '
                'organisasi jika Anda mencurigai akun digunakan orang lain.',
          ),
          (
            heading: 'Presensi dan pengajuan',
            body:
                'Catat kehadiran sesuai waktu, lokasi, dan ketentuan kerja yang '
                'berlaku di organisasi Anda. Berikan informasi dan lampiran yang '
                'akurat saat membuat pengajuan. Periksa status presensi dan '
                'pengajuan di aplikasi. Jika ada kesalahan atau gangguan teknis, '
                'hubungi HR atau atasan untuk mengikuti prosedur koreksi yang berlaku.',
          ),
          (
            heading: 'Penggunaan yang diperbolehkan',
            body:
                'Gunakan aplikasi untuk keperluan pekerjaan sesuai wewenang Anda. '
                'Dilarang menggunakan akun orang lain, memalsukan lokasi, foto, atau '
                'catatan kehadiran, serta mengakses atau membagikan data karyawan '
                'tanpa kewenangan.',
          ),
          (
            heading: 'Kamera, lokasi, dan koneksi',
            body:
                'Aktivasi dan verifikasi wajah memerlukan kamera. Presensi '
                'berbasis lokasi memerlukan izin lokasi. Beberapa fitur membutuhkan '
                'koneksi internet untuk mengirim data dan menerima konfirmasi. '
                'Jika fitur wajib tidak dapat digunakan, hubungi HR atau admin '
                'untuk mengetahui prosedur yang berlaku di organisasi Anda.',
          ),
          (
            heading: 'Bantuan dan akses akun',
            body:
                'Hubungi HR atau admin organisasi Anda untuk bantuan aktivasi, '
                'pemulihan akun, atau perubahan hak akses. Untuk informasi '
                'tentang pemrosesan data, buka Kebijakan Privasi dari halaman masuk.',
          ),
        ],
      ),
    );
  }
}
