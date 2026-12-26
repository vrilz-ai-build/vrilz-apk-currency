import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'bahasa.dart';
import 'balas.dart';
import 'belum.dart';
import 'wallpaper.dart';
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

/// Isi gelembung pesan: kartu undangan, foto, atau teks biasa.
Widget isiPesan(Map<String, dynamic> p, bool aku) {
  final isi = p['isi'] as String;
  final foto = p['foto'] as String?;
  if (foto != null) return FotoChat(key: ValueKey(foto), path: foto);
  final gaya = TextStyle(color: aku ? Colors.white : ink);
  if (!isi.contains(awalanLink)) return Text(isi, style: gaya);
  final kode = isi.split(awalanLink).last.split(RegExp(r'\s')).first;
  final lain = isi.replaceAll('$awalanLink$kode', '').trim();
  return Column(mainAxisSize: MainAxisSize.min, children: [
    if (lain.isNotEmpty) Text(lain, style: gaya),
    KartuUndangan(key: ValueKey(kode), kode: kode),
  ]);
}

class KartuUndangan extends StatefulWidget {
  const KartuUndangan({super.key, required this.kode});
  final String kode;
  @override
  State<KartuUndangan> createState() => _KartuUndanganState();
}

class _KartuUndanganState extends State<KartuUndangan> {
  Map<String, dynamic>? grup;
  bool selesai = false;

  @override
  void initState() {
    super.initState();
    ubahGrup.addListener(muat);
    muat();
  }

  @override
  void dispose() {
    ubahGrup.removeListener(muat);
    super.dispose();
  }

  Future<void> muat() async {
    try {
      final r =
          await db.rpc('info_grup', params: {'k': widget.kode}) as List;
      if (!mounted) return;
      setState(() {
        grup = r.isEmpty ? null : Map<String, dynamic>.from(r.first as Map);
        selesai = true;
      });
    } catch (e) {
      debugPrint('Gagal memuat undangan: $e');
      if (mounted) setState(() => selesai = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = grup;
    return Container(
      width: 230,
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: const Color(0xFFF3E6E8),
          borderRadius: BorderRadius.circular(16)),
      child: !selesai
          ? const CupertinoActivityIndicator()
          : g == null
              ? Text(tr('Undangan tidak berlaku'),
                  style: const TextStyle(color: ink))
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  fotoBulat(g['foto'] as String?, 28),
                  const SizedBox(height: 8),
                  Text(g['nama'] as String,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: ink, fontWeight: FontWeight.w700)),
                  Text(tr('Undangan grup'),
                      style:
                          const TextStyle(color: Colors.black54, fontSize: 12)),
                  const SizedBox(height: 8),
                  if (g['sudah'] == true)
                    Text(tr('Anda sudah bergabung'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: red, fontWeight: FontWeight.w600))
                  else
                    FilledButton(
                        onPressed: () =>
                            gabungGrup(context, '$awalanLink${widget.kode}'),
                        child: Text(tr('Gabung grup'))),
                ]),
    );
  }
}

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

class DaftarGrup extends StatefulWidget {
  const DaftarGrup(
      {super.key,
      required this.cari,
      required this.hanyaBelum,
      required this.hanyaFavorit,
      required this.favorit,
      required this.sematan,
      required this.disemat,
      required this.tahan});
  final Set<String> sematan;
  final bool disemat;
  final String cari;
  final bool hanyaBelum, hanyaFavorit;
  final Set<String> favorit;
  final void Function(String kunci) tahan;
  @override
  State<DaftarGrup> createState() => _DaftarGrupState();
}

class _DaftarGrupState extends State<DaftarGrup> {
  List<Map<String, dynamic>> grup = [];

  @override
  void initState() {
    super.initState();
    ubahGrup.addListener(muat);
    muat();
  }

  @override
  void dispose() {
    ubahGrup.removeListener(muat);
    super.dispose();
  }

