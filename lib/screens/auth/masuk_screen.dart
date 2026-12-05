import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_pelanggan.dart';
import '../../core/tema/spasi.dart';
import '../../core/tema/warna_sidik.dart';
import '../../providers/sesi_provider.dart';
import '../../services/layanan_pelanggan.dart' show AkunMenungguPersetujuan;
import '../../services/masuk_google.dart';
import '../../widgets/kolom_isian.dart';
import '../../widgets/lencana_kan.dart';
import '../../widgets/panel_pemberitahuan.dart';
import '../../widgets/panel_sidik.dart';
import '../../widgets/status_tampil.dart';
import 'tombol_google.dart';
import '../../widgets/tombol_sidik.dart';
import 'kerangka_auth.dart';
import 'lupa_sandi_screen.dart';
import 'menunggu_persetujuan_screen.dart';
import 'terima_undangan_screen.dart';

/// Layar masuk. Dua pintu saja: MASUK (sudah punya akun) dan PAKAI KODE
/// UNDANGAN (baru diundang). Tidak ada "Daftar": akun pelanggan hanya lahir
/// dari undangan (keputusan 18 Sep 2026).
///
/// Susunan (R1b): judul "Masuk ke SIDIK", penjelasan, dua isian berlabel
/// permanen di atas kolom ([KolomIsian]), pesan galat tepat di bawah isian,
/// SATU tombol utama "Masuk", lalu "Lupa sandi?" (tombol teks). Logika dan
/// validasi tidak berubah.
///
/// "Masuk dengan Google" (keputusan pemilik 4 Des 2026) di bawah "Lupa
/// sandi?", dipisah "atau". Hanya tampil bila Firebase hidup di build ini
/// ([PenyediaGoogle.tersedia]); tanpa `google-services.json` layar sama
/// seperti sebelumnya. Email Google yang belum punya akun dibuatkan akun oleh
/// server (keputusan pemilik 5 Des 2026) yang menunggu admin lab
/// menghubungkannya ke perusahaan: layar ini lalu berganti ke
/// [MenungguPersetujuanScreen] tanpa menyimpan token.
///
/// Tidak ada lagi tombol "Lacak alat" di sini: lacak tanpa login dicabut
/// (5 Des 2026) dan pindah ke dalam aplikasi sesudah masuk.
class MasukScreen extends ConsumerStatefulWidget {
  const MasukScreen({super.key});

  @override
  ConsumerState<MasukScreen> createState() => _MasukScreenState();
}

class _MasukScreenState extends ConsumerState<MasukScreen> {
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  bool _sibuk = false;
  bool _sibukGoogle = false;
  bool _lihatSandi = false;
  String? _galat;

  /// `true` sesudah server menjawab 202 `menunggu_persetujuan`.
  bool _menunggu = false;
  String? _pesanMenunggu;

  @override
  void dispose() {
    _email.dispose();
    _sandi.dispose();
    super.dispose();
  }

  /// Pesan untuk email Google yang belum punya akun (403
  /// `akun_belum_terdaftar`). Kalimat app, bukan pesan server: akun pelanggan
  /// hanya lahir dari undangan, jadi arahnya selalu sama.
  static const pesanBelumTerdaftar =
      'Email ini belum terdaftar. Minta undangan ke lab.';

  Future<void> _masukGoogle() async {
    setState(() {
      _sibukGoogle = true;
      _galat = null;
    });
    try {
      await ref.read(sesiProvider.notifier).masukGoogle();
    } on AkunMenungguPersetujuan catch (e) {
      if (mounted) {
        setState(() {
          _menunggu = true;
          _pesanMenunggu = e.pesanServer;
        });
      }
    } on GalatMasukGoogle catch (e) {
      // Batal = pengguna menutup pemilih akun: tidak ada yang perlu dikatakan.
      if (mounted && e.jenis != JenisGalatGoogle.batal) {
        setState(() => _galat = e.pesan);
      }
    } on GalatApi catch (e) {
      if (mounted) {
        setState(
          () => _galat = e.kode == 'akun_belum_terdaftar'
              ? pesanBelumTerdaftar
              : e.pesan,
        );
      }
    } finally {
      if (mounted) setState(() => _sibukGoogle = false);
    }
  }

