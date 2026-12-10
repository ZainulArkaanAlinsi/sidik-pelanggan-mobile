import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';

import '../core/api_pelanggan.dart';
import '../core/penyimpan_pratinjau.dart';
import '../models/akun.dart';
import '../models/anggota.dart';
import '../models/arsip.dart';
import '../models/data_pelanggan.dart';
import '../models/paket.dart';

/// Hasil masuk / terima undangan: token + akunnya.
class SesiBaru {
  const SesiBaru(this.token, this.akun, {this.akunSudahAda = false});

  final String token;
  final Akun akun;

  /// Hanya diisi oleh terima-undangan: email undangan SUDAH punya akun, jadi
  /// yang dipakai akun lama itu (nama & sandi isian diabaikan server). Lihat
  /// [tampakAkunLama].
  final bool akunSudahAda;
}

/// CADANGAN: apakah [akun] yang dijawab `POST /auth/terima-undangan` tampak akun
/// LAMA, bukan akun yang baru dibuat dari isian [namaDiketik]. Dipakai hanya
/// bila jawaban server tidak membawa `data.akun_sudah_ada`; yang berlaku
/// adalah penanda dari server ([LayananPelanggan.terimaUndangan]).
///
/// Server lama tidak mengirim penanda "akun sudah ada": untuk email yang sudah
/// terdaftar ia menambahkan perusahaan ke akun itu dan membalas 201 biasa.
/// Satu-satunya petunjuk ada di jawabannya sendiri:
/// - akun yang baru lahir punya TEPAT satu keanggotaan, jadi lebih dari satu =
///   akun lama;
/// - akun yang baru lahir memakai nama isian apa adanya (server hanya
///   merapikan spasi di ujung), jadi nama yang berbeda = akun lama.
/// Akun lama yang kebetulan bernama sama dan baru punya satu perusahaan tidak
/// terdeteksi oleh tebakan ini; itu sebabnya penanda dari server diutamakan
/// (`docs/kebutuhan-api-pelanggan.md` §3).
bool tampakAkunLama(String namaDiketik, Akun akun) {
  String rapi(String s) =>
      s.trim().toLowerCase().split(RegExp(r'\s+')).join(' ');
  return akun.keanggotaan.length > 1 || rapi(akun.nama) != rapi(namaDiketik);
}

/// Akun Google sudah dibuat (atau sudah ada) di server tetapi belum
/// dihubungkan admin lab ke perusahaan: `POST /masuk/google` menjawab `202
/// {status: menunggu_persetujuan}` tanpa token. Tidak ada sesi yang disimpan.
class AkunMenungguPersetujuan implements Exception {
  const AkunMenungguPersetujuan([this.pesanServer]);

  static const status = 'menunggu_persetujuan';

  /// `pesan` dari server, bila ada. Layar memakai kalimatnya sendiri dan
  /// hanya menampilkan ini sebagai keterangan tambahan.
  final String? pesanServer;

  @override
  String toString() => 'AkunMenungguPersetujuan';
}

/// Tahap yang gagal setelah PDF berhasil diunduh.
enum JenisGagalPdf { simpan, tidakAdaPembuka, buka }

/// Galat lokal sesudah unduhan selesai (bukan galat server/jaringan).
class GalatBerkasPdf implements Exception {
  const GalatBerkasPdf(this.jenis);

  final JenisGagalPdf jenis;

  String get pesan => switch (jenis) {
    JenisGagalPdf.simpan =>
      'PDF berhasil diunduh, tapi gagal disimpan di HP. Periksa ruang penyimpanan, lalu coba lagi.',
    JenisGagalPdf.tidakAdaPembuka =>
      'PDF terunduh, tapi tidak ada aplikasi pembuka PDF di HP ini.',
    JenisGagalPdf.buka =>
      'PDF terunduh, tapi gagal dibuka. Coba lagi, atau pasang aplikasi pembuka PDF lain.',
  };

  @override
  String toString() => pesan;
}

