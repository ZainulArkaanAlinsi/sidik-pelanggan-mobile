import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_pelanggan.dart';
import '../../core/format.dart';
import '../../core/kode_lacak.dart';
import '../../core/penyimpan_lacak.dart';
import '../../core/tema/spasi.dart';
import '../../core/tema/warna_sidik.dart';
import '../../models/data_pelanggan.dart';
import '../../models/garis_tahap_pelanggan.dart';
import '../../models/lacak.dart';
import '../../providers/lacak_provider.dart';
import '../../services/layanan_pelanggan.dart' show GalatBerkasPdf;
import '../../widgets/bagian_sidik.dart';
import '../../widgets/baris_info.dart';
import '../../widgets/baris_sidik.dart';
import '../../widgets/halaman_sidik.dart';
import '../../widgets/jejak_tahap.dart';
import '../../widgets/keadaan_kosong.dart';
import '../../widgets/kolom_isian.dart';
import '../../widgets/panel_pemberitahuan.dart';
import '../../widgets/panel_sidik.dart';
import '../../widgets/pemetaan_status.dart';
import '../../widgets/segmen_pil.dart';
import '../../widgets/status_tampil.dart';
import '../../widgets/stempel.dart';
import '../../widgets/tombol_sidik.dart';

/// Cara mencari alat.
enum ModeLacak { kode, seri }

/// Lacak SATU alat tanpa akun (keputusan pemilik 4 Des 2026): kode unik dari
/// admin, atau nomor seri + nomor order. Dibuka dari layar Masuk (sebelum
/// masuk) dan dari Beranda (sesudah masuk); perilakunya sama, karena
/// permintaannya tidak pernah membawa sesi (`apiLacakProvider`).
///
/// Kode yang berhasil dilacak disimpan di HP ini ("Alat tersimpan", maks. 20)
/// supaya bisa dipakai terus tanpa meminta ke admin lagi.
class LacakAlatScreen extends ConsumerStatefulWidget {
  const LacakAlatScreen({super.key, this.kodeAwal});

  /// Kode yang langsung dilacak saat layar dibuka (mis. dari "Alat tersimpan").
  final String? kodeAwal;

  @override
  ConsumerState<LacakAlatScreen> createState() => _LacakAlatScreenState();
}

class _LacakAlatScreenState extends ConsumerState<LacakAlatScreen> {
  final _kode = TextEditingController();
  final _seri = TextEditingController();
  final _order = TextEditingController();

  ModeLacak _mode = ModeLacak.kode;
  bool _sibuk = false;
  Map<String, String> _galatIsian = const {};
  Object? _galat;
  HasilLacak? _hasil;

  /// Kode (normal) yang menghasilkan [_hasil]; `null` bila hasil dari nomor
  /// seri + order.
  String? _kodeHasil;

  /// Mode permintaan yang menghasilkan [_galat] (pesan 404 berbeda per mode).
  ModeLacak _modeGalat = ModeLacak.kode;

  /// Nomor sertifikat yang PDF-nya sedang diunduh.
  final Set<String> _mengunduh = {};

  @override
  void initState() {
    super.initState();
    final awal = widget.kodeAwal;
    if (awal != null && awal.isNotEmpty) {
      _kode.text = KodeLacak.tampil(awal);
      WidgetsBinding.instance.addPostFrameCallback((_) => _lacak());
    }
  }

  @override
  void dispose() {
    _kode.dispose();
    _seri.dispose();
    _order.dispose();
    super.dispose();
  }

