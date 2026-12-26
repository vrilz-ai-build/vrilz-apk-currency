import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'bahasa.dart';
import 'main.dart';

SupabaseClient get db => Supabase.instance.client;
const idAi = '__ai__';

Future<List<String>> nomorSaya() async => [
      for (final r in await db
          .from('nomor')
          .select('number')
          .eq('user_id', db.auth.currentUser!.id))
        r['number'] as String
    ];

Future<Map<String, dynamic>> profilSaya() async {
  final uid = db.auth.currentUser!.id;
  final ada = await db.from('profil').select().eq('user_id', uid).maybeSingle();
  if (ada != null) return ada;
  final nama = db.auth.currentUser?.userMetadata?['full_name'] as String? ?? tr('Pengguna');
  await db.from('profil').insert({'user_id': uid, 'nama': nama});
  return {'user_id': uid, 'nama': nama, 'foto': null, 'centang_biru': true};
}

String? urlFoto(String? path, String bucket) =>
    path == null ? null : db.storage.from(bucket).getPublicUrl(path);

void pesanError(BuildContext c, Object e) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(
      content: Text(e is PostgrestException ? e.message : 'Gagal: $e')));
}

Future<String?> unggah(String bucket, XFile file) async {
  final uid = db.auth.currentUser!.id;
  final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.jpg';
  await db.storage.from(bucket).uploadBinary(path, await file.readAsBytes(),
      fileOptions: FileOptions(contentType: file.mimeType ?? 'image/jpeg', upsert: true));
  return path;
}

