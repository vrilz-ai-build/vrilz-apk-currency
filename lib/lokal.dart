import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'chat.dart' show db;

/// Salinan chat di HP (SQLite), supaya riwayat tetap bisa dibaca tanpa internet.
typedef Baris = List<Map<String, dynamic>>;

Future<Database>? _buka;

Future<Database> _lokal() => _buka ??= () async {
      sqfliteFfiInit();
      final dir = await getApplicationSupportDirectory();
      await dir.create(recursive: true);
      return databaseFactoryFfi.openDatabase('${dir.path}/chat.db',
          options: OpenDatabaseOptions(
              version: 1,
              onCreate: (d, _) => d.execute(
                  'create table pesan (akun text, jenis text, id integer, '
                  'grup text, data text, primary key (akun, jenis, id))')));
    }();

Future<Baris> _baca(String akun, String jenis, String grup) async {
  final d = await _lokal();
  final r = await d.query('pesan',
      columns: ['data'],
      where: 'akun = ? and jenis = ? and grup = ?',
      whereArgs: [akun, jenis, grup],
      orderBy: 'id desc',
      limit: 5000);
  return [
    for (final b in r)
      Map<String, dynamic>.from(jsonDecode(b['data'] as String) as Map)
  ];
}

/// Simpan data server. Yang lebih lama dari jendela server tidak disentuh.
Future<void> _simpan(String akun, String jenis, String grup, Baris isi) async {
  if (isi.isEmpty) return;
  final ids = [for (final p in isi) p['id'] as int];
  final terlama = ids.reduce((a, b) => a < b ? a : b);
  final d = await _lokal();
  await d.transaction((t) async {
    await t.delete('pesan',
        where: 'akun = ? and jenis = ? and grup = ? and id >= ?',
        whereArgs: [akun, jenis, grup, terlama]);
    final b = t.batch();
    for (final p in isi) {
      b.insert(
          'pesan',
          {
            'akun': akun,
            'jenis': jenis,
            'id': p['id'],
            'grup': grup,
            'data': jsonEncode(p),
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await b.commit(noResult: true);
  });
}

/// Bungkus stream Supabase: tampilkan dulu isi HP, lalu gabung dengan server.
/// [jenis] 'pesan' atau 'pesan_grup'; [grup] kosong untuk semua chat pribadi.
Stream<Baris> denganLokal(String jenis, Stream<Baris> server,
        {Object? grup}) =>
    Stream<Baris>.multi((keluar) {
      final akun = db.auth.currentUser?.id ?? '';
      final kunci = grup == null ? '' : '$grup';
      var lama = <Map<String, dynamic>>[];
      var sudahServer = false;
      StreamSubscription<Baris>? sambungan;

      Future<void> mulai() async {
        try {
          lama = await _baca(akun, jenis, kunci);
        } catch (e) {
          debugPrint('Gagal membaca chat lokal: $e');
        }
        if (keluar.isClosed) return;
        if (lama.isNotEmpty && !sudahServer) keluar.add(lama);
        sambungan = server.listen((isi) {
          sudahServer = true;
          if (isi.isNotEmpty) {
            final terlama =
                isi.map((p) => p['id'] as int).reduce((a, b) => a < b ? a : b);
            lama = [
              ...isi,
              ...lama.where((p) => (p['id'] as int) < terlama),
            ];
            _simpan(akun, jenis, kunci, isi).catchError(
                (Object e) => debugPrint('Gagal menyimpan chat: $e'));
          }
          keluar.add(isi.isEmpty ? lama : List.of(lama));
        }, onError: (Object e, StackTrace s) {
          // Offline: kalau sudah ada salinan, biarkan itu yang tampil.
          if (lama.isEmpty) keluar.addError(e, s);
        });
        if (keluar.isClosed) await sambungan?.cancel();
      }

      keluar.onCancel = () => sambungan?.cancel();
      mulai();
    });

/// Daftar kecil (nomor, kontak, grup): pakai salinan terakhir kalau offline.
Future<Baris> denganCadangan(
    String nama, Future<List<dynamic>> Function() ambil) async {
  final kunci = 'cadangan_${db.auth.currentUser?.id}_$nama';
  final c = await SharedPreferences.getInstance();
  try {
    final r = [
      for (final b in await ambil()) Map<String, dynamic>.from(b as Map)
    ];
    await c.setString(kunci, jsonEncode(r));
    return r;
  } catch (e) {
    final simpanan = c.getString(kunci);
    if (simpanan == null) rethrow;
    return [
      for (final b in jsonDecode(simpanan) as List)
        Map<String, dynamic>.from(b as Map)
    ];
  }
}
