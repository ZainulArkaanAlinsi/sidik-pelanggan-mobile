import '../core/format.dart';
import 'data_pelanggan.dart';

/// Bentuk jawaban `POST /lacak` (tanpa token): status dan sertifikat SATU alat
/// yang dicari dengan kode lacak atau nomor seri + nomor order.
///
/// Semua isi dihitung SERVER (tahap, label, status sertifikat). Aplikasi tidak
/// menilai masa berlaku sendiri: jam HP bisa salah.

String? _teks(Object? v) {
  final s = v == null ? null : '$v'.trim();
  return s == null || s.isEmpty ? null : s;
}

Map<String, dynamic>? _peta(Object? v) =>
    v is Map ? v.map((k, v) => MapEntry('$k', v)) : null;

class AlatLacak {
  const AlatLacak({required this.nama, this.merek, this.tipe, this.nomorSeri});

  final String nama;
  final String? merek;
  final String? tipe;
  final String? nomorSeri;

  /// "Merek tipe" tanpa pemisah; `null` bila dua-duanya kosong.
  String? get merekTipe {
    final s = [merek, tipe].whereType<String>().join(' ').trim();
    return s.isEmpty ? null : s;
  }

  factory AlatLacak.dariJson(Map<String, dynamic> j) => AlatLacak(
    nama: _teks(j['nama']) ?? 'Alat',
    merek: _teks(j['merek']),
    tipe: _teks(j['tipe']),
    nomorSeri: _teks(j['nomor_seri']),
  );
}

class OrderLacak {
  const OrderLacak({
    required this.nomorOrder,
    required this.tahap,
    required this.tahapLabel,
    this.diperbaruiPada,
  });

  final String? nomorOrder;

  /// Kode tahap dari server (`dikalibrasi`, `siap_diambil`, …).
  final String tahap;

  /// Kata tahap versi pelanggan dari server.
  final String tahapLabel;
  final DateTime? diperbaruiPada;

  factory OrderLacak.dariJson(Map<String, dynamic> j) {
    final tahap = _teks(j['tahap']) ?? '';
    return OrderLacak(
      nomorOrder: _teks(j['nomor_order']),
      tahap: tahap,
      tahapLabel: _teks(j['tahap_label']) ?? tahap,
      diperbaruiPada: Format.baca(_teks(j['diperbarui_pada'])),
    );
  }
}

class SertifikatLacak {
  const SertifikatLacak({
    required this.nomor,
    this.tanggalKalibrasi,
    this.berlakuSampai,
    this.status,
    this.statusMentah,
    this.urlUnduh,
  });

  final String nomor;
  final DateTime? tanggalKalibrasi;
  final DateTime? berlakuSampai;

  /// Status dokumen yang dikenal aplikasi; `null` = kode baru dari server
  /// (ditampilkan apa adanya lewat [statusMentah]).
  final StatusDokumen? status;
  final String? statusMentah;

  /// Tautan bertanda tangan (berlaku 15 menit) untuk `GET` PDF, TANPA token.
  /// `null` = PDF belum tersedia.
  final String? urlUnduh;

  bool get bisaDiunduh =>
      urlUnduh != null && status != StatusDokumen.dibatalkan;

  factory SertifikatLacak.dariJson(Map<String, dynamic> j) {
    final mentah = _teks(j['status']);
    return SertifikatLacak(
      nomor: _teks(j['nomor']) ?? '-',
      tanggalKalibrasi: Format.baca(_teks(j['tanggal_kalibrasi'])),
      berlakuSampai: Format.baca(_teks(j['berlaku_sampai'])),
      status: StatusDokumen.dariApi(mentah),
      statusMentah: mentah,
      urlUnduh: _teks(j['url_unduh']),
    );
  }
}

class HasilLacak {
  const HasilLacak({
    required this.alat,
    this.namaPerusahaan,
    this.orderTerakhir,
    this.sertifikat = const [],
  });

  final AlatLacak alat;
  final String? namaPerusahaan;
  final OrderLacak? orderTerakhir;
  final List<SertifikatLacak> sertifikat;

  /// [badan] = seluruh jawaban (`{data: {...}}`). Bentuk yang rusak
  /// ([FormatException]) tidak boleh tampil sebagai alat kosong.
  factory HasilLacak.dariJson(Map<String, dynamic> badan) {
    final d = _peta(badan['data']);
    final alat = _peta(d?['alat']);
    if (d == null || alat == null) {
      throw const FormatException('jawaban lacak tanpa data.alat');
    }
    final order = _peta(d['order_terakhir']);
    final daftar = d['sertifikat'];
    return HasilLacak(
      alat: AlatLacak.dariJson(alat),
      namaPerusahaan: _teks(_peta(d['perusahaan'])?['nama']),
      orderTerakhir: order == null ? null : OrderLacak.dariJson(order),
      sertifikat: [
        if (daftar is List)
          for (final s in daftar)
            if (_peta(s) case final m?) SertifikatLacak.dariJson(m),
      ],
    );
  }
}
