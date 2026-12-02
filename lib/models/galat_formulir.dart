import '../core/api_pelanggan.dart';

/// Satu kalimat untuk 429. Server memakai kalimat berbeda per pembatas (satu di
/// antaranya tanpa `kode`), jadi yang dipakai statusnya, bukan kalimatnya.
const pesanTerlaluSering =
    'Terlalu banyak percobaan. Tunggu sebentar, lalu coba lagi.';

/// Galat penulisan yang siap digambar layar formulir: kalimat per kolom
/// ([isian], kunci = nama kolom yang dikirim) atau satu kalimat [umum] di atas
/// tombol. Tidak pernah dua-duanya.
class GalatFormulir {
  const GalatFormulir({this.isian = const {}, this.umum});

  final Map<String, String> isian;
  final String? umum;
}

/// Petakan [galat] penulisan ke tampilan formulir.
///
/// [kolom] = kolom yang digambar layar; isian server di luarnya dibuang, bukan
/// ditampilkan di kolom yang tidak ada. [kodeKeKolom] memetakan `kode` galat
/// server ke kolom yang salah (mis. `sandi_salah` ke `sandi`). Cabang memakai
/// `kode` dan status, bukan kalimat server.
GalatFormulir galatFormulir(
  GalatApi galat, {
  required Set<String> kolom,
  Map<String, String> kodeKeKolom = const {},
}) {
  if (galat.status == 429) {
    return const GalatFormulir(umum: pesanTerlaluSering);
  }
  final kolomKode = kodeKeKolom[galat.kode];
  if (kolomKode != null) {
    return GalatFormulir(isian: {kolomKode: galat.pesan});
  }
  final dikenal = {
    for (final e in galat.isian.entries)
      if (kolom.contains(e.key)) e.key: e.value,
  };
  if (dikenal.isNotEmpty) return GalatFormulir(isian: dikenal);
  return GalatFormulir(umum: galat.pesan);
}
