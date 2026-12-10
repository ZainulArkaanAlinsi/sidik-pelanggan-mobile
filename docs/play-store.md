# Rilis Google Play (persiapan)

Status kesiapan (dicek 10 Des 2026)
- applicationId `com.ptsidik.pelanggan` (final). versionCode dari `pubspec.yaml` (`+8`), naik tiap rilis.
- targetSdk/compileSdk dari Flutter 3.44.8 (compileSdk 36); cek ulang syarat targetSdk Play saat unggah.
- Tanda tangan: `android/key.properties` = kunci RILIS APK saat ini. Untuk Play pakai Play App Signing:
  buat KUNCI UNGGAH terpisah (jangan pakai kunci APK), daftarkan di Play Console.
- Build: `flutter build appbundle --release --dart-define=BUILD_PLAY=true`.
  `BUILD_PLAY=true` mematikan pembaruan APK dalam aplikasi (Play melarangnya).
- Izin: INTERNET, ACCESS_NETWORK_STATE (API), POST_NOTIFICATIONS (notifikasi),
  REQUEST_INSTALL_PACKAGES (HANYA untuk pembaruan APK). TODO sebelum unggah Play: hapus izin terakhir
  dari build Play (mis. flavor `play` dengan `tools:node="remove"`), kalau tidak Play meminta formulir deklarasi.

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
URL wajib (belum ada). Isi minimal: data yang dikumpulkan di atas, tujuan, penyedia pihak ketiga,
retensi, cara hapus akun, kontak PT SIDIK. Bisa di-host di situs unduhan.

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