  Future<void> _lacak() async {
    if (_sibuk) return;
    FocusScope.of(context).unfocus();
    final mode = _mode;
    final galat = <String, String>{};
    final kode = KodeLacak.normalkan(_kode.text);
    if (mode == ModeLacak.kode) {
      if (kode.isEmpty) {
        galat['kode'] = 'Isi kode unik dari admin PT Sidik.';
      } else if (!KodeLacak.sah(kode)) {
        galat['kode'] =
            'Kode berisi 10 huruf atau angka, contoh K7M2P-Q9RT4. '
            'Tidak ada huruf O, I, L atau angka 0, 1.';
      }
    } else {
      if (_seri.text.trim().isEmpty) {
        galat['nomor_seri'] = 'Isi nomor seri alat.';
      }
      if (_order.text.trim().isEmpty) {
        galat['nomor_order'] = 'Isi nomor order dari tanda terima.';
      }
    }
    if (galat.isNotEmpty) {
      setState(() => _galatIsian = galat);
      return;
    }
    if (mode == ModeLacak.kode) _kode.text = KodeLacak.tampil(kode);

    setState(() {
      _sibuk = true;
      _galatIsian = const {};
      _galat = null;
    });
    final layanan = ref.read(layananLacakProvider);
    try {
      final hasil = mode == ModeLacak.kode
          ? await layanan.lacakKode(kode)
          : await layanan.lacakSeri(
              nomorSeri: _seri.text,
              nomorOrder: _order.text,
            );
      if (mode == ModeLacak.kode) {
        await ref
            .read(alatTersimpanProvider.notifier)
            .simpan(kode, hasil.alat.nama);
      }
      if (!mounted) return;
      setState(() {
        _hasil = hasil;
        _kodeHasil = mode == ModeLacak.kode ? kode : null;
      });
    } on GalatApi catch (e) {
      if (!mounted) return;
      setState(() {
        _hasil = null;
        _modeGalat = mode;
        if (e.status == 422 && e.isian.isNotEmpty) {
          _galatIsian = e.isian;
        } else {
          _galat = e;
        }
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _hasil = null;
        _modeGalat = mode;
        _galat = e;
      });
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  void _pilihMode(int i) => setState(() {
    _mode = ModeLacak.values[i];
    _galatIsian = const {};
  });

  void _muatTersimpan(AlatTersimpan a) {
    setState(() {
      _mode = ModeLacak.kode;
      _kode.text = KodeLacak.tampil(a.kode);
    });
    _lacak();
  }

  Future<void> _hapusTersimpan(AlatTersimpan a) async {
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(alatTersimpanProvider.notifier).hapus(a.kode);
    messenger.showSnackBar(
      SnackBar(content: Text('${a.nama} dihapus dari Alat tersimpan.')),
    );
  }

  /// Unduh dan buka PDF [s]. Tautan bertanda tangan berlaku 15 menit; server
  /// menjawab 404 (atau 403) untuk tanda tangan salah/kedaluwarsa. Sekali per
  /// ketukan: muat ulang hasil, ambil tautan baru untuk nomor yang sama, lalu
  /// coba lagi. Gagal kedua kali = pesan, tanpa memuat ulang lagi. 410 =
  /// sertifikat dibatalkan: pesan saja.
  Future<void> _bukaPdf(SertifikatLacak s) async {
    setState(() => _mengunduh.add(s.nomor));
    final messenger = ScaffoldMessenger.of(context);
    void kabar(String teks) =>
        messenger.showSnackBar(SnackBar(content: Text(teks)));
    try {
      var sr = s;
      for (var percobaan = 0; ; percobaan++) {
        try {
          await ref.read(layananLacakProvider).unduhDanBukaPdf(sr);
          return;
        } on GalatApi catch (e) {
          final tautanBasi = e.status == 403 || e.status == 404;
          if (!tautanBasi || percobaan > 0 || !mounted) rethrow;
          await _muatUlangHasil();
          if (!mounted) return;
          final baru = _hasil?.sertifikat
              .where((x) => x.nomor == s.nomor && x.bisaDiunduh)
              .firstOrNull;
          if (baru == null) {
            kabar(
              'Sertifikat ini tidak lagi bisa diunduh. Periksa hasil '
              'terbaru di layar ini.',
            );
            return;
          }
          sr = baru;
        }
      }
    } on GalatApi catch (e) {
      if (e.status == 410) {
        kabar(
          'Sertifikat ini sudah dibatalkan lab, jadi PDF-nya tidak '
          'bisa dibuka.',
        );
      } else if (e.status == 403 || e.status == 404) {
        kabar(
          'PDF sertifikat belum bisa diunduh. Coba lagi beberapa saat '
          'lagi; kalau berulang, hubungi PT Sidik.',
        );
      } else {
        kabar(e.pesan);
      }
    } on GalatBerkasPdf catch (e) {
      kabar(e.pesan);
    } catch (_) {
      kabar('PDF belum bisa dibuka. Coba lagi sebentar lagi.');
    } finally {
      if (mounted) setState(() => _mengunduh.remove(s.nomor));
    }
  }

  /// Ulangi permintaan yang menghasilkan [_hasil] (isian bisa sudah diubah).
  Future<void> _muatUlangHasil() async {
    final kode = _kodeHasil;
    if (kode != null) {
      _mode = ModeLacak.kode;
      _kode.text = KodeLacak.tampil(kode);
    }
    await _lacak();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.teks;
    final s = context.skema;
    final tersimpan = ref.watch(alatTersimpanProvider).value ?? const [];
    return HalamanSidik(
      judul: 'Lacak alat',
      isi: ListView(
        padding: Spasi.daftar(context),
        children: [
          Text(
            'Lihat status dan sertifikat satu alat dengan kode unik dari '
            'admin PT Sidik, tanpa perlu masuk.',
            style: t.bodyMedium?.copyWith(color: s.onSurfaceVariant),
          ),
          const SizedBox(height: Spasi.lg),
          SegmenPil(
            pilihan: const ['Kode unik', 'Nomor seri + nomor order'],
            terpilih: _mode.index,
            onPilih: _sibuk ? null : _pilihMode,
          ),
          const SizedBox(height: Spasi.lg),
          PanelSidik(padding: PanelSidik.paddingIsi, anak: [_formulir()]),
          const SizedBox(height: Spasi.xl),
          ..._keadaan(),
          const BagianSidik('Alat tersimpan'),
          if (tersimpan.isEmpty)
            Text(
              'Kode yang berhasil dilacak tersimpan di HP ini, jadi bisa '
              'dibuka lagi tanpa mengetik ulang.',
              style: t.bodySmall?.copyWith(color: s.onSurfaceVariant),
            )
          else
            PanelSidik(
              padding: PanelSidik.paddingBaris,
              anak: [
                for (final a in tersimpan)
                  _BarisTersimpan(
                    alat: a,
                    aktif: !_sibuk,
                    onTap: () => _muatTersimpan(a),
                    onHapus: () => _hapusTersimpan(a),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _formulir() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_mode == ModeLacak.kode)
        KolomIsian(
          label: 'Kode unik',
          pengendali: _kode,
          petunjuk: 'K7M2P-Q9RT4',
          bantuan:
              '10 huruf atau angka dari admin. Spasi dan tanda minus '
              'boleh diketik.',
          galat: _galatIsian['kode'],
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.search,
          aktif: !_sibuk,
          onSubmitted: (_) => _lacak(),
        )
      else ...[
        KolomIsian(
          label: 'Nomor seri',
          pengendali: _seri,
          petunjuk: 'Tertera di badan alat',
          galat: _galatIsian['nomor_seri'],
          textInputAction: TextInputAction.next,
          aktif: !_sibuk,
        ),
        const SizedBox(height: Spasi.lg),
        KolomIsian(
          label: 'Nomor order',
          pengendali: _order,
          petunjuk: 'Tertera di tanda terima alat',
          galat: _galatIsian['nomor_order'],
          textInputAction: TextInputAction.search,
          aktif: !_sibuk,
          onSubmitted: (_) => _lacak(),
        ),
      ],
      const SizedBox(height: Spasi.xl),
      TombolSidik(
        label: 'Lacak',
        ikon: Icons.search,
        ragam: RagamTombol.utama,
        penuh: true,
        sibuk: _sibuk,
        onPressed: _lacak,
      ),
    ],
  );

  /// Memuat, galat, atau hasil (di atas "Alat tersimpan").
  List<Widget> _keadaan() {
    const jarak = SizedBox(height: Spasi.xl);
    if (_sibuk && _hasil == null) {
      return const [_Memuat(), jarak];
    }
    final galat = _galat;
    if (galat != null) {
      return [
        _PanelGalat(galat: galat, mode: _modeGalat, cobaLagi: _lacak),
        jarak,
      ];
    }
    final hasil = _hasil;
    if (hasil == null) return const [];
    return [
      _Hasil(
        hasil: hasil,
        kode: _kodeHasil,
        mengunduh: _mengunduh,
        onBuka: _bukaPdf,
      ),
      jarak,
    ];
  }
}

class _Memuat extends StatelessWidget {
  const _Memuat();

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: 'Mencari alat',
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: Spasi.xl),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: Spasi.md),
          ExcludeSemantics(
            child: Text('Mencari alat…', style: context.teks.bodyMedium),
          ),
        ],
      ),
    ),
  );
}