Future<XFile?> pilihFoto(BuildContext context) => showCupertinoModalPopup<XFile?>(
      context: context,
      builder: (c) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(
                  c, ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 80)),
              child: Text(tr('Kamera'))),
          CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(
                  c, ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80)),
              child: Text(tr('Galeri'))),
        ],
        cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
      ),
    ).then((v) => v as Future<XFile?>?).then((f) => f);

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  static int tab = 0;

  Widget item(int i, IconData icon, String label) => Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => tab = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: tab == i ? Colors.white.withAlpha(210) : null,
              borderRadius: BorderRadius.circular(30),
            ),
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: tab == i ? red : ink),
              Text(label,
                  style: TextStyle(fontSize: 11, color: tab == i ? red : ink)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBody: true,
        body: switch (tab) {
          0 => const Home(),
          1 => const ChatPage(),
          2 => const StatusPage(),
          _ => const Pengaturan(),
        },
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(36),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  height: 70,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withAlpha(170),
                          const Color(0x40C8102E),
                        ]),
                    borderRadius: BorderRadius.circular(36),
                    border: Border.all(color: Colors.white, width: 1.2),
                  ),
                  child: Row(children: [
                    item(0, CupertinoIcons.house_fill, tr('Beranda')),
                    item(1, CupertinoIcons.chat_bubble_2_fill, 'Chat'),
                    item(2, Icons.donut_large, tr('Status')),
                    item(3, CupertinoIcons.gear_solid, tr('Pengaturan')),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  List<String> nomor = [];
  String? aktif;
  Map<String, String> kontak = {};
  final stream = db
      .from('pesan')
      .stream(primaryKey: ['id'])
      .order('id', ascending: false)
      .limit(500);
  @override
  void initState() {
    super.initState();
    muat();
  }

  Future<void> muat() async {
    try {
      final n = await nomorSaya();
      final k = await db.from('kontak').select();
      if (!mounted) return;
      setState(() {
        nomor = n;
        aktif = n.contains(aktif) ? aktif : n.firstOrNull;
        kontak = {
          for (final r in k) r['number'] as String: r['nama'] as String
        };
      });
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  Future<void> daftar() async {
    try {
      aktif = await db.rpc('buat_nomor') as String;
      await muat();
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  Future<void> tambah([String awal = '']) async {
    final nama = TextEditingController();
    final no = TextEditingController(
        text: awal.isEmpty ? '+62 9233 784 ' : awal);
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (c) => CupertinoAlertDialog(
        title: Text(tr('Simpan kontak')),
        content: Column(children: [
          const SizedBox(height: 12),
          CupertinoTextField(controller: nama, placeholder: tr('Nama')),
          const SizedBox(height: 8),
          CupertinoTextField(
              controller: no, keyboardType: TextInputType.phone),
        ]),
        actions: [
          CupertinoDialogAction(
              onPressed: () => Navigator.pop(c),
              child: Text(tr('Batal'))),
          CupertinoDialogAction(
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr('Simpan'))),
        ],
      ),
    );
    if (ok != true || nama.text.trim().isEmpty) return;
    try {
      await db.from('kontak').upsert(
          {'number': no.text.trim(), 'nama': nama.text.trim()},
          onConflict: 'owner,number');
      await muat();
    } catch (e) {
      if (mounted) pesanError(context, 'Nomor tidak terdaftar');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chat'), actions: [
        IconButton(onPressed: muat, icon: const Icon(CupertinoIcons.refresh)),
        IconButton(
            onPressed: () => tambah(), icon: const Icon(CupertinoIcons.person_add)),
      ]),
      body: aktif == null
          ? Center(
              child: FilledButton(
                  onPressed: daftar,
                  child: Text(tr('Daftar, dapatkan nomor'))))
          : StreamBuilder<List<Map<String, dynamic>>>(
                    stream: stream,
                    builder: (context, snap) {
                      final terakhir = <String, String>{};
                      for (final p in snap.data ?? []) {
                        if (p['dari'] == aktif) {
                          terakhir.putIfAbsent(p['ke'], () => p['isi']);
                        } else if (p['ke'] == aktif) {
                          terakhir.putIfAbsent(p['dari'], () => p['isi']);
                        }
                      }
                      final semua = {...terakhir.keys, ...kontak.keys};
                      return ListView(
                          padding: const EdgeInsets.only(bottom: 110),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Wrap(spacing: 8, children: [
                                for (final n in nomor)
                                  ChoiceChip(
                                      label: Text(n),
                                      selected: n == aktif,
                                      onSelected: (_) =>
                                          setState(() => aktif = n)),
                                if (nomor.length < 2)
                                  ActionChip(
                                      label: Text(tr('+ Nomor')),
                                      onPressed: daftar),
                              ]),
                            ),
                            ListTile(
                              leading: const CircleAvatar(
                                  backgroundColor: red,
                                  child: Icon(Icons.auto_awesome,
                                      color: Colors.white)),
                              title: Row(children: const [
                                Text('VrilzzHub Meta',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w700)),
                                SizedBox(width: 4),
                                Icon(Icons.verified,
                                    color: Colors.blue, size: 17),
                              ]),
                              subtitle: Text(tr('Asisten AI • tanya apa saja')),
                              onTap: () => Navigator.push(context,
                                  CupertinoPageRoute(builder: (_) => const RoomAi())),
                            ),
                            const Divider(height: 1),
                            for (final n in semua)
                              ListTile(
                                leading: const CircleAvatar(
                                    child: Icon(CupertinoIcons.person_fill)),
                                title: Text(kontak[n] ?? n),
                                subtitle: Text(terakhir[n] ?? n,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                trailing: kontak.containsKey(n)
                                    ? null
                                    : TextButton(
                                        onPressed: () => tambah(n),
                                        child: Text(tr('Simpan'))),
                                onTap: () => Navigator.push(
                                    context,
                                    CupertinoPageRoute(
                                        builder: (_) => Room(
                                            saya: aktif!,
                                            dia: n,
                                            nama: kontak[n] ?? n))),
                              ),
                          ]);
                    }),
    );
  }
}