/// Semua panggilan ke `/api/pelanggan/v1`, dalam satu kelas yang tipis.
///
/// Tidak ada logika bisnis di sini — status jatuh tempo dan
/// kepemilikan dihitung SERVER. Aplikasi yang menghitung ulang sendiri pasti
/// suatu hari berbeda pendapat dengan layar lab.
class LayananPelanggan {
  /// [penyimpan] = tempat PDF disimpan sementara (cache aplikasi, dibuang saat
  /// keluar akun / ganti perusahaan); [pembukaBerkas] = penampil PDF HP.
  /// Bawaan keduanya untuk produksi; tes menggantinya.
  LayananPelanggan(
    this.api, {
    PenyimpanPratinjau? penyimpan,
    Future<OpenResult> Function(String path)? pembukaBerkas,
  }) : _penyimpan = penyimpan ?? PenyimpanPratinjau(),
       _bukaBerkas =
           pembukaBerkas ??
           ((path) => OpenFilex.open(path, type: 'application/pdf'));

  final ApiPelanggan api;
  final PenyimpanPratinjau _penyimpan;
  final Future<OpenResult> Function(String path) _bukaBerkas;

  // ── Tanpa token ──────────────────────────────────────────────────────

  Future<StatusAplikasi> statusAplikasi() async => StatusAplikasi.dariJson(
    (await api.get('/app/status'))['data'] as Map<String, dynamic>,
  );

  /// Kontak, dokumen, alamat lab (kontrak lengkap §6). Tanpa token.
  ///
  /// 404 = server belum punya endpoint ini: dianggap "belum ada informasi"
  /// (layar menyembunyikan tombol kontak/dokumen), bukan galat.
  Future<InfoAplikasi> infoAplikasi() async {
    final Map<String, dynamic> badan;
    try {
      badan = await api.get('/app/info');
    } on GalatApi catch (e) {
      if (e.tidakDitemukan) return InfoAplikasi.kosong;
      rethrow;
    }
    final d = badan['data'];
    return d is Map<String, dynamic>
        ? InfoAplikasi.dariJson(d)
        : InfoAplikasi.kosong;
  }

  Future<SesiBaru> masuk(
    String email,
    String sandi, {
    String? namaPerangkat,
  }) async {
    final b = await api.post('/auth/masuk', {
      'email': email.trim(),
      'sandi': sandi,
      'nama_perangkat': ?namaPerangkat,
    });
    return _sesi(b);
  }

  /// Masuk dengan Google. [idToken] = Firebase ID token; server
  /// memverifikasinya. Akun pelanggan aktif: jawaban identik dengan
  /// `/auth/masuk`. Email yang belum punya akun dibuatkan akun baru yang
  /// menunggu admin lab menghubungkannya ke perusahaan (keputusan pemilik
  /// 5 Des 2026): server menjawab `202 {status: menunggu_persetujuan}` TANPA
  /// token, dan di sini itu jadi [AkunMenungguPersetujuan]. Email akun lab
  /// tetap ditolak server (403).
  Future<SesiBaru> masukGoogle(String idToken, {String? namaPerangkat}) async {
    final b = await api.post('/masuk/google', {
      'id_token': idToken,
      'nama_perangkat': ?namaPerangkat,
    });
    if (b['status'] == AkunMenungguPersetujuan.status) {
      final pesan = b['pesan'];
      throw AkunMenungguPersetujuan(
        pesan is String && pesan.trim().isNotEmpty ? pesan.trim() : null,
      );
    }
    return _sesi(b);
  }

