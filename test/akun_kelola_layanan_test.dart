// Layanan dan sesi untuk edit profil, hapus akun, dan undangan anggota:
// jalur, metode, header, dan badan PERSIS kontrak server (`PATCH`/`DELETE
// /saya`, `POST /anggota/undangan`, `DELETE /anggota/undangan/{id}`), serta
// pemetaan galat server ke tampilan formulir.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:sidik_pelanggan/core/api_pelanggan.dart';
import 'package:sidik_pelanggan/core/konfigurasi.dart';
import 'package:sidik_pelanggan/core/penyimpan_cache.dart';
import 'package:sidik_pelanggan/core/penyimpan_pratinjau.dart';
import 'package:sidik_pelanggan/models/akun.dart';
import 'package:sidik_pelanggan/models/galat_formulir.dart';
import 'package:sidik_pelanggan/providers/sesi_provider.dart';
import 'package:sidik_pelanggan/services/layanan_pelanggan.dart';

import 'dukungan/dukungan.dart';

/// Penyimpan sesi yang gagal dibersihkan (mis. Keystore tidak bisa ditulis).
class _PenyimpanGagalHapus extends PenyimpanSesiMemori {
  _PenyimpanGagalHapus({
    super.tokenAwal,
    super.perusahaanAwal,
    super.penggunaAwal,
  });

  @override
  Future<void> hapus() async => throw const FileSystemException('gagal');
}

/// Folder PDF sertifikat yang gagal dibersihkan. [gagal] dinyalakan SETELAH
/// sesi dipulihkan: pemulihan sesi membersihkan folder tanpa menunggu hasilnya,
/// jadi galat di sana akan lolos sebagai galat async dan bukan bagian uji.
class _PratinjauGagalBersihkan extends PenyimpanPratinjauMemori {
  bool gagal = false;

  @override
  Future<void> bersihkan() async {
    await super.bersihkan();
    if (gagal) throw const FileSystemException('pratinjau gagal');
  }
}

/// Cache jawaban yang gagal dikosongkan.
class _CacheGagalHapusSemua extends PenyimpanCacheMemori {
  @override
  Future<void> hapusSemua() async =>
      throw const FileSystemException('cache gagal');
}

Map<String, dynamic> _akun({
  String nama = 'Budi Anggota',
  String? telepon = '081200000001',
  String? jabatan,
}) => {
  'id': 7,
  'nama': nama,
  'email': 'budi@contoh.test',
  'telepon': telepon,
  'jabatan': jabatan,
  'status': 'aktif',
  'butuh_verifikasi': false,
  'keanggotaan': [
    {'customer_id': 3, 'nama_perusahaan': 'PT Contoh', 'peran': 'pic_utama'},
  ],
};

const _hapusJawaban = {
  'message': 'Akun Anda sudah dihapus.',
  'data': {
    'dihapus': [
      'nama',
      'email',
      'nomor HP',
      'jabatan',
      'seluruh sesi & perangkat',
    ],
    'tetap_tersimpan': [
      'data perusahaan',
      'alat',
      'permintaan kalibrasi',
      'sertifikat',
    ],
  },
};

Future<http.Response> _json(Object isi, [int status = 200]) async =>
    http.Response(
      jsonEncode(isi),
      status,
      headers: {'content-type': 'application/json'},
    );

String _jalur(http.Request r) =>
    r.url.path.replaceFirst(Konfigurasi.prefix, '');

