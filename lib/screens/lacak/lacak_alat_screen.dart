import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/tema/spasi.dart';
import '../../models/data_pelanggan.dart';
import '../../providers/data_provider.dart';
import '../../widgets/halaman_sidik.dart';
import '../../widgets/keadaan_galat.dart';
import '../../widgets/kolom_cari_utuh.dart';
import '../alat/alat_detail_screen.dart';
import '../alat/daftar_alat_bagian.dart';

/// "Lacak alat" DI DALAM aplikasi (keputusan pemilik 5 Des 2026: lacak tanpa
/// login dicabut). Satu kolom cari memanggil `GET /lacak?q=`; server hanya
/// mencari alat perusahaan aktif pengguna menurut nomor seri, nomor order,
/// atau kode akses alat. Hasil memakai kartu alat yang sama dengan "Alat saya"
/// dan membuka [AlatDetailScreen] (dari sana sertifikatnya).
///
/// Empat keadaan: belum mencari (petunjuk), memuat (kerangka statis), galat
/// (`KeadaanGalat` + "Coba lagi"), kosong (200 dengan daftar kosong).
class LacakAlatScreen extends ConsumerStatefulWidget {
  const LacakAlatScreen({super.key});

  static const String judul = 'Temukan Sertifikat';
  static const String petunjuk = 'Cari sertifikat (nomor seri / order / kode akses)';

  @override
  ConsumerState<LacakAlatScreen> createState() => _LacakAlatScreenState();
}

class _LacakAlatScreenState extends ConsumerState<LacakAlatScreen> {
  String _kata = '';

  void _bukaAlat(Alat a) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => AlatDetailScreen(id: a.id)));

  @override
  Widget build(BuildContext context) => HalamanSidik(
    judul: LacakAlatScreen.judul,
    isi: Column(
      children: [
        KolomCariUtuh(
          petunjuk: LacakAlatScreen.petunjuk,
          onCari: (kata) => setState(() => _kata = kata),
        ),
        Expanded(child: _kata.isEmpty ? _belumMencari() : _hasil(_kata)),
      ],
    ),
  );

  Widget _belumMencari() => ListView(
    padding: Spasi.daftar(context),
    children: const [
      UbinKosongAlat(
        ikon: Icons.manage_search_outlined,
        judul: 'Temukan sertifikat perusahaan Anda',
        keterangan:
            'Ketik nomor seri, nomor order, atau kode akses alat. Hanya alat '
            'milik perusahaan Anda yang dicari.',
      ),
    ],
  );

  Widget _hasil(String kata) {
    final async = ref.watch(lacakAlatProvider(kata));
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(lacakAlatProvider(kata));
        await ref.read(lacakAlatProvider(kata).future);
      },
      child: async.when(
        loading: () => const KerangkaAlat(jumlah: 2),
        error: (e, _) => KeadaanGalat(
          galat: e,
          cobaLagi: () => ref.invalidate(lacakAlatProvider(kata)),
        ),
        data: (d) {
          if (d.isi.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: Spasi.daftar(context),
              children: [
                UbinKosongAlat(
                  ikon: Icons.search_off_outlined,
                  judul: 'Alat tidak ditemukan',
                  keterangan:
                      'Tidak ada alat perusahaan Anda dengan nomor seri, nomor '
                      'order, atau kode akses "$kata". Periksa ketikannya, '
                      'lalu coba lagi.',
                ),
              ],
            );
          }
          return DaftarUbinAlat(
            alat: d.isi,
            onBuka: _bukaAlat,
            ujung: UjungDaftarAlat(
              data: d,
              muatLagi: ({ulangiGalat = false}) => ref
                  .read(lacakAlatProvider(kata).notifier)
                  .muatLagi(ulangiGalat: ulangiGalat),
            ),
          );
        },
      ),
    );
  }
}
