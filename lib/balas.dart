import 'dart:io' show Platform;
import 'dart:ui';
import 'teks.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'bahasa.dart';
import 'belum.dart';
import 'chat.dart';
import 'grup.dart';
import 'kaca.dart';
import 'main.dart';
import 'suara.dart';

/// Pesan yang sedang dibalas.
typedef Balasan = ({String dari, String isi});

/// Kolom tambahan saat mengirim balasan.
Map<String, dynamic> kolomBalas(Balasan? b) =>
    b == null ? {} : {'balas_dari': b.dari, 'balas_isi': b.isi};

const _emoji = ['❤️', '😂', '😭', '👍', '👎', '😡', '🤔', '🔥', '🥰', '👌'];

bool _pesanGrup(Map<String, dynamic> p) => p.containsKey('grup_id');

String _kunciHapus(Map<String, dynamic> p) =>
    'hapus_${_pesanGrup(p) ? 'g' : 'p'}_${db.auth.currentUser!.id}';

/// Pesan yang sudah "dihapus untuk saya" di HP ini.
String _kunciBersih(String chat) =>
    'bersih_${db.auth.currentUser!.id}_$chat';

bool chatDihapus(String chat) => catatan?.getInt(_kunciBersih(chat)) != null;

/// Hapus chat untuk saya: pesan sampai id ini tidak ditampilkan lagi.
Future<void> bersihkanChat(String chat, int sampai) async {
  final c = await muatCatatan();
  await c.setInt(_kunciBersih(chat), sampai);
  sudahBaca.value++;
}

bool tersembunyi(Map<String, dynamic> p) =>
    idPesan(p) <=
        (catatan?.getInt(_kunciBersih(p['grup_id'] != null
                ? kunciGrup(p['grup_id'])
                : kunciPribadi(p['dari'], p['ke']))) ??
            -1) ||
    (catatan?.getStringList(_kunciHapus(p))?.contains('${p['id']}') ?? false);

Future<void> _hapusUntukSaya(Map<String, dynamic> p) async {
  final c = await muatCatatan();
  final kunci = _kunciHapus(p);
  await c.setStringList(kunci, [...?c.getStringList(kunci), '${p['id']}']);
  sudahBaca.value++;
}

Future<void> _reaksi(
    BuildContext context, Map<String, dynamic> p, String emoji) async {
  try {
    await db.rpc(_pesanGrup(p) ? 'reaksi_grup' : 'reaksi_pesan',
        params: {'pesan_id': '${p['id']}', 'emoji': emoji});
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}

Future<void> _tarik(BuildContext context, Map<String, dynamic> p) async {
  try {
    await db.rpc(_pesanGrup(p) ? 'tarik_grup' : 'tarik_pesan',
        params: {'pesan_id': '${p['id']}'});
  } catch (e) {
    if (context.mounted) pesanError(context, e);
    return;
  }
  // Foto dan suara ikut dihapus dari bucket, supaya tidak ada berkas yatim.
  await hapusBerkasChat(
      [p['foto'], p['audio'], p['file']].whereType<String>().toList());
}

Future<void> _simpanFoto(BuildContext context, String path) async {
  try {
    await Gal.putImageBytes(await db.storage.from('chat').download(path));
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(notifKaca(tr('Foto disimpan ke galeri')));
    }
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}

/// Emoji yang menempel di bawah gelembung.
Widget denganReaksi(Map<String, dynamic> p, bool aku, Widget gelembung) {
  final r = p['reaksi'];
  if (r is! Map || r.isEmpty) return gelembung;
  final jumlah = <String, int>{};
  for (final e in r.values) {
    jumlah['$e'] = (jumlah['$e'] ?? 0) + 1;
  }
  return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          aku ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        gelembung,
        Container(
          margin: EdgeInsets.only(
              top: 2, left: !aku && _pesanGrup(p) ? 46 : 8, right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x22000000))),
          child: TeksAsli(
              jumlah.entries
                  .map((e) => e.value > 1 ? '${e.key} ${e.value}' : e.key)
                  .join(' '),
              style: const TextStyle(color: ink, fontSize: 13)),
        ),
      ]);
}