/// Galat lacak dengan kalimat yang menjelaskan langkah berikutnya. 404 sengaja
/// SATU kalimat untuk semua sebab (kode salah, nomor tidak cocok, alat bukan
/// milik siapa pun): server menjawab seragam dan layar tidak menebak.
class _PanelGalat extends StatelessWidget {
  const _PanelGalat({
    required this.galat,
    required this.mode,
    required this.cobaLagi,
  });

  final Object galat;
  final ModeLacak mode;
  final VoidCallback cobaLagi;

  @override
  Widget build(BuildContext context) {
    final g = galat;
    final tombol = TombolSidik(
      label: 'Coba lagi',
      ikon: Icons.refresh,
      onPressed: cobaLagi,
    );
    final (nada, ikon, judul, isi, aksi) = switch (g) {
      GalatApi(status: 404) => (
        NadaStatus.awas,
        Icons.search_off,
        'Alat tidak ditemukan',
        mode == ModeLacak.kode
            ? 'Periksa lagi kode dari admin PT Sidik. Kode berisi 10 huruf '
                  'atau angka, contoh K7M2P-Q9RT4.'
            : 'Periksa nomor seri dan nomor order. Keduanya harus dari '
                  'order yang sama.',
        null,
      ),
      GalatApi(status: 429) => (
        NadaStatus.awas,
        Icons.hourglass_empty,
        'Terlalu sering mencoba',
        'Tunggu beberapa menit, lalu coba lagi.',
        null,
      ),
      GalatApi(jaringan: true) => (
        NadaStatus.netral,
        Icons.wifi_off_outlined,
        'Tidak ada koneksi',
        'Periksa koneksi internet, lalu coba lagi.',
        tombol,
      ),
      GalatApi() => (
        NadaStatus.gagal,
        Icons.error_outline,
        'Alat belum bisa dilacak',
        g.pesan,
        tombol,
      ),
      _ => (
        NadaStatus.gagal,
        Icons.error_outline,
        'Alat belum bisa dilacak',
        'Jawaban server tidak bisa dibaca. Coba lagi sebentar lagi.',
        tombol,
      ),
    };
    return Semantics(
      liveRegion: true,
      child: PanelPemberitahuan(
        nada: nada,
        ikon: ikon,
        judul: judul,
        isi: isi,
        aksi: aksi,
      ),
    );
  }
}