  Future<SesiBaru> terimaUndangan({
    required String email,
    required String kode,
    required String nama,
    required String telepon,
    String? jabatan,
    required String sandi,
    required bool setujuSyarat,
  }) async {
    final b = await api.post('/auth/terima-undangan', {
      'email': email.trim(),
      'kode': kode.trim(),
      'nama': nama.trim(),
      'telepon': telepon.trim(),
      if (jabatan != null && jabatan.trim().isNotEmpty)
        'jabatan': jabatan.trim(),
      'sandi': sandi,
      'setuju_syarat': setujuSyarat,
    });
    final sesi = _sesi(b);
    // Penanda dari server (kontrak §1, additive 12 Nov 2026): `true` = email
    // ini sudah punya akun sebelum undangan ditukar. Hanya bila kuncinya tidak
    // ada (server lama) aplikasi menebak dari jawabannya, seperti sebelumnya.
    final bendera = (b['data'] as Map<String, dynamic>)['akun_sudah_ada'];
    return SesiBaru(
      sesi.token,
      sesi.akun,
      akunSudahAda: bendera is bool ? bendera : tampakAkunLama(nama, sesi.akun),
    );
  }

  Future<void> lupaSandi(String email) =>
      api.post('/auth/lupa-sandi', {'email': email.trim()});

  Future<void> aturUlangSandi({
    required String email,
    required String otp,
    required String sandi,
  }) => api.post('/auth/atur-ulang-sandi', {
    'email': email.trim(),
    'otp': otp.trim(),
    'sandi': sandi,
  });

  SesiBaru _sesi(Map<String, dynamic> b) {
    final d = b['data'] as Map<String, dynamic>;
    return SesiBaru(
      '${d['token']}',
      Akun.dariJson(d['user'] as Map<String, dynamic>),
    );
  }

  // ── Akun ─────────────────────────────────────────────────────────────

  Future<Akun> saya() async =>
      Akun.dariJson((await api.get('/saya'))['data'] as Map<String, dynamic>);

  /// Ubah profil sendiri (`PATCH /saya`). `null` = kolom tidak dikirim, jadi
  /// tidak berubah. [jabatan] kosong menghapus jabatan; hanya kolom itu yang
  /// boleh dikosongkan di server. Email tidak bisa diubah. Jawaban: akun
  /// terkini.
  Future<Akun> perbaruiProfil({
    String? nama,
    String? telepon,
    String? jabatan,
  }) async {
    final b = await api.patch('/saya', {
      'nama': ?nama?.trim(),
      'telepon': ?telepon?.trim(),
      if (jabatan != null)
        'jabatan': jabatan.trim().isEmpty ? null : jabatan.trim(),
    });
    // `PATCH` tidak menyegarkan cache `GET /saya` (bentuk jawabannya sama):
    // tanpa ini layar yang dibuka offline menampilkan nama sebelum diubah.
    await api.catatJawabanGet('/saya', b);
    return Akun.dariJson(b['data'] as Map<String, dynamic>);
  }

  /// Hapus akun sendiri (`DELETE /saya`, REQ-AUTH-11). Server memeriksa sandi
  /// lebih dulu, mewajibkan [konfirmasi] `true`, lalu mencabut semua sesi dan
  /// perangkat. Sandi hanya dikirim sekali, tidak disimpan.
  Future<HasilHapusAkun> hapusAkun({
    required String sandi,
    required bool konfirmasi,
  }) async => HasilHapusAkun.dariJson(
    await api.delete('/saya', {'sandi': sandi, 'konfirmasi': konfirmasi}),
  );

  /// Ganti sandi sendiri (`POST /saya/ganti-sandi`). Sesi di HP ini tetap
  /// hidup; sesi di perangkat LAIN dicabut server. Jawaban: jumlah sesi lain
  /// yang dicabut.
  ///
  /// Sandi tidak pernah disimpan atau dicatat di sini; hanya dikirim sekali.
  Future<int> gantiSandi({
    required String sandiLama,
    required String sandiBaru,
  }) async {
    final b = await api.post('/saya/ganti-sandi', {
      'sandi_lama': sandiLama,
      'sandi': sandiBaru,
    });
    final n = (b['data'] as Map?)?['sesi_dicabut'];
    return n is num ? n.toInt() : 0;
  }

  Future<void> keluar() => api.post('/auth/keluar');

