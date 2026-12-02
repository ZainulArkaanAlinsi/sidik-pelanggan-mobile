// Tiga layar kelola akun (ubah profil, hapus akun, undang anggota) dan kartu
// undangan dengan "Batalkan undangan". Setiap layar diuji pada keadaan awal,
// memuat, sukses, galat server, dan pemeriksaan lokal, lewat layanan palsu:
// yang diperiksa adalah apa yang dikirim layar dan apa yang tampil.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:sidik_pelanggan/core/api_pelanggan.dart';
import 'package:sidik_pelanggan/models/akun.dart';
import 'package:sidik_pelanggan/models/anggota.dart';
import 'package:sidik_pelanggan/models/galat_formulir.dart';
import 'package:sidik_pelanggan/providers/data_provider.dart';
import 'package:sidik_pelanggan/providers/sesi_provider.dart';
import 'package:sidik_pelanggan/screens/akun/edit_profil_screen.dart';
import 'package:sidik_pelanggan/screens/akun/hapus_akun_screen.dart';
import 'package:sidik_pelanggan/screens/akun/kartu_undangan_menunggu.dart';
import 'package:sidik_pelanggan/screens/akun/undang_anggota_screen.dart';
import 'package:sidik_pelanggan/widgets/kolom_isian.dart';
import 'package:sidik_pelanggan/widgets/tombol_sidik.dart';

import 'dukungan/dukungan.dart';
import 'dukungan/fixture_fitur.dart';
import 'dukungan/layar_uji.dart';

const _hasilHapus = HasilHapusAkun(
  pesan: 'Akun Anda sudah dihapus.',
  dihapus: ['nama', 'email', 'nomor HP'],
  tetapTersimpan: ['data perusahaan', 'sertifikat'],
);

/// Layanan yang mencatat tulisan dan bisa ditahan ([tahan]) atau digagalkan
/// ([galat]).
class _Palsu extends LayananUji {
  _Palsu({this.galat, this.tahan});

  final GalatApi? galat;
  final Completer<void>? tahan;

  final profil = <({String? nama, String? telepon, String? jabatan})>[];
  final hapus = <({String sandi, bool konfirmasi})>[];
  final undang = <({String email, String peran})>[];
  final batal = <int>[];

  Future<void> _giliran() async {
    await tahan?.future;
    if (galat != null) throw galat!;
  }

  @override
  Future<Akun> perbaruiProfil({
    String? nama,
    String? telepon,
    String? jabatan,
  }) async {
    profil.add((nama: nama, telepon: telepon, jabatan: jabatan));
    await _giliran();
    return Akun.dariJson({
      ..._akunJson,
      'nama': nama ?? _akunJson['nama'],
      'telepon': telepon ?? _akunJson['telepon'],
      'jabatan': jabatan ?? _akunJson['jabatan'],
    });
  }

  @override
  Future<HasilHapusAkun> hapusAkun({
    required String sandi,
    required bool konfirmasi,
  }) async {
    hapus.add((sandi: sandi, konfirmasi: konfirmasi));
    await _giliran();
    return _hasilHapus;
  }

  @override
  Future<UndanganMenunggu> undangAnggota({
    required String email,
    required String peran,
  }) async {
    undang.add((email: email.trim(), peran: peran));
    await _giliran();
    return UndanganMenunggu(id: 41, email: email.trim(), peran: peran);
  }

  @override
  Future<void> batalkanUndangan(int idUndangan) async {
    batal.add(idUndangan);
    await _giliran();
  }
}

const _akunJson = <String, dynamic>{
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

Sesi _sesi() => Sesi(akun: Akun.dariJson(_akunJson), perusahaanId: 3);

/// Berapa kali [anggotaProvider] dibangun: naik tiap `invalidate`.
class _CatatAnggota {
  int dibangun = 0;

  Override get override => anggotaProvider.overrideWith((ref) {
    dibangun++;
    return const DaftarAnggota(
      anggota: [],
      undangan: [],
      maksAnggota: 0,
      peranSaya: 'pic_utama',
    );
  });
}

/// Induk dengan tombol "buka" yang mendorong [layar]: menutup layar dan
/// snackbar sesudahnya bisa diamati.
Widget _induk(Widget layar, _Palsu palsu, {_CatatAnggota? anggota}) => bungkus(
  Builder(
    builder: (context) => Scaffold(
      body: TextButton(
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => layar)),
        child: const Text('buka'),
      ),
    ),
  ),
  override: overrideDasar(
    tambahan: [
      layananProvider.overrideWithValue(palsu),
      sesiTetap(_sesi()),
      ?anggota?.override,
    ],
  ),
);