void main() {
  late List<http.Request> diterima;
  late PenyimpanCacheMemori cache;

  LayananPelanggan layanan(
    Future<http.Response> Function(http.Request r) jawab,
  ) {
    diterima = [];
    cache = PenyimpanCacheMemori();
    return LayananPelanggan(
      ApiPelanggan(
        klien: MockClient((r) {
          diterima.add(r);
          return jawab(r);
        }),
        token: 'tkn-uji',
        perusahaanId: 3,
        cache: cache,
        lingkupCache: 'u7',
        jedaUlang: const [],
      ),
    );
  }

  group('PATCH /saya', () {
    test('metode, jalur, header, dan akun terkini dari jawaban', () async {
      final akun = await layanan(
        (_) => _json({'data': _akun(nama: 'Budi Baru')}),
      ).perbaruiProfil(nama: 'Budi Baru');

      final r = diterima.single;
      expect(r.method, 'PATCH');
      expect(_jalur(r), '/saya');
      expect(r.headers['Authorization'], 'Bearer tkn-uji');
      expect(r.headers['X-Perusahaan-Id'], '3');
      expect(akun.nama, 'Budi Baru');
    });

    test('hanya kolom yang diisi yang dikirim, dipangkas spasinya', () async {
      await layanan(
        (_) => _json({'data': _akun()}),
      ).perbaruiProfil(nama: '  Budi Baru ', telepon: ' 0812 9999 ');

      expect(jsonDecode(diterima.single.body), {
        'nama': 'Budi Baru',
        'telepon': '0812 9999',
      });
    });

    test(
      'jabatan kosong dikirim sebagai null (menghapus); null tidak dikirim',
      () async {
        final l = layanan((_) => _json({'data': _akun()}));
        await l.perbaruiProfil(jabatan: '   ');
        expect(jsonDecode(diterima.last.body), {'jabatan': null});

        await l.perbaruiProfil(nama: 'Budi');
        expect(jsonDecode(diterima.last.body), {'nama': 'Budi'});
      },
    );

    test('cache GET /saya disegarkan agar layar offline tidak basi', () async {
      await layanan(
        (_) => _json({'data': _akun(nama: 'Budi Baru')}),
      ).perbaruiProfil(nama: 'Budi Baru');

      final kunci = cache.isi.keys.single;
      expect(kunci, endsWith('/saya'));
      final tersimpan = jsonDecode(cache.isi[kunci]!.isi) as Map;
      expect((tersimpan['data'] as Map)['nama'], 'Budi Baru');
    });

    test('422 membawa kalimat per kolom dan tidak mengubah cache', () async {
      final l = layanan(
        (_) => _json({
          'message': 'The given data was invalid.',
          'errors': {
            'telepon': ['Nomor HP tidak valid.'],
          },
        }, 422),
      );

      await expectLater(
        l.perbaruiProfil(telepon: 'abc'),
        throwsA(
          isA<GalatApi>()
              .having((e) => e.status, 'status', 422)
              .having(
                (e) => e.isian['telepon'],
                'telepon',
                'Nomor HP tidak valid.',
              ),
        ),
      );
      expect(cache.isi, isEmpty);
    });

    test('tidak pernah diulang otomatis saat jaringan putus', () async {
      final l = layanan((_) => throw const SocketException('putus'));

      await expectLater(
        l.perbaruiProfil(nama: 'Budi'),
        throwsA(isA<GalatApi>().having((e) => e.jaringan, 'jaringan', isTrue)),
      );
      expect(diterima, hasLength(1));
    });
  });

  group('DELETE /saya', () {
    test(
      'badan membawa sandi dan konfirmasi; jawaban dibaca apa adanya',
      () async {
        final hasil = await layanan(
          (_) => _json(_hapusJawaban),
        ).hapusAkun(sandi: 'sandi-rahasia-1', konfirmasi: true);

        final r = diterima.single;
        expect(r.method, 'DELETE');
        expect(_jalur(r), '/saya');
        expect(r.headers['Authorization'], 'Bearer tkn-uji');
        expect(jsonDecode(r.body), {
          'sandi': 'sandi-rahasia-1',
          'konfirmasi': true,
        });
        expect(hasil.pesan, 'Akun Anda sudah dihapus.');
        expect(hasil.dihapus, contains('nomor HP'));
        expect(hasil.tetapTersimpan, contains('sertifikat'));
      },
    );

    test('sandi salah: 422 dengan kode sandi_salah dan pesan server', () async {
      final l = layanan(
        (_) => _json({
          'kode': 'sandi_salah',
          'message': 'Sandi tidak cocok. Akun tidak jadi dihapus.',
        }, 422),
      );

      await expectLater(
        l.hapusAkun(sandi: 'salah', konfirmasi: true),
        throwsA(
          isA<GalatApi>()
              .having((e) => e.kode, 'kode', 'sandi_salah')
              .having(
                (e) => e.pesan,
                'pesan',
                'Sandi tidak cocok. Akun tidak jadi dihapus.',
              ),
        ),
      );
    });

    test('HasilHapusAkun tahan jawaban tanpa data atau bukan daftar', () {
      final kosong = HasilHapusAkun.dariJson(const {});
      expect(kosong.pesan, isEmpty);
      expect(kosong.dihapus, isEmpty);
      expect(kosong.tetapTersimpan, isEmpty);

      final aneh = HasilHapusAkun.dariJson(const {
        'data': {'dihapus': 'nama', 'tetap_tersimpan': null},
      });
      expect(aneh.dihapus, isEmpty);
      expect(aneh.tetapTersimpan, isEmpty);
    });
  });

  group('undangan anggota', () {
    test(
      'POST /anggota/undangan: badan, header, dan undangan dari jawaban',
      () async {
        final u = await layanan(
          (_) => _json({
            'message': 'Undangan dikirim ke rina@contoh.test.',
            'data': {
              'id': 41,
              'email': 'rina@contoh.test',
              'peran': 'pic_utama',
              'kedaluwarsa_pada': '2026-12-09T10:00:00+07:00',
            },
          }, 201),
        ).undangAnggota(email: '  rina@contoh.test ', peran: 'pic_utama');

        final r = diterima.single;
        expect(r.method, 'POST');
        expect(_jalur(r), '/anggota/undangan');
        expect(r.headers['X-Perusahaan-Id'], '3');
        expect(jsonDecode(r.body), {
          'email': 'rina@contoh.test',
          'peran': 'pic_utama',
        });
        expect(u.id, 41);
        expect(u.email, 'rina@contoh.test');
        expect(u.labelPeran, 'PIC utama');
        expect(u.kedaluwarsa, isNotNull);
      },
    );

    test(
      '403 bukan_pic_utama dan 422 email membawa kode dan isian server',
      () async {
        await expectLater(
          layanan(
            (_) => _json({
              'kode': 'bukan_pic_utama',
              'message': 'Hanya PIC utama perusahaan yang bisa melakukan ini.',
            }, 403),
          ).undangAnggota(email: 'a@b.co', peran: 'staf'),
          throwsA(
            isA<GalatApi>()
                .having((e) => e.status, 'status', 403)
                .having((e) => e.kode, 'kode', 'bukan_pic_utama'),
          ),
        );

        await expectLater(
          layanan(
            (_) => _json({
              'message': 'Orang ini sudah jadi anggota aktif.',
              'errors': {
                'email': ['Orang ini sudah jadi anggota aktif.'],
              },
            }, 422),
          ).undangAnggota(email: 'a@b.co', peran: 'staf'),
          throwsA(
            isA<GalatApi>().having(
              (e) => e.isian['email'],
              'email',
              'Orang ini sudah jadi anggota aktif.',
            ),
          ),
        );
      },
    );

    test(
      'DELETE /anggota/undangan/{id}: jalur memuat id, tanpa badan',
      () async {
        await layanan(
          (_) => _json({'message': 'Undangan dibatalkan.'}),
        ).batalkanUndangan(41);

        final r = diterima.single;
        expect(r.method, 'DELETE');
        expect(_jalur(r), '/anggota/undangan/41');
        expect(r.body, isEmpty);
      },
    );

    test(
      'batal: 404 selalu satu kalimat umum, bukan pesan framework',
      () async {
        await expectLater(
          layanan(
            (_) => _json({
              'message': 'No query results for model [UndanganPelanggan].',
            }, 404),
          ).batalkanUndangan(99),
          throwsA(
            isA<GalatApi>()
                .having((e) => e.status, 'status', 404)
                .having((e) => e.pesan, 'pesan', ApiPelanggan.pesan404),
          ),
        );
      },
    );
  });

  group('galatFormulir', () {
    const kolom = {'sandi', 'konfirmasi'};

    test('429 jadi satu kalimat tetap, apa pun kalimat server', () {
      final g = galatFormulir(
        const GalatApi(status: 429, pesan: 'Coba lagi dalam 32 detik.'),
        kolom: kolom,
      );
      expect(g.umum, pesanTerlaluSering);
      expect(g.isian, isEmpty);
    });

    test('kode dipetakan ke kolom lewat kodeKeKolom', () {
      final g = galatFormulir(
        const GalatApi(
          status: 422,
          kode: 'sandi_salah',
          pesan: 'Sandi tidak cocok. Akun tidak jadi dihapus.',
        ),
        kolom: kolom,
        kodeKeKolom: const {'sandi_salah': 'sandi'},
      );
      expect(g.isian, {'sandi': 'Sandi tidak cocok. Akun tidak jadi dihapus.'});
      expect(g.umum, isNull);
    });

    test('isian server hanya yang kolomnya digambar layar', () {
      final g = galatFormulir(
        const GalatApi(
          status: 422,
          pesan: 'invalid',
          isian: {'konfirmasi': 'Wajib dicentang.', 'lain': 'tak ada kolomnya'},
        ),
        kolom: kolom,
      );
      expect(g.isian, {'konfirmasi': 'Wajib dicentang.'});
      expect(g.umum, isNull);
    });

    test(
      'isian di luar kolom, 403, 404, dan jaringan jatuh ke kalimat umum',
      () {
        final tanpaKolom = galatFormulir(
          const GalatApi(
            status: 422,
            pesan: 'Data tidak valid.',
            isian: {'lain': 'x'},
          ),
          kolom: kolom,
        );
        expect(tanpaKolom.umum, 'Data tidak valid.');
        expect(tanpaKolom.isian, isEmpty);

        final pic = galatFormulir(
          const GalatApi(
            status: 403,
            kode: 'bukan_pic_utama',
            pesan: 'Hanya PIC utama perusahaan yang bisa melakukan ini.',
          ),
          kolom: kolom,
        );
        expect(pic.umum, 'Hanya PIC utama perusahaan yang bisa melakukan ini.');

        final hilang = galatFormulir(
          const GalatApi(status: 404, pesan: ApiPelanggan.pesan404),
          kolom: kolom,
        );
        expect(hilang.umum, ApiPelanggan.pesan404);

        final putus = galatFormulir(
          const GalatApi(status: 0, pesan: 'Tidak ada sambungan.'),
          kolom: kolom,
        );
        expect(putus.umum, 'Tidak ada sambungan.');
      },
    );
  });

  group('SesiController', () {
    late PenyimpanSesiMemori penyimpan;

    /// Container dengan sesi tersimpan, server palsu [jawab], dan sesi sudah
    /// dipulihkan lewat `GET /saya`. [gagalHapus]: penyimpan sesi melempar
    /// saat dibersihkan. [pratinjau] dan [cache]: pengganti penyimpan PDF
    /// sertifikat dan cache jawaban.
    Future<ProviderContainer> siap(
      Future<http.Response> Function(http.Request r) jawab, {
      bool gagalHapus = false,
      PenyimpanPratinjau? pratinjau,
      PenyimpanCache? cache,
    }) async {
      diterima = [];
      penyimpan =
          (gagalHapus ? _PenyimpanGagalHapus.new : PenyimpanSesiMemori.new)(
            tokenAwal: 'tkn-uji',
            perusahaanAwal: 3,
            penggunaAwal: 7,
          );
      final api = ApiPelanggan(
        klien: MockClient((r) {
          diterima.add(r);
          if (r.method == 'GET' && _jalur(r) == '/saya') {
            return _json({'data': _akun()});
          }
          return jawab(r);
        }),
        jedaUlang: const [],
      );
      final c = ProviderContainer(
        overrides: overrideDasar(
          sesi: penyimpan,
          pratinjau: pratinjau,
          cache: cache,
          tambahan: [apiProvider.overrideWithValue(api)],
        ),
      );
      addTearDown(c.dispose);
      await c.read(sesiProvider.future);
      return c;
    }

    test('perbaruiProfil: nama baru langsung ada di sesi', () async {
      final c = await siap((_) => _json({'data': _akun(nama: 'Budi Baru')}));

      await c.read(sesiProvider.notifier).perbaruiProfil(nama: 'Budi Baru');

      expect(c.read(sesiProvider).value?.akun.nama, 'Budi Baru');
      expect(c.read(sesiProvider).value?.perusahaanId, 3);
      expect(penyimpan.tokenAwal, 'tkn-uji');
    });

    test('perbaruiProfil gagal: galat dilempar, sesi tidak berubah', () async {
      final c = await siap(
        (_) => _json({
          'message': 'invalid',
          'errors': {
            'nama': ['Nama terlalu pendek.'],
          },
        }, 422),
      );

      await expectLater(
        c.read(sesiProvider.notifier).perbaruiProfil(nama: 'B'),
        throwsA(isA<GalatApi>()),
      );

      expect(c.read(sesiProvider).value?.akun.nama, 'Budi Anggota');
    });

    test(
      'hapusAkun berhasil: sesi dan token lokal dibuang, tanpa /auth/keluar',
      () async {
        final c = await siap((_) => _json(_hapusJawaban));

        final hasil = await c
            .read(sesiProvider.notifier)
            .hapusAkun(sandi: 'sandi-rahasia-1', konfirmasi: true);

        expect(hasil.tetapTersimpan, contains('sertifikat'));
        expect(c.read(sesiProvider).value, isNull);
        expect(penyimpan.tokenAwal, isNull);
        expect(penyimpan.penggunaAwal, isNull);
        // Token sudah dicabut server: memanggil keluar hanya menghasilkan 401.
        expect(
          diterima.where((r) => _jalur(r).startsWith('/auth/keluar')),
          isEmpty,
        );
      },
    );

    test('hapusAkun berhasil: banner "sesi berakhir" dibersihkan', () async {
      final c = await siap((_) => _json(_hapusJawaban));
      c.read(sesiBerakhirProvider.notifier).atur(true);

      await c
          .read(sesiProvider.notifier)
          .hapusAkun(sandi: 'sandi-rahasia-1', konfirmasi: true);

      expect(c.read(sesiBerakhirProvider), isFalse);
    });

    test('hapusAkun: penyimpanan gagal dibersihkan, hasil tetap kembali dan '
        'sesi memori dibuang', () async {
      final c = await siap((_) => _json(_hapusJawaban), gagalHapus: true);

      final hasil = await c
          .read(sesiProvider.notifier)
          .hapusAkun(sandi: 'sandi-rahasia-1', konfirmasi: true);

      expect(hasil.tetapTersimpan, contains('sertifikat'));
      expect(c.read(sesiProvider).value, isNull);
      expect(c.read(apiProvider).token, isNull);
      expect(c.read(apiProvider).perusahaanId, isNull);
    });

    test('hapusAkun: token gagal dihapus, PDF sertifikat dan cache tetap '
        'dibuang dari HP', () async {
      final pratinjau = PenyimpanPratinjauMemori();
      final cache = PenyimpanCacheMemori();
      final c = await siap(
        (_) => _json(_hapusJawaban),
        gagalHapus: true,
        pratinjau: pratinjau,
        cache: cache,
      );
      await cache.simpan('kunci-uji', '{"x":1}');
      final sebelum = pratinjau.dibersihkan;

      await c
          .read(sesiProvider.notifier)
          .hapusAkun(sandi: 'sandi-rahasia-1', konfirmasi: true);

      expect(pratinjau.dibersihkan, sebelum + 1);
      expect(cache.isi, isEmpty);
    });

    test('hapusAkun: PDF sertifikat gagal dibuang, cache dan sesi memori '
        'tetap dibuang, hasil tetap kembali', () async {
      final pratinjau = _PratinjauGagalBersihkan();
      final cache = PenyimpanCacheMemori();
      final c = await siap(
        (_) => _json(_hapusJawaban),
        pratinjau: pratinjau,
        cache: cache,
      );
      await cache.simpan('kunci-uji', '{"x":1}');
      pratinjau.gagal = true;

      final hasil = await c
          .read(sesiProvider.notifier)
          .hapusAkun(sandi: 'sandi-rahasia-1', konfirmasi: true);

      expect(hasil.tetapTersimpan, contains('sertifikat'));
      expect(cache.isi, isEmpty);
      expect(penyimpan.tokenAwal, isNull);
      expect(c.read(sesiProvider).value, isNull);
      expect(c.read(apiProvider).token, isNull);
    });

    test('hapusAkun: cache gagal dikosongkan, token, PDF sertifikat, dan '
        'sesi memori tetap dibuang, hasil tetap kembali', () async {
      final pratinjau = PenyimpanPratinjauMemori();
      final c = await siap(
        (_) => _json(_hapusJawaban),
        pratinjau: pratinjau,
        cache: _CacheGagalHapusSemua(),
      );
      final sebelum = pratinjau.dibersihkan;

      final hasil = await c
          .read(sesiProvider.notifier)
          .hapusAkun(sandi: 'sandi-rahasia-1', konfirmasi: true);

      expect(hasil.tetapTersimpan, contains('sertifikat'));
      expect(penyimpan.tokenAwal, isNull);
      expect(pratinjau.dibersihkan, sebelum + 1);
      expect(c.read(sesiProvider).value, isNull);
      expect(c.read(apiProvider).token, isNull);
    });

    test('keluar: token gagal dihapus, galat pertama dilempar tetapi PDF, '
        'cache, dan sesi memori tetap dibuang', () async {
      final pratinjau = PenyimpanPratinjauMemori();
      final cache = PenyimpanCacheMemori();
      final c = await siap(
        (_) => _json({'message': 'ok'}),
        gagalHapus: true,
        pratinjau: pratinjau,
        cache: cache,
      );
      await cache.simpan('kunci-uji', '{"x":1}');
      final sebelum = pratinjau.dibersihkan;

      await expectLater(
        c.read(sesiProvider.notifier).keluar(),
        throwsA(isA<FileSystemException>()),
      );

      expect(pratinjau.dibersihkan, sebelum + 1);
      expect(cache.isi, isEmpty);
      expect(c.read(sesiProvider).value, isNull);
      expect(c.read(apiProvider).token, isNull);
    });

    test('sesi berakhir (401): galat I/O lokal tidak lolos sebagai galat async, '
        'PDF dibuang, cache TETAP', () async {
      final pratinjau = PenyimpanPratinjauMemori();
      final cache = PenyimpanCacheMemori();
      final c = await siap(
        (_) => _json(_hapusJawaban),
        gagalHapus: true,
        pratinjau: pratinjau,
        cache: cache,
      );
      await cache.simpan('kunci-uji', '{"x":1}');
      final sebelum = pratinjau.dibersihkan;

      c.read(apiProvider).saatTokenDitolak!();
      // Biarkan pembersihan tanpa-tunggu itu selesai; galat yang lolos akan
      // menggagalkan tes ini sebagai galat async tak tertangkap.
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(c.read(sesiProvider).value, isNull);
      expect(c.read(sesiBerakhirProvider), isTrue);
      expect(pratinjau.dibersihkan, sebelum + 1);
      expect(cache.isi, isNotEmpty);
    });

    test('hapusAkun gagal: sesi dan token lokal TETAP', () async {
      final c = await siap(
        (_) => _json({
          'kode': 'sandi_salah',
          'message': 'Sandi tidak cocok. Akun tidak jadi dihapus.',
        }, 422),
      );

      await expectLater(
        c
            .read(sesiProvider.notifier)
            .hapusAkun(sandi: 'salah', konfirmasi: true),
        throwsA(isA<GalatApi>().having((e) => e.kode, 'kode', 'sandi_salah')),
      );

      expect(c.read(sesiProvider).value, isNotNull);
      expect(penyimpan.tokenAwal, 'tkn-uji');
    });
  });
}