class _Hasil extends StatelessWidget {
  const _Hasil({
    required this.hasil,
    required this.kode,
    required this.mengunduh,
    required this.onBuka,
  });

  final HasilLacak hasil;
  final String? kode;
  final Set<String> mengunduh;
  final void Function(SertifikatLacak) onBuka;

  @override
  Widget build(BuildContext context) {
    final t = context.teks;
    final s = context.skema;
    final alat = hasil.alat;
    final order = hasil.orderTerakhir;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelSidik(
          padding: PanelSidik.paddingIsi,
          anak: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(alat.nama, style: t.titleLarge),
                ),
                const SizedBox(height: Spasi.md),
                BarisInfo('Merek / tipe', alat.merekTipe),
                BarisInfo('Nomor seri', alat.nomorSeri, angka: true),
                BarisInfo('Perusahaan', hasil.namaPerusahaan),
                if (kode != null)
                  BarisInfo('Kode unik', KodeLacak.tampil(kode!), angka: true),
              ],
            ),
          ],
        ),
        const SizedBox(height: Spasi.xl),
        const BagianSidik('Order terakhir'),
        PanelSidik(
          padding: PanelSidik.paddingIsi,
          anak: [
            if (order == null)
              Text(
                'Belum ada order kalibrasi untuk alat ini.',
                style: t.bodyMedium?.copyWith(color: s.onSurfaceVariant),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  JejakTahap(
                    garisWaktu: garisWaktuPelanggan(order.tahap),
                    kodeTahap: order.tahap,
                    kata: order.tahapLabel,
                    nadaKata: statusPaket(order.tahap, order.tahapLabel).nada,
                  ),
                  const SizedBox(height: Spasi.md),
                  BarisInfo('Nomor order', order.nomorOrder, angka: true),
                  BarisInfo(
                    'Diperbarui',
                    Format.tanggalJam(order.diperbaruiPada),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: Spasi.xl),
        const BagianSidik('Sertifikat'),
        if (hasil.sertifikat.isEmpty)
          const PanelSidik(
            padding: PanelSidik.paddingIsi,
            anak: [
              KeadaanKosongIsi(
                ikon: Icons.description_outlined,
                judul: 'Belum ada sertifikat',
                keterangan:
                    'Sertifikat alat ini muncul di sini setelah diterbitkan '
                    'lab.',
              ),
            ],
          )
        else
          PanelSidik(
            padding: PanelSidik.paddingBaris,
            anak: [
              for (final sr in hasil.sertifikat)
                _BarisSertifikat(
                  sertifikat: sr,
                  sibuk: mengunduh.contains(sr.nomor),
                  onBuka: () => onBuka(sr),
                ),
            ],
          ),
      ],
    );
  }
}

