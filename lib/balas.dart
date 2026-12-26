import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'bahasa.dart';
import 'chat.dart';
import 'main.dart';

/// Pesan yang sedang dibalas.
typedef Balasan = ({String dari, String isi});

/// Kolom tambahan saat mengirim balasan.
Map<String, dynamic> kolomBalas(Balasan? b) =>
    b == null ? {} : {'balas_dari': b.dari, 'balas_isi': b.isi};

/// Menu saat pesan ditahan.
void menuPesan(BuildContext context, Map<String, dynamic> p,
    {required VoidCallback balas, void Function(String isi)? terjemahkan}) {
  final isi = p['isi'] as String;
  showCupertinoModalPopup(
      context: context,
      builder: (c) {
        CupertinoActionSheetAction aksi(String label, VoidCallback jalan) =>
            CupertinoActionSheetAction(
                onPressed: () {
                  Navigator.pop(c);
                  jalan();
                },
                child: Text(tr(label)));
        return CupertinoActionSheet(
            actions: [
              aksi('Balas', balas),
              aksi('Teruskan', () => teruskan(context, p)),
              aksi('Salin', () => Clipboard.setData(ClipboardData(text: isi))),
              if (terjemahkan != null)
                aksi('Terjemahkan', () => terjemahkan(isi)),
            ],
            cancelButton: CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))));
      });
}

/// Geser pesan ke kanan untuk membalas.
Widget geserBalas(
        {required Key key,
        required VoidCallback balas,
        required Widget child}) =>
    Dismissible(
      key: key,
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: 0.2},
      confirmDismiss: (_) async {
        balas();
        return false; // pesan kembali ke tempatnya, tidak dihapus
      },
      background: const Align(
          alignment: Alignment.centerLeft,
          child: Icon(CupertinoIcons.reply, color: red)),
      child: child,
    );

/// Kotak kutipan dan label "Diteruskan" di dalam gelembung.
Widget kepalaPesan(Map<String, dynamic> p, bool aku, String Function(String) nama) {
  final warna = aku ? Colors.white : ink;
  final kutipan = p['balas_isi'] as String?;
  return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (p['diteruskan'] == true)
          Text('↪ ${tr('Diteruskan')}',
              style: TextStyle(
                  color: warna.withAlpha(180),
                  fontSize: 12,
                  fontStyle: FontStyle.italic)),
        if (kutipan != null)
          Container(
            constraints: const BoxConstraints(maxWidth: 220),
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
                color: warna.withAlpha(30),
                borderRadius: BorderRadius.circular(8)),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(nama(p['balas_dari'] as String? ?? ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: warna,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                  Text(kutipan,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: warna, fontSize: 13)),
                ]),
          ),
      ]);
}

/// Bar "membalas ..." di atas kolom ketik.
Widget barBalas(Balasan b, String nama, VoidCallback batal) => Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        const Icon(CupertinoIcons.reply, color: red, size: 18),
        const SizedBox(width: 10),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
              Text(nama,
                  style: const TextStyle(
                      color: red, fontWeight: FontWeight.w700, fontSize: 12)),
              Text(b.isi, maxLines: 1, overflow: TextOverflow.ellipsis),
            ])),
        IconButton(onPressed: batal, icon: const Icon(Icons.close, size: 18)),
      ]),
    );

typedef _Tujuan = ({String nama, String? nomor, Object? grup});

/// Daftar kontak, orang yang pernah chat, dan grup.
Future<List<_Tujuan>> _daftarTujuan(String? saya) async {
  final kontak = {
    for (final r in await db.from('kontak').select())
      r['number'] as String: r['nama'] as String
  };
  final nomor = <String>{...kontak.keys};
  if (saya != null) {
    final r = await db
        .from('pesan')
        .select('dari,ke')
        .order('id', ascending: false)
        .limit(500);
    for (final p in r) {
      if (p['dari'] == saya) nomor.add(p['ke'] as String);
      if (p['ke'] == saya) nomor.add(p['dari'] as String);
    }
  }
  return [
    for (final n in nomor) (nama: kontak[n] ?? n, nomor: n, grup: null),
    for (final g in await db.from('grup').select())
      (nama: g['nama'] as String, nomor: null, grup: g['id'] as Object),
  ];
}

Future<void> teruskan(BuildContext context, Map<String, dynamic> p) async {
  try {
    final mine = await nomorSaya();
    final pilihan =
        (await SharedPreferences.getInstance()).getString('nomor_aktif');
    final saya = mine.contains(pilihan) ? pilihan : mine.firstOrNull;
    final daftar = await _daftarTujuan(saya);
    if (!context.mounted) return;
    final t = await showModalBottomSheet<_Tujuan>(
        context: context,
        builder: (c) => SafeArea(
              child: ListView(shrinkWrap: true, children: [
                ListTile(
                    title: Text(tr('Teruskan ke...'),
                        style: const TextStyle(fontWeight: FontWeight.w700))),
                for (final t in daftar)
                  ListTile(
                    leading: Icon(t.grup == null
                        ? CupertinoIcons.person_fill
                        : CupertinoIcons.person_3_fill),
                    title: Text(t.nama),
                    onTap: () => Navigator.pop(c, t),
                  ),
              ]),
            ));
    if (t == null) return;
    if (t.grup == null && saya == null) throw 'Kamu belum punya nomor';

    // Foto disalin ulang supaya penerima baru boleh membukanya.
    String? foto = p['foto'] as String?;
    if (foto != null) {
      final bytes = await db.storage.from('chat').download(foto);
      foto =
          '${db.auth.currentUser!.id}/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await db.storage.from('chat').uploadBinary(foto, bytes);
    }
    final data = {
      'isi': p['isi'],
      'diteruskan': true,
      if (foto != null) 'foto': foto,
    };
    if (t.grup != null) {
      await db.from('pesan_grup').insert({...data, 'grup_id': t.grup});
    } else {
      await db.from('pesan').insert({...data, 'dari': saya, 'ke': t.nomor});
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${tr('Diteruskan ke')} ${t.nama}')));
    }
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}
