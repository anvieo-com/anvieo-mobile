import 'package:material_ui/material_ui.dart';

import 'legal_document_sheet.dart';

class PrivacyPolicySheet {
  static const title = 'Kebijakan Privasi';

  static Future<void> show(BuildContext context) {
    return LegalDocumentSheet.show(
      context,
      const LegalDocumentSheet(
        title: title,
        introduction:
            'Kebijakan ini menjelaskan data pribadi yang diproses saat Anda '
            'menggunakan Anvieo ESS untuk layanan karyawan di organisasi Anda.',
        sections: [
          (
            heading: 'Akun dan administrasi karyawan',
            body:
                'Aplikasi menggunakan identitas karyawan, nama, nomor ponsel '
                'atau email, serta data organisasi untuk aktivasi, masuk, '
                'pemulihan akun, dan pengaturan akses. Data jadwal kerja, '
                'kehadiran, pengajuan izin atau cuti beserta lampiran yang Anda '
                'kirim, dan informasi kinerja digunakan untuk menyediakan layanan '
                'karyawan dan mendukung administrasi kepegawaian.',
          ),
          (
            heading: 'Foto wajah dan verifikasi identitas',
            body:
                'Aplikasi meminta izin kamera saat Anda mendaftarkan atau '
                'memverifikasi wajah. Foto pendaftaran dikirim ke server untuk '
                'membentuk templat wajah. Swafoto saat verifikasi dikirim untuk '
                'dicocokkan dengan templat yang terdaftar. Foto dapat disertakan '
                'sebagai bukti presensi pada alur yang menggunakannya.',
          ),
          (
            heading: 'Lokasi, perangkat, dan jaringan',
            body:
                'Aplikasi menggunakan lokasi saat fitur berbasis lokasi '
                'dijalankan, misalnya untuk memeriksa titik presensi atau '
                'melengkapi pengajuan yang meminta lokasi. Saat mengirim presensi, '
                'aplikasi dapat menyertakan waktu, koordinat GPS, tingkat akurasi, '
                'identitas dan model perangkat, versi aplikasi, alamat IP, serta '
                'informasi jaringan seperti nama dan pengenal Wi-Fi jika tersedia. '
                'Data ini membantu pemeriksaan catatan presensi dan perangkat '
                'yang digunakan.',
          ),
          (
            heading: 'Penyimpanan dan akses data',
            body:
                'Sebagian data profil, sesi, dan presensi disimpan di perangkat '
                'agar aplikasi dapat digunakan. Data yang dikirim ke server dapat '
                'diakses oleh petugas organisasi sesuai kewenangannya, misalnya '
                'HR atau atasan yang memproses pengajuan. Masa simpan mengikuti '
                'ketentuan organisasi dan kewajiban hukum yang berlaku. Saat '
                'menampilkan peta, aplikasi meminta gambar peta dari OpenStreetMap. '
                'Permintaan ini memuat informasi koneksi dan area peta yang diminta.',
          ),
          (
            heading: 'Izin dan permintaan terkait data',
            body:
                'Izin kamera dan lokasi dapat diubah melalui pengaturan '
                'perangkat. Fitur yang memerlukan izin tersebut mungkin tidak '
                'dapat digunakan setelah izin dicabut. Hubungi HR atau admin '
                'organisasi Anda untuk meminta informasi, akses, koreksi, atau '
                'penghapusan data pribadi sesuai ketentuan yang berlaku, '
                'termasuk untuk mengetahui masa simpan data wajah dan kontak '
                'yang menangani permintaan privasi.',
          ),
        ],
      ),
    );
  }
}