  Future<void> _masuk() async {
    if (_email.text.trim().isEmpty || _sandi.text.isEmpty) {
      setState(() => _galat = 'Isi email dan sandi Anda.');
      return;
    }
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      await ref.read(sesiProvider.notifier).masuk(_email.text, _sandi.text);
    } on GalatApi catch (e) {
      if (mounted) setState(() => _galat = e.pesan);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_menunggu) {
      return MenungguPersetujuanScreen(
        sibuk: _sibukGoogle,
        galat: _galat,
        pesanServer: _pesanMenunggu,
        onCobaLagi: _masukGoogle,
        onKeluar: () => setState(() {
          _menunggu = false;
          _pesanMenunggu = null;
          _galat = null;
        }),
      );
    }

    final t = context.teks;
    final s = context.skema;

    return KerangkaAuth(
      kartu: [
        const JudulAuth('Masuk ke SIDIK'),
        const SizedBox(height: Spasi.xs),
        Text(
          'Lihat status kalibrasi alat, unduh sertifikat, dan lihat riwayat kalibrasi alat Anda di PT Sidik.',
          style: t.bodyMedium?.copyWith(color: s.onSurfaceVariant),
        ),
        if (ref.watch(sesiBerakhirProvider)) ...[
          const SizedBox(height: Spasi.lg),
          const PanelPemberitahuan(
            nada: NadaStatus.awas,
            ikon: Icons.lock_clock_outlined,
            judul: 'Sesi Anda berakhir. Silakan masuk lagi.',
          ),
        ],
        const SizedBox(height: Spasi.xl),
        KolomIsian(
          label: 'Email',
          pengendali: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: Spasi.lg),
        KolomIsian(
          label: 'Sandi',
          pengendali: _sandi,
          rahasia: !_lihatSandi,
          autofillHints: const [AutofillHints.password],
          onSubmitted: (_) => _masuk(),
          ikonAkhir: IconButton(
            tooltip: _lihatSandi ? 'Sembunyikan sandi' : 'Tampilkan sandi',
            icon: Icon(
              _lihatSandi
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
            onPressed: () => setState(() => _lihatSandi = !_lihatSandi),
          ),
        ),
        if (_galat != null) ...[
          const SizedBox(height: Spasi.md),
          PesanGalatAuth(_galat!),
        ],
        const SizedBox(height: Spasi.xl),
        TombolSidik(
          label: 'Masuk',
          ragam: RagamTombol.utama,
          penuh: true,
          sibuk: _sibuk,
          onPressed: _sibukGoogle ? null : _masuk,
        ),
        const SizedBox(height: Spasi.sm),
        Align(
          child: TombolSidik(
            label: 'Lupa sandi?',
            ragam: RagamTombol.teks,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LupaSandiScreen(emailAwal: _email.text),
              ),
            ),
          ),
        ),
        if (ref.watch(penyediaGoogleProvider).tersedia) ...[
          const SizedBox(height: Spasi.md),
          const _PemisahAtau(),
          const SizedBox(height: Spasi.md),
          TombolGoogle(
            sibuk: _sibukGoogle,
            onPressed: _sibuk ? null : _masukGoogle,
          ),
        ],
      ],
      bawah: [
        PanelSidik(
          padding: PanelSidik.paddingIsi,
          anak: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Baru diundang?', style: t.titleSmall),
                const SizedBox(height: Spasi.xs),
                Text(
                  'PIC perusahaan Anda atau admin lab mengirim kode undangan ke email Anda.',
                  style: t.bodySmall,
                ),
                const SizedBox(height: Spasi.md),
                TombolSidik(
                  label: 'Pakai kode undangan',
                  ikon: Icons.mark_email_read_outlined,
                  penuh: true,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TerimaUndanganScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: Spasi.xl),
        const Center(child: LencanaKan()),
      ],
    );
  }
}

/// Garis tipis "atau" di antara masuk dengan sandi dan masuk dengan Google.
class _PemisahAtau extends StatelessWidget {
  const _PemisahAtau();

  @override
  Widget build(BuildContext context) {
    final s = context.skema;
    return Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spasi.md),
          child: Text(
            'atau',
            style: context.teks.bodySmall?.copyWith(color: s.onSurfaceVariant),
          ),
        ),
        const Expanded(child: Divider()),
      ],
    );
  }
}
