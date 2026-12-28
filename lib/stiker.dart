import 'dart:convert';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'teks.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'bahasa.dart';
import 'chat.dart';
import 'kaca.dart';
import 'kontak.dart';
import 'antrean.dart';
import 'lokal.dart';
import 'main.dart';

typedef Stiker = ({String path, String nama});

bool adalahStiker(Map<String, dynamic> p) =>
    (p['foto'] as String?)?.contains('.stiker.') ?? false;

/// Label gelap di belakang jam stiker supaya terbaca di wallpaper apa pun.
Widget labelStiker(bool stiker, Widget isi) => stiker
    ? Container(
        padding: const EdgeInsets.fromLTRB(8, 0, 6, 2),
        decoration: BoxDecoration(
            color: Colors.black45, borderRadius: BorderRadius.circular(10)),
        child: isi)
    : isi;

String get _folder => '${db.auth.currentUser!.id}/stiker';

// Nama stiker disimpan di nama file: <waktu>.<nama base64>.<png|gif>
String _namaDari(String file) {
  try {
    return utf8.decode(base64Url.decode(file.split('.')[1]));
  } catch (_) {
    return 'Stiker';
  }
}

Future<List<Stiker>> daftarStiker() async {
  // Daftar nama disimpan di HP, jadi panel tetap terbuka tanpa internet.
  final r = await denganCadangan(
      'stiker',
      () async => [
            for (final f
                in await db.storage.from('chat').list(path: _folder))
              {'name': f.name}
          ]);
  final hasil = [
    for (final f in r.map((f) => f['name'] as String))
      if (f.endsWith('.png') || f.endsWith('.gif'))
        (path: '$_folder/$f', nama: _namaDari(f))
  ];
  // Unduh semua gambarnya sekarang, termasuk yang belum kelihatan di layar.
  for (final x in hasil) {
    berkasMedia('chat', x.path).then((_) {}, onError: (_) {});
  }
  return hasil;
}

/// Pilih gambar, beri nama, lalu simpan sebagai stiker. True kalau tersimpan.
Future<bool> buatStiker(BuildContext context) async {
  final gambar = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (gambar == null || !context.mounted) return false;
  final isian = TextEditingController();
  final nama = await showCupertinoDialog<String>(
      context: context,
      builder: (c) => CupertinoAlertDialog(
            title: Text(tr('Nama stiker')),
            content: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: CupertinoTextField(controller: isian, maxLength: 30)),
            actions: [
              CupertinoDialogAction(
                  onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
              CupertinoDialogAction(
                  onPressed: () => Navigator.pop(c, isian.text.trim()),
                  child: Text(tr('Simpan'))),
            ],
          ));
  if (nama == null || nama.isEmpty) return false;
  try {
    var isi = await gambar.readAsBytes();
    final gif = isi.length > 3 && String.fromCharCodes(isi.take(4)) == 'GIF8';
    // PNG supaya latar transparan tetap transparan.
    if (!gif && !Platform.isWindows) {
      isi = await FlutterImageCompress.compressWithList(isi,
          minWidth: 512, minHeight: 512, format: CompressFormat.png);
    }
    final file = '${DateTime.now().millisecondsSinceEpoch}.'
        '${base64Url.encode(utf8.encode(nama))}.${gif ? 'gif' : 'png'}';
    await db.storage.from('chat').uploadBinary('$_folder/$file', isi,
        fileOptions: FileOptions(contentType: gif ? 'image/gif' : 'image/png'));
    return true;
  } catch (e) {
    if (context.mounted) pesanError(context, e);
    return false;
  }
}