Future<void> _buka(
  WidgetTester tester,
  Widget layar,
  _Palsu palsu, {
  _CatatAnggota? anggota,
}) async {
  layarHp(tester, tinggi: 1400);
  await tester.pumpWidget(_induk(layar, palsu, anggota: anggota));
  // Di aplikasi, sesi sudah dipulihkan gerbang sebelum layar mana pun dibuka.
  ProviderScope.containerOf(
    tester.element(find.text('buka')),
  ).read(sesiProvider);
  await tester.pump();
  await tester.tap(find.text('buka'));
  await tester.pumpAndSettle();
}

Finder _isian(String label) => find.descendant(
  of: find.widgetWithText(KolomIsian, label),
  matching: find.byType(TextField),
);

Future<void> _ketik(WidgetTester tester, String label, String nilai) async {
  await tester.enterText(_isian(label), nilai);
  await tester.pump();
}

TombolSidik _tombol(WidgetTester tester, String label) =>
    tester.widget<TombolSidik>(find.widgetWithText(TombolSidik, label));

Future<void> _tekan(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(TombolSidik, label));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(siapkanTesFitur);

  group('EditProfilScreen', () {
    const layar = EditProfilScreen();

    testWidgets('awal: terisi dari akun, email terkunci, tombol mati', (
      tester,
    ) async {
      await _buka(tester, layar, _Palsu());

      expect(tester.widget<TextField>(_isian('Email')).enabled, isFalse);
      expect(
        tester.widget<TextField>(_isian('Email')).controller!.text,
        'budi@contoh.test',
      );
      expect(
        tester.widget<TextField>(_isian('Nama lengkap')).controller!.text,
        'Budi Anggota',
      );
      expect(
        tester.widget<TextField>(_isian('Nomor HP')).controller!.text,
        '081200000001',
      );
      expect(
        tester.widget<TextField>(_isian('Jabatan (opsional)')).controller!.text,
        'Staf Mutu',
      );
      expect(_tombol(tester, 'Simpan perubahan').onPressed, isNull);
    });

    testWidgets('memuat: tombol sibuk selama permintaan jalan', (tester) async {
      final tahan = Completer<void>();
      await _buka(tester, layar, _Palsu(tahan: tahan));

      await _ketik(tester, 'Nama lengkap', 'Budi Baru');
      await tester.tap(find.widgetWithText(TombolSidik, 'Simpan perubahan'));
      await tester.pump();
      expect(_tombol(tester, 'Simpan perubahan').sibuk, isTrue);

      tahan.complete();
      await tester.pumpAndSettle();
      expect(find.byType(EditProfilScreen), findsNothing);
    });

    testWidgets('sukses: hanya kolom yang berubah dikirim, layar menutup', (
      tester,
    ) async {
      final palsu = _Palsu();
      await _buka(tester, layar, palsu);

      await _ketik(tester, 'Nama lengkap', 'Budi Baru');
      expect(_tombol(tester, 'Simpan perubahan').onPressed, isNotNull);
      await _tekan(tester, 'Simpan perubahan');

      expect(palsu.profil.single, (
        nama: 'Budi Baru',
        telepon: null,
        jabatan: null,
      ));
      expect(find.byType(EditProfilScreen), findsNothing);
      expect(find.text('Profil disimpan.'), findsOneWidget);
      final c = ProviderScope.containerOf(tester.element(find.text('buka')));
      expect(c.read(sesiProvider).value?.akun.nama, 'Budi Baru');
    });

    testWidgets('jabatan dikosongkan dikirim kosong (server menghapusnya)', (
      tester,
    ) async {
      final palsu = _Palsu();
      await _buka(tester, layar, palsu);

      await _ketik(tester, 'Jabatan (opsional)', '');
      await _tekan(tester, 'Simpan perubahan');

      expect(palsu.profil.single, (nama: null, telepon: null, jabatan: ''));
    });

    testWidgets('galat server 422: kalimat di kolomnya, layar tetap', (
      tester,
    ) async {
      final palsu = _Palsu(
        galat: const GalatApi(
          status: 422,
          pesan: 'invalid',
          isian: {'telepon': 'Nomor HP tidak valid.'},
        ),
      );
      await _buka(tester, layar, palsu);

      await _ketik(tester, 'Nomor HP', '123');
      await _tekan(tester, 'Simpan perubahan');

      expect(find.text('Nomor HP tidak valid.'), findsOneWidget);
      expect(find.byType(EditProfilScreen), findsOneWidget);
      expect(_tombol(tester, 'Simpan perubahan').sibuk, isFalse);
    });

    testWidgets('galat jaringan: kalimat umum di atas tombol, isian utuh', (
      tester,
    ) async {
      final palsu = _Palsu(
        galat: const GalatApi(status: 0, pesan: 'Tidak ada sambungan.'),
      );
      await _buka(tester, layar, palsu);

      await _ketik(tester, 'Nama lengkap', 'Budi Baru');
      await _tekan(tester, 'Simpan perubahan');

      expect(find.text('Tidak ada sambungan.'), findsOneWidget);
      expect(
        tester.widget<TextField>(_isian('Nama lengkap')).controller!.text,
        'Budi Baru',
      );
    });

    testWidgets('validasi: nama pendek, telepon dikosongkan, tanpa kirim', (
      tester,
    ) async {
      final palsu = _Palsu();
      await _buka(tester, layar, palsu);

      await _ketik(tester, 'Nama lengkap', 'B');
      await _ketik(tester, 'Nomor HP', '');
      await _tekan(tester, 'Simpan perubahan');

      expect(find.text('Nama minimal 2 karakter.'), findsOneWidget);
      expect(find.text('Nomor HP wajib diisi.'), findsOneWidget);
      expect(palsu.profil, isEmpty);
    });

    testWidgets('validasi: nama dan jabatan lebih dari 100 karakter', (
      tester,
    ) async {
      final palsu = _Palsu();
      await _buka(tester, layar, palsu);

      await _ketik(tester, 'Nama lengkap', 'a' * 101);
      await _ketik(tester, 'Jabatan (opsional)', 'b' * 101);
      await _tekan(tester, 'Simpan perubahan');

      expect(find.text('Nama maksimal 100 karakter.'), findsOneWidget);
      expect(find.text('Jabatan maksimal 100 karakter.'), findsOneWidget);
      expect(palsu.profil, isEmpty);
    });
  });

  group('HapusAkunScreen', () {
    const layar = HapusAkunScreen();
    const sandi = 'sandi-rahasia-1';

    Future<void> isiDanCentang(WidgetTester tester) async {
      await _ketik(tester, 'Sandi', sandi);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
    }

    testWidgets('awal: peringatan, tombol mati sampai sandi DAN centang', (
      tester,
    ) async {
      await _buka(tester, layar, _Palsu());

      expect(find.textContaining('tidak bisa dipulihkan'), findsWidgets);
      expect(_tombol(tester, 'Hapus akun saya').onPressed, isNull);

      await _ketik(tester, 'Sandi', sandi);
      expect(_tombol(tester, 'Hapus akun saya').onPressed, isNull);

      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      expect(_tombol(tester, 'Hapus akun saya').onPressed, isNotNull);

      await _ketik(tester, 'Sandi', '');
      expect(_tombol(tester, 'Hapus akun saya').onPressed, isNull);
    });

    testWidgets('memuat: tombol sibuk, centang terkunci, kembali ditahan', (
      tester,
    ) async {
      final tahan = Completer<void>();
      await _buka(tester, layar, _Palsu(tahan: tahan));

      await isiDanCentang(tester);
      await tester.tap(find.widgetWithText(TombolSidik, 'Hapus akun saya'));
      await tester.pump();

      expect(_tombol(tester, 'Hapus akun saya').sibuk, isTrue);
      expect(
        tester
            .widget<CheckboxListTile>(find.byType(CheckboxListTile))
            .onChanged,
        isNull,
      );
      await tester.pageBack();
      // Bukan pumpAndSettle: indikator sibuk tidak pernah berhenti beranimasi.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(HapusAkunScreen), findsOneWidget);

      tahan.complete();
      await tester.pumpAndSettle();
    });

    testWidgets(
      'sukses: sandi dan konfirmasi terkirim, sesi dibuang, hasil server tampil',
      (tester) async {
        final palsu = _Palsu();
        await _buka(tester, layar, palsu);
        final c = ProviderScope.containerOf(
          tester.element(find.byType(HapusAkunScreen)),
        );
        expect(c.read(sesiProvider).value, isNotNull);

        await isiDanCentang(tester);
        await _tekan(tester, 'Hapus akun saya');

        expect(palsu.hapus.single, (sandi: sandi, konfirmasi: true));
        expect(c.read(sesiProvider).value, isNull);

        // Layar tetap berdiri dan menampilkan jawaban server.
        expect(find.text('Akun Anda sudah dihapus.'), findsOneWidget);
        expect(find.text('Dihapus'), findsOneWidget);
        expect(find.text('nomor HP'), findsOneWidget);
        expect(find.text('Tetap tersimpan'), findsOneWidget);
        expect(find.text('sertifikat'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(find.textContaining(sandi), findsNothing);

        await _tekan(tester, 'Selesai');
        expect(find.byType(HapusAkunScreen), findsNothing);
      },
    );

    testWidgets('sandi salah: kalimat di kolom sandi, sesi TETAP', (
      tester,
    ) async {
      final palsu = _Palsu(
        galat: const GalatApi(
          status: 422,
          kode: 'sandi_salah',
          pesan: 'Sandi tidak cocok. Akun tidak jadi dihapus.',
        ),
      );
      await _buka(tester, layar, palsu);

      await isiDanCentang(tester);
      await _tekan(tester, 'Hapus akun saya');

      expect(
        find.text('Sandi tidak cocok. Akun tidak jadi dihapus.'),
        findsOneWidget,
      );
      expect(find.byType(HapusAkunScreen), findsOneWidget);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(HapusAkunScreen)),
      );
      expect(c.read(sesiProvider).value, isNotNull);
      expect(_tombol(tester, 'Hapus akun saya').sibuk, isFalse);
    });

    testWidgets('konfirmasi ditolak server: kalimat di bawah kotak centang', (
      tester,
    ) async {
      final palsu = _Palsu(
        galat: const GalatApi(
          status: 422,
          pesan: 'invalid',
          isian: {'konfirmasi': 'Centang konfirmasi dulu.'},
        ),
      );
      await _buka(tester, layar, palsu);

      await isiDanCentang(tester);
      await _tekan(tester, 'Hapus akun saya');

      expect(find.text('Centang konfirmasi dulu.'), findsOneWidget);
    });

    testWidgets('terlalu sering (429): satu kalimat tetap, tanpa kode server', (
      tester,
    ) async {
      final palsu = _Palsu(
        galat: const GalatApi(status: 429, pesan: 'Coba lagi dalam 32 detik.'),
      );
      await _buka(tester, layar, palsu);

      await isiDanCentang(tester);
      await _tekan(tester, 'Hapus akun saya');

      expect(find.text(pesanTerlaluSering), findsOneWidget);
      expect(find.text('Coba lagi dalam 32 detik.'), findsNothing);
    });

    testWidgets('jaringan putus: minta cek masuk dulu, sesi TETAP', (
      tester,
    ) async {
      final palsu = _Palsu(
        galat: const GalatApi(status: 0, pesan: 'Tidak ada sambungan.'),
      );
      await _buka(tester, layar, palsu);

      await isiDanCentang(tester);
      await _tekan(tester, 'Hapus akun saya');

      expect(
        find.text(
          'Koneksi terputus. Cek dulu apakah Anda masih bisa masuk; bila '
          'tidak, akun sudah terhapus.',
        ),
        findsOneWidget,
      );
      expect(find.text('Tidak ada sambungan.'), findsNothing);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(HapusAkunScreen)),
      );
      expect(c.read(sesiProvider).value, isNotNull);
      expect(_tombol(tester, 'Hapus akun saya').onPressed, isNotNull);
    });
  });

  group('UndangAnggotaScreen', () {
    const layar = UndangAnggotaScreen();

    testWidgets('awal: dua peran, tombol mati sampai email terisi', (
      tester,
    ) async {
      await _buka(tester, layar, _Palsu());

      expect(find.text('Staf'), findsOneWidget);
      expect(find.text('PIC utama'), findsOneWidget);
      expect(_tombol(tester, 'Kirim undangan').onPressed, isNull);

      await _ketik(tester, 'Email', 'rina@contoh.test');
      expect(_tombol(tester, 'Kirim undangan').onPressed, isNotNull);
    });

    testWidgets('memuat: tombol sibuk selama permintaan jalan', (tester) async {
      final tahan = Completer<void>();
      await _buka(tester, layar, _Palsu(tahan: tahan));

      await _ketik(tester, 'Email', 'rina@contoh.test');
      await tester.tap(find.widgetWithText(TombolSidik, 'Kirim undangan'));
      await tester.pump();
      expect(_tombol(tester, 'Kirim undangan').sibuk, isTrue);

      tahan.complete();
      await tester.pumpAndSettle();
    });

    testWidgets(
      'sukses: peran staf bawaan, daftar dimuat ulang, layar menutup',
      (tester) async {
        final palsu = _Palsu();
        final anggota = _CatatAnggota();
        await _buka(tester, layar, palsu, anggota: anggota);
        final c = ProviderScope.containerOf(
          tester.element(find.byType(UndangAnggotaScreen)),
        );
        final jaga = c.listen(anggotaProvider, (_, _) {});
        addTearDown(jaga.close);
        await tester.pump();
        final sebelum = anggota.dibangun;

        await _ketik(tester, 'Email', '  rina@contoh.test ');
        await _tekan(tester, 'Kirim undangan');

        expect(palsu.undang.single, (email: 'rina@contoh.test', peran: 'staf'));
        expect(anggota.dibangun, greaterThan(sebelum));
        expect(find.byType(UndangAnggotaScreen), findsNothing);
        expect(
          find.text('Undangan dikirim ke rina@contoh.test.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('memilih PIC utama mengirim pic_utama', (tester) async {
      final palsu = _Palsu();
      await _buka(tester, layar, palsu);

      await tester.tap(find.text('PIC utama'), warnIfMissed: false);
      await tester.pumpAndSettle();
      await _ketik(tester, 'Email', 'rina@contoh.test');
      await _tekan(tester, 'Kirim undangan');

      expect(palsu.undang.single.peran, 'pic_utama');
    });

    testWidgets('validasi: email tanpa bentuk wajar tidak dikirim', (
      tester,
    ) async {
      final palsu = _Palsu();
      await _buka(tester, layar, palsu);

      await _ketik(tester, 'Email', 'bukan-email');
      await _tekan(tester, 'Kirim undangan');

      expect(find.text('Alamat email tidak valid.'), findsOneWidget);
      expect(palsu.undang, isEmpty);
    });

    testWidgets('422 email: kalimat server di bawah kolom email', (
      tester,
    ) async {
      final palsu = _Palsu(
        galat: const GalatApi(
          status: 422,
          pesan: 'invalid',
          isian: {'email': 'Orang ini sudah jadi anggota aktif.'},
        ),
      );
      await _buka(tester, layar, palsu);

      await _ketik(tester, 'Email', 'rina@contoh.test');
      await _tekan(tester, 'Kirim undangan');

      expect(find.text('Orang ini sudah jadi anggota aktif.'), findsOneWidget);
      expect(find.byType(UndangAnggotaScreen), findsOneWidget);
    });

    testWidgets('422 peran: kalimat server di bawah pilihan peran', (
      tester,
    ) async {
      final palsu = _Palsu(
        galat: const GalatApi(
          status: 422,
          pesan: 'invalid',
          isian: {'peran': 'Peran tidak dikenal.'},
        ),
      );
      await _buka(tester, layar, palsu);

      await _ketik(tester, 'Email', 'rina@contoh.test');
      await _tekan(tester, 'Kirim undangan');

      expect(find.text('Peran tidak dikenal.'), findsOneWidget);
    });

    testWidgets('403 bukan PIC utama: pesan server tampil apa adanya', (
      tester,
    ) async {
      final palsu = _Palsu(
        galat: const GalatApi(
          status: 403,
          kode: 'bukan_pic_utama',
          pesan: 'Hanya PIC utama perusahaan yang bisa melakukan ini.',
        ),
      );
      await _buka(tester, layar, palsu);

      await _ketik(tester, 'Email', 'rina@contoh.test');
      await _tekan(tester, 'Kirim undangan');

      expect(
        find.text('Hanya PIC utama perusahaan yang bisa melakukan ini.'),
        findsOneWidget,
      );
    });

    testWidgets('terlalu sering (429): satu kalimat tetap', (tester) async {
      final palsu = _Palsu(
        galat: const GalatApi(status: 429, pesan: 'Terlalu banyak undangan.'),
      );
      await _buka(tester, layar, palsu);

      await _ketik(tester, 'Email', 'rina@contoh.test');
      await _tekan(tester, 'Kirim undangan');

      expect(find.text(pesanTerlaluSering), findsOneWidget);
    });
  });

  group('KartuUndanganMenunggu', () {
    final undangan = UndanganMenunggu(
      id: 41,
      email: 'rina@contoh.test',
      peran: 'staf',
      kedaluwarsa: DateTime(2026, 12, 9),
    );

    Future<_CatatAnggota> pasang(WidgetTester tester, _Palsu palsu) async {
      layarHp(tester);
      final anggota = _CatatAnggota();
      await tester.pumpWidget(
        bungkus(
          Scaffold(body: KartuUndanganMenunggu(undangan)),
          override: overrideDasar(
            tambahan: [
              layananProvider.overrideWithValue(palsu),
              sesiTetap(_sesi()),
              anggota.override,
            ],
          ),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(KartuUndanganMenunggu)),
      );
      c.listen(anggotaProvider, (_, _) {});
      await tester.pump();
      return anggota;
    }

    testWidgets('awal: email, peran, masa berlaku, dan tombol batalkan', (
      tester,
    ) async {
      await pasang(tester, _Palsu());

      expect(find.text('rina@contoh.test'), findsOneWidget);
      expect(find.text('Staf'), findsOneWidget);
      expect(find.text('Berlaku sampai 9 Des 2026'), findsOneWidget);
      expect(_tombol(tester, 'Batalkan undangan').onPressed, isNotNull);
    });

    testWidgets('"Kembali" di dialog tidak memanggil server', (tester) async {
      final palsu = _Palsu();
      await pasang(tester, palsu);

      await _tekan(tester, 'Batalkan undangan');
      expect(find.text('Batalkan undangan?'), findsOneWidget);
      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();

      expect(palsu.batal, isEmpty);
    });

    testWidgets('memuat: tombol sibuk selama pembatalan jalan', (tester) async {
      final tahan = Completer<void>();
      await pasang(tester, _Palsu(tahan: tahan));

      await _tekan(tester, 'Batalkan undangan');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Batalkan undangan'),
        ),
      );
      await tester.pump();
      expect(_tombol(tester, 'Batalkan undangan').sibuk, isTrue);

      tahan.complete();
      await tester.pumpAndSettle();
    });

    testWidgets(
      'sukses: id undangan dikirim, kabar tampil, daftar dimuat ulang',
      (tester) async {
        final palsu = _Palsu();
        final anggota = await pasang(tester, palsu);
        final sebelum = anggota.dibangun;

        await _tekan(tester, 'Batalkan undangan');
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Batalkan undangan'),
          ),
        );
        await tester.pumpAndSettle();

        expect(palsu.batal, [41]);
        expect(
          find.text('Undangan untuk rina@contoh.test dibatalkan.'),
          findsOneWidget,
        );
        expect(anggota.dibangun, greaterThan(sebelum));
      },
    );

    testWidgets('404: kalimat umum, dan daftar tetap dimuat ulang', (
      tester,
    ) async {
      final palsu = _Palsu(
        galat: const GalatApi(status: 404, pesan: ApiPelanggan.pesan404),
      );
      final anggota = await pasang(tester, palsu);
      final sebelum = anggota.dibangun;

      await _tekan(tester, 'Batalkan undangan');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Batalkan undangan'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(ApiPelanggan.pesan404), findsOneWidget);
      expect(anggota.dibangun, greaterThan(sebelum));
      expect(_tombol(tester, 'Batalkan undangan').sibuk, isFalse);
    });
  });
}