/// Menu saat pesan ditahan: emoji di atas, pesan di tengah, menu di bawah.
void menuPesan(BuildContext context, Map<String, dynamic> p,
    {required Widget pesan,
    required bool aku,
    required VoidCallback balas,
    required VoidCallback segarkan,
    void Function(String isi)? terjemahkan}) {
  final isi = p['isi'] as String;
  final foto = p['foto'] as String?;
  final ditarik = p['ditarik'] == true;
  final r = p['reaksi'];
  final punyaku = r is Map ? r[db.auth.currentUser!.id] : null;
  HapticFeedback.mediumImpact();
  FocusManager.instance.primaryFocus?.unfocus();
  showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: tr('Tutup'),
      // Di PC latar digelapkan supaya menu tidak bercampur dengan pesan.
      barrierColor: Platform.isWindows ? Colors.black87 : Colors.black12,
      transitionDuration: const Duration(milliseconds: 220),
      transitionBuilder: (_, anim, __, child) {
        final halus = CurvedAnimation(parent: anim, curve: Curves.easeOut);
        return BackdropFilter(
          filter: ImageFilter.blur(
              sigmaX: 16 * halus.value, sigmaY: 16 * halus.value),
          child: FadeTransition(
              opacity: halus,
              child: ScaleTransition(
                  scale: Tween(begin: 0.92, end: 1.0).animate(halus),
                  child: child)),
        );
      },
      pageBuilder: (c, _, __) {
        Widget aksi(String label, IconData ikon, VoidCallback jalan,
            {Color warna = ink}) {
          return InkWell(
            onTap: () {
              Navigator.pop(c);
              jalan();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              child: Row(children: [
                Icon(ikon, color: warna, size: 21),
                const SizedBox(width: 14),
                Text(tr(label), style: TextStyle(color: warna, fontSize: 16)),
              ]),
            ),
          );
        }

        final barEmoji = Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
              color: Colors.white.withAlpha(240),
              borderRadius: BorderRadius.circular(32)),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(5),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final e in _emoji)
                GestureDetector(
                  onTap: () {
                    Navigator.pop(c);
                    // Ketuk emoji yang sama lagi untuk menghapusnya.
                    _reaksi(context, p, punyaku == e ? '' : e);
                  },
                  child: Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: punyaku == e ? const Color(0xFFF9DDE1) : null),
                    child: Text(e, style: const TextStyle(fontSize: 27)),
                  ),
                ),
            ]),
          ),
        );

        final menu = Container(
          width: 250,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
              color: Colors.white.withAlpha(235),
              borderRadius: BorderRadius.circular(24)),
          child: Material(
            type: MaterialType.transparency,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (!ditarik) ...[
                aksi('Balas', CupertinoIcons.reply, balas),
                aksi('Teruskan', CupertinoIcons.arrowshape_turn_up_right,
                    () => teruskan(context, p)),
                aksi('Salin', CupertinoIcons.doc_on_doc,
                    () => Clipboard.setData(ClipboardData(text: isi))),
                if (foto != null)
                  aksi('Simpan foto', CupertinoIcons.arrow_down_to_line,
                      () => _simpanFoto(context, foto))
                else if (terjemahkan != null && p['file'] == null)
                  aksi('Terjemahkan', CupertinoIcons.globe,
                      () => terjemahkan(isi)),
              ],
              aksi('Hapus untuk saya', CupertinoIcons.trash, () async {
                await _hapusUntukSaya(p);
                if (context.mounted) segarkan();
              }),
              if (aku && !ditarik)
                aksi('Tarik pesan', CupertinoIcons.arrow_counterclockwise,
                    () => _tarik(context, p),
                    warna: red),
            ]),
          ),
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.pop(c),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                      crossAxisAlignment: aku
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        if (!ditarik) barEmoji,
                        IgnorePointer(child: pesan),
                        const SizedBox(height: 8),
                        menu,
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
                  TeksAsli(nama(p['balas_dari'] as String? ?? ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: warna,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                  TeksAsli(kutipan,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: warna, fontSize: 13)),
                ]),
          ),
      ]);
}

/// Bar "membalas ..." di atas kolom ketik.
Widget barBalas(Balasan b, String nama, VoidCallback batal) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      child: kacaCair(
          r: 22,
          child: Padding(
            padding: const EdgeInsets.only(left: 14),
            child: Row(children: [
              const Icon(CupertinoIcons.reply, color: red, size: 18),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                    TeksAsli(nama,
                        style: const TextStyle(
                            color: red,
                            fontWeight: FontWeight.w700,
                            fontSize: 12)),
                    TeksAsli(b.isi,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: ink)),
                  ])),
              IconButton(
                  onPressed: batal,
                  icon: const Icon(Icons.close, size: 18, color: ink)),
            ]),
          )),
    );

typedef _Tujuan = ({String nama, String? nomor, Object? grup});

/// Daftar kontak, orang yang pernah chat, dan grup.
Future<List<_Tujuan>> _daftarTujuan(String? saya, String? utama) async {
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
      if (grupDiNomor(g['id'], saya, utama))
      (nama: g['nama'] as String, nomor: null, grup: g['id'] as Object),
  ];
}

Future<void> teruskan(BuildContext context, Map<String, dynamic> p) async {
  try {
    final mine = await nomorSaya();
    final pilihan =
        (await SharedPreferences.getInstance()).getString('nomor_aktif');
    final saya = mine.contains(pilihan) ? pilihan : mine.firstOrNull;
    await muatNomorGrup();
    final daftar = await _daftarTujuan(saya, mine.firstOrNull);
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
                    title: TeksAsli(t.nama),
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
      final akhiran = foto.contains('.stiker.')
          ? 'stiker.${foto.split('.').last}'
          : foto.endsWith('.gif') ? 'gif' : 'jpg';
      foto =
          '${db.auth.currentUser!.id}/${DateTime.now().millisecondsSinceEpoch}.$akhiran';
      await db.storage.from('chat').uploadBinary(foto, bytes);
    }
    String? audio = p['audio'] as String?;
    if (audio != null) audio = await salinSuara(audio);
    String? file = p['file'] as String?;
    if (file != null) {
      final baru = '${db.auth.currentUser!.id}/'
          '${DateTime.now().millisecondsSinceEpoch}/${file.split('/').last}';
      await db.storage.from('chat').copy(file, baru);
      file = baru;
    }
    final data = {
      'isi': p['isi'],
      'diteruskan': true,
      if (foto != null) 'foto': foto,
      if (audio != null) 'audio': audio,
      if (file != null) 'file': file,
    };
    if (t.grup != null) {
      await db.from('pesan_grup').insert({...data, 'grup_id': t.grup});
    } else {
      await db.from('pesan').insert({...data, 'dari': saya, 'ke': t.nomor});
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          notifKaca('${tr('Diteruskan ke')} ${t.nama}'));
    }
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}
