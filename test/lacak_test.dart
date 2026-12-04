// Lacak alat tanpa akun (keputusan pemilik 4 Des 2026): normalisasi kode,
// parsing jawaban `POST /lacak`, galat 404/422/429/jaringan, tautan unduh
// tanpa sesi, dan daftar "Alat tersimpan" (simpan/hapus, maks. 20).
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:sidik_pelanggan/core/api_pelanggan.dart';
import 'package:sidik_pelanggan/core/kode_lacak.dart';
import 'package:sidik_pelanggan/core/penyimpan_lacak.dart';
import 'package:sidik_pelanggan/core/tema/tema_sidik.dart';
import 'package:sidik_pelanggan/models/data_pelanggan.dart';
import 'package:sidik_pelanggan/models/lacak.dart';
import 'package:sidik_pelanggan/providers/lacak_provider.dart';
import 'package:sidik_pelanggan/screens/lacak/lacak_alat_screen.dart';
import 'package:sidik_pelanggan/services/layanan_lacak.dart';
import 'package:sidik_pelanggan/widgets/kolom_isian.dart';

import 'dukungan/dukungan.dart';
import 'dukungan/fixture_fitur.dart';
import 'dukungan/layar_uji.dart';

Map<String, dynamic> _jawabanLengkap() => {
  'data': {
    'alat': {
      'nama': 'Jangka Sorong Digital',
      'merek': 'Mitutoyo',
      'tipe': 'CD-15CPX',
      'nomor_seri': 'SN 2201-0457',
    },
    'perusahaan': {'nama': 'PT Contoh Pelanggan'},
    'order_terakhir': {
      'nomor_order': 'ORD-2026-0142',
      'tahap': 'siap_diambil',
      'tahap_label': 'Siap diambil',
      'diperbarui_pada': '2026-12-03T08:15:00+07:00',
    },
    'sertifikat': [
      {
        'nomor': 'SDK/2025/11/0457',
        'tanggal_kalibrasi': '2025-11-20',
        'berlaku_sampai': '2026-11-20',
        'status': 'berlaku',
        'url_unduh': 'https://api.contoh.test/unduh?signature=abc',
      },
      {
        'nomor': 'SDK/2024/11/0311',
        'tanggal_kalibrasi': '2024-11-18',
        'berlaku_sampai': null,
        'status': 'status_baru',
        'url_unduh': null,
      },
    ],
  },
};

/// Klien palsu: mencatat permintaan terakhir, menjawab [status] + [badan].
({ApiPelanggan api, List<http.BaseRequest> catatan}) _api(
  int status,
  Object badan, {
  String jenis = 'application/json',
}) {
  final catatan = <http.BaseRequest>[];
  final api = ApiPelanggan(
    klien: MockClient((r) async {
      catatan.add(r);
      return http.Response.bytes(
        badan is List<int> ? badan : utf8.encode(jsonEncode(badan)),
        status,
        headers: {'content-type': jenis},
      );
    }),
    jedaUlang: const [],
  );
  return (api: api, catatan: catatan);
}

