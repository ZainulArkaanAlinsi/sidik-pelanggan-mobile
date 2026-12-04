import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';

import '../core/api_pelanggan.dart';
import '../core/kode_lacak.dart';
import '../core/penyimpan_pratinjau.dart';
import '../models/lacak.dart';
import 'layanan_pelanggan.dart' show GalatBerkasPdf, JenisGagalPdf;

/// `POST /lacak`: status dan sertifikat SATU alat tanpa akun (keputusan
/// pemilik 4 Des 2026). Hanya membaca; POST karena kode tidak boleh ikut di
/// URL (log proxy, riwayat).
///
/// [api] HARUS objek tanpa sesi (`apiLacakProvider`): permintaan ini tidak
/// membawa token atau perusahaan aktif, juga saat pelanggan sudah masuk.
class LayananLacak {
  LayananLacak(
    this.api, {
    PenyimpanPratinjau? penyimpan,
    Future<OpenResult> Function(String path)? pembukaBerkas,
  }) : _penyimpan = penyimpan ?? PenyimpanPratinjau(),
       _bukaBerkas =
           pembukaBerkas ??
           ((path) => OpenFilex.open(path, type: 'application/pdf'));

  final ApiPelanggan api;
  final PenyimpanPratinjau _penyimpan;
  final Future<OpenResult> Function(String path) _bukaBerkas;

  /// Cari dengan kode lacak. Kode dikirim dalam bentuk normal
  /// ([KodeLacak.normalkan]); bentuknya diperiksa layar sebelum memanggil.
  Future<HasilLacak> lacakKode(String kode) async => HasilLacak.dariJson(
    await api.post('/lacak', {'kode': KodeLacak.normalkan(kode)}),
  );

  /// Cari dengan nomor seri DAN nomor order (nomor seri saja ditolak server
  /// dengan 422).
  Future<HasilLacak> lacakSeri({
    required String nomorSeri,
    required String nomorOrder,
  }) async => HasilLacak.dariJson(
    await api.post('/lacak', {
      'nomor_seri': nomorSeri.trim(),
      'nomor_order': nomorOrder.trim(),
    }),
  );

  /// Byte PDF dari tautan bertanda tangan sertifikat [s].
  Future<Uint8List> unduhPdf(SertifikatLacak s) =>
      api.unduhTautan(s.urlUnduh ?? '');

  /// Unduh lalu buka dengan penampil PDF HP: jalur yang sama dengan
  /// `LayananPelanggan.unduhDanBukaPdf` (cache aplikasi
  /// [PenyimpanPratinjau], galat [GalatBerkasPdf] per tahap). Sertifikat lacak
  /// tidak punya ID; nama berkas memakai ID negatif dari nomornya supaya tidak
  /// bertabrakan dengan sertifikat akun.
  Future<String> unduhDanBukaPdf(SertifikatLacak s) async {
    final byte = await unduhPdf(s);
    final String path;
    try {
      path = (await _penyimpan.simpan(idBerkas(s.nomor), byte)).path;
    } on Object {
      throw const GalatBerkasPdf(JenisGagalPdf.simpan);
    }
    final OpenResult hasil;
    try {
      hasil = await _bukaBerkas(path);
    } on Object {
      throw const GalatBerkasPdf(JenisGagalPdf.buka);
    }
    switch (hasil.type) {
      case ResultType.done:
        return path;
      case ResultType.noAppToOpen:
        throw const GalatBerkasPdf(JenisGagalPdf.tidakAdaPembuka);
      case ResultType.fileNotFound:
        throw const GalatBerkasPdf(JenisGagalPdf.simpan);
      case ResultType.permissionDenied:
      case ResultType.error:
        throw const GalatBerkasPdf(JenisGagalPdf.buka);
    }
  }

  /// ID berkas pratinjau untuk nomor sertifikat: negatif, stabil (FNV-1a 31
  /// bit), jadi unduhan ulang menimpa berkas yang sama.
  static int idBerkas(String nomor) {
    var h = 2166136261;
    for (final c in nomor.codeUnits) {
      h = ((h ^ c) * 16777619) & 2147483647;
    }
    return -(h + 1);
  }
}

