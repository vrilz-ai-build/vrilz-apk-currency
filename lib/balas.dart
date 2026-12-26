import 'dart:ui';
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

/// Menu saat pesan ditahan, gaya iPhone: latar diburamkan, pesannya menonjol.
void menuPesan(BuildContext context, Map<String, dynamic> p,
    {required Widget pesan,
    required bool aku,
    required VoidCallback balas,
    void Function(String isi)? terjemahkan}) {
  final isi = p['isi'] as String;
  HapticFeedback.mediumImpact();
  FocusManager.instance.primaryFocus?.unfocus();
  showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: tr('Tutup'),
      barrierColor: Colors.black26,
      transitionDuration: const Duration(milliseconds: 220),
      transitionBuilder: (_, anim, __, child) {
        final halus = CurvedAnimation(parent: anim, curve: Curves.easeOut);
        return BackdropFilter(
          filter: ImageFilter.blur(
              sigmaX: 14 * halus.value, sigmaY: 14 * halus.value),
          child: FadeTransition(
              opacity: halus,
              child: ScaleTransition(
                  scale: Tween(begin: 0.92, end: 1.0).animate(halus),
                  child: child)),
        );
      },
      pageBuilder: (c, _, __) {
        Widget aksi(String label, IconData ikon, VoidCallback jalan) =>
            InkWell(
              onTap: () {
                Navigator.pop(c);
                jalan();
              },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                child: Row(children: [
                  Expanded(
                      child: Text(tr(label),
                          style: const TextStyle(color: ink, fontSize: 16))),
                  Icon(ikon, color: ink, size: 20),
                ]),
              ),
            );
        final menu = [
          aksi('Balas', CupertinoIcons.reply, balas),
          aksi('Teruskan', CupertinoIcons.arrowshape_turn_up_right,
              () => teruskan(context, p)),
          aksi('Salin', CupertinoIcons.doc_on_doc,
              () => Clipboard.setData(ClipboardData(text: isi))),
          if (terjemahkan != null)
            aksi('Terjemahkan', CupertinoIcons.globe, () => terjemahkan(isi)),
        ];
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.pop(c),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                      crossAxisAlignment: aku
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        IgnorePointer(child: pesan),
                        const SizedBox(height: 10),
                        Container(
                          width: 240,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                              color: Colors.white.withAlpha(235),
                              borderRadius: BorderRadius.circular(16)),
                          child: Material(
                            type: MaterialType.transparency,
                            child:
                                Column(mainAxisSize: MainAxisSize.min, children: [
                              for (var i = 0; i < menu.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                      height: 1, color: Color(0x1F000000)),
                                menu[i],
                              ]
                            ]),
                          ),
                        ),
                      ]),
                ),
              ),
            ),
          ),
        );
      });
}

/// Geser pesan ke kanan untuk membalas. Geserannya dibatasi seperti di chat
/// pada umumnya, lalu pesan balik lagi ke tempatnya.
Widget geserBalas(
        {required Key key,
        required VoidCallback balas,
        required Widget child}) =>
    _GeserBalas(key: key, balas: balas, child: child);

class _GeserBalas extends StatefulWidget {
  const _GeserBalas({super.key, required this.balas, required this.child});
  final VoidCallback balas;
  final Widget child;
  @override
  State<_GeserBalas> createState() => _GeserBalasState();
}

class _GeserBalasState extends State<_GeserBalas> {
  static const _batas = 64.0; // paling jauh pesan bisa digeser
  static const _picu = 44.0; // lewat titik ini = balas
  double jarak = 0;
  bool ditarik = false;

  void geser(DragUpdateDetails d) {
    final baru = (jarak + d.delta.dx).clamp(0.0, _batas);
    if (jarak < _picu && baru >= _picu) HapticFeedback.lightImpact();
    setState(() {
      jarak = baru;
      ditarik = true;
    });
  }

  void lepas({bool batal = false}) {
    final kena = !batal && jarak >= _picu;
    setState(() {
      jarak = 0;
      ditarik = false;
    });
    if (kena) widget.balas();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragUpdate: geser,
        onHorizontalDragEnd: (_) => lepas(),
        onHorizontalDragCancel: () => lepas(batal: true),
        child: Stack(children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Opacity(
                opacity: (jarak / _picu).clamp(0.0, 1.0),
                child: const Icon(CupertinoIcons.reply, color: red, size: 22),
              ),
            ),
          ),
          AnimatedContainer(
            // ikut jari tanpa jeda, baliknya pakai animasi
            duration: Duration(milliseconds: ditarik ? 0 : 180),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(jarak, 0, 0),
            child: widget.child,
          ),
        ]),
      );
}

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