  /// Cabut SEMUA token akun ini, termasuk HP ini (F03). Jawaban: jumlah sesi
  /// yang dicabut.
  Future<int> keluarSemua() async {
    final b = await api.post('/auth/keluar-semua');
    final n = (b['data'] as Map?)?['sesi_dicabut'];
    return n is num ? n.toInt() : 0;
  }

  Future<void> daftarPerangkat(String token, String platform, String? versi) =>
      api.post('/perangkat', {
        'token': token,
        'platform': platform,
        'versi_app': versi,
      });

  Future<void> cabutPerangkat(String token) =>
      api.delete('/perangkat', {'token': token});

  // ── Data perusahaan (slice F) ─────────────────────────────────────────

  Future<Beranda> beranda() async =>
      Beranda.dariJson(await api.get('/beranda'));

  Future<Halaman<Alat>> daftarAlat({
    String? cari,
    String? saring,
    int halaman = 1,
  }) async => Halaman.dariJson(
    await api.get(
      '/alat',
      query: {'q': cari, 'saring': saring, 'page': '$halaman'},
    ),
    Alat.dariJson,
  );

  /// Lacak alat perusahaan SENDIRI (`GET /lacak?q=`, keputusan pemilik
  /// 5 Des 2026: lacak hanya di balik login). [kata] dicocokkan server ke nomor
  /// seri, nomor order, atau kode akses alat. Bentuk jawaban sama dengan
  /// `GET /alat`; tanpa hasil = daftar kosong (200), bukan galat.
  Future<Halaman<Alat>> lacakAlat(String kata, {int halaman = 1}) async =>
      Halaman.dariJson(
        await api.get(
          '/lacak',
          query: {'q': kata.trim(), if (halaman > 1) 'page': '$halaman'},
        ),
        Alat.dariJson,
      );

  Future<Alat> alat(int id) async => Alat.dariJson(
    (await api.get('/alat/$id'))['data'] as Map<String, dynamic>,
  );

  /// Alat yang sudah lewat jadwal atau jatuh tempo dalam [sampaiHari] hari —
  /// bahan hitungan Beranda untuk kelompok 31–60 dan 61–90 hari, yang belum
  /// punya saringan di server (`saring` hanya `segera` = 30 hari dan `lewat`).
  ///
  /// Memakai `GET /alat` yang sama dengan daftar alat, 100 per halaman. Server
  /// mengurutkan jatuh tempo menaik (yang paling lewat dulu, alat tanpa jadwal
  /// terakhir), jadi paging berhenti begitu satu halaman penuh sudah di luar
  /// jendela. [maksHalaman] menjaga agar perusahaan dengan alat sangat banyak
  /// tidak menarik tanpa batas. Hasilnya SEMUA alat dari halaman yang dibaca
  /// (belum disaring); `hari_ke_jatuh_tempo` tetap hitungan server.
  Future<List<Alat>> alatMenujuJatuhTempo({
    int sampaiHari = 90,
    int maksHalaman = 10,
  }) async {
    final hasil = <Alat>[];
    for (var h = 1; h <= maksHalaman; h++) {
      final hal = Halaman.dariJson(
        await api.get('/alat', query: {'page': '$h', 'per_page': '100'}),
        Alat.dariJson,
      );
      final dalamJendela = hal.isi.where((a) {
        final hari = a.hariKeJatuhTempo;
        return hari != null && hari <= sampaiHari;
      });
      hasil.addAll(hal.isi);
      if (dalamJendela.isEmpty || !hal.adaLagi) break;
    }
    return hasil;
  }

  Future<Halaman<Sertifikat>> daftarSertifikat({
    String? cari,
    bool termasukDigantikan = false,
    int halaman = 1,
  }) async => Halaman.dariJson(
    await api.get(
      '/sertifikat',
      query: {
        'q': cari,
        'termasuk_digantikan': termasukDigantikan ? '1' : null,
        'page': '$halaman',
      },
    ),
    Sertifikat.dariJson,
  );

