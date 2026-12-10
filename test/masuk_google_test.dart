// "Masuk dengan Google" (keputusan pemilik 4 Des 2026): tombol hanya ada bila
// Firebase hidup, alur Google -> server Sidik memakai penyimpanan sesi yang
// sama dengan masuk email, dan sesi Firebase/Google selalu dibuang sesudahnya.
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:sidik_pelanggan/core/api_pelanggan.dart';
import 'package:sidik_pelanggan/core/tema/tema_sidik.dart';
import 'package:sidik_pelanggan/providers/sesi_provider.dart';
import 'package:sidik_pelanggan/screens/auth/masuk_screen.dart';
import 'package:sidik_pelanggan/screens/auth/menunggu_persetujuan_screen.dart';
import 'package:sidik_pelanggan/services/masuk_google.dart';
import 'package:sidik_pelanggan/screens/auth/tombol_google.dart';

import 'dukungan/dukungan.dart';

class _GooglePalsu implements PenyediaGoogle {
  _GooglePalsu({this.tersedia = true, this.galat});

  @override
  final bool tersedia;

  /// Dilempar oleh [ambilIdToken] bila diisi.
  final GalatMasukGoogle? galat;
  int diminta = 0;
  int dikeluarkan = 0;

  @override
  Future<String> ambilIdToken() async {
    diminta++;
    if (galat != null) throw galat!;
    return 'firebase-id-token-uji';
  }

  @override
  Future<void> keluar() async => dikeluarkan++;
}

const _akun = <String, dynamic>{
  'id': 7,
  'nama': 'Budi Anggota',
  'email': 'budi@contoh.test',
  'telepon': '081200000001',
  'jabatan': 'Staf Mutu',
  'status': 'aktif',
  'butuh_verifikasi': false,
  'keanggotaan': [
    {'customer_id': 3, 'nama_perusahaan': 'PT Contoh', 'peran': 'pic_utama'},
  ],
};

class _Uji {
  _Uji(this.google, Future<http.Response> Function(http.Request) jawab)
    : klien = MockClient((r) {
        permintaan.add(r);
        return jawab(r);
      });

  final _GooglePalsu google;
  final MockClient klien;
  static final permintaan = <http.Request>[];
  final sesi = PenyimpanSesiMemori();