class StatusPage extends StatefulWidget {
  const StatusPage({super.key});
  @override
  State<StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<StatusPage> {
  final stream =
      db.from('cerita').stream(primaryKey: ['id']).order('dibuat', ascending: false);
  Map<String, String> namaOrang = {};

  @override
  void initState() {
    super.initState();
    db.from('profil').select('user_id,nama').then((r) {
      if (mounted) {
        setState(() => namaOrang = {
              for (final p in r) p['user_id'] as String: p['nama'] as String
            });
      }
    });
  }

  Future<void> tambahCerita() async {
    final foto = await pilihFoto(context);
    if (foto == null) return;
    try {
      final path = await unggah('cerita', foto);
      await db.from('cerita').insert({'foto': path});
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(tr('Story dibagikan'))));
      }
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  Widget baris(List<Map<String, dynamic>> list, String nama) => ListTile(
        leading: Container(
          padding: const EdgeInsets.all(2.5),
          decoration: const BoxDecoration(shape: BoxShape.circle, color: red),
          child: CircleAvatar(
              backgroundImage:
                  NetworkImage(urlFoto(list.first['foto'], 'cerita')!)),
        ),
        title: Text(nama),
        onTap: () => Navigator.push(context,
            CupertinoPageRoute(builder: (_) => LihatCerita(list: list, nama: nama))),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Status'))),
        body: StreamBuilder<List<Map<String, dynamic>>>(
            stream: stream,
            builder: (context, snap) {
              final orang = <String, List<Map<String, dynamic>>>{};
              for (final c in snap.data ?? <Map<String, dynamic>>[]) {
                orang.putIfAbsent(c['user_id'] as String, () => []).add(c);
              }
              final milikku = orang.remove(db.auth.currentUser!.id);
              return ListView(
                  padding: const EdgeInsets.only(bottom: 110),
                  children: [
                    ListTile(
                      leading: const CircleAvatar(
                          backgroundColor: red,
                          child: Icon(Icons.add, color: Colors.white)),
                      title: Text(tr('Tambah status')),
                      subtitle: Text(tr('Hilang setelah 24 jam')),
                      onTap: tambahCerita,
                    ),
                    if (milikku != null) baris(milikku, tr('Status saya')),
                    const Divider(height: 1),
                    for (final e in orang.entries)
                      baris(e.value, namaOrang[e.key] ?? tr('Pengguna')),
                  ]);
            }),
      );
}

class LihatCerita extends StatelessWidget {
  const LihatCerita({super.key, required this.list, required this.nama});
  final List<Map<String, dynamic>> list;
  final String nama;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: PageView(children: [
            for (final c in list)
              Stack(fit: StackFit.expand, children: [
                if (c['foto'] != null)
                  Image.network(urlFoto(c['foto'], 'cerita')!, fit: BoxFit.contain),
                Positioned(
                    top: 16,
                    left: 16,
                    child: Text(nama,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w700))),
                Positioned(
                    top: 14,
                    right: 10,
                    child: IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, color: Colors.white))),
              ]),
          ]),
        ),
      );
}

class Room extends StatefulWidget {
  const Room(
      {super.key, required this.saya, required this.dia, required this.nama});
  final String saya, dia, nama;
  @override
  State<Room> createState() => _RoomState();
}

class _RoomState extends State<Room> {
  final teks = TextEditingController();
  final stream = db
      .from('pesan')
      .stream(primaryKey: ['id'])
      .order('id', ascending: false)
      .limit(500);
  bool centangBiruSaya = true;

  @override
  void initState() {
    super.initState();
    profilSaya().then((p) => setState(() => centangBiruSaya = p['centang_biru'] as bool));
  }

  Future<void> tandaiDibaca(List<Map<String, dynamic>> isi) async {
    if (!centangBiruSaya) return;
    final belum = isi.where((p) => p['ke'] == widget.saya && p['dibaca'] == null);
    for (final p in belum) {
      db.from('pesan').update({'dibaca': DateTime.now().toIso8601String()}).eq('id', p['id']);
    }
  }

  Future<void> kirim() async {
    final isi = teks.text.trim();
    if (isi.isEmpty) return;
    teks.clear();
    try {
      await db
          .from('pesan')
          .insert({'dari': widget.saya, 'ke': widget.dia, 'isi': isi});
    } catch (e) {
      teks.text = isi;
      if (mounted) pesanError(context, e);
    }
  }

