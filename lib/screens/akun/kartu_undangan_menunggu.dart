import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_pelanggan.dart';
import '../../core/format.dart';
import '../../core/tema/spasi.dart';
import '../../core/tema/warna_sidik.dart';
import '../../models/anggota.dart';
import '../../providers/data_provider.dart';
import '../../providers/sesi_provider.dart';
import '../../widgets/panel_sidik.dart';
import '../../widgets/tombol_sidik.dart';

/// Satu undangan yang belum ditukar, dengan tombol "Batalkan undangan"
/// (`DELETE /anggota/undangan/{id}`). Hanya dipasang untuk PIC utama; server
/// yang menegakkannya.
///
/// Sesudah dibatalkan, atau gagal, daftar anggota dimuat ulang: undangan yang
/// ditampilkan bisa sudah basi (kedaluwarsa, dibatalkan PIC lain, atau sudah
/// ditukar).
class KartuUndanganMenunggu extends ConsumerStatefulWidget {
  const KartuUndanganMenunggu(this.undangan, {super.key});

  final UndanganMenunggu undangan;

  @override
  ConsumerState<KartuUndanganMenunggu> createState() =>
      _KartuUndanganMenungguState();
}

class _KartuUndanganMenungguState extends ConsumerState<KartuUndanganMenunggu> {
  bool _sibuk = false;

  Future<void> _batalkan() async {
    final u = widget.undangan;
    final yakin = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Batalkan undangan?'),
        content: Text(
          'Kode undangan untuk ${u.email} tidak bisa dipakai lagi. Anda bisa '
          'mengundangnya kembali nanti.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Kembali'),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Batalkan undangan'),
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;
    final pesan = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context);
    final layanan = ref.read(layananProvider);
    setState(() => _sibuk = true);
    try {
      await layanan.batalkanUndangan(u.id);
      pesan.showSnackBar(
        SnackBar(content: Text('Undangan untuk ${u.email} dibatalkan.')),
      );
    } on GalatApi catch (e) {
      pesan.showSnackBar(SnackBar(content: Text(e.pesan)));
    } finally {
      if (mounted) setState(() => _sibuk = false);
      container.invalidate(anggotaProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.undangan;
    final t = context.teks;
    // Satu butir = satu panel isi bebas; tiap fakta di barisnya sendiri
    // (gerbang desain: bukan KartuSidik, bukan "A · B").
    return PanelSidik(
      padding: PanelSidik.paddingIsi,
      anak: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.mail_outline),
                const SizedBox(width: Spasi.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(u.email, style: t.titleSmall),
                      Text(u.labelPeran, style: t.bodySmall),
                      Text(
                        'Berlaku sampai ${Format.tanggal(u.kedaluwarsa)}',
                        style: t.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spasi.md),
            TombolSidik(
              label: 'Batalkan undangan',
              ragam: RagamTombol.sekunder,
              sibuk: _sibuk,
              onPressed: _batalkan,
            ),
          ],
        ),
      ],
    );
  }
}
