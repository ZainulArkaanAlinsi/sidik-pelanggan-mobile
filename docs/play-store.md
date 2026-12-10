# Rilis Google Play (persiapan)

Status kesiapan (dicek 10 Des 2026)
- applicationId `com.ptsidik.pelanggan` (final). versionCode dari `pubspec.yaml` (`+8`), naik tiap rilis.
- targetSdk/compileSdk dari Flutter 3.44.8: compileSdk 36, targetSdk = `flutter.targetSdkVersion` (dicek di
  manifest hasil build, lihat bawah). Syarat Play (dicek 10 Des 2026, developer.android.com/google/play/requirements/target-sdk):
  sejak 31 Agu 2026 aplikasi baru dan pembaruan WAJIB target Android 16 (API 36) atau lebih.
- Flavor Android (applicationId sama `com.ptsidik.pelanggan`): `sideload` (default via `default-flavor` di
  pubspec; APK GitHub, izin REQUEST_INSTALL_PACKAGES ada) dan `play` (overlay `android/app/src/play/AndroidManifest.xml`
  mencabut izin itu).
- Build APK sideload (tidak berubah): `flutter build apk --release` / `tool/rilis.ps1`.
- Build Play: `flutter build appbundle --release --flavor play --dart-define=BUILD_PLAY=true`
  (hasil `build/app/outputs/bundle/playRelease/app-play-release.aab`).
  `BUILD_PLAY=true` mematikan pembaruan APK dalam aplikasi (Play melarangnya).
- Izin build Play: INTERNET, ACCESS_NETWORK_STATE, POST_NOTIFICATIONS. Tanpa REQUEST_INSTALL_PACKAGES (diverifikasi di
  merged manifest + AAB). PERHATIAN: manifest gabungan juga memuat READ_MEDIA_IMAGES/VIDEO/AUDIO (dari plugin, bukan
  kode kita); Play membatasi izin media ini. TODO: cari plugin sumbernya dan cabut dengan `tools:node="remove"` di
  overlay `play` bila tidak dipakai.
- Tanda tangan: `android/key.properties` = kunci RILIS APK saat ini (jangan dipakai untuk Play). Untuk Play pakai
  Play App Signing dengan KUNCI UNGGAH terpisah. Perintah (dijalankan pemilik, bukan agen):
  `keytool -genkeypair -v -keystore upload-keystore.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
  Simpan `.jks` dan sandinya di luar repo (pengelola sandi/brankas pemilik, cadangan terpisah); isi `android/key.properties`
  (storeFile/storePassword/keyAlias/keyPassword; berkas itu di-.gitignore). Daftarkan sertifikat kunci unggah di
  Play Console saat mengaktifkan Play App Signing. Catatan: `build.gradle.kts` memakai satu `key.properties` untuk
  rilis; saat membangun AAB Play, arahkan ke kunci unggah (bukan kunci APK).

## Listing (Indonesia)
- Judul: SIDIK Pelanggan
- Singkat (80): Pantau alat, paket, dan sertifikat kalibrasi Anda dari PT SIDIK.
- Lengkap: Aplikasi untuk pelanggan PT SIDIK. Lihat daftar alat dan status kalibrasinya, lacak paket
  yang sedang dikerjakan, unduh sertifikat kalibrasi, lacak satu alat dengan kode akses tanpa login,
  dan terima notifikasi saat sertifikat terbit. Masuk dengan email atau akun Google; akun baru
  diaktifkan setelah disetujui laboratorium.

## Data Safety (sesuai isi aplikasi)
- Dikumpulkan: nama, email, nomor telepon, jabatan (akun); ID perangkat/token notifikasi; kode akses lacak.
- Tujuan: fungsi aplikasi, autentikasi, notifikasi. Tidak untuk iklan, tidak dijual.
- Dibagikan: tidak ke pihak ketiga selain penyedia infrastruktur (Google/Firebase untuk masuk Google
  dan notifikasi; Render untuk server API).
- Dienkripsi saat transit (HTTPS). Pengguna dapat menghapus akun di aplikasi (`DELETE /saya`).
- Konfirmasi ulang dengan pemilik sebelum diisi.

## Kebijakan privasi
URL wajib. Draf isi: `docs/kebijakan-privasi.md` (placeholder alamat/email/tanggal harus diisi pemilik, lalu
di-host di URL publik dan dimasukkan ke Play Console).

## Screenshot
Min. 2 (disarankan 4-8) ponsel: beranda, daftar alat, detail sertifikat, lacak paket. Ikon 512x512,
feature graphic 1024x500.

## Peringkat konten
Kuesioner IARC: tanpa kekerasan, judi, konten dewasa; aplikasi utilitas bisnis. Kategori: Bisnis.

## Langkah yang harus dilakukan pemilik
1. Buat akun Google Play Developer (biaya sekali US$25, verifikasi identitas/organisasi).
2. Buat aplikasi, isi listing, Data Safety, peringkat konten, URL privasi.
3. Unggah AAB ke jalur pengujian internal, lalu produksi (aktifkan Play App Signing, daftarkan kunci unggah).
4. Kirim untuk ditinjau (biasanya beberapa hari).