  Future<void> terjemahkan(String isi) async {
    showCupertinoDialog(
        context: context,
        builder: (_) => const CupertinoAlertDialog(content: Padding(
            padding: EdgeInsets.all(12), child: CupertinoActivityIndicator())));
    try {
      final res = await db.functions.invoke('obrolan', body: {'action': 'translate', 'text': isi});
      if (!mounted) return;
      Navigator.pop(context);
      showCupertinoDialog(
          context: context,
          builder: (c) => CupertinoAlertDialog(
                title: Text(tr('Terjemahan')),
                content: Text(res.data['hasil'] as String? ?? '-'),
                actions: [
                  CupertinoDialogAction(
                      onPressed: () => Navigator.pop(c), child: Text(tr('Tutup')))
                ],
              ));
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) pesanError(context, e);
    }
  }

  void tahanPesan(String isi) => showCupertinoModalPopup(
      context: context,
      builder: (c) => CupertinoActionSheet(actions: [
        CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(c);
              Clipboard.setData(ClipboardData(text: isi));
            },
            child: Text(tr('Salin'))),
        CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(c);
              terjemahkan(isi);
            },
            child: Text(tr('Terjemahkan'))),
      ], cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(c), child: Text(tr('Batal')))));

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF7F1F2),
        appBar: AppBar(title: Text(widget.nama)),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                  stream: stream,
                  builder: (context, snap) {
                    final isi = [
                      for (final p in snap.data ?? <Map<String, dynamic>>[])
                        if ((p['dari'] == widget.saya &&
                                p['ke'] == widget.dia) ||
                            (p['dari'] == widget.dia && p['ke'] == widget.saya))
                          p
                    ];
                    WidgetsBinding.instance.addPostFrameCallback((_) => tandaiDibaca(isi));
                    return ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.all(12),
                        itemCount: isi.length,
                        itemBuilder: (_, i) {
                          final p = isi[i];
                          final aku = p['dari'] == widget.saya;
                          final dibaca = p['dibaca'] != null;
                          return Align(
                            alignment: aku
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: GestureDetector(
                              onLongPress: () => tahanPesan(p['isi']),
                              child: Container(
                                constraints: const BoxConstraints(maxWidth: 280),
                                margin: const EdgeInsets.only(top: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                    color: aku ? red : Colors.white,
                                    borderRadius: BorderRadius.circular(20)),
                                child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(p['isi'],
                                          style: TextStyle(
                                              color: aku ? Colors.white : ink)),
                                      if (aku)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 3),
                                          child: Icon(
                                              dibaca && centangBiruSaya
                                                  ? Icons.done_all
                                                  : Icons.done,
                                              size: 15,
                                              color: dibaca && centangBiruSaya
                                                  ? Colors.lightBlueAccent
                                                  : Colors.white70),
                                        ),
                                    ]),
                              ),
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
                        placeholder: tr('Pesan'),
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

class RoomAi extends StatefulWidget {
  const RoomAi({super.key});
  @override
  State<RoomAi> createState() => _RoomAiState();
}

class _RoomAiState extends State<RoomAi> {
  final teks = TextEditingController();
  final pesan = <(bool, String)>[];
  bool busy = false;

  Future<void> kirim() async {
    final isi = teks.text.trim();
    if (isi.isEmpty || busy) return;
    teks.clear();
    setState(() {
      pesan.insert(0, (true, isi));
      busy = true;
    });
    try {
      final res = await db.functions.invoke('obrolan', body: {'action': 'chat', 'text': isi});
      pesan.insert(0, (false, res.data['hasil'] as String? ?? '...'));
    } catch (e) {
      pesan.insert(0, (false, 'Gagal: $e'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF7F1F2),
        appBar: AppBar(title: Row(children: const [
          Text('VrilzzHub Meta'),
          SizedBox(width: 6),
          Icon(Icons.verified, color: Colors.blue, size: 18),
        ])),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: pesan.length + (busy ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (busy && i == 0) {
                      return const Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                              padding: EdgeInsets.all(10),
                              child: CupertinoActivityIndicator()));
                    }
                    final (aku, isi) = pesan[busy ? i - 1 : i];
                    return Align(
                      alignment: aku ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 280),
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                            color: aku ? red : Colors.white,
                            borderRadius: BorderRadius.circular(20)),
                        child: Text(isi, style: TextStyle(color: aku ? Colors.white : ink)),
                      ),
                    );
                  }),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                Expanded(
                    child: CupertinoTextField(
                        controller: teks,
                        placeholder: tr('Tanya apa saja...'),
                        padding: const EdgeInsets.all(14),
                        onSubmitted: (_) => kirim())),
                IconButton.filled(
                    onPressed: busy ? null : kirim,
                    icon: const Icon(CupertinoIcons.arrow_up)),
              ]),
            ),
          ]),
        ),
      );
}

class Pengaturan extends StatefulWidget {
  const Pengaturan({super.key});
  @override
  State<Pengaturan> createState() => _PengaturanState();
}

class _PengaturanState extends State<Pengaturan> {
  Map<String, dynamic>? profil;

  @override
  void initState() {
    super.initState();
    profilSaya().then((p) => setState(() => profil = p));
  }

