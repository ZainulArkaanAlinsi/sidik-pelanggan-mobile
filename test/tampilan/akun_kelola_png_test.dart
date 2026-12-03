// Pemotret PNG layar kelola akun (ubah profil, hapus akun, undang anggota,
// kartu undangan) untuk persetujuan tampilan sebelum layar dipasang ke
// navigasi. Hanya memotret bila `SIDIK_PNG_DIR` diisi (folder di luar repo);
// tanpa itu semua tes di sini dilewati.
//
//   SIDIK_PNG_DIR=<folder> flutter test test/tampilan/akun_kelola_png_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sidik_pelanggan/core/tema/spasi.dart';
import 'package:sidik_pelanggan/core/tema/tema_sidik.dart';
import 'package:sidik_pelanggan/models/akun.dart';
import 'package:sidik_pelanggan/models/anggota.dart';
import 'package:sidik_pelanggan/providers/sesi_provider.dart';
import 'package:sidik_pelanggan/screens/akun/akun_screen.dart';
import 'package:sidik_pelanggan/screens/akun/anggota_screen.dart';
import 'package:sidik_pelanggan/screens/akun/edit_profil_screen.dart';
import 'package:sidik_pelanggan/screens/akun/hapus_akun_screen.dart';
import 'package:sidik_pelanggan/screens/akun/kartu_undangan_menunggu.dart';
import 'package:sidik_pelanggan/screens/akun/undang_anggota_screen.dart';
import 'package:sidik_pelanggan/widgets/bagian_sidik.dart';
import 'package:sidik_pelanggan/widgets/halaman_sidik.dart';
import 'package:sidik_pelanggan/widgets/kolom_isian.dart';
import 'package:sidik_pelanggan/widgets/tombol_sidik.dart';

import '../dukungan/dukungan.dart';
import '../dukungan/fixture_fitur.dart';
import '../dukungan/font_ikon.dart';
import '../dukungan/layar_uji.dart';

Map<String, dynamic> _anggotaJson(
  int id,
  String nama,
  String email, {
  String peran = 'staf',
  bool saya = false,
}) => {
  'id': id,
  'peran': peran,
  'status': 'aktif',
  'bergabung_pada': '2026-09-01T03:00:00+00:00',
  'dinonaktifkan_pada': null,
  'orang': {
    'id': 100 + id,
    'nama': nama,
    'email': email,
    'telepon': null,
    'jabatan': 'Staf Mutu',
  },
  'saya': saya,
};

class _Layanan extends LayananUji {
  @override
  Future<DaftarAnggota> anggota() async => DaftarAnggota.dariJson({
    'anggota': [
      _anggotaJson(
        1,
        'Budi Hartono',
        'budi@contoh.example',
        peran: 'pic_utama',
        saya: true,
      ),
      _anggotaJson(2, 'Sari Wulandari', 'sari@contoh.example'),
    ],
    'undangan_menunggu': [
      {
        'id': 41,
        'email': 'rina@contoh.example',
        'peran': 'staf',
        'kedaluwarsa_pada': '2026-12-09T00:00:00+00:00',
      },
    ],
    'maks_anggota': 10,
    'saya': {'customer_id': 3, 'member_id': 1, 'peran': 'pic_utama'},
  });

  @override
  Future<HasilHapusAkun> hapusAkun({
    required String sandi,
    required bool konfirmasi,
  }) async => const HasilHapusAkun(
    pesan: 'Akun Anda sudah dihapus.',
    dihapus: [
      'nama',
      'email',
      'nomor HP',
      'jabatan',
      'seluruh sesi & perangkat',
    ],
    tetapTersimpan: [
      'data perusahaan',
      'alat',
      'permintaan kalibrasi',
      'sertifikat',
    ],
  );
}

Sesi _sesi() => Sesi(
  akun: Akun.dariJson({
    'id': 7,
    'nama': 'Budi Hartono',
    'email': 'budi@contoh.example',
    'telepon': '081234567890',
    'jabatan': 'Staf Mutu',
    'status': 'aktif',
    'butuh_verifikasi': false,
    'keanggotaan': [
      {
        'customer_id': 3,
        'nama_perusahaan': 'PT Contoh Pelanggan',
        'peran': 'pic_utama',
      },
    ],
  }),
  perusahaanId: 3,
);

Finder _isian(String label) => find.descendant(
  of: find.widgetWithText(KolomIsian, label),
  matching: find.byType(TextField),
);

