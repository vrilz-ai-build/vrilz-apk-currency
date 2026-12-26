import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'chat.dart';
import 'kaca.dart';
import 'main.dart';

const awalanLink = 'https://vrilzzhub.grub.vrilzzsert.';
final ubahGrup = ValueNotifier(0);

Future<List<String>?> _isian(
    BuildContext context, String judul, List<String> label) async {
  final c = [for (final _ in label) TextEditingController()];
  final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (d) => CupertinoAlertDialog(
            title: Text(judul),
            content: Column(children: [
              for (var i = 0; i < label.length; i++)
                Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: CupertinoTextField(
                        controller: c[i], placeholder: label[i])),
            ]),
            actions: [
              CupertinoDialogAction(
                  onPressed: () => Navigator.pop(d), child: const Text('Batal')),
              CupertinoDialogAction(
                  onPressed: () => Navigator.pop(d, true),
                  child: const Text('OK')),
            ],
          ));
  return ok == true ? [for (final e in c) e.text.trim()] : null;
}

Future<void> gabungGrup(BuildContext context, String link) async {
  try {
    final kode = link.split(awalanLink).last.trim().split(RegExp(r'\s')).first;
    await db.rpc('gabung_grup', params: {'k': kode});
    ubahGrup.value++;
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Berhasil gabung, cek halaman Chat')));
    }
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}

Widget tombolGabung(BuildContext context, String isi) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: FilledButton.tonalIcon(
          onPressed: () => gabungGrup(context, isi),
          icon: const Icon(Icons.group_add_outlined),
          label: const Text('Gabung grup')),
    );

void menuGrup(BuildContext context) => showCupertinoModalPopup(
    context: context,
    builder: (s) => CupertinoActionSheet(
          actions: [
            CupertinoActionSheetAction(
                onPressed: () async {
                  Navigator.pop(s);
                  final v = await _isian(
                      context, 'Buat grup', ['Nama grup', 'Deskripsi grup']);
                  if (v == null || v[0].isEmpty) return;
                  try {
                    await db.rpc('buat_grup', params: {'n': v[0], 'd': v[1]});
                    ubahGrup.value++;
                  } catch (e) {
                    if (context.mounted) pesanError(context, e);
                  }
                },
                child: const Text('Buat grup')),
            CupertinoActionSheetAction(
                onPressed: () async {
                  Navigator.pop(s);
                  final v = await _isian(
                      context, 'Gabung grup', ['Tempel link grup']);
                  if (v == null || v[0].isEmpty || !context.mounted) return;
                  await gabungGrup(context, v[0]);
                },
                child: const Text('Gabung lewat link')),
          ],
          cancelButton: CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(s), child: const Text('Batal')),
        ));

class DaftarGrup extends StatelessWidget {
  const DaftarGrup({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: ubahGrup,
      builder: (_, __, ___) => FutureBuilder<List<Map<String, dynamic>>>(
          future: db.from('grup').select(),
          builder: (context, snap) => Column(children: [
                for (final g in snap.data ?? <Map<String, dynamic>>[])
                  tileKaca(ListTile(
                    leading: const CircleAvatar(
                        backgroundColor: red,
                        child: Icon(Icons.groups, color: Colors.white)),
                    title: Text(g['nama']),
                    subtitle: Text(g['deskripsi'],
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.push(context,
                        CupertinoPageRoute(builder: (_) => RoomGrup(grup: g))),
                  )),
              ])));
}

class RoomGrup extends StatefulWidget {
  const RoomGrup({super.key, required this.grup});
  final Map<String, dynamic> grup;
  @override
  State<RoomGrup> createState() => _RoomGrupState();
}

class _RoomGrupState extends State<RoomGrup> {
  final teks = TextEditingController();
  late final stream = db
      .from('pesan_grup')
      .stream(primaryKey: ['id'])
      .eq('grup_id', widget.grup['id'])
      .order('id', ascending: false)
      .limit(200);
  Map<String, String> nama = {};
  Map<String, String?> foto = {};

  @override
  void initState() {
    super.initState();
    db.from('profil').select('user_id,nama,foto').then((r) {
      if (mounted) {
        setState(() {
          nama = {
            for (final p in r) p['user_id'] as String: p['nama'] as String
          };
          foto = {
            for (final p in r) p['user_id'] as String: p['foto'] as String?
          };
        });
      }
    });
  }

  Future<void> kirim() async {
    final isi = teks.text.trim();
    if (isi.isEmpty) return;
    teks.clear();
    try {
      await db
          .from('pesan_grup')
          .insert({'grup_id': widget.grup['id'], 'isi': isi});
    } catch (e) {
      teks.text = isi;
      if (mounted) pesanError(context, e);
    }
  }

  void info() {
    final link = '$awalanLink${widget.grup['kode']}';
    showCupertinoModalPopup(
        context: context,
        builder: (s) => CupertinoActionSheet(
              title: Text(widget.grup['nama']),
              message: Text('${widget.grup['deskripsi']}\n\n$link'),
              actions: [
                CupertinoActionSheetAction(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: link));
                      Navigator.pop(s);
                    },
                    child: const Text('Salin link')),
                CupertinoActionSheetAction(
                    onPressed: () {
                      Navigator.pop(s);
                      SharePlus.instance.share(ShareParams(text: link));
                    },
                    child: const Text('Bagikan link')),
                CupertinoActionSheetAction(
                    isDestructiveAction: true,
                    onPressed: () async {
                      Navigator.pop(s);
                      await db
                          .from('anggota')
                          .delete()
                          .eq('grup_id', widget.grup['id'])
                          .eq('user_id', db.auth.currentUser!.id);
                      ubahGrup.value++;
                      if (mounted) Navigator.pop(context);
                    },
                    child: const Text('Keluar grup')),
              ],
              cancelButton: CupertinoActionSheetAction(
                  onPressed: () => Navigator.pop(s),
                  child: const Text('Tutup')),
            ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF7F1F2),
        appBar: AppBar(title: Text(widget.grup['nama']), actions: [
          IconButton(
              onPressed: info, icon: const Icon(CupertinoIcons.info_circle)),
        ]),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                  stream: stream,
                  builder: (context, snap) {
                    final isi = snap.data ?? <Map<String, dynamic>>[];
                    return ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.all(12),
                        itemCount: isi.length,
                        itemBuilder: (_, i) {
                          final p = isi[i];
                          final aku = p['user_id'] == db.auth.currentUser!.id;
                          return Align(
                            alignment: aku
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 280),
                              margin: const EdgeInsets.only(top: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                  color: aku ? red : Colors.white,
                                  borderRadius: BorderRadius.circular(20)),
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                if (!aku) fotoBulat(foto[p['user_id']], 12),
                                Text(
                                  aku
                                      ? p['isi']
                                      : '${nama[p['user_id']] ?? 'Pengguna'}\n${p['isi']}',
                                  style: TextStyle(
                                      color: aku ? Colors.white : ink)),
                                if ((p['isi'] as String).contains(awalanLink))
                                  tombolGabung(context, p['isi']),
                              ]),
                            ),
                          );
                        });
                  }),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                Expanded(
                    child: CupertinoTextField(
                        controller: teks,
                        placeholder: 'Pesan',
                        padding: const EdgeInsets.all(14),
                        onSubmitted: (_) => kirim())),
                IconButton.filled(
                    onPressed: kirim,
                    icon: const Icon(CupertinoIcons.arrow_up)),
              ]),
            ),
          ]),
        ),
      );
}
