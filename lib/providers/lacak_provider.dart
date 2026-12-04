import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_pelanggan.dart';
import '../core/konfigurasi.dart';
import '../core/penyimpan_lacak.dart';
import '../services/layanan_lacak.dart';
import 'sesi_provider.dart';

/// Mode contoh lacak alat (data tetap, tanpa jaringan). Tidak pernah berlaku
/// di build produksi.
const modeContohLacak =
    bool.fromEnvironment('LACAK_CONTOH') && !Konfigurasi.produksi;

/// Klien API TANPA sesi untuk `POST /lacak` dan tautan unduh bertanda tangan.
/// Sengaja bukan `apiProvider`: objek itu membawa token dan perusahaan aktif
/// sesudah masuk, sedangkan lacak alat harus sama persis dengan atau tanpa
/// akun. Tanpa cache: hasil lacak tidak pernah disajikan dari salinan lama.
final apiLacakProvider = Provider<ApiPelanggan>((ref) => ApiPelanggan());

final layananLacakProvider = Provider<LayananLacak>(
  (ref) => modeContohLacak
      ? LayananLacakContoh()
      : LayananLacak(
          ref.watch(apiLacakProvider),
          penyimpan: ref.watch(penyimpanPratinjauProvider),
        ),
);

final penyimpanLacakProvider = Provider<PenyimpanLacak>(
  (ref) => PenyimpanLacak(),
);

/// Daftar "Alat tersimpan" di HP ini (terbaru di depan, maks. 20).
final alatTersimpanProvider =
    AsyncNotifierProvider<AlatTersimpanController, List<AlatTersimpan>>(
      AlatTersimpanController.new,
    );

class AlatTersimpanController extends AsyncNotifier<List<AlatTersimpan>> {
  PenyimpanLacak get _penyimpan => ref.read(penyimpanLacakProvider);

  @override
  Future<List<AlatTersimpan>> build() => _penyimpan.baca();

  /// Simpan kode yang BARU SAJA berhasil dilacak.
  Future<void> simpan(String kode, String nama) async {
    state = AsyncData(await _penyimpan.simpan(kode, nama));
  }

  Future<void> hapus(String kode) async {
    state = AsyncData(await _penyimpan.hapus(kode));
  }
}