  Future<void> gantiFoto() async {
    final foto = await pilihFoto(context);
    if (foto == null) return;
    try {
      final path = await unggah('avatars', foto);
      await db.from('profil').update({'foto': path}).eq('user_id', db.auth.currentUser!.id);
      setState(() => profil = {...profil!, 'foto': path});
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  Future<void> gantiNama() async {
    final ctrl = TextEditingController(text: profil?['nama'] as String? ?? '');
    final ok = await showCupertinoDialog<bool>(
        context: context,
        builder: (c) => CupertinoAlertDialog(
              title: Text(tr('Nama kamu')),
              content: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: CupertinoTextField(controller: ctrl)),
              actions: [
                CupertinoDialogAction(
                    onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
                CupertinoDialogAction(
                    onPressed: () => Navigator.pop(c, true), child: Text(tr('Simpan'))),
              ],
            ));
    if (ok != true || ctrl.text.trim().isEmpty) return;
    await db.from('profil').update({'nama': ctrl.text.trim()}).eq('user_id', db.auth.currentUser!.id);
    setState(() => profil = {...profil!, 'nama': ctrl.text.trim()});
  }

  Future<void> ubahPrivasi(bool v) async {
    setState(() => profil = {...profil!, 'centang_biru': v});
    await db.from('profil').update({'centang_biru': v}).eq('user_id', db.auth.currentUser!.id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: CupertinoColors.systemGroupedBackground,
        appBar: AppBar(
            backgroundColor: CupertinoColors.systemGroupedBackground,
            title: Text(tr('Pengaturan'))),
        body: ListView(padding: const EdgeInsets.only(bottom: 120), children: [
          const SizedBox(height: 12),
          Center(
            child: GestureDetector(
              onTap: gantiFoto,
              child: Stack(children: [
                CircleAvatar(
                  radius: 44,
                  backgroundColor: const Color(0xFFF3E6E8),
                  backgroundImage: profil?['foto'] == null
                      ? null
                      : NetworkImage(urlFoto(profil!['foto'], 'avatars')!),
                  child: profil?['foto'] == null
                      ? Icon(CupertinoIcons.person_fill, size: 40, color: red)
                      : null,
                ),
                Positioned(
                    right: 0,
                    bottom: 0,
                    child: CircleAvatar(
                        radius: 14,
                        backgroundColor: red,
                        child: const Icon(Icons.camera_alt, size: 14, color: Colors.white))),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Center(
              child: TextButton(
                  onPressed: gantiNama,
                  child: Text(profil?['nama'] as String? ?? '...',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: ink)))),
          CupertinoListSection.insetGrouped(
              header: Text(tr('AKUN')),
              children: [
                CupertinoListTile(
                    title: Text(db.auth.currentUser?.email ?? '')),
              ]),
          CupertinoListSection.insetGrouped(
              header: Text(tr('PRIVASI & KEAMANAN')),
              footer: Text(
                  tr('Kalau dimatikan, orang yang kamu ajak chat cuma lihat centang abu-abu (terkirim), tidak tahu kamu sudah baca.')),
              children: [
                CupertinoListTile(
                    title: Text(tr('Tampilkan centang biru')),
                    trailing: CupertinoSwitch(
                        value: profil?['centang_biru'] as bool? ?? true,
                        onChanged: profil == null ? null : ubahPrivasi)),
              ]),
          CupertinoListSection.insetGrouped(children: [
            CupertinoListTile(
              title: Text(tr('Bahasa')),
              additionalInfo: Text(daftarBahasa[bahasa.value]!),
              trailing: const CupertinoListTileChevron(),
              onTap: () => pilihBahasa(context),
            ),
          ]),
          CupertinoListSection.insetGrouped(
              header: Text(tr('AJAK TEMAN')),
              children: [
                CupertinoListTile(
                  title: Text(tr('Bagikan aplikasi')),
                  leading: const Icon(CupertinoIcons.share, color: red),
                  onTap: () => SharePlus.instance.share(ShareParams(
                      text:
                          'Coba VrilzzSert, bisa scan soal dijawab AI, main tebak kata/gambar, dan chat. '
                          'Download APK-nya: GANTI_LINK_DOWNLOAD_KAMU_DI_SINI')),
                ),
              ]),
          CupertinoListSection.insetGrouped(children: [
            CupertinoListTile(
                title: Text(tr('Keluar'), style: TextStyle(color: red)),
                onTap: () => db.auth.signOut()),
          ]),
        ]),
      );
}
