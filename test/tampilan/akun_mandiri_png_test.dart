// Pemotret PNG untuk persetujuan tampilan (keputusan pemilik 5 Des 2026):
// layar Masuk tanpa pintu lacak, layar menunggu persetujuan sesudah masuk
// Google, dan "Lacak alat" di dalam aplikasi (kosong, hasil, tidak ditemukan)
// beserta pintunya di Beranda. Hanya memotret bila `SIDIK_PNG_DIR` diisi.
//
//   SIDIK_PNG_DIR=<folder> flutter test test/tampilan/akun_mandiri_png_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sidik_pelanggan/core/tema/tema_sidik.dart';
import 'package:sidik_pelanggan/models/data_pelanggan.dart';
import 'package:sidik_pelanggan/providers/sesi_provider.dart';
import 'package:sidik_pelanggan/screens/auth/masuk_screen.dart';
import 'package:sidik_pelanggan/screens/auth/menunggu_persetujuan_screen.dart';
import 'package:sidik_pelanggan/screens/lacak/lacak_alat_screen.dart';
import 'package:sidik_pelanggan/services/masuk_google.dart';

import '../dukungan/dukungan.dart';
import '../dukungan/fixture_fitur.dart';
import '../dukungan/font_ikon.dart';
import '../dukungan/layar_uji.dart';

class _GoogleAda implements PenyediaGoogle {
  @override
  bool get tersedia => true;

  @override
  Future<String> ambilIdToken() async => 'x';

  @override
  Future<void> keluar() async {}
}

class _Layanan extends LayananUji {
  @override
  Future<Halaman<Alat>> lacakAlat(String kata, {int halaman = 1}) async {
    final isi = kata.startsWith('SN')
        ? [
            Alat.dariJson(
              alatJson(
                42,
                'Termometer Digital',
                hari: 40,
                serial: 'SN-0042',
                merk: 'Fluke',
              ),
            ),
          ]
        : <Alat>[];
    return Halaman(isi: isi, halaman: 1, halamanTerakhir: 1, total: isi.length);
  }
}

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
    double tinggi = 900,
    bool masuk = true,
    Future<void> Function(WidgetTester)? langkah,
  }) async {
    layarHp(tester, lebar: 392, tinggi: tinggi);
    final kunci = GlobalKey();
    final container = ProviderContainer(
      overrides: overrideDasar(
        tambahan: [
          layananProvider.overrideWithValue(_Layanan()),
          penyediaGoogleProvider.overrideWithValue(_GoogleAda()),
          if (masuk) sesiTetap(sesiUji()),
        ],
      ),
    );
    addTearDown(container.dispose);
    if (masuk) await tester.runAsync(() => container.read(sesiProvider.future));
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
    // Gambar aset (logo, logo G) dimuat async: beri waktu nyata, lalu gambar.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final batas = tester.renderObject<RenderRepaintBoundary>(find.byKey(kunci));
    await tester.runAsync(() async {
      final gambar = await batas.toImage(pixelRatio: 2.0);
      final data = await gambar.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$nama.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Future<void> cari(WidgetTester t, String kata) async {
    await t.enterText(find.byType(TextField), kata);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
  }

  testWidgets('masuk tanpa lacak', skip: lewati, (tester) async {
    await potret(
      tester,
      'pelanggan_lacak_login',
      const MasukScreen(),
      tinggi: 1150,
      masuk: false,
    );
  });

  testWidgets('google menunggu persetujuan', skip: lewati, (tester) async {
    await potret(
      tester,
      'pelanggan_google_menunggu',
      MenungguPersetujuanScreen(onCobaLagi: () {}, onKeluar: () {}),
      masuk: false,
    );
  });

  testWidgets('lacak dalam app: belum mencari', skip: lewati, (tester) async {
    await potret(tester, 'pelanggan_lacak_awal', const LacakAlatScreen());
  });

  testWidgets('lacak dalam app: hasil', skip: lewati, (tester) async {
    await potret(
      tester,
      'pelanggan_lacak_hasil',
      const LacakAlatScreen(),
      langkah: (t) => cari(t, 'SN-0042'),
    );
  });

  testWidgets('lacak dalam app: tidak ditemukan', skip: lewati, (tester) async {
    await potret(
      tester,
      'pelanggan_lacak_kosong',
      const LacakAlatScreen(),
      langkah: (t) => cari(t, 'ORD-0099'),
    );
  });
}