  // Daftar disimpan supaya tidak diambil ulang setiap mengetik di kolom cari.
  Future<void> muat() async {
    try {
      final r = await db.from('grup').select();
      if (mounted) setState(() => grup = r);
    } catch (e) {
      debugPrint('Gagal memuat grup: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final g in grup)
          if ((g['nama'] as String).toLowerCase().contains(widget.cari) &&
              (!widget.hanyaFavorit || widget.favorit.contains('g_${g['id']}')) &&
              widget.sematan.contains('g_${g['id']}') == widget.disemat)
            BarisGrup(
                key: ValueKey(g['id']),
                grup: g,
                hanyaBelum: widget.hanyaBelum,
                tahan: () => widget.tahan('g_${g['id']}')),
      ]);
}

/// Satu grup di daftar chat, lengkap dengan angka pesan belum dibaca.
class BarisGrup extends StatefulWidget {
  const BarisGrup(
      {super.key,
      required this.grup,
      required this.hanyaBelum,
      required this.tahan});
  final Map<String, dynamic> grup;
  final bool hanyaBelum;
  final VoidCallback tahan;
  @override
  State<BarisGrup> createState() => _BarisGrupState();
}

class _BarisGrupState extends State<BarisGrup> {
  late final stream = db
      .from('pesan_grup')
      .stream(primaryKey: ['id'])
      .eq('grup_id', widget.grup['id'])
      .order('id', ascending: false)
      .limit(100);

  int hitung(List<Map<String, dynamic>>? isi) {
    final c = catatan;
    if (c == null || isi == null) return 0;
    final kunci = kunciGrup(widget.grup['id']);
    final sampai = c.getInt(kunci);
    if (sampai == null) {
      c.setInt(kunci, idTerbaru(isi));
      return 0;
    }
    final uid = db.auth.currentUser!.id;
    return isi
        .where((p) => p['user_id'] != uid && idPesan(p) > sampai)
        .length;
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.grup;
    return StreamBuilder<List<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snap) => ValueListenableBuilder(
            valueListenable: sudahBaca,
            builder: (_, __, ___) {
              final n = hitung(snap.data);
              if (widget.hanyaBelum && n == 0) return const SizedBox.shrink();
              return ListTile(
                leading: fotoBulat(g['foto'] as String?, 26),
                onLongPress: widget.tahan,
                title: Text(g['nama']),
                subtitle: Text(g['deskripsi'],
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: n > 0 ? angkaBelum(n) : null,
                onTap: () => Navigator.push(context,
                    CupertinoPageRoute(builder: (_) => RoomGrup(grup: g))),
              );
            }));
  }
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
  Map<String, String> nomor = {};
  Balasan? balasan;
  final fokus = FocusNode();
  List<Map<String, dynamic>> semuaPesan = [];

  String namaPengirim(String uid) => uid == db.auth.currentUser!.id
      ? tr('Kamu')
      : nama[uid] ?? tr('Pengguna');

  void balas(Map<String, dynamic> p) {
    setState(() =>
        balasan = (dari: p['user_id'] as String, isi: p['isi'] as String));
    fokus.requestFocus();
  }
  late String? fotoGrup = widget.grup['foto'] as String?;

