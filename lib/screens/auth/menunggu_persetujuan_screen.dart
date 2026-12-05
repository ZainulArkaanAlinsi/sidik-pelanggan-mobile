import 'package:flutter/material.dart';

import '../../core/tema/spasi.dart';
import '../../core/tema/warna_sidik.dart';
import '../../widgets/panel_pemberitahuan.dart';
import '../../widgets/status_tampil.dart';
import '../../widgets/tombol_sidik.dart';
import 'kerangka_auth.dart';

/// Keadaan sesudah "Masuk dengan Google" dijawab `202 {status:
/// menunggu_persetujuan}` (keputusan pemilik 5 Des 2026): akun Google sudah
/// dibuat di server, tetapi belum dihubungkan admin lab ke perusahaan, jadi
/// belum ada token dan belum ada data yang boleh tampil.
///
/// Dua tindakan: "Coba lagi" (ulangi masuk dengan Google; bila admin sudah
/// menghubungkan, sesi dimulai seperti biasa) dan "Keluar" (kembali ke layar
/// Masuk). Layar ini tidak menyimpan apa pun.
class MenungguPersetujuanScreen extends StatelessWidget {
  const MenungguPersetujuanScreen({
    super.key,
    required this.onCobaLagi,
    required this.onKeluar,
    this.sibuk = false,
    this.galat,
    this.pesanServer,
  });

  static const String judul = 'Akun menunggu persetujuan';
  static const String isi =
      'Akun Anda sudah dibuat. Admin laboratorium PT Sidik perlu '
      'menghubungkannya ke perusahaan Anda sebelum data alat dan sertifikat '
      'bisa dilihat.';
  static const String catatan =
      'Setelah admin menghubungkan akun Anda, ketuk "Coba lagi" untuk masuk.';

  final VoidCallback? onCobaLagi;
  final VoidCallback onKeluar;
  final bool sibuk;

  /// Galat percobaan ulang terakhir (mis. jaringan), bila ada.
  final String? galat;

  /// `pesan` dari server; hanya tampil bila berbeda dari kalimat layar.
  final String? pesanServer;

  @override
  Widget build(BuildContext context) {
    final t = context.teks;
    final s = context.skema;
    return KerangkaAuth(
      kartu: [
        const JudulAuth(judul),
        const SizedBox(height: Spasi.lg),
        PanelPemberitahuan(
          nada: NadaStatus.tunggu,
          ikon: Icons.hourglass_top_outlined,
          judul: 'Menunggu admin lab',
          isi: isi,
          catatan: catatan,
        ),
        if (pesanServer != null && pesanServer != isi) ...[
          const SizedBox(height: Spasi.md),
          Text(
            pesanServer!,
            style: t.bodySmall?.copyWith(color: s.onSurfaceVariant),
          ),
        ],
        if (galat != null) ...[
          const SizedBox(height: Spasi.md),
          PesanGalatAuth(galat!),
        ],
        const SizedBox(height: Spasi.xl),
        TombolSidik(
          label: 'Coba lagi',
          ikon: Icons.refresh,
          ragam: RagamTombol.utama,
          penuh: true,
          sibuk: sibuk,
          onPressed: onCobaLagi,
        ),
        const SizedBox(height: Spasi.sm),
        TombolSidik(
          label: 'Keluar',
          ragam: RagamTombol.sekunder,
          penuh: true,
          onPressed: sibuk ? null : onKeluar,
        ),
        const SizedBox(height: Spasi.md),
        Text(
          'Saat mencoba lagi, pilih akun Google yang sama.',
          style: t.bodySmall?.copyWith(color: s.onSurfaceVariant),
        ),
      ],
    );
  }
}
