import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'teks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'chat.dart' show db;
import 'lokal.dart';
import 'main.dart';

/// Pesan yang menunggu internet (ikon jam), seperti di WhatsApp.
final antrean = ValueNotifier<List<Map<String, dynamic>>>([]);

/// Berkas yang belum terunggah: path di server -> tipe isinya.
Map<String, String?> _unggahan = {};
String? _milik;
Timer? _jadwal;
bool _sibuk = false;

bool offline(Object e) {
  final t = '$e';
  return t.contains('SocketException') ||
      t.contains('Failed host lookup') ||
      t.contains('ClientException') ||
      t.contains('TimeoutException') ||
      t.contains('AuthRetryableFetchException');
}

Future<void> muatAntrean() async {
  final uid = db.auth.currentUser?.id;
  if (uid == _milik) return;
  final c = await SharedPreferences.getInstance();
  if (uid == _milik) return;
  _milik = uid;
  final a = c.getString('antrean_$uid');
  final u = c.getString('unggahan_$uid');
  antrean.value = [
    if (a != null)
      for (final x in jsonDecode(a) as List)
        Map<String, dynamic>.from(x as Map)
  ];
  _unggahan = u == null ? {} : Map<String, String?>.from(jsonDecode(u) as Map);
}

Future<void> _simpan() async {
  final c = await SharedPreferences.getInstance();
  await c.setString('antrean_$_milik', jsonEncode(antrean.value));
  await c.setString('unggahan_$_milik', jsonEncode(_unggahan));
}

/// Unggah ke bucket "chat". Saat offline, berkasnya disimpan dulu di HP.
Future<void> unggahChat(String path, Uint8List isi, String? tipe) async {
  await muatAntrean();
  final file = await tempatMedia('chat', path);
  await file.parent.create(recursive: true);
  await file.writeAsBytes(isi);
  try {
    await db.storage.from('chat').uploadBinary(path, isi,
        fileOptions: FileOptions(contentType: tipe, upsert: true));
  } catch (e) {
    if (!offline(e)) rethrow;
    _unggahan[path] = tipe;
    await _simpan();
  }
}

List<String> _berkasBaris(Map<String, dynamic> data) {
  final foto = data['foto'] as String?;
  return [
    for (final k in const ['foto', 'audio', 'file'])
      if (data[k] is String) data[k] as String,
    if (foto != null && foto.endsWith('.live.jpg'))
      foto.replaceFirst(RegExp(r'jpg$'), 'mp4'),
  ];
}

/// Kirim pesan sekarang, atau masukkan antrean kalau tidak ada internet.
Future<void> kirimBaris(String tabel, Map<String, dynamic> data) async {
  await muatAntrean();
  final perluUnggah = _berkasBaris(data).any(_unggahan.containsKey);
  final adaAntrean = antrean.value.any((x) => x['gagal'] != true);
  if (!perluUnggah && !adaAntrean) {
    try {
      await db.from(tabel).insert(data);
      return;
    } catch (e) {
      if (!offline(e)) rethrow;
    }
  }
  antrean.value = [
    ...antrean.value,
    {'no': DateTime.now().microsecondsSinceEpoch, 'tabel': tabel, 'data': data}
  ];
  await _simpan();
  unawaited(kirimAntrean());
}

/// Kirim antrean berurutan. Berhenti kalau masih offline.
Future<void> kirimAntrean() async {
  if (_sibuk) return;
  _sibuk = true;
  try {
    await muatAntrean();
    while (true) {
      final i = antrean.value.indexWhere((x) => x['gagal'] != true);
      if (i < 0) break;
      final x = antrean.value[i];
      if (db.auth.currentSession?.isExpired ?? true) {
        await db.auth.refreshSession();
      }
      var gagal = false;
      try {
        final data = Map<String, dynamic>.from(x['data'] as Map);
        for (final path in _berkasBaris(data)) {
          if (!_unggahan.containsKey(path)) continue;
          final file = await tempatMedia('chat', path);
          await db.storage.from('chat').uploadBinary(
              path, await file.readAsBytes(),
              fileOptions:
                  FileOptions(contentType: _unggahan[path], upsert: true));
          _unggahan.remove(path);
          await _simpan();
        }
        await db.from(x['tabel'] as String).insert(data);
      } catch (e) {
        if (offline(e)) break;
        debugPrint('Pesan antrean ditolak: $e');
        gagal = true;
      }
      antrean.value = [
        for (final y in antrean.value)
          if (y['no'] != x['no']) y else if (gagal) {...y, 'gagal': true}
      ];
      await _simpan();
    }
  } catch (e) {
    debugPrint('Antrean menunggu: $e');
  } finally {
    _sibuk = false;
  }
}

void mulaiAntrean() {
  _jadwal ??=
      Timer.periodic(const Duration(seconds: 5), (_) => kirimAntrean());
  unawaited(kirimAntrean());
}

/// Gelembung pesan yang belum terkirim, di atas kolom ketik.
class AntreanChat extends StatelessWidget {
  const AntreanChat({super.key, required this.cocok});
  final bool Function(String tabel, Map data) cocok;

  Future<void> _hapus(BuildContext context, Object? no) async {
    final ya = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text('Batalkan pesan ini?'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Tidak')),
                TextButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Hapus')),
              ],
            ));
    if (ya != true) return;
    antrean.value = [
      for (final y in antrean.value)
        if (y['no'] != no) y
    ];
    await _simpan();
  }

  Widget _isi(Map data) {
    final foto = data['foto'] as String?;
    if (foto == null) {
      return TeksAsli('${data['isi']}',
          style: const TextStyle(color: Colors.white, fontSize: 15));
    }
    return FutureBuilder<File>(
        future: tempatMedia('chat', foto),
        builder: (_, s) => s.data == null
            ? const SizedBox(width: 140, height: 140)
            : Image.file(s.data!,
                width: 140,
                height: 140,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.image, color: Colors.white, size: 60)));
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<List<Map<String, dynamic>>>(
        valueListenable: antrean,
        builder: (context, semua, _) {
          final milik = [
            for (final x in semua)
              if (cocok(x['tabel'] as String, x['data'] as Map)) x
          ];
          if (milik.isEmpty) return const SizedBox.shrink();
          return ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView(
                shrinkWrap: true,
                reverse: true,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final x in milik.reversed)
                    Align(
                      alignment: Alignment.centerRight,
                      child: GestureDetector(
                        onLongPress: () => _hapus(context, x['no']),
                        child: Container(
                          margin: const EdgeInsets.only(top: 6),
                          padding: const EdgeInsets.fromLTRB(14, 9, 10, 6),
                          constraints: const BoxConstraints(maxWidth: 280),
                          decoration: BoxDecoration(
                              color: red,
                              borderRadius: BorderRadius.circular(18)),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                _isi(x['data'] as Map),
                                const SizedBox(height: 3),
                                Icon(
                                    x['gagal'] == true
                                        ? Icons.error_outline
                                        : Icons.access_time,
                                    size: 14,
                                    color: Colors.white70),
                              ]),
                        ),
                      ),
                    ),
                ]),
          );
        },
      );
}
