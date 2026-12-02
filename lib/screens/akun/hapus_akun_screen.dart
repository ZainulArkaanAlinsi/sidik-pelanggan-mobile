import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_pelanggan.dart';
import '../../core/tema/spasi.dart';
import '../../core/tema/ukuran.dart';
import '../../core/tema/warna_sidik.dart';
import '../../models/akun.dart';
import '../../models/galat_formulir.dart';
import '../../providers/sesi_provider.dart';
import '../../widgets/bagian_sidik.dart';
import '../../widgets/halaman_sidik.dart';
import '../../widgets/kolom_isian.dart';
import '../../widgets/tombol_sidik.dart';

/// Jawaban hilang di jalan, padahal server mungkin sudah menghapus akunnya.
/// "Coba lagi" tidak tepat: token sudah dicabut, percobaan ulang kena 401.
const _pesanKoneksiPutus =
    'Koneksi terputus. Cek dulu apakah Anda masih bisa masuk; bila tidak, '
    'akun sudah terhapus.';

/// Hapus akun sendiri (`DELETE /saya`, REQ-AUTH-11). Dua pengaman di luar
/// ketukan tombol: sandi, dan kotak persetujuan yang juga diwajibkan server.
///
/// Begitu server menjawab, sesi dan data di HP ini dibuang ([SesiController]),
/// lalu gerbang menampilkan layar Masuk DI BAWAH layar ini. Layar ini tetap
/// berdiri dan menampilkan jawaban server (apa yang dihapus, apa yang tetap
/// tersimpan) sampai orangnya menekan "Selesai".
///
/// Sandi hanya hidup di kolom isian; tidak disimpan dan tidak dicatat.
class HapusAkunScreen extends ConsumerStatefulWidget {
  const HapusAkunScreen({super.key});

  @override
  ConsumerState<HapusAkunScreen> createState() => _HapusAkunScreenState();
}

class _HapusAkunScreenState extends ConsumerState<HapusAkunScreen> {
  final _sandi = TextEditingController();
  bool _setuju = false;
  bool _sibuk = false;
  String? _galat;
  Map<String, String> _galatIsian = const {};
  HasilHapusAkun? _hasil;

  @override
  void initState() {
    super.initState();
    _sandi.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _sandi.dispose();
    super.dispose();
  }

  Future<void> _hapus() async {
    setState(() {
      _sibuk = true;
      _galat = null;
      _galatIsian = const {};
    });
    try {
      final hasil = await ref
          .read(sesiProvider.notifier)
          .hapusAkun(sandi: _sandi.text, konfirmasi: _setuju);
      if (mounted) {
        _sandi.clear();
        setState(() => _hasil = hasil);
      }
    } on GalatApi catch (e) {
      if (!mounted) return;
      final g = galatFormulir(
        e,
        kolom: const {'sandi', 'konfirmasi'},
        kodeKeKolom: const {'sandi_salah': 'sandi'},
      );
      setState(() {
        _galat = e.jaringan ? _pesanKoneksiPutus : g.umum;
        _galatIsian = g.isian;
      });
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasil = _hasil;
    return PopScope(
      canPop: !_sibuk,
      child: HalamanSidik(
        judul: 'Hapus akun',
        latarPutih: true,
        // Akunnya sudah tidak ada: kembali ke kerangka lama tidak ada artinya.
        otomatisKembali: hasil == null,
        isi: ListView(
          padding: Spasi.denganTepiBawah(
            context,
            const EdgeInsets.all(Spasi.xl),
          ),
          children: hasil == null
              ? _formulir(context)
              : _selesai(context, hasil),
        ),
      ),
    );
  }

  List<Widget> _formulir(BuildContext context) {
    final s = context.skema;
    return [
      Text(
        'Akun Anda dihapus dan tidak bisa dipulihkan. Anda keluar dari semua '
        'perangkat. Rekaman perusahaan, seperti alat dan sertifikat, tidak '
        'ikut dihapus.',
        style: context.teks.bodyMedium?.copyWith(color: s.onSurfaceVariant),
      ),
      const SizedBox(height: Spasi.xl),
      Padding(
        padding: const EdgeInsets.only(bottom: Spasi.md),
        child: KolomIsian(
          label: 'Sandi',
          pengendali: _sandi,
          rahasia: true,
          autofillHints: const [AutofillHints.password],
          bantuan: 'Masukkan sandi untuk memastikan ini Anda.',
          galat: _galatIsian['sandi'],
        ),
      ),
      CheckboxListTile(
        value: _setuju,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        onChanged: _sibuk ? null : (v) => setState(() => _setuju = v ?? false),
        title: const Text('Saya mengerti akun ini tidak bisa dipulihkan.'),
        subtitle: _galatIsian['konfirmasi'] == null
            ? null
            : Text(
                _galatIsian['konfirmasi']!,
                style: TextStyle(color: s.error),
              ),
      ),
      const SizedBox(height: Spasi.lg),
      if (_galat != null) ...[
        Text(_galat!, style: TextStyle(color: s.error)),
        const SizedBox(height: Spasi.md),
      ],
      TombolSidik(
        label: 'Hapus akun saya',
        ragam: RagamTombol.bahaya,
        penuh: true,
        sibuk: _sibuk,
        onPressed: _setuju && _sandi.text.isNotEmpty ? _hapus : null,
      ),
    ];
  }

  List<Widget> _selesai(BuildContext context, HasilHapusAkun hasil) {
    final t = context.teks;
    return [
      if (hasil.pesan.isNotEmpty) Text(hasil.pesan, style: t.titleMedium),
      if (hasil.dihapus.isNotEmpty) ...[
        const BagianSidik('Dihapus'),
        for (final butir in hasil.dihapus) _Butir(Icons.delete_outline, butir),
      ],
      if (hasil.tetapTersimpan.isNotEmpty) ...[
        const BagianSidik('Tetap tersimpan'),
        for (final butir in hasil.tetapTersimpan)
          _Butir(Icons.inventory_2_outlined, butir),
      ],
      const SizedBox(height: Spasi.xl),
      TombolSidik(
        label: 'Selesai',
        ragam: RagamTombol.utama,
        penuh: true,
        onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
      ),
    ];
  }
}

class _Butir extends StatelessWidget {
  const _Butir(this.ikon, this.teks);

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Spasi.sm),
    child: Row(
      children: [
        ExcludeSemantics(
          child: Icon(
            ikon,
            size: UkuranIkon.sedang,
            color: context.skema.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: Spasi.md),
        Expanded(child: Text(teks, style: context.teks.bodyMedium)),
      ],
    ),
  );
}