/// Mode contoh (`--dart-define=LACAK_CONTOH=true`, tidak pernah di build
/// produksi) dan bahan tes/PNG: jawaban tetap tanpa jaringan.
///
/// - `K7M2P-Q9RT4`: alat sedang dikalibrasi, dua sertifikat;
/// - `H3N8W-X5Y2C`: alat tanpa order dan tanpa sertifikat;
/// - `ZZZZZ-ZZZZZ`: 429 terlalu sering;
/// - nomor seri `SN 2201-0457` + order `ORD-2026-0142`: sama dengan kode
///   pertama;
/// - selain itu: 404 `tidak_ditemukan`.
class LayananLacakContoh extends LayananLacak {
  LayananLacakContoh({this.jeda = const Duration(milliseconds: 400)})
    : super(ApiPelanggan());

  final Duration jeda;

  static const kodeLengkap = 'K7M2PQ9RT4';
  static const kodeKosong = 'H3N8WX5Y2C';
  static const kodeTerlaluSering = 'ZZZZZZZZZZ';

  static final hasilLengkap = HasilLacak.dariJson(const {
    'data': {
      'alat': {
        'nama': 'Jangka Sorong Digital',
        'merek': 'Mitutoyo',
        'tipe': 'CD-15CPX',
        'nomor_seri': 'SN 2201-0457',
      },
      'perusahaan': {'nama': 'PT Contoh Pelanggan'},
      'order_terakhir': {
        'nomor_order': 'ORD-2026-0142',
        'tahap': 'dikalibrasi',
        'tahap_label': 'Sedang dikalibrasi',
        'diperbarui_pada': '2026-12-03T08:15:00+07:00',
      },
      'sertifikat': [
        {
          'nomor': 'SDK/2025/11/0457',
          'tanggal_kalibrasi': '2025-11-20',
          'berlaku_sampai': '2026-11-20',
          'status': 'berlaku',
          'url_unduh': 'https://contoh.invalid/lacak/sertifikat-1.pdf',
        },
        {
          'nomor': 'SDK/2024/11/0311',
          'tanggal_kalibrasi': '2024-11-18',
          'berlaku_sampai': '2025-11-18',
          'status': 'digantikan',
          'url_unduh': 'https://contoh.invalid/lacak/sertifikat-2.pdf',
        },
      ],
    },
  });

  static final hasilKosong = HasilLacak.dariJson(const {
    'data': {
      'alat': {
        'nama': 'Termometer Digital',
        'merek': 'Fluke',
        'tipe': '51-II',
        'nomor_seri': 'FL-88213',
      },
      'perusahaan': {'nama': 'PT Contoh Pelanggan'},
      'order_terakhir': null,
      'sertifikat': <Object>[],
    },
  });

  static const _tidakDitemukan = GalatApi(
    status: 404,
    kode: 'tidak_ditemukan',
    pesan: ApiPelanggan.pesan404,
  );

  @override
  Future<HasilLacak> lacakKode(String kode) async {
    await Future<void>.delayed(jeda);
    return switch (KodeLacak.normalkan(kode)) {
      kodeLengkap => hasilLengkap,
      kodeKosong => hasilKosong,
      kodeTerlaluSering => throw const GalatApi(
        status: 429,
        pesan: 'Terlalu banyak percobaan. Tunggu sebentar, lalu coba lagi.',
      ),
      _ => throw _tidakDitemukan,
    };
  }

  @override
  Future<HasilLacak> lacakSeri({
    required String nomorSeri,
    required String nomorOrder,
  }) async {
    await Future<void>.delayed(jeda);
    if (nomorSeri.trim() == 'SN 2201-0457' &&
        nomorOrder.trim() == 'ORD-2026-0142') {
      return hasilLengkap;
    }
    throw _tidakDitemukan;
  }

  @override
  Future<Uint8List> unduhPdf(SertifikatLacak s) async => throw const GalatApi(
    status: 503,
    kode: 'mode_contoh',
    pesan: 'Mode contoh: PDF sertifikat tidak tersedia.',
  );
}