class _BarisSertifikat extends StatelessWidget {
  const _BarisSertifikat({
    required this.sertifikat,
    required this.sibuk,
    required this.onBuka,
  });

  final SertifikatLacak sertifikat;
  final bool sibuk;
  final VoidCallback onBuka;

  @override
  Widget build(BuildContext context) {
    final t = context.teks;
    final s = context.skema;
    final sr = sertifikat;
    final redup = t.bodySmall?.copyWith(color: s.onSurfaceVariant);
    // Normal diam: lencana hanya untuk yang BUKAN berlaku (digantikan,
    // dibatalkan, atau status baru dari server).
    final lencana = switch (sr.status) {
      StatusDokumen.berlaku => null,
      final StatusDokumen d => statusDokumen(d),
      null when sr.statusMentah != null => StatusTampil(
        sr.statusMentah!,
        NadaStatus.netral,
        Icons.help_outline,
      ),
      null => null,
    };
    return BarisSidik(
      judul: sr.nomor,
      gayaNomor: true,
      panah: false,
      baris: [
        Text(
          'Dikalibrasi ${Format.tanggal(sr.tanggalKalibrasi)}',
          style: redup,
        ),
        Text(
          'Berlaku sampai ${Format.tanggal(sr.berlakuSampai)}',
          style: redup,
        ),
        if (lencana != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Stempel(lencana),
          ),
      ],
      akhir: sr.bisaDiunduh
          ? TombolSidik(
              label: 'Buka PDF',
              ikon: Icons.picture_as_pdf_outlined,
              ragam: RagamTombol.sekunder,
              sibuk: sibuk,
              onPressed: onBuka,
            )
          : Text('PDF belum tersedia', style: redup),
    );
  }
}

class _BarisTersimpan extends StatelessWidget {
  const _BarisTersimpan({
    required this.alat,
    required this.aktif,
    required this.onTap,
    required this.onHapus,
  });

  final AlatTersimpan alat;
  final bool aktif;
  final VoidCallback onTap;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) {
    final s = context.skema;
    return Dismissible(
      key: ValueKey('tersimpan-${alat.kode}'),
      direction: aktif ? DismissDirection.endToStart : DismissDirection.none,
      onDismissed: (_) => onHapus(),
      background: ColoredBox(
        color: s.errorContainer,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spasi.xl),
            child: Icon(Icons.delete_outline, color: s.onErrorContainer),
          ),
        ),
      ),
      child: BarisSidik(
        judul: alat.nama,
        maksBarisJudul: 2,
        panah: false,
        onTap: aktif ? onTap : null,
        baris: [
          Text(
            'Kode ${KodeLacak.akhiran(alat.kode)}',
            style: context.teks.bodySmall?.copyWith(color: s.onSurfaceVariant),
          ),
        ],
        akhir: IconButton(
          tooltip: 'Hapus ${alat.nama} dari Alat tersimpan',
          icon: const Icon(Icons.delete_outline),
          onPressed: aktif ? onHapus : null,
        ),
      ),
    );
  }
}
