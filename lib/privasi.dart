import 'teks.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'bahasa.dart';
import 'chat.dart';
import 'kaca.dart';
import 'main.dart';

const modeFoto = {
  'semua': 'Semua orang',
  'pilihan': 'Kontak dipilih',
  'privat': 'Private',
};

Future<List<dynamic>> _terbagi() async {
  try {
    return await db.rpc('foto_terbagi') as List;
  } catch (e) {
    debugPrint('Gagal memuat foto terbagi: $e');
    return [];
  }
}

/// Foto per nomor: yang publik ditambah yang dibagikan khusus ke kita.
Future<List<dynamic>> fotoNomorTerlihat() async => [
      // Yang khusus ditaruh duluan supaya dipakai lebih dulu.
      ...await _terbagi(),
      ...await db.rpc('foto_nomor') as List,
    ];

/// Foto per akun yang dibagikan khusus ke kita.
Future<Map<String, String>> fotoKhusus() async => {
      for (final r in await _terbagi())
        if (r['foto'] != null) r['user_id'] as String: r['foto'] as String
    };

/// Pilih siapa yang boleh melihat foto profil. True kalau berubah.
Future<bool> aturPrivasiFoto(BuildContext context) async {
  final mode = await showCupertinoModalPopup<String>(
      context: context,
      builder: (c) => CupertinoActionSheet(
            title: Text(tr('Siapa yang bisa lihat foto profil')),
            actions: [
              for (final e in modeFoto.entries)
                CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(c, e.key),
                    child: Text(tr(e.value))),
            ],
            cancelButton: CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
          ));
  if (mode == null || !context.mounted) return false;
  try {
    List<String>? izin;
    if (mode == 'pilihan') {
      final lama = await db
          .from('foto_privasi')
          .select('izin')
          .eq('user_id', db.auth.currentUser!.id)
          .maybeSingle();
      if (!context.mounted) return false;
      izin = await Navigator.push<List<String>>(
          context,
          CupertinoPageRoute(
              builder: (_) => _PilihKontak(
                  awal: {...((lama?['izin'] as List?) ?? []).cast<String>()})));
      if (izin == null) return false;
    }
    await db.rpc('atur_foto', params: {'p_mode': mode, 'p_izin': izin});
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(notifKaca(tr('Privasi foto disimpan')));
    }
    return true;
  } catch (e) {
    if (context.mounted) pesanError(context, e);
    return false;
  }
}

class _PilihKontak extends StatefulWidget {
  const _PilihKontak({required this.awal});
  final Set<String> awal;
  @override
  State<_PilihKontak> createState() => _PilihKontakState();
}

class _PilihKontakState extends State<_PilihKontak> {
  late final dipilih = {...widget.awal};
  final data = db.from('kontak').select().order('nama', ascending: true);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Kontak dipilih')), actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, dipilih.toList()),
              child: Text(tr('Simpan'))),
        ]),
        body: FutureBuilder(
            future: data,
            builder: (_, snap) {
              if (snap.hasError) {
                return Center(child: Text(pesanRamah(snap.error!)));
              }
              final isi = snap.data;
              if (isi == null) {
                return const Center(child: CupertinoActivityIndicator());
              }
              if (isi.isEmpty) {
                return Center(child: Text(tr('Belum ada kontak tersimpan')));
              }
              return ListView(children: [
                for (final r in isi)
                  CheckboxListTile(
                    value: dipilih.contains(r['number']),
                    title: TeksAsli(r['nama'] as String),
                    subtitle: TeksAsli(r['number'] as String),
                    onChanged: (v) => setState(() {
                      final n = r['number'] as String;
                      v == true ? dipilih.add(n) : dipilih.remove(n);
                    }),
                  ),
              ]);
            }),
      );
}
