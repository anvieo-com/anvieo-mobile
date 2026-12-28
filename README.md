# Anvieo ESS

Aplikasi Flutter untuk layanan mandiri karyawan ANVIEO.

## Menjalankan aplikasi

Buat `.env.mobile.json` di root proyek dan isi `ANVIEO_API_KEY` dengan nilai `API_KEY` dari konfigurasi backend mobile. Git mengabaikan berkas ini.

```json
{
  "ANVIEO_API_KEY": ""
}
```

```sh
flutter pub get
flutter run --dart-define-from-file=.env.mobile.json
```

Gunakan flag `--dart-define-from-file=.env.mobile.json` juga saat menjalankan `flutter build`.

