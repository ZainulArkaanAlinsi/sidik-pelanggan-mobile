// Pemotret PNG layar "Lacak alat" untuk persetujuan tampilan pemilik sebelum
// PR digabung: tiga ukuran (hp 392, sempit 320, tablet 840), terang dan gelap,
// keadaan isi formulir, hasil, dan galat; plus pintu masuknya di layar Masuk.
// Hanya memotret bila `SIDIK_PNG_DIR` diisi (folder di luar repo).
//
//   SIDIK_PNG_DIR=<folder> flutter test test/tampilan/lacak_png_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sidik_pelanggan/core/tema/tema_sidik.dart';
import 'package:sidik_pelanggan/providers/lacak_provider.dart';
import 'package:sidik_pelanggan/screens/auth/masuk_screen.dart';
import 'package:sidik_pelanggan/screens/lacak/lacak_alat_screen.dart';
import 'package:sidik_pelanggan/services/layanan_lacak.dart';
import 'package:sidik_pelanggan/widgets/kolom_isian.dart';

import '../dukungan/dukungan.dart';
import '../dukungan/fixture_fitur.dart';
import '../dukungan/font_ikon.dart';
import '../dukungan/layar_uji.dart';

const _tersimpan = [
  {
    'kode': 'H3N8WX5Y2C',
    'nama': 'Termometer Digital',
    'disimpan_pada': '2026-12-01T03:00:00Z',
  },
  {
    'kode': 'P4R7T9V2W3',
    'nama': 'Timbangan Analitik 220 g',
    'disimpan_pada': '2026-11-28T03:00:00Z',
  },
];

Finder _isian(String label) => find.descendant(
  of: find.widgetWithText(KolomIsian, label),
  matching: find.byType(TextField),
);

void main() {
  final folder = Platform.environment['SIDIK_PNG_DIR'];
  final lewati = folder == null;

  setUpAll(() async {
    await siapkanTesFitur();
    await muatFontIkonMaterial();
    if (folder != null) Directory(folder).createSync(recursive: true);
  });

  Future<void> potret(
    WidgetTester tester,
    String nama,
    Widget layar, {
    required double lebar,
    required double tinggi,
    required bool gelap,
    Future<void> Function(WidgetTester)? langkah,
  }) async {
    FlutterSecureStorage.setMockInitialValues({
      'lacak.alat_tersimpan': jsonEncode(_tersimpan),
    });
    layarHp(tester, lebar: lebar, tinggi: tinggi);
    final kunci = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...overrideDasar(),
          layananLacakProvider.overrideWithValue(
            LayananLacakContoh(jeda: Duration.zero),
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: gelap ? TemaSidik.gelap : TemaSidik.terang,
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

  Future<void> ketikKode(WidgetTester t, String kode) async {
    await t.enterText(_isian('Kode unik'), kode);
    await t.pumpAndSettle();
  }

  Future<void> lacak(WidgetTester t, String kode) async {
    await ketikKode(t, kode);
    await t.tap(find.text('Lacak'));
    await t.pumpAndSettle();
  }

  const ukuran = <String, ({double lebar, double tinggi, double tinggiHasil})>{
    'hp': (lebar: 392, tinggi: 900, tinggiHasil: 1750),
    'sempit': (lebar: 320, tinggi: 900, tinggiHasil: 2000),
    'tablet': (lebar: 840, tinggi: 1200, tinggiHasil: 1700),
  };

  for (final u in ukuran.entries) {
    for (final gelap in [false, true]) {
      final tema = gelap ? 'gelap' : 'terang';
      final ukur = u.value;

      testWidgets('lacak isi ${u.key} $tema', skip: lewati, (tester) async {
        await potret(
          tester,
          'lacak_isi_${u.key}_$tema',
          const LacakAlatScreen(),
          lebar: ukur.lebar,
          tinggi: ukur.tinggi,
          gelap: gelap,
          langkah: (t) => ketikKode(t, 'k7m2p q9rt4'),
        );
      });

      testWidgets('lacak hasil ${u.key} $tema', skip: lewati, (tester) async {
        await potret(
          tester,
          'lacak_hasil_${u.key}_$tema',
          const LacakAlatScreen(),
          lebar: ukur.lebar,
          tinggi: ukur.tinggiHasil,
          gelap: gelap,
          langkah: (t) => lacak(t, 'K7M2P-Q9RT4'),
        );
      });

      testWidgets('lacak galat ${u.key} $tema', skip: lewati, (tester) async {
        await potret(
          tester,
          'lacak_galat_${u.key}_$tema',
          const LacakAlatScreen(),
          lebar: ukur.lebar,
          tinggi: ukur.tinggi,
          gelap: gelap,
          langkah: (t) => lacak(t, 'AAAAA-BBBBB'),
        );
      });
    }
  }

  for (final gelap in [false, true]) {
    final tema = gelap ? 'gelap' : 'terang';
    testWidgets('lacak hasil kosong hp $tema', skip: lewati, (tester) async {
      await potret(
        tester,
        'lacak_kosong_hp_$tema',
        const LacakAlatScreen(),
        lebar: 392,
        tinggi: 1300,
        gelap: gelap,
        langkah: (t) => lacak(t, 'H3N8W-X5Y2C'),
      );
    });

    testWidgets('lacak 429 hp $tema', skip: lewati, (tester) async {
      await potret(
        tester,
        'lacak_galat429_hp_$tema',
        const LacakAlatScreen(),
        lebar: 392,
        tinggi: 900,
        gelap: gelap,
        langkah: (t) => lacak(t, 'ZZZZZ-ZZZZZ'),
      );
    });

    testWidgets('lacak pintu masuk hp $tema', skip: lewati, (tester) async {
      await potret(
        tester,
        'lacak_pintu_masuk_hp_$tema',
        const MasukScreen(),
        lebar: 392,
        tinggi: 1100,
        gelap: gelap,
      );
    });
  }
}
