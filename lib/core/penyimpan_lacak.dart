import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'kode_lacak.dart';

/// Satu alat yang pernah berhasil dilacak dengan kode di HP ini.
class AlatTersimpan {
  const AlatTersimpan({
    required this.kode,
    required this.nama,
    required this.disimpanPada,
  });

  /// Kode bentuk normal (10 karakter, tanpa minus).
  final String kode;
  final String nama;
  final DateTime disimpanPada;

  Map<String, Object> keJson() => {
    'kode': kode,
    'nama': nama,
    'disimpan_pada': disimpanPada.toUtc().toIso8601String(),
  };

  static AlatTersimpan? dariJson(Object? j) {
    if (j is! Map) return null;
    final kode = KodeLacak.normalkan('${j['kode'] ?? ''}');
    if (!KodeLacak.sah(kode)) return null;
    final nama = '${j['nama'] ?? ''}'.trim();
    return AlatTersimpan(
      kode: kode,
      nama: nama.isEmpty ? 'Alat' : nama,
      disimpanPada:
          DateTime.tryParse('${j['disimpan_pada'] ?? ''}') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

/// Daftar "Alat tersimpan" di penyimpanan TERENKRIPSI HP (Keystore/Keychain):
/// kode lacak membuka status dan sertifikat satu alat tanpa akun, jadi
/// diperlakukan seperti kredensial, bukan setelan biasa.
///
/// Milik HP, bukan akun: kode bisa dipakai sebelum masuk dan tidak terikat
/// perusahaan aktif. Paling banyak [maks] butir; yang terbaru di depan.
class PenyimpanLacak {
  PenyimpanLacak([FlutterSecureStorage? penyimpan])
    : _s = penyimpan ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;

  static const _kunci = 'lacak.alat_tersimpan';
  static const maks = 20;

  Future<List<AlatTersimpan>> baca() async {
    final mentah = await _s.read(key: _kunci);
    if (mentah == null || mentah.isEmpty) return const [];
    try {
      final d = jsonDecode(mentah);
      if (d is! List) return const [];
      return [for (final j in d) ?AlatTersimpan.dariJson(j)];
    } on FormatException {
      // Isi rusak tidak boleh menjatuhkan layar; daftar dianggap kosong.
      return const [];
    }
  }

  /// Simpan atau segarkan [kode] (nama terbaru, pindah ke depan). Daftar
  /// dipotong ke [maks]: yang paling lama tersimpan dibuang.
  Future<List<AlatTersimpan>> simpan(
    String kode,
    String nama, {
    DateTime? waktu,
  }) async {
    final n = KodeLacak.normalkan(kode);
    final baru = AlatTersimpan(
      kode: n,
      nama: nama.trim().isEmpty ? 'Alat' : nama.trim(),
      disimpanPada: waktu ?? DateTime.now(),
    );
    final daftar = [
      baru,
      for (final a in await baca())
        if (a.kode != n) a,
    ].take(maks).toList();
    await _tulis(daftar);
    return daftar;
  }

  Future<List<AlatTersimpan>> hapus(String kode) async {
    final n = KodeLacak.normalkan(kode);
    final daftar = [
      for (final a in await baca())
        if (a.kode != n) a,
    ];
    await _tulis(daftar);
    return daftar;
  }

  Future<void> _tulis(List<AlatTersimpan> daftar) => daftar.isEmpty
      ? _s.delete(key: _kunci)
      : _s.write(
          key: _kunci,
          value: jsonEncode([for (final a in daftar) a.keJson()]),
        );
}