/// Ketuk stiker di chat: tawarkan simpan ke koleksi sendiri (favorit).
/// Namanya tetap nama dari pembuat, diambil dari isi pesan "💟 nama".
Future<void> tawariFavorit(
    BuildContext context, String path, String isiPesan) async {
  var nama = isiPesan.replaceFirst('💟', '').trim();
  if (nama.isEmpty) nama = 'Stiker';
  final ya = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (c) => CupertinoActionSheet(
            title: TeksAsli(nama),
            actions: [
              CupertinoActionSheetAction(
                  onPressed: () => Navigator.pop(c, true),
                  child: Text(tr('Tambah ke Favorit'))),
            ],
            cancelButton: CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
          ));
  if (ya != true || !context.mounted) return;
  try {
    final isi = await db.storage.from('chat').download(path);
    final gif = path.endsWith('.gif');
    final kode = base64Url.encode(utf8.encode(nama));
    final ekor = '.$kode.${gif ? 'gif' : 'png'}';
    // Nama dan ukuran sama berarti stiker ini sudah disimpan.
    final punya = await db.storage.from('chat').list(path: _folder);
    final ada = punya.any(
        (f) => f.name.endsWith(ekor) && f.metadata?['size'] == isi.length);
    if (!ada) {
      await db.storage.from('chat').uploadBinary(
          '$_folder/${DateTime.now().millisecondsSinceEpoch}$ekor', isi,
          fileOptions:
              FileOptions(contentType: gif ? 'image/gif' : 'image/png'));
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(notifKaca(tr(ada
              ? 'Stiker sudah ada di favorit'
              : 'Ditambahkan ke favorit')));
    }
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}

/// Kisi stiker dengan nama. Buat dan hapus hanya di Pengaturan (pilih == null).
class KisiStiker extends StatefulWidget {
  const KisiStiker({super.key, this.pilih});
  final void Function(Stiker s)? pilih;
  @override
  State<KisiStiker> createState() => _KisiStikerState();
}

class _KisiStikerState extends State<KisiStiker> {
  late Future<List<Stiker>> data = daftarStiker();

  void muat() {
    if (mounted) {
      setState(() {
        data = daftarStiker();
      });
    }
  }

  Future<void> hapus(Stiker s) async {
    final ya = await showCupertinoDialog<bool>(
        context: context,
        builder: (c) => CupertinoAlertDialog(
              title: Text('${tr('Hapus stiker')} "${s.nama}"?'),
              actions: [
                CupertinoDialogAction(
                    onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
                CupertinoDialogAction(
                    isDestructiveAction: true,
                    onPressed: () => Navigator.pop(c, true),
                    child: Text(tr('Hapus'))),
              ],
            ));
    if (ya != true) return;
    try {
      await db.storage.from('chat').remove([s.path]);
      muat();
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Stiker>>(
      future: data,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Gagal memuat stiker: ${snap.error}'));
        }
        final isi = snap.data;
        if (isi == null) {
          return const Center(child: CupertinoActivityIndicator());
        }
        // Di chat (pilih != null) cuma untuk memilih stiker.
        final baru = widget.pilih == null ? 1 : 0;
        if (baru == 0 && isi.isEmpty) {
          return Center(
              child: Text(tr('Belum ada stiker. Buat di Pengaturan.')));
        }
        return GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 100,
                childAspectRatio: .8,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10),
            itemCount: isi.length + baru,
            itemBuilder: (_, i) {
              final s = i < baru ? null : isi[i - baru];
              return GestureDetector(
                onTap: s == null
                    ? () async {
                        if (await buatStiker(context)) muat();
                      }
                    : () => widget.pilih?.call(s),
                onLongPress:
                    s == null || widget.pilih != null ? null : () => hapus(s),
                child: Column(children: [
                  Expanded(
                      child: s == null
                          ? const Icon(CupertinoIcons.add_circled,
                              size: 44, color: red)
                          : Image(
                              image: GambarSimpan('chat', s.path),
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.broken_image_outlined))),
                  const SizedBox(height: 4),
                  Text(s?.nama ?? tr('Buat stiker'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12)),
                ]),
              );
            });
      });
}