  Future<Sertifikat> sertifikat(int id) async => Sertifikat.dariJson(
    (await api.get('/sertifikat/$id'))['data'] as Map<String, dynamic>,
  );

  /// Arsip sertifikat menurut tanggal terbit (`GET /sertifikat/garis-waktu`):
  /// tahun, bulan, pekan, lalu hari beserta sertifikatnya. Pengelompokan,
  /// label, dan jumlah dihitung SERVER; [parameter] hanya meneruskan
  /// `telusuri` dari kelompok yang dibuka. Perusahaan dari header
  /// `X-Perusahaan-Id`, bukan dari parameter. Sertifikat yang sudah digantikan
  /// revisi disembunyikan server seperti di daftar Sertifikat.
  ///
  /// Tanpa kata cari: pencarian memakai [daftarSertifikat] (daftar datar).
  /// Hanya membaca (`GET`). Perusahaan lain / rute yang belum ada = 404
  /// ([GalatApi.tidakDitemukan]).
  Future<HasilArsip> garisWaktuSertifikat(
    ParameterArsip parameter, {
    int halaman = 1,
  }) async => HasilArsip.dariJson(
    await api.get(
      '/sertifikat/garis-waktu',
      query: parameter.query(halaman: halaman),
    ),
  );

  /// Byte PDF sertifikat untuk pratinjau di dalam aplikasi. Jalurnya sama
  /// dengan [unduhDanBukaPdf] (`ApiPelanggan.unduh`: header Authorization hanya
  /// ke host API). Menyimpannya sementara = `PenyimpanPratinjau`.
  Future<Uint8List> unduhPdf(Sertifikat s) =>
      api.unduh('/sertifikat/${s.id}/unduh');

  /// Unduh PDF ke cache aplikasi ([PenyimpanPratinjau]), lalu buka dengan
  /// penampil PDF HP. Berkas yang sama ditimpa kalau diunduh ulang — tidak
  /// menumpuk salinan. Dulu disimpan di folder Dokumen aplikasi dan tidak
  /// pernah dibersihkan; sisa dari versi lama dibuang `PenyimpanPratinjau.
  /// bersihkan`.
  ///
  /// Galat dipisah menurut tahapnya: gagal unduh/jaringan = [GalatApi] (dari
  /// [ApiPelanggan.unduh]); gagal menulis berkas atau tak ada aplikasi
  /// pembuka = [GalatBerkasPdf].
  Future<String> unduhDanBukaPdf(Sertifikat s) async {
    final byte = await api.unduh('/sertifikat/${s.id}/unduh');
    final String path;
    try {
      // Cache aplikasi yang sama dengan pratinjau: dibuang saat keluar akun
      // atau berganti perusahaan, dan namanya tidak memuat nomor sertifikat.
      path = (await _penyimpan.simpan(s.id, byte)).path;
    } on Object {
      throw const GalatBerkasPdf(JenisGagalPdf.simpan);
    }

    final OpenResult hasil;
    try {
      hasil = await _bukaBerkas(path);
    } on Object {
      throw const GalatBerkasPdf(JenisGagalPdf.buka);
    }
    switch (hasil.type) {
      case ResultType.done:
        return path;
      case ResultType.noAppToOpen:
        throw const GalatBerkasPdf(JenisGagalPdf.tidakAdaPembuka);
      case ResultType.fileNotFound:
        throw const GalatBerkasPdf(JenisGagalPdf.simpan);
      case ResultType.permissionDenied:
      case ResultType.error:
        throw const GalatBerkasPdf(JenisGagalPdf.buka);
    }
  }

  // ── Anggota, preferensi, paket ────────────────────────────────────────

  /// Anggota perusahaan AKTIF (header `X-Perusahaan-Id`). Semua peran boleh
  /// melihat.
  Future<DaftarAnggota> anggota() async => DaftarAnggota.dariJson(
    (await api.get('/anggota'))['data'] as Map<String, dynamic>,
  );