void main() {
  final folder = Platform.environment['SIDIK_PNG_DIR'];
  final lewati = folder == null
      ? 'hanya memotret bila SIDIK_PNG_DIR diisi'
      : null;

  setUpAll(() async {
    await siapkanTesFitur();
    await muatFontIkonMaterial();
    if (folder != null) Directory(folder).createSync(recursive: true);
  });

  Future<void> potret(
    WidgetTester tester,
    String nama,
    Widget layar, {
    double tinggi = 900,
    Future<void> Function(WidgetTester)? langkah,
  }) async {
    layarHp(tester, lebar: 392, tinggi: tinggi);
    final kunci = GlobalKey();
    final container = ProviderContainer(
      overrides: overrideDasar(
        tambahan: [
          layananProvider.overrideWithValue(_Layanan()),
          sesiTetap(_sesi()),
        ],
      ),
    );
    addTearDown(container.dispose);
    // Sesi sudah dipulihkan sebelum layar mana pun dibuka, seperti di aplikasi.
    await tester.runAsync(() => container.read(sesiProvider.future));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: TemaSidik.terang,
          builder: (context, child) => RepaintBoundary(
            key: kunci,
            child: MediaQuery.withClampedTextScaling(
              minScaleFactor: 1.0,
              maxScaleFactor: 1.0,
              child: child!,
            ),
          ),
          home: layar,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (langkah != null) await langkah(tester);
    expect(tester.takeException(), isNull);
    final batas = tester.renderObject<RenderRepaintBoundary>(find.byKey(kunci));
    await tester.runAsync(() async {
      final gambar = await batas.toImage(pixelRatio: 2.0);
      final data = await gambar.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$nama.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  testWidgets('0a jalan masuk di Akun', skip: lewati != null, (tester) async {
    await potret(
      tester,
      '0a_akun_jalan_masuk',
      const AkunScreen(),
      tinggi: 1400,
    );
  });

  testWidgets('0b jalan masuk di Anggota perusahaan', skip: lewati != null, (
    tester,
  ) async {
    await potret(tester, '0b_anggota_jalan_masuk', const AnggotaScreen());
  });

  testWidgets('1 ubah profil', skip: lewati != null, (tester) async {
    await potret(
      tester,
      '1_ubah_profil',
      const EditProfilScreen(),
      langkah: (t) async {
        await t.enterText(_isian('Nomor HP'), '0812 9876 5432');
        await t.pumpAndSettle();
      },
    );
  });

  testWidgets('2 hapus akun, formulir terisi', skip: lewati != null, (
    tester,
  ) async {
    await potret(
      tester,
      '2_hapus_akun',
      const HapusAkunScreen(),
      langkah: (t) async {
        await t.enterText(_isian('Sandi'), 'sandi-rahasia-1');
        await t.tap(find.byType(CheckboxListTile));
        await t.pumpAndSettle();
      },
    );
  });

  testWidgets('2b hapus akun, jawaban server', skip: lewati != null, (
    tester,
  ) async {
    await potret(
      tester,
      '2b_hapus_akun_selesai',
      const HapusAkunScreen(),
      langkah: (t) async {
        await t.enterText(_isian('Sandi'), 'sandi-rahasia-1');
        await t.tap(find.byType(CheckboxListTile));
        await t.pump();
        await t.tap(find.widgetWithText(TombolSidik, 'Hapus akun saya'));
        await t.pumpAndSettle();
      },
    );
  });

  testWidgets('3 undang anggota', skip: lewati != null, (tester) async {
    await potret(
      tester,
      '3_undang_anggota',
      const UndangAnggotaScreen(),
      langkah: (t) async {
        await t.enterText(_isian('Email'), 'rina@contoh.example');
        await t.tap(find.text('PIC utama'), warnIfMissed: false);
        await t.pumpAndSettle();
      },
    );
  });

  testWidgets('3b kartu undangan menunggu', skip: lewati != null, (
    tester,
  ) async {
    await potret(
      tester,
      '3b_kartu_undangan',
      HalamanSidik(
        judul: 'Anggota',
        latarPutih: true,
        isi: ListView(
          padding: const EdgeInsets.all(Spasi.xl),
          children: [
            const BagianSidik('Undangan menunggu'),
            for (final u in [
              UndanganMenunggu(
                id: 41,
                email: 'rina@contoh.example',
                peran: 'staf',
                kedaluwarsa: DateTime(2026, 12, 9),
              ),
              UndanganMenunggu(
                id: 42,
                email: 'andi.pratama@contoh.example',
                peran: 'pic_utama',
                kedaluwarsa: DateTime(2026, 12, 10),
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: Spasi.md),
                child: KartuUndanganMenunggu(u),
              ),
          ],
        ),
      ),
      tinggi: 500,
    );
  });
}