/// Halaman "Stiker saya" di Pengaturan.
class HalamanStiker extends StatelessWidget {
  const HalamanStiker({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Stiker saya'))),
        body: Column(children: [
          Padding(
              padding: const EdgeInsets.all(8),
              child: Text(tr('Tahan stiker untuk menghapus.'),
                  style: const TextStyle(color: Colors.black54))),
          const Expanded(child: KisiStiker()),
        ]),
      );
}

/// Buka pilihan stiker, lalu kirim salinannya.
Future<void> pilihStiker(BuildContext context,
    Future<void> Function(String path, String nama) kirim) async {
  final s = await showModalBottomSheet<Stiker>(
      context: context,
      builder: (c) => SizedBox(
          height: 320,
          child: KisiStiker(pilih: (s) => Navigator.pop(c, s))));
  if (s == null) return;
  try {
    // Disalin, supaya tarik pesan tidak ikut menghapus koleksi stiker.
    final path = '${db.auth.currentUser!.id}/'
        '${DateTime.now().millisecondsSinceEpoch}.stiker.'
        '${s.path.split('.').last}';
    try {
      await db.storage
          .from('chat')
          .copy(s.path, path)
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      if (!offline(e)) rethrow;
      // Offline: pakai salinan di HP, diunggah saat internet ada.
      final isi = await File(await berkasMedia('chat', s.path)).readAsBytes();
      await unggahChat(
          path, isi, path.endsWith('.gif') ? 'image/gif' : 'image/png');
    }
    await kirim(path, s.nama);
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}

/// Tombol + di kiri: kirim foto dari galeri atau kirim file.
class TombolTambah extends StatefulWidget {
  const TombolTambah(
      {super.key,
      required this.kirimFoto,
      required this.kirimFile,
      required this.kirimKontak});
  final Future<void> Function(String isi) kirimKontak;
  final Future<void> Function(String path) kirimFoto;
  final Future<void> Function(String path) kirimFile;
  @override
  State<TombolTambah> createState() => _TombolTambahState();
}

class _TombolTambahState extends State<TombolTambah> {
  static const _maksimal = 20 * 1024 * 1024;
  bool sibuk = false;

  Future<void> pilih() async {
    final jenis = await showCupertinoModalPopup<String>(
        context: context,
        builder: (c) => CupertinoActionSheet(
              actions: [
                CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(c, 'foto'),
                    child: Text(tr('Galeri'))),
                CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(c, 'file'),
                    child: Text(tr('File'))),
                CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(c, 'kontak'),
                    child: Text(tr('Kontak'))),
              ],
              cancelButton: CupertinoActionSheetAction(
                  onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
            ));
    if (jenis == null || !mounted) return;
    try {
      if (jenis == 'kontak') {
        final isi = await pilihKontak(context);
        if (isi != null) await widget.kirimKontak(isi);
        return;
      }
      final f = jenis == 'foto'
          ? await ImagePicker().pickImage(source: ImageSource.gallery)
          : await openFile();
      if (f == null || !mounted) return;
      if (jenis == 'file' && await f.length() > _maksimal) {
        throw 'File terlalu besar, maksimal 20 MB';
      }
      setState(() => sibuk = true);
      if (jenis != 'file') {
        final path =
            await unggah('chat', f).timeout(const Duration(seconds: 60));
        await widget.kirimFoto(path!);
      } else {
        // Storage menolak sebagian karakter, jadi nama file dirapikan.
        final nama = f.name.replaceAll(RegExp(r'[^A-Za-z0-9._ -]'), '_');
        final path = '${db.auth.currentUser!.id}/'
            '${DateTime.now().millisecondsSinceEpoch}/$nama';
        await unggahChat(path, await f.readAsBytes(), null)
            .timeout(const Duration(minutes: 3));
        await widget.kirimFile(path);
      }
    } catch (e) {
      if (mounted) pesanError(context, e);
    } finally {
      if (mounted) setState(() => sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 48,
        height: 48,
        child: sibuk
            ? const Center(child: CupertinoActivityIndicator())
            : IconButton(
                onPressed: pilih,
                icon: const Icon(CupertinoIcons.add, color: ink)),
      );
}

/// Gelembung file: ketuk untuk mengunduh lalu buka atau simpan.
class KartuFile extends StatefulWidget {
  const KartuFile({super.key, required this.path, required this.aku});
  final String path;
  final bool aku;
  @override
  State<KartuFile> createState() => _KartuFileState();
}

class _KartuFileState extends State<KartuFile> {
  bool sibuk = false;
  String get nama => widget.path.split('/').last;

  Future<void> buka() async {
    if (sibuk) return;
    setState(() => sibuk = true);
    try {
      final isi = await db.storage.from('chat').download(widget.path);
      final file = File('${(await getTemporaryDirectory()).path}/$nama');
      await file.writeAsBytes(isi);
      await SharePlus.instance
          .share(ShareParams(files: [XFile(file.path)]));
    } catch (e) {
      if (mounted) pesanError(context, e);
    } finally {
      if (mounted) setState(() => sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final warna = widget.aku ? Colors.white : ink;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: buka,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        sibuk
            ? const CupertinoActivityIndicator()
            : Icon(CupertinoIcons.doc_fill, color: warna),
        const SizedBox(width: 8),
        Flexible(
            child: TeksAsli(nama,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: warna))),
      ]),
    );
  }
}