  Future<void> gantiFotoGrup() async {
    try {
      final file = await pilihFoto(context);
      if (file == null) return;
      final path =
          await unggah('avatars', file).timeout(const Duration(seconds: 60));
      await db.rpc('set_foto_grup',
          params: {'g': widget.grup['id'], 'f': path});
      ubahGrup.value++;
      if (mounted) setState(() => fotoGrup = path);
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  Future<void> kirimFoto(String path) => db
      .from('pesan_grup')
      .insert({'grup_id': widget.grup['id'], 'isi': '📷 Foto', 'foto': path});

  @override
  void initState() {
    super.initState();
    muatNomor();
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

  Future<void> muatNomor() async {
    try {
      final r = await db.rpc('nomor_anggota',
          params: {'g': '${widget.grup['id']}'}) as List;
      if (!mounted) return;
      setState(() => nomor = {
            for (final n in r) n['user_id'] as String: n['number'] as String
          });
    } catch (e) {
      debugPrint('Gagal memuat nomor anggota: $e');
    }
  }

  /// Gelembung grup: foto di luar, nama dan nomor di atas, lebar ikut isi.
  Widget gelembung(Map<String, dynamic> p, bool aku) {
    final uid = p['user_id'] as String;
    final waktu =
        DateTime.tryParse('${p['dibuat'] ?? p['created_at']}')?.toLocal();
    final kotak = Container(
      constraints: const BoxConstraints(maxWidth: 270),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
          color: aku ? red : Colors.white,
          borderRadius: BorderRadius.circular(16)),
      child: IntrinsicWidth(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!aku)
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                          child: Text(nama[uid] ?? tr('Pengguna'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: red,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700))),
                      if (nomor[uid] != null)
                        Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: Text(nomor[uid]!,
                                style: const TextStyle(
                                    color: Colors.black45, fontSize: 11))),
                    ]),
              kepalaPesan(p, aku, namaPengirim),
              isiPesan(p, aku),
              if (waktu != null)
                Text(
                    '${waktu.hour.toString().padLeft(2, '0')}.${waktu.minute.toString().padLeft(2, '0')}',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                        color: aku ? Colors.white70 : Colors.black45,
                        fontSize: 10)),
            ]),
      ),
    );
    return Row(
        mainAxisAlignment:
            aku ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!aku) ...[fotoBulat(foto[uid], 16), const SizedBox(width: 6)],
          Flexible(child: kotak),
        ]);
  }

  Future<void> kirim() async {
    final isi = teks.text.trim();
    if (isi.isEmpty) return;
    teks.clear();
    final b = balasan;
    setState(() => balasan = null);
    try {
      await db.from('pesan_grup').insert(
          {'grup_id': widget.grup['id'], 'isi': isi, ...kolomBalas(b)});
    } catch (e) {
      teks.text = isi;
      if (mounted) setState(() => balasan = b);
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
                      Navigator.pop(s);
                      gantiFotoGrup();
                    },
                    child: Text(tr('Ganti foto grup'))),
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
  Widget build(BuildContext context) => LatarChat(
        kunci: kunciGrup(widget.grup['id']),
        child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: headerKaca(context,
            foto: fotoBulat(fotoGrup, 18),
            nama: widget.grup['nama'],
            onTap: info,
            aksi: [
              IconButton(
                  onPressed: () => menuWallpaper(context, kunciGrup(widget.grup['id'])),
                  icon: const Icon(CupertinoIcons.photo)),
              IconButton(
                  onPressed: info,
                  icon: const Icon(CupertinoIcons.info_circle)),
            ]),
        body: SafeArea(
          top: false,
          child: Column(children: [
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                  stream: stream,
                  builder: (context, snap) {
                    // Saat koneksi putus sebentar, chat lama tetap tampil.
                    if (snap.hasData) semuaPesan = snap.data!;
                    final isi = [
                      for (final p in semuaPesan)
                        if (!tersembunyi(p)) p
                    ];
                    if (snap.hasData) {
                      WidgetsBinding.instance.addPostFrameCallback((_) =>
                          tandaiSampai(
                              kunciGrup(widget.grup['id']), idTerbaru(isi)));
                    }
                    return ListView.builder(
                        reverse: true,
                        padding: EdgeInsets.fromLTRB(
                            12, MediaQuery.paddingOf(context).top + 8, 12, 12),
                        itemCount: isi.length,
                        // Pesan lama tidak dibangun ulang saat ada pesan baru.
                        findChildIndexCallback: (key) {
                          final i = isi.indexWhere((p) => p['id'] == (key as ValueKey).value);
                          return i < 0 ? null : i;
                        },
                        itemBuilder: (_, i) {
                          final p = isi[i];
                          final aku = p['user_id'] == db.auth.currentUser!.id;
                          return geserBalas(
                              key: ValueKey(p['id']),
                              balas: () => balas(p),
                              child: Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: GestureDetector(
                                    onLongPress: () => menuPesan(context, p,
                                        pesan: gelembung(p, aku),
                                        segarkan: () => setState(() {}),
                                        aku: aku,
                                        balas: () => balas(p)),
                                    child: denganReaksi(p, aku, gelembung(p, aku))),
                              ));
                        });
                  }),
            ),
            if (balasan != null)
              barBalas(balasan!, namaPengirim(balasan!.dari),
                  () => setState(() => balasan = null)),
            inputKaca(
                teks: teks,
                fokus: fokus,
                petunjuk: tr('Pesan'),
                kamera: TombolFoto(kirim: kirimFoto),
                kirim: kirim),
          ]),
        ),
      ));
}