  /// Nonaktifkan satu anggota (PIC utama saja — server yang menegakkan).
  /// [idAnggota] = `Anggota.id` (ID keanggotaan).
  Future<void> nonaktifkanAnggota(int idAnggota) =>
      api.post('/anggota/$idAnggota/nonaktifkan');

  /// Undang orang ke perusahaan aktif (`POST /anggota/undangan`, PIC utama
  /// saja). [peran] = `pic_utama` atau `staf`. Kode undangan dikirim server ke
  /// email itu, tidak pernah ke aplikasi. Undangan lama untuk email yang sama
  /// dibatalkan server.
  Future<UndanganMenunggu> undangAnggota({
    required String email,
    required String peran,
  }) async {
    final b = await api.post('/anggota/undangan', {
      'email': email.trim(),
      'peran': peran,
    });
    return UndanganMenunggu.dariJson(b['data'] as Map<String, dynamic>);
  }

  /// Batalkan undangan yang belum dipakai (PIC utama saja). [idUndangan] =
  /// `UndanganMenunggu.id`. Undangan perusahaan lain dijawab 404, sama dengan
  /// yang tidak ada.
  Future<void> batalkanUndangan(int idUndangan) =>
      api.delete('/anggota/undangan/$idUndangan');

  /// Saklar notifikasi anggota ini di perusahaan aktif.
  Future<Map<String, bool>> preferensiNotifikasi() async =>
      _saklar(await api.get('/preferensi-notifikasi'));

  /// Simpan SEBAGIAN saklar (yang tidak dikirim tidak berubah). Jawaban:
  /// seluruh set terkini.
  Future<Map<String, bool>> simpanPreferensiNotifikasi(
    Map<String, bool> sebagian,
  ) async => _saklar(await api.put('/preferensi-notifikasi', sebagian));

  /// Catat set saklar terkonfirmasi sebagai jawaban `GET` terakhir di cache HP
  /// ini: `PUT` tidak menyegarkan cache `GET`, jadi tanpa ini layar yang dibuka
  /// offline menampilkan pilihan sebelum ketukan terakhir. Bentuknya sama dengan
  /// jawaban server (`{data: {kunci: bool}}`).
  Future<void> catatPreferensiNotifikasi(Map<String, bool> set) =>
      api.catatJawabanGet('/preferensi-notifikasi', {'data': set});

  /// Hanya nilai boolean yang diambil: `data` yang bukan objek (PHP mengirim
  /// `[]` untuk larik kosong) atau nilai bukan boolean tidak menjatuhkan layar.
  Map<String, bool> _saklar(Map<String, dynamic> badan) {
    final d = badan['data'];
    if (d is! Map) return {};
    return {
      for (final e in d.entries)
        if (e.value is bool) '${e.key}': e.value as bool,
    };
  }

  /// Pelacakan paket (order). [selesai] = riwayat; bawaan server = yang masih
  /// berjalan. [cari] mencari NOMOR order.
  Future<Halaman<Paket>> daftarPaket({
    String? cari,
    bool selesai = false,
    int halaman = 1,
  }) async => Halaman.dariJson(
    await api.get(
      '/paket',
      query: {'q': cari, 'selesai': selesai ? '1' : null, 'page': '$halaman'},
    ),
    Paket.dariJson,
  );

  Future<DetailPaket> paket(int id) async =>
      DetailPaket.dariJson(await api.get('/paket/$id'));

  Future<Halaman<Notifikasi>> daftarNotifikasi({int halaman = 1}) async =>
      Halaman.dariJson(
        await api.get('/notifikasi', query: {'page': '$halaman'}),
        Notifikasi.dariJson,
      );

  Future<int> jumlahNotifikasiBelumDibaca() async =>
      ((await api.get('/notifikasi/jumlah'))['data']['belum_dibaca'] as num)
          .toInt();

  Future<void> tandaiDibaca(String id) => api.post('/notifikasi/$id/dibaca');

  Future<void> tandaiSemuaDibaca() => api.post('/notifikasi/dibaca-semua');
}
