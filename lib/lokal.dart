import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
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
      limit: 20000);
  return [
    for (final b in r)
      Map<String, dynamic>.from(jsonDecode(b['data'] as String) as Map)
  ];
}

/// Simpan data server. Pesan yang sudah dihapus server tetap ada di HP.
Future<void> _simpan(String akun, String jenis, String grup, Baris isi) async {
  if (isi.isEmpty) return;
  final d = await _lokal();
  final b = d.batch();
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
}

/// Isi chat yang sudah dibaca, supaya dibuka lagi tanpa memuat ulang.
final _ingatan = <String, Baris>{};

/// Bungkus stream Supabase: tampilkan dulu isi HP, lalu gabung dengan server.
/// [jenis] 'pesan' atau 'pesan_grup'; [grup] kosong untuk semua chat pribadi.
Stream<Baris> denganLokal(String jenis, Stream<Baris> server,
        {Object? grup}) =>
    Stream<Baris>.multi((keluar) {
      final akun = db.auth.currentUser?.id ?? '';
      final kunci = grup == null ? '' : '$grup';
      final tanda = '$akun|$jenis|$kunci';
      var lama = _ingatan[tanda] ?? <Map<String, dynamic>>[];
      if (lama.isNotEmpty) keluar.add(lama);
      var sudahServer = false;
      StreamSubscription<Baris>? sambungan;

      Future<void> mulai() async {
        try {
          if (lama.isEmpty) lama = await _baca(akun, jenis, kunci);
        } catch (e) {
          debugPrint('Gagal membaca chat lokal: $e');
        }
        if (keluar.isClosed) return;
        if (lama.isNotEmpty && !sudahServer) keluar.add(lama);
        sambungan = server.listen((isi) {
          sudahServer = true;
          _unduhOtomatis(isi);
          if (isi.isNotEmpty) {
            // Gabung per id: data server menang, sisanya tetap dari HP.
            final semua = <int, Map<String, dynamic>>{
              for (final p in lama) p['id'] as int: p,
              for (final p in isi) p['id'] as int: p,
            };
            lama = semua.values.toList()
              ..sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
            _simpan(akun, jenis, kunci, isi).catchError(
                (Object e) => debugPrint('Gagal menyimpan chat: $e'));
          }
          _ingatan[tanda] = lama;
          keluar.add(List.of(lama));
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
    final hasil = await Future(() async => await ambil())
        .timeout(const Duration(seconds: 10));
    final r = [for (final b in hasil) Map<String, dynamic>.from(b as Map)];
    // Sesi kedaluwarsa bisa membalas kosong: jangan timpa salinan yang ada.
    if (r.isEmpty && (db.auth.currentSession?.isExpired ?? true)) {
      final simpanan = await bacaCadangan(nama);
      if (simpanan != null) return simpanan;
    }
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

/// Salinan terakhir dari [denganCadangan] tanpa menunggu server.
Future<Baris?> bacaCadangan(String nama) async {
  final c = await SharedPreferences.getInstance();
  final s = c.getString('cadangan_${db.auth.currentUser?.id}_$nama');
  if (s == null) return null;
  return [
    for (final b in jsonDecode(s) as List) Map<String, dynamic>.from(b as Map)
  ];
}

final _unduhan = <String, Future<String>>{};

/// Berkas media di HP. Diunduh sekali, sesudahnya bisa dibuka tanpa internet.
Future<File> tempatMedia(String bucket, String path) async => File(
    '${(await getApplicationSupportDirectory()).path}/media/'
    '${'$bucket/$path'.replaceAll('/', '_')}');

/// Unduh foto dan suara pesan terbaru otomatis, supaya bisa dibuka offline.
void _unduhOtomatis(Baris isi) {
  for (final p in isi.take(200)) {
    for (final k in const ['audio', 'foto']) {
      final path = p[k];
      if (path is String) {
        berkasMedia('chat', path).then((_) {}, onError: (_) {});
      }
    }
  }
}

Future<String> berkasMedia(String bucket, String path) {
  final kunci = '$bucket/$path';
  return _unduhan.putIfAbsent(kunci, () async {
    try {
      final file = await tempatMedia(bucket, path);
      if (await file.exists()) return file.path;
      await file.parent.create(recursive: true);
      final url = bucket == 'chat'
          ? await db.storage.from(bucket).createSignedUrl(path, 3600)
          : db.storage.from(bucket).getPublicUrl(path);
      final klien = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final jawab = await (await klien.getUrl(Uri.parse(url))).close();
        if (jawab.statusCode != 200) {
          throw HttpException('Gagal mengunduh (${jawab.statusCode})');
        }
        // Tulis ke berkas sementara dulu, supaya tidak tersimpan setengah.
        final sementara = File('${file.path}.part');
        await jawab.pipe(sementara.openWrite());
        await sementara.rename(file.path);
      } finally {
        klien.close();
      }
      return file.path;
    } catch (_) {
      _unduhan.remove(kunci); // gagal: coba lagi nanti
      rethrow;
    }
  });
}

/// Alamat internet atau berkas di HP.
ImageProvider gambarDari(String s) =>
    s.startsWith('http') ? NetworkImage(s) : FileImage(File(s)) as ImageProvider;

/// Gambar yang disimpan di HP setelah pertama kali dimuat.
@immutable
class GambarSimpan extends ImageProvider<GambarSimpan> {
  const GambarSimpan(this.bucket, this.path);
  final String bucket, path;

  @override
  Future<GambarSimpan> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
          GambarSimpan key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _muat(decode), scale: 1);

  Future<ui.Codec> _muat(ImageDecoderCallback decode) async {
    try {
      final isi = await File(await berkasMedia(bucket, path)).readAsBytes();
      return await decode(await ui.ImmutableBuffer.fromUint8List(isi));
    } catch (_) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is GambarSimpan && other.bucket == bucket && other.path == path;

  @override
  int get hashCode => Object.hash(bucket, path);
}

DateTime? _terakhirSemua;

/// Ambil semua grup, anggota, pesan, dan medianya sejak aplikasi dibuka,
/// supaya bisa dilihat offline walaupun grupnya belum pernah diketuk.
Future<void> muatSemua() async {
  final lalu = _terakhirSemua;
  if (lalu != null && DateTime.now().difference(lalu).inMinutes < 2) return;
  _terakhirSemua = DateTime.now();
  try {
    final akun = db.auth.currentUser?.id ?? '';
    final grup = await denganCadangan('grup', () => db.from('grup').select());
    final profil = await denganCadangan(
        'profil_grup', () => db.from('profil').select('user_id,nama,foto'));
    final foto = {
      for (final p in profil) p['user_id'] as String: p['foto'] as String?
    };
    for (final g in grup) {
      final id = g['id'] as Object;
      final anggota = await denganCadangan(
          'anggota_$id',
          () async => await db.rpc('nomor_anggota', params: {'g': '$id'})
              as List);
      for (final a in anggota) {
        final uid = a['user_id'] as String;
        await denganCadangan('foto_$uid',
            () => db.from('profil').select('foto').eq('user_id', uid));
        final f = foto[uid];
        if (f != null) {
          berkasMedia('avatars', f).then((_) {}, onError: (_) {});
        }
      }
      final isi = await db
          .from('pesan_grup')
          .select()
          .eq('grup_id', id)
          .order('id', ascending: false)
          .limit(200);
      await _simpan(akun, 'pesan_grup', '$id', isi);
      _unduhOtomatis(isi);
    }
  } catch (e) {
    _terakhirSemua = null; // gagal (misalnya offline): coba lagi nanti
    debugPrint('Muat otomatis tertunda: $e');
  }
}

Future<List<Map<String, Object?>>> eksporChat(String akun) async =>
    (await _lokal()).query('pesan',
        columns: ['jenis', 'id', 'grup', 'data'],
        where: 'akun = ?',
        whereArgs: [akun]);

/// Mengembalikan jumlah pesan yang baru ditambahkan.
Future<int> imporChat(String akun, List<dynamic> isi) async {
  final d = await _lokal();
  Future<int> hitung() async => (await d.rawQuery(
          'select count(*) as n from pesan where akun = ?', [akun]))
      .first['n'] as int;
  final sebelum = await hitung();
  await d.transaction((t) async {
    final b = t.batch();
    for (final p in isi) {
      final m = p as Map;
      b.insert(
          'pesan',
          {
            'akun': akun,
            'jenis': m['jenis'],
            'id': m['id'],
            'grup': m['grup'],
            'data': m['data'],
          },
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await b.commit(noResult: true);
  });
  return await hitung() - sebelum;
}
