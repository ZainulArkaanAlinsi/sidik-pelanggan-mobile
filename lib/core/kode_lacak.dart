/// Kode lacak satu alat (keputusan pemilik 4 Des 2026): diberikan admin lab,
/// berlaku per alat, dan bisa dipakai terus tanpa akun.
///
/// Bentuk tampilan `XXXXX-XXXXX`: 10 karakter dari huruf besar dan angka TANPA
/// `0`, `O`, `1`, `I`, `L` (mudah tertukar saat dibacakan atau diketik ulang).
/// Yang dikirim ke server bentuk normal: huruf besar, tanpa spasi dan minus.
abstract final class KodeLacak {
  /// Panjang kode normal (tanpa minus).
  static const panjang = 10;

  /// Huruf dan angka yang dipakai kode. `0 O 1 I L` sengaja tidak ada.
  static const abjad = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';

  /// Huruf besar, tanpa spasi (termasuk spasi lebar/tab) dan tanpa minus.
  /// Tidak menebak karakter yang salah ketik (mis. `O` → `0`): kode yang
  /// tidak sah dilaporkan [sah], bukan diperbaiki diam-diam.
  static String normalkan(String masukan) =>
      masukan.toUpperCase().replaceAll(RegExp(r'[\s\-‐-―−]'), '');

  /// Kode normal [kode] berbentuk sah: tepat [panjang] karakter dari [abjad].
  static bool sah(String kode) =>
      kode.length == panjang && kode.split('').every(abjad.contains);

  /// Bentuk tampilan `XXXXX-XXXXX` dari kode (normal atau tidak). Masukan yang
  /// bukan 10 karakter dikembalikan dalam bentuk normalnya saja.
  static String tampil(String kode) {
    final n = normalkan(kode);
    if (n.length != panjang) return n;
    return '${n.substring(0, 5)}-${n.substring(5)}';
  }

  /// Akhiran kode untuk daftar "Alat tersimpan": lima karakter terakhir,
  /// cukup untuk membedakan tanpa menampilkan kode utuh di layar.
  static String akhiran(String kode) {
    final n = normalkan(kode);
    return n.length <= 5 ? n : '…${n.substring(n.length - 5)}';
  }
}
