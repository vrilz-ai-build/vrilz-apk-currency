import 'dart:convert';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'chat.dart';
import 'kaca.dart';
import 'lokal.dart';

void _notif(BuildContext c, String teks) {
  if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(notifKaca(teks));
}

/// Simpan seluruh chat di HP ke satu berkas.
Future<void> buatCadangan(BuildContext context) async {
  try {
    final akun = db.auth.currentUser!.id;
    final isi = await eksporChat(akun);
    if (isi.isEmpty) {
      if (context.mounted) _notif(context, 'Belum ada chat untuk dicadangkan');
      return;
    }
    final data = gzip.encode(utf8.encode(
        jsonEncode({'versi': 1, 'akun': akun, 'pesan': isi})));
    final nama =
        'VrilzzSert-chat-${DateTime.now().toIso8601String().substring(0, 10)}.vzbackup';
    if (Platform.isWindows) {
      final tujuan = await getSaveLocation(suggestedName: nama);
      if (tujuan == null) return;
      await File(tujuan.path).writeAsBytes(data);
      if (context.mounted) _notif(context, 'Cadangan tersimpan');
    } else {
      final file = File('${(await getTemporaryDirectory()).path}/$nama');
      await file.writeAsBytes(data);
      await SharePlus.instance
          .share(ShareParams(files: [XFile(file.path)]));
    }
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}

/// Masukkan chat dari berkas cadangan. Pesan yang sudah ada tidak ditimpa.
Future<void> pulihkanCadangan(BuildContext context) async {
  try {
    final f = await openFile();
    if (f == null) return;
    final Map data;
    try {
      data = jsonDecode(utf8.decode(gzip.decode(await f.readAsBytes()))) as Map;
    } catch (_) {
      if (context.mounted) _notif(context, 'Ini bukan berkas cadangan');
      return;
    }
    final akun = db.auth.currentUser!.id;
    if (data['akun'] != akun) {
      if (context.mounted) _notif(context, 'Cadangan ini milik akun lain');
      return;
    }
    final jumlah = await imporChat(akun, data['pesan'] as List);
    if (context.mounted) {
      _notif(context, '$jumlah pesan dipulihkan. Buka ulang aplikasinya.');
    }
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}
