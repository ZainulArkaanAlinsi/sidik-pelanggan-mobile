// "Lacak alat" di balik login (keputusan pemilik 5 Des 2026): tidak ada pintu
// lacak di layar Masuk, kolom cari memanggil `GET /lacak?q=` dengan token
// sesi, dan hasilnya membuka layar detail alat yang sudah ada.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:sidik_pelanggan/core/api_pelanggan.dart';
import 'package:sidik_pelanggan/core/tema/tema_sidik.dart';
import 'package:sidik_pelanggan/providers/sesi_provider.dart';
import 'package:sidik_pelanggan/screens/alat/alat_detail_screen.dart';
import 'package:sidik_pelanggan/screens/auth/masuk_screen.dart';
import 'package:sidik_pelanggan/screens/lacak/lacak_alat_screen.dart';
import 'package:sidik_pelanggan/widgets/kartu_alat.dart';

import 'dukungan/dukungan.dart';
import 'dukungan/fixture_fitur.dart';

http.Response _json(int status, Object isi) => http.Response(
  jsonEncode(isi),
  status,
  headers: {'content-type': 'application/json'},
);

class _Server {
  final permintaan = <http.Request>[];

  /// Hasil `GET /lacak` per kata `q`.
  final hasil = <String, List<Map<String, dynamic>>>{
    'SN-0042': [
      alatJson(42, 'Termometer Digital', hari: 40, serial: 'SN-0042'),
    ],
  };

  Future<http.Response> tangani(http.Request r) async {
    permintaan.add(r);
    final jalur = r.url.path;
    if (jalur.endsWith('/lacak')) {
      final isi = hasil[r.url.queryParameters['q']] ?? const [];
      return _json(200, {
        'data': isi,
        'meta': {'current_page': 1, 'last_page': 1, 'total': isi.length},
      });
    }
    if (jalur.endsWith('/alat/42')) {
      return _json(200, {
        'data': alatJson(42, 'Termometer Digital', hari: 40, serial: 'SN-0042'),
      });
    }
    return _json(404, {'message': 'Not Found'});
  }
}

Future<_Server> _pasang(WidgetTester tester) async {
  final server = _Server();
  final api = ApiPelanggan(klien: MockClient(server.tangani))
    ..token = 'token-sidik'
    ..perusahaanId = 3;
  final container = ProviderContainer(
    overrides: overrideDasar(
      tambahan: [apiProvider.overrideWithValue(api), sesiTetap(sesiUji())],
    ),
  );
  addTearDown(container.dispose);
  // Sesi sudah dipulihkan sebelum layar data mana pun dibuka, seperti di app.
  await tester.runAsync(() => container.read(sesiProvider.future));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: TemaSidik.terang,
        home: const LacakAlatScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return server;
}

Future<void> _cari(WidgetTester tester, String kata) async {
  await tester.enterText(find.byType(TextField), kata);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(siapkanTesFitur);

  testWidgets('layar Masuk tidak punya pintu lacak tanpa login', (
    tester,
  ) async {
    await tester.pumpWidget(
      bungkus(const MasukScreen(), override: overrideDasar()),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Lacak'), findsNothing);
    expect(find.byType(LacakAlatScreen), findsNothing);
  });

  testWidgets('belum mencari: petunjuk, tanpa panggilan server', (
    tester,
  ) async {
    final server = await _pasang(tester);
    expect(find.text('Temukan sertifikat perusahaan Anda'), findsOneWidget);
    expect(
      server.permintaan.where((r) => r.url.path.endsWith('/lacak')),
      isEmpty,
    );
  });

  testWidgets('cari: GET /lacak?q= bertoken, hasil membuka detail alat', (
    tester,
  ) async {
    final server = await _pasang(tester);
    await _cari(tester, '  SN-0042 ');

    final r = server.permintaan.singleWhere(
      (r) => r.url.path.endsWith('/lacak'),
    );
    expect(r.method, 'GET');
    expect(r.url.path, endsWith('/api/pelanggan/v1/lacak'));
    expect(r.url.queryParameters['q'], 'SN-0042');
    expect(r.headers['authorization'], 'Bearer token-sidik');

    expect(find.byType(KartuAlat), findsOneWidget);
    await tester.tap(find.byType(KartuAlat));
    await tester.pumpAndSettle();
    expect(find.byType(AlatDetailScreen), findsOneWidget);
    expect(
      server.permintaan.any((r) => r.url.path.endsWith('/alat/42')),
      isTrue,
    );
  });

  testWidgets('tanpa hasil (200 kosong): keadaan "tidak ditemukan"', (
    tester,
  ) async {
    await _pasang(tester);
    await _cari(tester, 'ORD-TIDAK-ADA');
    expect(find.text('Alat tidak ditemukan'), findsOneWidget);
    expect(find.byType(KartuAlat), findsNothing);
  });
}
