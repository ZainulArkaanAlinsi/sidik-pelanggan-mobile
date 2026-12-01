import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_pelanggan.dart';
import '../../core/tema/spasi.dart';
import '../../core/tema/warna_sidik.dart';
import '../../models/akun.dart';
import '../../models/galat_formulir.dart';
import '../../providers/sesi_provider.dart';
import '../../widgets/halaman_sidik.dart';
import '../../widgets/kolom_isian.dart';
import '../../widgets/tombol_sidik.dart';

/// Ubah nama, nomor HP, dan jabatan sendiri (`PATCH /saya`). Email tidak bisa
/// diubah. Hanya kolom yang berubah yang dikirim, jadi nomor HP lama yang
/// tidak disentuh tidak ikut diperiksa ulang server.
///
/// Pemeriksaan di sini hanya yang bisa dijawab tanpa server (kosong, panjang);
/// bentuk nomor HP dan aturan lain milik server.
class EditProfilScreen extends ConsumerStatefulWidget {
  const EditProfilScreen({super.key});

  @override
  ConsumerState<EditProfilScreen> createState() => _EditProfilScreenState();
}

class _EditProfilScreenState extends ConsumerState<EditProfilScreen> {
  static const _panjangMaks = 100;
  static const _kolom = {'nama', 'telepon', 'jabatan'};

  late final Akun? _akun = ref.read(sesiProvider).value?.akun;
  late final _email = TextEditingController(text: _akun?.email);
  late final _nama = TextEditingController(text: _akun?.nama);
  late final _telepon = TextEditingController(text: _akun?.telepon);
  late final _jabatan = TextEditingController(text: _akun?.jabatan);
  bool _sibuk = false;
  String? _galat;
  Map<String, String> _galatIsian = const {};

  @override
  void initState() {
    super.initState();
    for (final c in [_nama, _telepon, _jabatan]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_email, _nama, _telepon, _jabatan]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _berubahDari(TextEditingController c, String? awal) =>
      c.text.trim() != (awal ?? '');

  bool get _berubah =>
      _berubahDari(_nama, _akun?.nama) ||
      _berubahDari(_telepon, _akun?.telepon) ||
      _berubahDari(_jabatan, _akun?.jabatan);

  Map<String, String> _periksaLokal() {
    final nama = _nama.text.trim();
    return {
      if (nama.length < 2)
        'nama': 'Nama minimal 2 karakter.'
      else if (nama.length > _panjangMaks)
        'nama': 'Nama maksimal $_panjangMaks karakter.',
      if (_telepon.text.trim().isEmpty &&
          _berubahDari(_telepon, _akun?.telepon))
        'telepon': 'Nomor HP wajib diisi.',
      if (_jabatan.text.trim().length > _panjangMaks)
        'jabatan': 'Jabatan maksimal $_panjangMaks karakter.',
    };
  }

  Future<void> _simpan() async {
    final lokal = _periksaLokal();
    if (lokal.isNotEmpty) {
      setState(() {
        _galat = null;
        _galatIsian = lokal;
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
    try {
      await ref
          .read(sesiProvider.notifier)
          .perbaruiProfil(
            nama: _berubahDari(_nama, _akun?.nama) ? _nama.text : null,
            telepon: _berubahDari(_telepon, _akun?.telepon)
                ? _telepon.text
                : null,
            jabatan: _berubahDari(_jabatan, _akun?.jabatan)
                ? _jabatan.text
                : null,
          );
      pesan.showSnackBar(const SnackBar(content: Text('Profil disimpan.')));
      // Layar bisa sudah ditutup selagi permintaan jalan.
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

  Widget _isian(
    TextEditingController c,
    String label,
    String kunci, {
    TextInputType? keyboard,
    String? bantuan,
    Iterable<String>? petunjuk,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: Spasi.lg),
    child: KolomIsian(
      label: label,
      pengendali: c,
      keyboardType: keyboard,
      autofillHints: petunjuk,
      textCapitalization: kunci == 'nama'
          ? TextCapitalization.words
          : TextCapitalization.none,
      bantuan: bantuan,
      galat: _galatIsian[kunci],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return HalamanSidik(
      judul: 'Ubah profil',
      latarPutih: true,
      isi: ListView(
        padding: Spasi.denganTepiBawah(context, const EdgeInsets.all(Spasi.xl)),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: Spasi.lg),
            child: KolomIsian(
              label: 'Email',
              pengendali: _email,
              aktif: false,
              bantuan: 'Email dipakai untuk masuk dan tidak bisa diubah.',
            ),
          ),
          _isian(
            _nama,
            'Nama lengkap',
            'nama',
            petunjuk: const [AutofillHints.name],
          ),
          _isian(
            _telepon,
            'Nomor HP',
            'telepon',
            keyboard: TextInputType.phone,
            bantuan: 'Contoh: 0812 3456 7890',
            petunjuk: const [AutofillHints.telephoneNumber],
          ),
          _isian(
            _jabatan,
            'Jabatan (opsional)',
            'jabatan',
            bantuan: 'Kosongkan untuk menghapus jabatan.',
          ),
          if (_galat != null) ...[
            Text(_galat!, style: TextStyle(color: context.skema.error)),
            const SizedBox(height: Spasi.md),
          ],
          TombolSidik(
            label: 'Simpan perubahan',
            ragam: RagamTombol.utama,
            penuh: true,
            sibuk: _sibuk,
            onPressed: _berubah ? _simpan : null,
          ),
        ],
      ),
    );
  }
}
