import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_pelanggan.dart';
import '../../core/tautan_luar.dart';
import '../../core/tema/spasi.dart';
import '../../core/tema/warna_sidik.dart';
import '../../models/galat_formulir.dart';
import '../../providers/data_provider.dart';
import '../../providers/sesi_provider.dart';
import '../../widgets/halaman_sidik.dart';
import '../../widgets/kolom_isian.dart';
import '../../widgets/segmen_pil.dart';
import '../../widgets/tombol_sidik.dart';

/// PIC utama mengundang orang lewat email (`POST /anggota/undangan`). Server
/// mengirim kode undangan ke alamat itu; orangnya menukarnya di layar terima
/// undangan.
///
/// Yang boleh mengundang hanya PIC utama, dan itu ditegakkan server (403
/// `bukan_pic_utama`, pesannya ditampilkan apa adanya). Layar ini tidak
/// mengira peran sendiri.
class UndangAnggotaScreen extends ConsumerStatefulWidget {
  const UndangAnggotaScreen({super.key});

  @override
  ConsumerState<UndangAnggotaScreen> createState() =>
      _UndangAnggotaScreenState();
}

class _UndangAnggotaScreenState extends ConsumerState<UndangAnggotaScreen> {
  /// Urutan sejajar dengan [_label]; nilainya yang dikirim ke server.
  static const _peran = ['staf', 'pic_utama'];
  static const _label = ['Staf', 'PIC utama'];
  static const _kolom = {'email', 'peran'};

  final _email = TextEditingController();
  int _terpilih = 0;
  bool _sibuk = false;
  String? _galat;
  Map<String, String> _galatIsian = const {};

  @override
  void initState() {
    super.initState();
    _email.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _kirim() async {
    if (TautanLuar.alamatEmail(_email.text) == null) {
      setState(() {
        _galat = null;
        _galatIsian = const {'email': 'Alamat email tidak valid.'};
      });
      return;
    }
    setState(() {
      _sibuk = true;
      _galat = null;
      _galatIsian = const {};
    });
    final pesan = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    // Diambil sebelum await: layar bisa ditutup selagi permintaan jalan.
    final container = ProviderScope.containerOf(context);
    try {
      final u = await ref
          .read(layananProvider)
          .undangAnggota(email: _email.text, peran: _peran[_terpilih]);
      container.invalidate(anggotaProvider);
      pesan.showSnackBar(
        SnackBar(content: Text('Undangan dikirim ke ${u.email}.')),
      );
      if (mounted) navigator.pop();
    } on GalatApi catch (e) {
      if (!mounted) return;
      final g = galatFormulir(e, kolom: _kolom);
      setState(() {
        _galat = g.umum;
        _galatIsian = g.isian;
      });
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.skema;
    final t = context.teks;
    return HalamanSidik(
      judul: 'Undang anggota',
      latarPutih: true,
      isi: ListView(
        padding: Spasi.denganTepiBawah(context, const EdgeInsets.all(Spasi.xl)),
        children: [
          Text(
            'Kami mengirim kode undangan ke email ini. Orang yang diundang '
            'memasukkan kode itu di aplikasi untuk bergabung.',
            style: t.bodyMedium?.copyWith(color: s.onSurfaceVariant),
          ),
          const SizedBox(height: Spasi.xl),
          Padding(
            padding: const EdgeInsets.only(bottom: Spasi.lg),
            child: KolomIsian(
              label: 'Email',
              pengendali: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              galat: _galatIsian['email'],
            ),
          ),
          Text('Peran', style: t.titleSmall),
          const SizedBox(height: Spasi.sm),
          SegmenPil(
            pilihan: _label,
            terpilih: _terpilih,
            onPilih: _sibuk ? null : (i) => setState(() => _terpilih = i),
          ),
          if (_galatIsian['peran'] != null) ...[
            const SizedBox(height: Spasi.sm),
            Text(_galatIsian['peran']!, style: TextStyle(color: s.error)),
          ],
          const SizedBox(height: Spasi.xl),
          if (_galat != null) ...[
            Text(_galat!, style: TextStyle(color: s.error)),
            const SizedBox(height: Spasi.md),
          ],
          TombolSidik(
            label: 'Kirim undangan',
            ragam: RagamTombol.utama,
            penuh: true,
            sibuk: _sibuk,
            onPressed: _email.text.trim().isEmpty ? null : _kirim,
          ),
        ],
      ),
    );
  }
}
