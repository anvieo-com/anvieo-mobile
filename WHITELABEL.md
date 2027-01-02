# Edisi aplikasi (flavor) — umum & whitelabel

Satu codebase menghasilkan beberapa aplikasi:

| Edisi (flavor) | applicationId (Android) | Nama app | Login |
|---|---|---|---|
| `umum` | `com.envieo.ess` | Anvieo ESS | No. HP / email (unik lintas-tenant) |
| `kopel` | `id.co.kbmsolutions.presensi.rendyv2` | Presensi KBM | NIK (tenant terkunci oleh API key) |

Mode login & branding ditentukan `lib/core/config/flavor_config.dart`, dibaca dari
`--dart-define=APP_EDITION=<edisi>` (diisi lewat `.env.<edisi>.json`) atau, di Android,
dari `--flavor <edisi>` (`appFlavor`). Hanya **API key** yang rahasia dan diinjeksikan
saat build; sisanya dipetakan di kode sehingga binary-nya sama untuk semua edisi.

## Kunci API per edisi (JANGAN commit — repo ini publik)

Tiap edisi punya file kunci yang **di-ignore git** (pola `.env.*.json`):

- `.env.mobile.json`  → edisi umum
- `.env.kopel.json`   → edisi Kopel (Presensi KBM)

Template yang boleh di-commit: `.env.<edisi>.example.json`. Isi `.env.kopel.json`:

```json
{ "APP_EDITION": "kopel", "ANVIEO_API_KEY": "anv_...kunci khusus Kopel..." }
```

## Build

Android (APK):

```bash
# Aplikasi umum
flutter build apk --release --flavor umum  --dart-define-from-file=.env.mobile.json
# Whitelabel Kopel (Presensi KBM)
flutter build apk --release --flavor kopel --dart-define-from-file=.env.kopel.json
```

> Karena flavor sudah didefinisikan, build/`flutter run` sekarang **wajib** menyebut
> `--flavor`.

Hasil: `build/app/outputs/flutter-apk/app-<edisi>-release.apk`.

## Ikon

Ikon home screen per edisi di-generate terpisah dan hanya menimpa folder flavor-nya:

```bash
dart run flutter_launcher_icons -f flutter_launcher_icons-kopel.yaml
```

Sumber ikon Kopel: `assets/images/kopel-icon.png` → ditulis ke `android/app/src/kopel/res/`.
Logo splash/login Kopel: `assets/images/kopel-logo.png`.

## Menambah edisi whitelabel baru (mis. `foo`)

1. `android/app/build.gradle.kts` → tambah `create("foo")` dengan `applicationId` dan
   `manifestPlaceholders["appLabel"]`.
2. `lib/core/config/flavor_config.dart` → tambah case `foo` untuk `loginMode`, `appName`,
   `logoAsset`.
3. Aset `assets/images/foo-icon.png` + `foo-logo.png`, lalu buat
   `flutter_launcher_icons-foo.yaml` dan generate.
4. `.env.foo.json` berisi API key tenant `foo` (otomatis ter-ignore).

## iOS

iOS **tidak** memakai flavor/scheme Xcode terpisah (agar proyek iOS yang sudah
dikustomisasi — bundle ML Kit, linker flag `-ObjC -all_load`, SwiftPM — tidak
tersentuh). Sebagai gantinya:

- **Branding di dalam aplikasi** (login NIK, logo, `tenant_schema`) ikut lewat
  `APP_EDITION` di `.env.kopel.json`.
- **Sisi native** (bundle id, nama, ikon) di-override saat `xcodebuild`:
  - `PRODUCT_BUNDLE_IDENTIFIER=id.co.kbmsolutions.presensi.rendyv2`
  - `APP_DISPLAY_NAME="Presensi KBM"` — `CFBundleDisplayName` di `Info.plist`
    kini `$(APP_DISPLAY_NAME)`; defaultnya `Anvieo ESS` diatur di
    `ios/Flutter/{Debug,Release}.xcconfig`.
  - `ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon-kopel` — ikon terpisah di
    `ios/Runner/Assets.xcassets/AppIcon-kopel.appiconset` (AppIcon umum tetap).

Build & arsip (butuh App ID Kopel sudah terdaftar di Apple Developer):

```bash
APPLE_TEAM_ID=XXXXXXXXXX ios/build_kopel.sh
```

Script menjalankan `flutter build ios --config-only` lalu `xcodebuild archive`
dengan override di atas, dan mencetak perintah export IPA (sesuaikan
`ios/ExportOptions-kopel.plist`: isi `teamID`). Signing (App ID + provisioning
untuk bundle id baru) disiapkan di akun Apple Developer Anda.

> Catatan: karena tanpa scheme Xcode, menjalankan dari tombol Run Xcode memakai
> scheme Runner (edisi umum). Untuk uji Kopel di device, pakai script di atas
> atau `flutter run --dart-define-from-file=.env.kopel.json` lalu set bundle id
> sementara di Xcode. Bila nanti ingin ergonomi `--flavor` penuh di iOS, perlu
> menambah scheme + build config `*-kopel` di Xcode (duplikasi config Release →
> ubah bundle id, `APP_DISPLAY_NAME`, dan AppIcon name).