  Future<void> pasang(WidgetTester tester) async {
    permintaan.clear();
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrideDasar(
          sesi: sesi,
          tambahan: [
            apiProvider.overrideWithValue(ApiPelanggan(klien: klien)),
            penyediaGoogleProvider.overrideWithValue(google),
          ],
        ),
        child: MaterialApp(theme: TemaSidik.terang, home: const MasukScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> ketukGoogle(WidgetTester tester) async {
    final tombol = find.text(TombolGoogle.label);
    await tester.ensureVisible(tombol);
    await tester.tap(tombol);
    await tester.pumpAndSettle();
  }

  ProviderContainer wadah(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(MasukScreen)));
}

http.Response _json(int status, Object isi) => http.Response(
  jsonEncode(isi),
  status,
  headers: {'content-type': 'application/json'},
);

Future<http.Response> _tidakDipanggil(http.Request r) async =>
    throw StateError('tidak boleh ada panggilan: ${r.url}');

void main() {
  group('tombol', () {
    testWidgets('tanpa konfigurasi Firebase: tombol tidak ada', (tester) async {
      await _Uji(_GooglePalsu(tersedia: false), _tidakDipanggil).pasang(tester);
      expect(find.byType(TombolGoogle), findsNothing);
      expect(find.text('atau'), findsNothing);
      // Masuk email tetap seperti sebelumnya.
      expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
    });

    testWidgets('penyedia bawaan di luar HP (CI/test) tidak tersedia', (
      tester,
    ) async {
      expect(PenyediaGoogleFirebase().tersedia, isFalse);
      expect(
        PenyediaGoogleFirebase(firebaseHidup: () => true).tersedia,
        Platform.isAndroid || Platform.isIOS,
      );
    });

    testWidgets('dengan konfigurasi: tombol bermerek Google tampil', (
      tester,
    ) async {
      await _Uji(_GooglePalsu(), _tidakDipanggil).pasang(tester);
      expect(find.byType(TombolGoogle), findsOneWidget);
      expect(find.text('Masuk dengan Google'), findsOneWidget);
      expect(find.image(const AssetImage(TombolGoogle.aset)), findsOneWidget);
    });
  });

  group('alur', () {
    testWidgets('sukses: token server disimpan, Firebase dikeluarkan', (
      tester,
    ) async {
      final uji = _Uji(
        _GooglePalsu(),
        (r) async => _json(200, {
          'data': {'token': 'token-sidik-1', 'user': _akun},
        }),
      );
      await uji.pasang(tester);
      await uji.ketukGoogle(tester);

      expect(_Uji.permintaan, hasLength(1));
      final r = _Uji.permintaan.single;
      expect(r.method, 'POST');
      expect(r.url.path, endsWith('/api/pelanggan/v1/masuk/google'));
      expect(r.headers['authorization'], isNull);
      expect(jsonDecode(r.body), {'id_token': 'firebase-id-token-uji'});

      expect(await uji.sesi.token(), 'token-sidik-1');
      final sesi = uji.wadah(tester).read(sesiProvider).value;
      expect(sesi?.akun.id, 7);
      expect(sesi?.perusahaanId, 3);
      expect(uji.google.dikeluarkan, 1);
    });

    testWidgets('403 akun_belum_terdaftar: pesan jelas, tanpa sesi', (
      tester,
    ) async {
      final uji = _Uji(
        _GooglePalsu(),
        (r) async => _json(403, {
          'kode': 'akun_belum_terdaftar',
          'message': 'Akun tidak ditemukan.',
        }),
      );
      await uji.pasang(tester);
      await uji.ketukGoogle(tester);

      expect(
        find.text('Email ini belum terdaftar. Minta undangan ke lab.'),
        findsOneWidget,
      );
      expect(await uji.sesi.token(), isNull);
      expect(uji.wadah(tester).read(sesiProvider).value, isNull);
      expect(uji.google.dikeluarkan, 1);
    });

    testWidgets('202 menunggu_persetujuan: layar menunggu, tanpa token', (
      tester,
    ) async {
      final uji = _Uji(
        _GooglePalsu(),
        (r) async => _json(202, {
          'status': 'menunggu_persetujuan',
          'pesan': 'Akun dibuat, menunggu persetujuan admin.',
        }),
      );
      await uji.pasang(tester);
      await uji.ketukGoogle(tester);

      expect(find.byType(MenungguPersetujuanScreen), findsOneWidget);
      expect(find.text(MenungguPersetujuanScreen.judul), findsOneWidget);
      expect(find.text(MenungguPersetujuanScreen.isi), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.text('Keluar'), findsOneWidget);
      expect(await uji.sesi.token(), isNull);
      expect(uji.wadah(tester).read(sesiProvider).value, isNull);
      expect(uji.google.dikeluarkan, 1);
    });

    testWidgets('menunggu → Coba lagi mengulang Google; disetujui = masuk', (
      tester,
    ) async {
      var disetujui = false;
      final uji = _Uji(
        _GooglePalsu(),
        (r) async => disetujui
            ? _json(200, {
                'data': {'token': 'token-sidik-2', 'user': _akun},
              })
            : _json(202, {'status': 'menunggu_persetujuan', 'pesan': 'x'}),
      );
      await uji.pasang(tester);
      await uji.ketukGoogle(tester);

      // Masih menunggu: Coba lagi = Google + server lagi, tetap tanpa token.
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(uji.google.diminta, 2);
      expect(_Uji.permintaan, hasLength(2));
      expect(find.byType(MenungguPersetujuanScreen), findsOneWidget);
      expect(await uji.sesi.token(), isNull);

      // Admin menghubungkan akun ke perusahaan → Coba lagi memulai sesi.
      disetujui = true;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(uji.google.diminta, 3);
      expect(await uji.sesi.token(), 'token-sidik-2');
      expect(uji.wadah(tester).read(sesiProvider).value?.perusahaanId, 3);
    });

    testWidgets('menunggu → Keluar kembali ke formulir masuk', (tester) async {
      final uji = _Uji(
        _GooglePalsu(),
        (r) async => _json(202, {'status': 'menunggu_persetujuan'}),
      );
      await uji.pasang(tester);
      await uji.ketukGoogle(tester);
      expect(find.byType(MenungguPersetujuanScreen), findsOneWidget);

      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(find.byType(MenungguPersetujuanScreen), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
      expect(await uji.sesi.token(), isNull);
    });

    testWidgets('dibatalkan pengguna: diam, tanpa panggilan server', (
      tester,
    ) async {
      final uji = _Uji(
        _GooglePalsu(galat: const GalatMasukGoogle(JenisGalatGoogle.batal)),
        _tidakDipanggil,
      );
      await uji.pasang(tester);
      await uji.ketukGoogle(tester);

      expect(_Uji.permintaan, isEmpty);
      expect(find.byIcon(Icons.error_outline), findsNothing);
      expect(uji.google.dikeluarkan, 1);
      // Tombol aktif lagi.
      final t = tester.widget<TombolGoogle>(find.byType(TombolGoogle));
      expect(t.sibuk, isFalse);
    });

    testWidgets('server tak terjangkau: pesan jaringan', (tester) async {
      final uji = _Uji(
        _GooglePalsu(),
        (r) async => throw const SocketException('putus'),
      );
      await uji.pasang(tester);
      await uji.ketukGoogle(tester);

      expect(find.text(GalatApi.jaringan().pesan), findsOneWidget);
      expect(await uji.sesi.token(), isNull);
      expect(uji.google.dikeluarkan, 1);
    });

    testWidgets('Google tak terjangkau: pesan jaringan Google', (tester) async {
      final uji = _Uji(
        _GooglePalsu(galat: const GalatMasukGoogle(JenisGalatGoogle.jaringan)),
        _tidakDipanggil,
      );
      await uji.pasang(tester);
      await uji.ketukGoogle(tester);

      expect(
        find.text(const GalatMasukGoogle(JenisGalatGoogle.jaringan).pesan),
        findsOneWidget,
      );
      expect(_Uji.permintaan, isEmpty);
    });
  });

  group('pemetaan galat plugin', () {
    test('google_sign_in', () {
      GalatMasukGoogle g(GoogleSignInExceptionCode c) =>
          PenyediaGoogleFirebase.dariGoogle(GoogleSignInException(code: c));
      expect(
        g(GoogleSignInExceptionCode.canceled).jenis,
        JenisGalatGoogle.batal,
      );
      expect(
        g(GoogleSignInExceptionCode.clientConfigurationError).jenis,
        JenisGalatGoogle.konfigurasi,
      );
      expect(
        g(GoogleSignInExceptionCode.interrupted).jenis,
        JenisGalatGoogle.lain,
      );
    });

    test('firebase_auth', () {
      GalatMasukGoogle f(String kode) => PenyediaGoogleFirebase.dariFirebase(
        FirebaseAuthException(code: kode),
      );
      expect(f('network-request-failed').jenis, JenisGalatGoogle.jaringan);
      expect(f('operation-not-allowed').jenis, JenisGalatGoogle.konfigurasi);
      expect(f('user-disabled').jenis, JenisGalatGoogle.lain);
    });

    test('pesan tidak membocorkan rincian teknis', () {
      for (final j in JenisGalatGoogle.values) {
        final p = GalatMasukGoogle(j, 'clientConfigurationError: SHA-1').pesan;
        expect(p, isNot(contains('SHA')));
      }
    });
  });
}