void main() {
  group('KodeLacak', () {
    test('normalkan: huruf besar, tanpa spasi dan minus', () {
      expect(KodeLacak.normalkan(' k7m2p-q9rt4 '), 'K7M2PQ9RT4');
      expect(KodeLacak.normalkan('K7M2P Q9RT4'), 'K7M2PQ9RT4');
      expect(KodeLacak.normalkan('k7m2p – q9rt4'), 'K7M2PQ9RT4');
      expect(KodeLacak.normalkan('K7M\t2PQ-9RT-4'), 'K7M2PQ9RT4');
    });

    test('sah: 10 karakter tanpa 0/O/1/I/L', () {
      expect(KodeLacak.sah('K7M2PQ9RT4'), isTrue);
      expect(KodeLacak.sah('K7M2PQ9RT'), isFalse);
      expect(KodeLacak.sah('K7M2PQ9RT44'), isFalse);
      for (final c in ['0', 'O', '1', 'I', 'L']) {
        expect(KodeLacak.sah('K7M2PQ9RT$c'), isFalse, reason: c);
      }
      // Normalisasi tidak "memperbaiki" karakter terlarang.
      expect(KodeLacak.sah(KodeLacak.normalkan('k7m2p-q9rto')), isFalse);
    });

    test('tampil XXXXX-XXXXX dan akhiran', () {
      expect(KodeLacak.tampil('k7m2pq9rt4'), 'K7M2P-Q9RT4');
      expect(KodeLacak.tampil('K7M2P-Q9RT4'), 'K7M2P-Q9RT4');
      expect(KodeLacak.tampil('abc'), 'ABC');
      expect(KodeLacak.akhiran('K7M2PQ9RT4'), '…Q9RT4');
    });
  });

  group('HasilLacak.dariJson', () {
    test('jawaban lengkap', () {
      final h = HasilLacak.dariJson(_jawabanLengkap());
      expect(h.alat.nama, 'Jangka Sorong Digital');
      expect(h.alat.merekTipe, 'Mitutoyo CD-15CPX');
      expect(h.alat.nomorSeri, 'SN 2201-0457');
      expect(h.namaPerusahaan, 'PT Contoh Pelanggan');
      expect(h.orderTerakhir!.tahap, 'siap_diambil');
      expect(h.orderTerakhir!.tahapLabel, 'Siap diambil');
      expect(h.orderTerakhir!.diperbaruiPada, isNotNull);
      expect(h.sertifikat, hasLength(2));
      expect(h.sertifikat[0].status, StatusDokumen.berlaku);
      expect(h.sertifikat[0].bisaDiunduh, isTrue);
      expect(h.sertifikat[0].tanggalKalibrasi, DateTime(2025, 11, 20));
      // Status yang belum dikenal tetap dibawa apa adanya, tanpa tautan.
      expect(h.sertifikat[1].status, isNull);
      expect(h.sertifikat[1].statusMentah, 'status_baru');
      expect(h.sertifikat[1].bisaDiunduh, isFalse);
    });

    test('order null dan sertifikat kosong', () {
      final h = HasilLacak.dariJson({
        'data': {
          'alat': {'nama': 'Termometer'},
          'perusahaan': null,
          'order_terakhir': null,
          'sertifikat': <Object>[],
        },
      });
      expect(h.orderTerakhir, isNull);
      expect(h.sertifikat, isEmpty);
      expect(h.namaPerusahaan, isNull);
      expect(h.alat.merekTipe, isNull);
    });

    test('tanpa data.alat = FormatException, bukan alat kosong', () {
      expect(
        () => HasilLacak.dariJson({'data': <String, dynamic>{}}),
        throwsFormatException,
      );
      expect(() => HasilLacak.dariJson({}), throwsFormatException);
    });
  });

  group('LayananLacak', () {
    test('kode dinormalkan, POST /lacak tanpa token', () async {
      final k = _api(200, _jawabanLengkap());
      final h = await LayananLacak(k.api).lacakKode('k7m2p-q9rt4');
      expect(h.alat.nama, 'Jangka Sorong Digital');
      final r = k.catatan.single as http.Request;
      expect(r.method, 'POST');
      expect(r.url.path, endsWith('/api/pelanggan/v1/lacak'));
      expect(jsonDecode(r.body), {'kode': 'K7M2PQ9RT4'});
      expect(r.headers.containsKey('Authorization'), isFalse);
      expect(r.headers.containsKey('X-Perusahaan-Id'), isFalse);
    });

    test('nomor seri + nomor order dikirim berdua', () async {
      final k = _api(200, _jawabanLengkap());
      await LayananLacak(
        k.api,
      ).lacakSeri(nomorSeri: ' SN 2201-0457 ', nomorOrder: 'ORD-2026-0142');
      final r = k.catatan.single as http.Request;
      expect(jsonDecode(r.body), {
        'nomor_seri': 'SN 2201-0457',
        'nomor_order': 'ORD-2026-0142',
      });
    });

    test('404 seragam', () async {
      final k = _api(404, {'kode': 'tidak_ditemukan'});
      await expectLater(
        LayananLacak(k.api).lacakKode('K7M2PQ9RT4'),
        throwsA(
          isA<GalatApi>()
              .having((e) => e.status, 'status', 404)
              .having((e) => e.kode, 'kode', 'tidak_ditemukan'),
        ),
      );
    });

    test('422 membawa galat per kolom', () async {
      final k = _api(422, {
        'message': 'Nomor order wajib diisi.',
        'errors': {
          'nomor_order': ['Nomor order wajib diisi bersama nomor seri.'],
        },
      });
      await expectLater(
        LayananLacak(k.api).lacakSeri(nomorSeri: 'SN 1', nomorOrder: ''),
        throwsA(
          isA<GalatApi>()
              .having((e) => e.status, 'status', 422)
              .having(
                (e) => e.isian['nomor_order'],
                'isian',
                'Nomor order wajib diisi bersama nomor seri.',
              ),
        ),
      );
    });

    test('429 terlalu sering', () async {
      final k = _api(429, {'message': 'Too Many Attempts.'});
      await expectLater(
        LayananLacak(k.api).lacakKode('K7M2PQ9RT4'),
        throwsA(isA<GalatApi>().having((e) => e.status, 'status', 429)),
      );
    });

    test(
      'unduh tautan bertanda tangan TANPA sesi walau api membawa token',
      () async {
        final pdf = Uint8List.fromList(utf8.encode('%PDF-1.7 isi'));
        final k = _api(200, pdf, jenis: 'application/pdf');
        k.api
          ..token = 'rahasia'
          ..perusahaanId = 3;
        final byte = await k.api.unduhTautan(
          'https://api.contoh.test/unduh?signature=abc',
        );
        expect(byte, pdf);
        final r = k.catatan.single;
        expect(r.url.toString(), 'https://api.contoh.test/unduh?signature=abc');
        expect(r.headers.containsKey('Authorization'), isFalse);
        expect(r.headers.containsKey('X-Perusahaan-Id'), isFalse);
      },
    );

    test('tautan bukan http(s) ditolak sebelum ada permintaan', () async {
      final k = _api(200, const <int>[]);
      await expectLater(
        k.api.unduhTautan('file:///etc/passwd'),
        throwsA(
          isA<GalatApi>().having((e) => e.kode, 'kode', 'tautan_tidak_sah'),
        ),
      );
      await expectLater(k.api.unduhTautan(''), throwsA(isA<GalatApi>()));
      expect(k.catatan, isEmpty);
    });

    test('tautan yang dijawab bukan PDF ditolak', () async {
      final k = _api(200, utf8.encode('<html>'), jenis: 'text/html');
      await expectLater(
        k.api.unduhTautan('https://api.contoh.test/unduh?signature=abc'),
        throwsA(
          isA<GalatApi>().having((e) => e.kode, 'kode', 'berkas_bukan_pdf'),
        ),
      );
    });

    test('ID berkas pratinjau negatif dan stabil', () {
      final a = LayananLacak.idBerkas('SDK/2025/11/0457');
      expect(a, isNegative);
      expect(LayananLacak.idBerkas('SDK/2025/11/0457'), a);
      expect(LayananLacak.idBerkas('SDK/2024/11/0311'), isNot(a));
    });
  });

  group('PenyimpanLacak', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    test('simpan, segarkan ke depan, hapus', () async {
      final p = PenyimpanLacak();
      expect(await p.baca(), isEmpty);
      await p.simpan('k7m2p-q9rt4', 'Jangka Sorong');
      await p.simpan('H3N8WX5Y2C', 'Termometer');
      await p.simpan('K7M2PQ9RT4', 'Jangka Sorong Digital');
      final daftar = await p.baca();
      expect(daftar.map((a) => a.kode), ['K7M2PQ9RT4', 'H3N8WX5Y2C']);
      expect(daftar.first.nama, 'Jangka Sorong Digital');

      await p.hapus('K7M2P-Q9RT4');
      expect((await p.baca()).map((a) => a.kode), ['H3N8WX5Y2C']);
      await p.hapus('H3N8WX5Y2C');
      expect(await p.baca(), isEmpty);
    });

    test('maksimal 20: yang paling lama dibuang', () async {
      final p = PenyimpanLacak();
      const abjad = KodeLacak.abjad;
      for (var i = 0; i < 25; i++) {
        await p.simpan('AAAAAAAA${abjad[i ~/ 10]}${abjad[i % 10]}', 'Alat $i');
      }
      final daftar = await p.baca();
      expect(daftar, hasLength(PenyimpanLacak.maks));
      expect(daftar.first.nama, 'Alat 24');
      expect(daftar.last.nama, 'Alat 5');
    });

    test('isi rusak atau kode tidak sah diabaikan', () async {
      FlutterSecureStorage.setMockInitialValues({
        'lacak.alat_tersimpan': jsonEncode([
          {'kode': 'K7M2PQ9RT4', 'nama': 'Sah'},
          {'kode': '0000000000', 'nama': 'Tidak sah'},
          'bukan peta',
        ]),
      });
      expect((await PenyimpanLacak().baca()).map((a) => a.nama), ['Sah']);
      FlutterSecureStorage.setMockInitialValues({
        'lacak.alat_tersimpan': '{rusak',
      });
      expect(await PenyimpanLacak().baca(), isEmpty);
    });
  });

  group('LacakAlatScreen', () {
    setUpAll(siapkanTesFitur);
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    Future<void> pasang(WidgetTester tester, LayananLacak layanan) async {
      layarHp(tester, lebar: 392, tinggi: 1400);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...overrideDasar(),
            layananLacakProvider.overrideWithValue(layanan),
          ],
          child: MaterialApp(
            theme: TemaSidik.terang,
            home: const LacakAlatScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder isian(String label) => find.descendant(
      of: find.widgetWithText(KolomIsian, label),
      matching: find.byType(TextField),
    );

    Future<void> lacak(WidgetTester tester) async {
      await tester.tap(find.text('Lacak'));
      await tester.pumpAndSettle();
    }

    testWidgets('kode tidak sah ditolak di HP, tanpa panggilan', (
      tester,
    ) async {
      final layanan = _LayananHitung();
      await pasang(tester, layanan);
      await tester.enterText(isian('Kode unik').first, 'K7M2P-Q9RT0');
      await lacak(tester);
      expect(find.textContaining('Kode berisi 10 huruf'), findsOneWidget);
      expect(layanan.panggilan, 0);
    });

    testWidgets('kode berhasil: hasil tampil dan tersimpan, lalu dihapus', (
      tester,
    ) async {
      await pasang(tester, LayananLacakContoh(jeda: Duration.zero));
      await tester.enterText(isian('Kode unik').first, 'k7m2p q9rt4');
      await lacak(tester);

      expect(find.text('Jangka Sorong Digital'), findsNWidgets(2));
      expect(find.text('Sedang dikalibrasi'), findsOneWidget);
      expect(find.text('SDK/2025/11/0457'), findsOneWidget);
      expect(find.text('Digantikan'), findsOneWidget);
      expect(find.text('Kode …Q9RT4'), findsOneWidget);
      expect(
        (await PenyimpanLacak().baca()).single.kode,
        LayananLacakContoh.kodeLengkap,
      );

      await tester.tap(
        find.byTooltip('Hapus Jangka Sorong Digital dari Alat tersimpan'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kode …Q9RT4'), findsNothing);
      expect(await PenyimpanLacak().baca(), isEmpty);
    });

    testWidgets('alat tanpa order dan sertifikat: keadaan kosong', (
      tester,
    ) async {
      await pasang(tester, LayananLacakContoh(jeda: Duration.zero));
      await tester.enterText(isian('Kode unik').first, 'H3N8W-X5Y2C');
      await lacak(tester);
      expect(
        find.text('Belum ada order kalibrasi untuk alat ini.'),
        findsOneWidget,
      );
      expect(find.text('Belum ada sertifikat'), findsOneWidget);
    });

    testWidgets('404 dan 429 dengan pesan jelas', (tester) async {
      await pasang(tester, LayananLacakContoh(jeda: Duration.zero));
      await tester.enterText(isian('Kode unik').first, 'AAAAA-BBBBB');
      await lacak(tester);
      expect(find.text('Alat tidak ditemukan'), findsOneWidget);
      expect(find.textContaining('Periksa lagi kode'), findsOneWidget);
      expect(await PenyimpanLacak().baca(), isEmpty);

      await tester.enterText(isian('Kode unik').first, 'ZZZZZ-ZZZZZ');
      await lacak(tester);
      expect(find.text('Terlalu sering mencoba'), findsOneWidget);
    });

    testWidgets('offline: panel tanpa koneksi dengan Coba lagi', (
      tester,
    ) async {
      await pasang(tester, _LayananOffline());
      await tester.enterText(isian('Kode unik').first, 'K7M2P-Q9RT4');
      await lacak(tester);
      expect(find.text('Tidak ada koneksi'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('mode nomor seri + order, 422 tampil di kolomnya', (
      tester,
    ) async {
      await pasang(tester, _Layanan422());
      await tester.tap(
        find.text('Nomor seri + nomor order'),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      await tester.enterText(isian('Nomor seri').first, 'SN 1');
      await tester.enterText(isian('Nomor order').first, 'X');
      await lacak(tester);
      expect(find.text('Nomor order tidak dikenali.'), findsOneWidget);
    });

    testWidgets('mode nomor seri + order berhasil, tidak disimpan', (
      tester,
    ) async {
      await pasang(tester, LayananLacakContoh(jeda: Duration.zero));
      await tester.tap(
        find.text('Nomor seri + nomor order'),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      await tester.enterText(isian('Nomor seri').first, 'SN 2201-0457');
      await tester.enterText(isian('Nomor order').first, 'ORD-2026-0142');
      await lacak(tester);
      expect(find.text('SDK/2025/11/0457'), findsOneWidget);
      expect(await PenyimpanLacak().baca(), isEmpty);
    });

    Future<void> bukaPdfPertama(WidgetTester tester) async {
      await tester.enterText(isian('Kode unik'), 'K7M2P-Q9RT4');
      await lacak(tester);
      await tester.tap(find.text('Buka PDF').first);
      await tester.pumpAndSettle();
    }

    testWidgets('unduh 404: muat ulang sekali lalu unduh dengan tautan baru', (
      tester,
    ) async {
      final l = _LayananUnduh([404]);
      await pasang(tester, l);
      await bukaPdfPertama(tester);
      expect(l.lacak, 2);
      expect(l.unduh, 2);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('unduh 404 kedua: pesan, tanpa muat ulang lagi', (
      tester,
    ) async {
      final l = _LayananUnduh([404, 404, 404]);
      await pasang(tester, l);
      await bukaPdfPertama(tester);
      expect(l.lacak, 2);
      expect(l.unduh, 2);
      expect(
        find.textContaining('PDF sertifikat belum bisa diunduh'),
        findsOneWidget,
      );
    });

    testWidgets('unduh 410: pesan dibatalkan, tanpa muat ulang', (
      tester,
    ) async {
      final l = _LayananUnduh([410]);
      await pasang(tester, l);
      await bukaPdfPertama(tester);
      expect(l.lacak, 1);
      expect(l.unduh, 1);
      expect(find.textContaining('sudah dibatalkan lab'), findsOneWidget);
    });

    testWidgets('ketuk alat tersimpan memuat ulang', (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'lacak.alat_tersimpan': jsonEncode([
          {'kode': 'K7M2PQ9RT4', 'nama': 'Jangka Sorong Digital'},
        ]),
      });
      await pasang(tester, LayananLacakContoh(jeda: Duration.zero));
      await tester.tap(find.text('Kode …Q9RT4'));
      await tester.pumpAndSettle();
      expect(find.text('SDK/2025/11/0457'), findsOneWidget);
    });
  });
}

class _LayananHitung extends LayananLacakContoh {
  _LayananHitung() : super(jeda: Duration.zero);

  int panggilan = 0;

  @override
  Future<HasilLacak> lacakKode(String kode) {
    panggilan++;
    return super.lacakKode(kode);
  }
}

class _LayananOffline extends LayananLacakContoh {
  _LayananOffline() : super(jeda: Duration.zero);

  @override
  Future<HasilLacak> lacakKode(String kode) async => throw GalatApi.jaringan();
}

class _Layanan422 extends LayananLacakContoh {
  _Layanan422() : super(jeda: Duration.zero);

  @override
  Future<HasilLacak> lacakSeri({
    required String nomorSeri,
    required String nomorOrder,
  }) async => throw const GalatApi(
    status: 422,
    pesan: 'Data tidak valid.',
    isian: {'nomor_order': 'Nomor order tidak dikenali.'},
  );
}

/// Unduhan menjawab status dari [gagal] berurutan, lalu berhasil.
class _LayananUnduh extends LayananLacakContoh {
  _LayananUnduh(this.gagal) : super(jeda: Duration.zero);

  final List<int> gagal;
  int lacak = 0;
  int unduh = 0;

  @override
  Future<HasilLacak> lacakKode(String kode) {
    lacak++;
    return super.lacakKode(kode);
  }

  @override
  Future<String> unduhDanBukaPdf(SertifikatLacak s) async {
    unduh++;
    if (unduh <= gagal.length) {
      throw GalatApi(
        status: gagal[unduh - 1],
        pesan: 'galat ${gagal[unduh - 1]}',
      );
    }
    return 'sertifikat.pdf';
  }
}
