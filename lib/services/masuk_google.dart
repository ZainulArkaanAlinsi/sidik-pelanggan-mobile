import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'push_pelanggan.dart';

/// Kenapa langkah Google (sebelum server Sidik) berhenti.
enum JenisGalatGoogle {
  /// Pengguna menutup pemilih akun. Bukan galat: layar diam saja.
  batal,

  /// Tidak ada sinyal saat bicara dengan Google/Firebase.
  jaringan,

  /// Build ini belum terdaftar untuk Google Sign-In (SHA-1, klien web OAuth,
  /// provider Google di Firebase). Masalah konfigurasi, bukan salah pengguna.
  konfigurasi,

  /// Sisanya.
  lain,
}

class GalatMasukGoogle implements Exception {
  const GalatMasukGoogle(this.jenis, [this.rincian]);

  final JenisGalatGoogle jenis;

  /// Untuk log pengembang saja; tidak pernah tampil ke pengguna.
  final String? rincian;

  String get pesan => switch (jenis) {
    JenisGalatGoogle.batal => '',
    JenisGalatGoogle.jaringan =>
      'Tidak bisa terhubung ke Google. Periksa koneksi internet, lalu coba lagi.',
    JenisGalatGoogle.konfigurasi =>
      'Masuk dengan Google belum bisa dipakai di aplikasi ini. Silakan masuk dengan email dan sandi.',
    JenisGalatGoogle.lain =>
      'Masuk dengan Google gagal. Coba lagi, atau masuk dengan email dan sandi.',
  };

  @override
  String toString() =>
      'GalatMasukGoogle($jenis${rincian == null ? '' : ': $rincian'})';
}

/// Pintu ke akun Google. Tugasnya HANYA menghasilkan Firebase ID token untuk
/// dikirim ke server Sidik (`POST /masuk/google`); server yang memutuskan
/// akun mana, dan sesi aplikasi tetap token Sidik. Tidak ada Firestore.
abstract class PenyediaGoogle {
  /// `false` = tombol Google tidak ditampilkan (mis. build tanpa
  /// `google-services.json`, di CI, atau di luar Android/iOS).
  bool get tersedia;

  /// Buka pemilih akun Google lalu tukar ke Firebase ID token.
  /// Melempar [GalatMasukGoogle] (termasuk [JenisGalatGoogle.batal]).
  Future<String> ambilIdToken();

  /// Buang sesi Firebase/Google di HP ini. Tidak pernah melempar.
  Future<void> keluar();
}

/// Implementasi nyata: `google_sign_in` 7 (Credential Manager di Android) →
/// `firebase_auth` → `User.getIdToken()`.
///
/// Klien web OAuth dibaca plugin dari `google-services.json` (entri
/// `oauth_client` `client_type: 3`, muncul setelah provider Google diaktifkan
/// di konsol Firebase), jadi tidak ada ID klien di kode.
class PenyediaGoogleFirebase implements PenyediaGoogle {
  PenyediaGoogleFirebase({bool Function()? firebaseHidup})
    : _firebaseHidup = firebaseHidup ?? (() => PushPelanggan.hidup);

  final bool Function() _firebaseHidup;
  Future<void>? _inisialisasi;

  @override
  bool get tersedia => PushPelanggan.didukung && _firebaseHidup();

  @override
  Future<String> ambilIdToken() async {
    if (!tersedia) {
      throw const GalatMasukGoogle(
        JenisGalatGoogle.konfigurasi,
        'firebase mati',
      );
    }
    final google = GoogleSignIn.instance;
    try {
      await (_inisialisasi ??= google.initialize());
      if (!google.supportsAuthenticate()) {
        throw const GalatMasukGoogle(
          JenisGalatGoogle.konfigurasi,
          'authenticate tidak didukung',
        );
      }
      final akun = await google.authenticate();
      final idTokenGoogle = akun.authentication.idToken;
      if (idTokenGoogle == null) {
        throw const GalatMasukGoogle(JenisGalatGoogle.lain, 'idToken kosong');
      }
      final hasil = await FirebaseAuth.instance.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idTokenGoogle),
      );
      final token = await hasil.user?.getIdToken();
      if (token == null || token.isEmpty) {
        throw const GalatMasukGoogle(
          JenisGalatGoogle.lain,
          'token firebase kosong',
        );
      }
      return token;
    } on GalatMasukGoogle {
      rethrow;
    } on GoogleSignInException catch (e) {
      // Inisialisasi gagal jangan disimpan: percobaan berikut mencoba lagi.
      if (e.code != GoogleSignInExceptionCode.canceled) _inisialisasi = null;
      throw dariGoogle(e);
    } on FirebaseAuthException catch (e) {
      throw dariFirebase(e);
    } catch (e) {
      debugPrint('Masuk Google gagal: $e');
      throw GalatMasukGoogle(JenisGalatGoogle.lain, '$e');
    }
  }

  @visibleForTesting
  static GalatMasukGoogle dariGoogle(GoogleSignInException e) =>
      GalatMasukGoogle(switch (e.code) {
        GoogleSignInExceptionCode.canceled => JenisGalatGoogle.batal,
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          JenisGalatGoogle.konfigurasi,
        _ => JenisGalatGoogle.lain,
      }, '${e.code}: ${e.description}');

  @visibleForTesting
  static GalatMasukGoogle dariFirebase(FirebaseAuthException e) =>
      GalatMasukGoogle(switch (e.code) {
        'network-request-failed' => JenisGalatGoogle.jaringan,
        'operation-not-allowed' ||
        'invalid-credential' ||
        'app-not-authorized' => JenisGalatGoogle.konfigurasi,
        _ => JenisGalatGoogle.lain,
      }, e.code);

  @override
  Future<void> keluar() async {
    if (!tersedia) return;
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    try {
      // Supaya pemilih akun muncul lagi lain kali (bisa pilih akun lain).
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }
}
