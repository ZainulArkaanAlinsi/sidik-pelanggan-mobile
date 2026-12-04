import 'package:flutter/material.dart';

import '../../core/motion/gerak_bento.dart';
import '../../core/tema/bentuk.dart';
import '../../core/tema/palet_sidik.dart';
import '../../core/tema/spasi.dart';
import '../../core/tema/ukuran.dart';
import '../../widgets/dasar/cincin_fokus.dart';

/// Tombol "Masuk dengan Google" menurut pedoman merek Sign in with Google:
/// logo G resmi berwarna (tidak diubah ukuran warnanya), isi + garis + teks
/// dari tema "Light"/"Dark" Google (lihat [PaletSidik.googleIsiTerang] dst.),
/// tinggi dan sudut mengikuti tombol app supaya setara dengan tombol lain.
///
/// [sibuk] mengganti logo dengan pemutar dan mematikan tombol.
class TombolGoogle extends StatelessWidget {
  const TombolGoogle({super.key, this.onPressed, this.sibuk = false});

  static const String label = 'Masuk dengan Google';
  static const String aset = 'assets/images/logo_google_g.png';

  final VoidCallback? onPressed;
  final bool sibuk;

  @override
  Widget build(BuildContext context) {
    final gelap = Theme.of(context).brightness == Brightness.dark;
    final isi = gelap ? PaletSidik.googleIsiGelap : PaletSidik.googleIsiTerang;
    final garis = gelap
        ? PaletSidik.googleGarisGelap
        : PaletSidik.googleGarisTerang;
    final teks = gelap
        ? PaletSidik.googleTeksGelap
        : PaletSidik.googleTeksTerang;
    final aksi = sibuk ? null : onPressed;

    final tombol = OutlinedButton(
      onPressed: aksi,
      style: OutlinedButton.styleFrom(
        backgroundColor: isi,
        foregroundColor: teks,
        disabledBackgroundColor: isi,
        disabledForegroundColor: teks.withValues(alpha: 0.6),
        side: BorderSide(color: garis),
        padding: const EdgeInsets.symmetric(horizontal: Spasi.md),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: UkuranKontrol.logoGoogle,
            child: sibuk
                ? const CircularProgressIndicator(strokeWidth: 2)
                : Image.asset(
                    aset,
                    width: UkuranKontrol.logoGoogle,
                    height: UkuranKontrol.logoGoogle,
                    filterQuality: FilterQuality.medium,
                    excludeFromSemantics: true,
                  ),
          ),
          const SizedBox(width: UkuranKontrol.celahLogoGoogle),
          const Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );

    return SizedBox(
      width: double.infinity,
      child: CincinFokus(
        sudut: Bentuk.sudutTombol,
        child: TekanSkala(aktif: aksi != null, child: tombol),
      ),
    );
  }
}
