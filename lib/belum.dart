import 'teks.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:shared_preferences/shared_preferences.dart';
import 'chat.dart';
import 'main.dart';

/// Berubah setiap ada chat yang baru dibaca, supaya angkanya ikut diperbarui.
final sudahBaca = ValueNotifier(0);

/// Catatan "sudah dibaca sampai pesan nomor berapa", disimpan di HP ini.
SharedPreferences? catatan;

Future<SharedPreferences> muatCatatan() async =>
    catatan ??= await SharedPreferences.getInstance();

String _kunci(String chat) => 'baca_${db.auth.currentUser!.id}_$chat';

String kunciPribadi(String saya, String dia) => _kunci('p_${saya}_$dia');
String kunciGrup(Object id) => _kunci('g_$id');

int idPesan(Map<String, dynamic> p) => (p['id'] as num).toInt();

int idTerbaru(Iterable<Map<String, dynamic>> isi) =>
    isi.fold(0, (m, p) => idPesan(p) > m ? idPesan(p) : m);

Future<void> tandaiSampai(String kunci, int id) async {
  final c = await muatCatatan();
  if (id <= (c.getInt(kunci) ?? -1)) return;
  await c.setInt(kunci, id);
  sudahBaca.value++;
}

/// Jumlah pesan masuk per pengirim yang belum dibuka.
Map<String, int> hitungBelum(List<Map<String, dynamic>> isi, String saya) {
  final c = catatan;
  final hasil = <String, int>{};
  if (c == null) return hasil;
  // Pertama kali fitur ini dipakai, semua pesan lama dianggap sudah dibaca.
  final kunciAwal = _kunci('awal_$saya');
  var awal = c.getInt(kunciAwal);
  if (awal == null) {
    awal = idTerbaru(isi);
    c.setInt(kunciAwal, awal);
  }
  for (final p in isi) {
    if (p['ke'] != saya || p['dari'] == saya) continue;
    final dari = p['dari'] as String;
    if (idPesan(p) > (c.getInt(kunciPribadi(saya, dari)) ?? awal)) {
      hasil[dari] = (hasil[dari] ?? 0) + 1;
    }
  }
  return hasil;
}

/// Bulatan merah berisi jumlah pesan.
Widget angkaBelum(int n) => Container(
      constraints: const BoxConstraints(minWidth: 22),
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
          color: red,
          borderRadius: BorderRadius.circular(11)),
      // widthFactor 1: lebarnya pas angka, tidak melar memenuhi baris.
      child: Center(
        widthFactor: 1,
        child: Text(n > 99 ? '99+' : '$n',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700)),
      ),
    );
