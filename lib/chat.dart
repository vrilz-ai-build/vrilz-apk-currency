import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart';

SupabaseClient get db => Supabase.instance.client;

Future<List<String>> nomorSaya() async => [
      for (final r in await db
          .from('nomor')
          .select('number')
          .eq('user_id', db.auth.currentUser!.id))
        r['number'] as String
    ];

void pesanError(BuildContext c, Object e) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(
      content: Text(e is PostgrestException ? e.message : 'Gagal: $e')));
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;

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
                    item(0, CupertinoIcons.house_fill, 'Beranda'),
                    item(1, CupertinoIcons.chat_bubble_2_fill, 'Chat'),
                    item(2, CupertinoIcons.gear_solid, 'Pengaturan'),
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
        title: const Text('Simpan kontak'),
        content: Column(children: [
          const SizedBox(height: 12),
          CupertinoTextField(controller: nama, placeholder: 'Nama'),
          const SizedBox(height: 8),
          CupertinoTextField(
              controller: no, keyboardType: TextInputType.phone),
        ]),
        actions: [
          CupertinoDialogAction(
              onPressed: () => Navigator.pop(c),
              child: const Text('Batal')),
          CupertinoDialogAction(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Simpan')),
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
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Chat'), actions: [
          IconButton(
              onPressed: muat, icon: const Icon(CupertinoIcons.refresh)),
          IconButton(
              onPressed: () => tambah(),
              icon: const Icon(CupertinoIcons.person_add)),
        ]),
        body: aktif == null
            ? Center(
                child: FilledButton(
                    onPressed: daftar,
                    child: const Text('Daftar, dapatkan nomor')))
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
                                  label: const Text('+ Nomor'),
                                  onPressed: daftar),
                          ]),
                        ),
                        for (final n in semua)
                          ListTile(
                            leading: const CircleAvatar(
                                child: Icon(CupertinoIcons.person_fill)),
                            title: Text(kontak[n] ?? n),
                            subtitle: Text(terakhir[n] ?? n,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: kontak.containsKey(n)
                                ? null
                                : TextButton(
                                    onPressed: () => tambah(n),
                                    child: const Text('Simpan')),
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
                    return ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.all(12),
                        itemCount: isi.length,
                        itemBuilder: (_, i) {
                          final aku = isi[i]['dari'] == widget.saya;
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
                              child: Text(isi[i]['isi'],
                                  style: TextStyle(
                                      color: aku ? Colors.white : ink)),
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

class Pengaturan extends StatelessWidget {
  const Pengaturan({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Pengaturan')),
        body: ListView(children: [
          CupertinoListSection.insetGrouped(
              header: const Text('AKUN'),
              children: [
                CupertinoListTile(
                    title: Text(db.auth.currentUser?.email ?? '')),
              ]),
          FutureBuilder<List<String>>(
              future: nomorSaya(),
              builder: (_, s) => CupertinoListSection.insetGrouped(
                      header: const Text('NOMOR SAYA'),
                      children: [
                        for (final n in s.data ?? <String>[])
                          CupertinoListTile(title: SelectableText(n)),
                        if (s.data?.isEmpty ?? true)
                          const CupertinoListTile(
                              title: Text('Daftar lewat tab Chat')),
                      ])),
          CupertinoListSection.insetGrouped(children: [
            CupertinoListTile(
                title: const Text('Keluar', style: TextStyle(color: red)),
                onTap: () => db.auth.signOut()),
          ]),
        ]),
      );
}
