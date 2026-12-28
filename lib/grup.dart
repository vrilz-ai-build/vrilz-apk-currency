import 'teks.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'bahasa.dart';
import 'balas.dart';
import 'belum.dart';
import 'wallpaper.dart';
import 'chat.dart';
import 'pratinjau.dart';
import 'privasi.dart';
import 'kaca.dart';
import 'kontak.dart';
import 'link_aman.dart';
import 'antrean.dart';
import 'lokal.dart';
import 'main.dart';
import 'stiker.dart';
import 'suara.dart';
import 'waktu.dart';

const awalanLink = 'https://vrilzzhub.grub.vrilzzsert.';
final ubahGrup = ValueNotifier(0);

Future<List<String>?> _isian(
    BuildContext context, String judul, List<String> label,
    [String awal = '']) async {
  final c = [for (final _ in label) TextEditingController(text: awal)];
  final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (d) => CupertinoAlertDialog(
            title: Text(judul),
            content: Column(children: [
              for (var i = 0; i < label.length; i++)
                Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: CupertinoTextField(
                        controller: c[i], placeholder: tr(label[i]))),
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

/// Grup menempel di nomor yang dipakai saat membuat atau bergabung.
Map<String, String> nomorGrup = {};

Future<void> muatNomorGrup() async {
  try {
    final r = await denganCadangan(
        'grup_nomor', () => db.from('grup_nomor').select('grup_id,number'));
    nomorGrup = {
      for (final g in r) g['grup_id'] as String: g['number'] as String
    };
  } catch (e) {
    debugPrint('Gagal memuat nomor grup: $e');
  }
}

/// Grup lama yang belum punya catatan dianggap milik nomor pertama.
bool grupDiNomor(Object? id, String? aktif, String? utama) =>
    (nomorGrup['$id'] ?? utama) == aktif;

/// Jalankan buat / gabung grup, lalu catat grup barunya ke nomor aktif.
Future<void> _masukGrup(Future<dynamic> Function() aksi) async {
  Future<Set<String>> daftarId() async =>
      {for (final g in await db.from('grup').select('id')) '${g['id']}'};
  final milik = await nomorSaya();
  final pilihan =
      (await SharedPreferences.getInstance()).getString('nomor_aktif');
  final aktif = milik.contains(pilihan) ? pilihan : milik.firstOrNull;
  final lama = await daftarId();
  await aksi();
  final baru = (await daftarId()).difference(lama);
  if (aktif != null && baru.isNotEmpty) {
    await db.from('grup_nomor').upsert(
        [for (final id in baru) {'grup_id': id, 'number': aktif}],
        onConflict: 'user_id,grup_id');
  }
  ubahGrup.value++;
  if (baru.isEmpty) {
    throw 'Akun ini sudah ada di grup itu, cek nomor kamu yang lain';
  }
}

Future<void> gabungGrup(BuildContext context, String link) async {
  try {
    final kode = link.split(awalanLink).last.trim().split(RegExp(r'\s')).first;
    await _masukGrup(() => db.rpc('gabung_grup', params: {'k': kode}));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          notifKaca('Berhasil gabung, cek halaman Chat'));
    }
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}

/// Isi gelembung pesan: pemutar suara, kartu undangan, foto, atau teks biasa.
Widget isiPesan(Map<String, dynamic> p, bool aku, {Widget? bawah}) {
  final isi = p['isi'] as String;
  final audio = p['audio'] as String?;
  if (audio != null) {
    return PemutarSuara(
        key: ValueKey(audio), path: audio, aku: aku, bawah: bawah);
  }
  final file = p['file'] as String?;
  if (file != null) return KartuFile(key: ValueKey(file), path: file, aku: aku);
  final foto = p['foto'] as String?;
  if (foto != null) return FotoChat(key: ValueKey(foto), path: foto, isi: isi);
  final gaya = TextStyle(color: aku ? Colors.white : ink);
  final kontak = bacaKontak(isi);
  if (kontak != null) return KartuKontak(kontak: kontak);
  if (!isi.contains(awalanLink)) {
    final link = cariLink(isi);
    if (link == null) return TeksAsli(isi, style: gaya);
    // Link: kartu pratinjau di atas, teksnya di bawah, keduanya bisa diketuk.
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PratinjauLink(
              key: ValueKey(link),
              link: link,
              otomatis: aku && periksaLink(link).risiko != Risiko.bahaya),
          BadgeLink(link: link),
          Builder(
              builder: (context) => GestureDetector(
                  onTap: () => bukaAman(context, link),
                  child: TeksAsli(isi,
                      style: gaya.copyWith(
                          decoration: TextDecoration.underline,
                          decorationColor: gaya.color)))),
        ]);
  }
  final kode = isi.split(awalanLink).last.split(RegExp(r'\s')).first;
  final lain = isi.replaceAll('$awalanLink$kode', '').trim();
  return Column(mainAxisSize: MainAxisSize.min, children: [
    if (lain.isNotEmpty) TeksAsli(lain, style: gaya),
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
                  TeksAsli(g['nama'] as String,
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
                    await _masukGrup(() => db
                        .rpc('buat_grup', params: {'n': v[0], 'd': v[1]}));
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
      required this.aktif,
      required this.utama,
      required this.favorit,
      required this.arsip,
      required this.lihatArsip,
      required this.sematan,
      required this.orang,
      required this.tahan});
  final Set<String> sematan;
  final List<BarisOrang> orang;
  final String cari;
  final bool hanyaBelum, hanyaFavorit;
  final Set<String> favorit, arsip;
  final String? aktif, utama;
  final bool lihatArsip;
  final void Function(String kunci) tahan;
  @override
  State<DaftarGrup> createState() => _DaftarGrupState();
}

// Waktu pesan terakhir tiap grup, dilaporkan oleh barisnya sendiri.
final waktuGrup = ValueNotifier<Map<String, DateTime>>({});

/// Satu chat pribadi yang ikut diurutkan bersama grup.
typedef BarisOrang = ({String kunci, DateTime waktu, Widget baris});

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
      // Tampilkan salinan di HP dulu, jangan menunggu server.
      final lama = await bacaCadangan('grup');
      final catatan = await bacaCadangan('grup_nomor');
      if (lama != null && mounted) {
        if (catatan != null) {
          nomorGrup = {
            for (final g in catatan)
              g['grup_id'] as String: g['number'] as String
          };
        }
        setState(() => grup = lama);
      }
      // Simpan nama anggota sejak daftar grup dibuka, untuk dipakai offline.
      denganCadangan('profil_grup',
              () => db.from('profil').select('user_id,nama,foto'))
          .then((_) {}, onError: (_) {});
      await muatNomorGrup();
      final r = await denganCadangan('grup', () => db.from('grup').select());
      if (mounted) setState(() => grup = r);
    } catch (e) {
      debugPrint('Gagal memuat grup: $e');
    }
  }

  /// Pesan yang masih berikon jam juga menaikkan chatnya.
  DateTime _terbaru(String kunci, DateTime waktu) {
    var hasil = waktu;
    for (final x in antrean.value) {
      final d = x['data'] as Map;
      final milik = x['tabel'] == 'pesan'
          ? d['dari'] == widget.aktif && d['ke'] == kunci
          : 'g_${d['grup_id']}' == kunci;
      if (!milik) continue;
      final t = DateTime.fromMicrosecondsSinceEpoch(x['no'] as int);
      if (t.isAfter(hasil)) hasil = t;
    }
    return hasil;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([waktuGrup, antrean]),
      builder: (context, _) {
        final kosong = DateTime.fromMillisecondsSinceEpoch(0);
        final semua = <BarisOrang>[
          ...widget.orang,
          for (final g in grup)
            if ((g['nama'] as String).toLowerCase().contains(widget.cari) &&
                grupDiNomor(g['id'], widget.aktif, widget.utama) &&
                (!widget.hanyaFavorit ||
                    widget.favorit.contains('g_${g['id']}')) &&
                (widget.cari.isNotEmpty ||
                    widget.arsip.contains('g_${g['id']}') ==
                        widget.lihatArsip))
              (
                kunci: 'g_${g['id']}',
                waktu: waktuGrup.value['g_${g['id']}'] ?? kosong,
                baris: BarisGrup(
                    key: ValueKey('g_${g['id']}'),
                    grup: g,
                    hanyaBelum: widget.hanyaBelum,
                    pin: widget.sematan.contains('g_${g['id']}'),
                    favorit: widget.favorit.contains('g_${g['id']}'),
                    tahan: () => widget.tahan('g_${g['id']}')),
              ),
        ];
        // Seperti WA: yang dipin di atas, sisanya menurut pesan terbaru.
        semua.sort((a, b) {
          final pa = widget.sematan.contains(a.kunci);
          final pb = widget.sematan.contains(b.kunci);
          if (pa != pb) return pa ? -1 : 1;
          return _terbaru(b.kunci, b.waktu)
              .compareTo(_terbaru(a.kunci, a.waktu));
        });
        return Column(children: [for (final x in semua) x.baris]);
      });
}

/// Satu grup di daftar chat, lengkap dengan angka pesan belum dibaca.
class BarisGrup extends StatefulWidget {
  const BarisGrup(
      {super.key,
      required this.grup,
      required this.hanyaBelum,
      required this.pin,
      required this.favorit,
      required this.tahan});
  final Map<String, dynamic> grup;
  final bool hanyaBelum, pin, favorit;
  final VoidCallback tahan;
  @override
  State<BarisGrup> createState() => _BarisGrupState();
}

class _BarisGrupState extends State<BarisGrup> {
  late final stream = denganLokal(
      'pesan_grup',
      db
      .from('pesan_grup')
      .stream(primaryKey: ['id'])
      .eq('grup_id', widget.grup['id'])
      .order('id', ascending: false)
      .limit(100),
      grup: widget.grup['id']);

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

  void _catatWaktu(List<Map<String, dynamic>>? isi) {
    final p = isi?.where((p) => !tersembunyi(p)).firstOrNull;
    final t = DateTime.tryParse('${p?['created_at']}');
    final kunci = 'g_${widget.grup['id']}';
    if (t == null || waktuGrup.value[kunci] == t) return;
    // Jangan mengubah daftar di tengah proses menggambar.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      waktuGrup.value = {...waktuGrup.value, kunci: t};
    });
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
              _catatWaktu(snap.data);
              if (widget.hanyaBelum && n == 0) return const SizedBox.shrink();
              return ListTile(
                leading: fotoBulat(g['foto'] as String?, 26),
                onLongPress: widget.tahan,
                title: TeksAsli(g['nama']),
                subtitle: TeksAsli(g['deskripsi'],
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (n > 0) angkaBelum(n),
                  ...tandaChat(widget.pin, widget.favorit),
                ]),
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
  late final stream = denganLokal(
      'pesan_grup',
      db
      .from('pesan_grup')
      .stream(primaryKey: ['id'])
      .eq('grup_id', widget.grup['id'])
      .order('id', ascending: false)
      .limit(200),
      grup: widget.grup['id']);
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

  Future<void> kirimFoto(String path) =>
      kirimBaris('pesan_grup', {'grup_id': widget.grup['id'], 'isi': '📷 Foto', 'foto': path});

  Future<void> kirimSuara(String path) async {
    final b = balasan;
    setState(() => balasan = null);
    try {
      await kirimBaris('pesan_grup', {
        'grup_id': widget.grup['id'],
        'isi': '🎤 Pesan suara',
        'audio': path,
        ...kolomBalas(b),
      });
    } catch (e) {
      if (mounted) setState(() => balasan = b);
      rethrow;
    }
  }

  Future<void> kirimFile(String path) => kirimBaris('pesan_grup', {
        'grup_id': widget.grup['id'],
        'isi': '📄 ${path.split('/').last}',
        'file': path
      });

  Future<void> kirimKontak(String isi) =>
      kirimBaris('pesan_grup', {'grup_id': widget.grup['id'], 'isi': isi});

  Future<void> kirimStiker(String path, String nama) => kirimBaris(
      'pesan_grup',
      {'grup_id': widget.grup['id'], 'isi': '💟 $nama', 'foto': path});

  @override
  void initState() {
    super.initState();
    muatNomor();
    bacaCadangan('profil_grup').then((r) {
      if (r == null || !mounted) return;
      setState(() {
        nama = {
          for (final p in r) p['user_id'] as String: p['nama'] as String
        };
        foto = {
          for (final p in r) p['user_id'] as String: p['foto'] as String?
        };
      });
    });
    denganCadangan('profil_grup',
            () => db.from('profil').select('user_id,nama,foto'))
        .then((r) async {
      final khusus = await fotoKhusus();
      if (mounted) {
        setState(() {
          nama = {
            for (final p in r) p['user_id'] as String: p['nama'] as String
          };
          foto = {
            for (final p in r) p['user_id'] as String: p['foto'] as String?,
            ...khusus,
          };
        });
      }
    });
  }

  Future<void> muatNomor() async {
    try {
      final lama = await bacaCadangan('anggota_${widget.grup['id']}');
      if (lama != null && mounted) {
        setState(() => nomor = {
              for (final n in lama) n['user_id'] as String: n['number'] as String
            });
      }
      final r = await denganCadangan(
          'anggota_${widget.grup['id']}',
          () async => await db.rpc('nomor_anggota',
              params: {'g': '${widget.grup['id']}'}) as List);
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
    final waktu = waktuPesan(p);
    final stiker = adalahStiker(p);
    final kotak = Container(
      constraints: const BoxConstraints(maxWidth: 270),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
          color: stiker ? Colors.transparent : aku ? red : Colors.white,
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
                          child: TeksAsli(nama[uid] ?? tr('Pengguna'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: red,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700))),
                      if (nomor[uid] != null)
                        Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: TeksAsli(nomor[uid]!,
                                style: const TextStyle(
                                    color: Colors.black45, fontSize: 11))),
                    ]),
              kepalaPesan(p, aku && !stiker, namaPengirim),
              isiPesan(p, aku,
                  bawah: p['audio'] != null ? jamPesan(p, aku) : null),
              if (waktu != null && p['audio'] == null)
                Align(
                    alignment: Alignment.centerRight,
                    child: labelStiker(
                        stiker,
                        Text(formatJam(waktu),
                            style: TextStyle(
                                color: aku || stiker
                                    ? Colors.white70
                                    : Colors.black45,
                                fontSize: 10)))),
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
      await kirimBaris('pesan_grup',
          {'grup_id': widget.grup['id'], 'isi': isi, ...kolomBalas(b)});
    } catch (e) {
      teks.text = isi;
      if (mounted) setState(() => balasan = b);
      if (mounted) pesanError(context, e);
    }
  }

  void info() => Navigator.push(
      context,
      CupertinoPageRoute(
          builder: (_) => InfoGrup(
              grup: widget.grup, fotoGrup: fotoGrup, gantiFoto: gantiFotoGrup)));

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
        resizeToAvoidBottomInset: false,
        extendBody: true,
        body: StreamBuilder<List<Map<String, dynamic>>>(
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
                            12,
                            MediaQuery.paddingOf(context).top + 8,
                            12,
                            MediaQuery.paddingOf(context).bottom + 12),
                        itemCount: isi.length,
                        // Pesan lama tidak dibangun ulang saat ada pesan baru.
                        findChildIndexCallback: (key) {
                          final i = isi.indexWhere((p) => p['id'] == (key as ValueKey).value);
                          return i < 0 ? null : i;
                        },
                        itemBuilder: (_, i) {
                          final p = isi[i];
                          final aku = p['user_id'] == db.auth.currentUser!.id;
                          final baris = geserBalas(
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
                          return KeyedSubtree(
                              key: ValueKey(p['id']),
                              child: denganTanggal(isi, i, baris));
                        });
                  }),
        bottomNavigationBar: bawahChat(context, [
            AntreanChat(
                cocok: (t, d) =>
                    t == 'pesan_grup' && '${d['grup_id']}' == '${widget.grup['id']}'),
            if (balasan != null)
              barBalas(balasan!, namaPengirim(balasan!.dari),
                  () => setState(() => balasan = null)),
            inputKaca(
                teks: teks,
                fokus: fokus,
                petunjuk: tr('Pesan'),
                tambah: TombolTambah(
                    kirimFoto: kirimFoto,
                    kirimFile: kirimFile,
                    kirimKontak: kirimKontak),
                stiker: () => pilihStiker(context, kirimStiker),
                kamera: TombolFoto(kirim: kirimFoto),
                mikrofon: TombolSuara(kirim: kirimSuara),
                kirim: kirim),
        ]),
      ));
}

/// Halaman info grup: deskripsi, anggota, dan aksi grup.
class InfoGrup extends StatefulWidget {
  const InfoGrup(
      {super.key,
      required this.grup,
      required this.fotoGrup,
      required this.gantiFoto});
  final Map<String, dynamic> grup;
  final String? fotoGrup;
  final Future<void> Function() gantiFoto;
  @override
  State<InfoGrup> createState() => _InfoGrupState();
}

class _InfoGrupState extends State<InfoGrup> {
  // (judul, keterangan, foto): nomor tersimpan tampil nama, sisanya nomor.
  List<(String, String?, String?)>? anggota;

  @override
  void initState() {
    super.initState();
    muat();
  }

  Future<void> muat() async {
    try {
      final r = await db.rpc('nomor_anggota',
          params: {'g': '${widget.grup['id']}'}) as List;
      final kontak = {
        for (final k in await db.from('kontak').select())
          k['number'] as String: k['nama'] as String
      };
      final foto = {
        for (final p in await db.from('profil').select('user_id,foto'))
          p['user_id'] as String: p['foto'] as String?,
        ...await fotoKhusus(),
      };
      final saya = db.auth.currentUser!.id;
      final isi = <String, (String, String?, String?)>{};
      for (final a in r) {
        final uid = a['user_id'] as String;
        final no = a['number'] as String;
        final simpan = kontak[no];
        isi[uid] = (
          uid == saya ? tr('Kamu') : simpan ?? no,
          uid == saya || simpan != null ? no : null,
          foto[uid]
        );
      }
      if (mounted) setState(() => anggota = isi.values.toList());
    } catch (e) {
      if (!mounted) return;
      setState(() => anggota = []);
      pesanError(context, e);
    }
  }

  /// Anggota diketuk: tambah / edit kontak, atau chat.
  /// [nama] null berarti nomornya belum ada di kontak.
  Future<void> pilihanNomor(String nomor, String? nama) async {
    final pilih = await showCupertinoModalPopup<String>(
        context: context,
        builder: (c) => CupertinoActionSheet(
              title: TeksAsli(nama ?? nomor),
              actions: [
                CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(c, 'simpan'),
                    child: Text(tr(nama == null
                        ? 'Tambahkan ke kontak'
                        : 'Edit kontak'))),
                CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(c, 'chat'),
                    child: Text(tr('Chat'))),
              ],
              cancelButton: CupertinoActionSheetAction(
                  onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
            ));
    if (pilih == null || !mounted) return;
    if (pilih == 'chat') {
      await chatKontak(context, (nama: nama ?? nomor, nomor: nomor));
      return;
    }
    final v = await _isian(
        context,
        tr(nama == null ? 'Simpan kontak' : 'Edit kontak'),
        [tr('Nama')],
        nama ?? '');
    if (v == null || v[0].isEmpty || !mounted) return;
    try {
      await db.from('kontak').upsert({'number': nomor, 'nama': v[0]},
          onConflict: 'owner,number');
      await muat();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(notifKaca(tr('Kontak disimpan')));
      }
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  Future<void> keluar() async {
    try {
      await db
          .from('anggota')
          .delete()
          .eq('grup_id', widget.grup['id'])
          .eq('user_id', db.auth.currentUser!.id);
      ubahGrup.value++;
      if (mounted) {
        // Tutup halaman info dan ruang grupnya.
        Navigator.of(context)
          ..pop()
          ..pop();
      }
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.grup;
    final link = '$awalanLink${g['kode']}';
    final daftar = anggota;
    return Scaffold(
      appBar: AppBar(title: const Text('Info grup')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const SizedBox(height: 16),
        Center(child: fotoBulat(widget.fotoGrup, 48)),
        const SizedBox(height: 12),
        TeksAsli(g['nama'],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        Padding(
          padding: const EdgeInsets.all(20),
          child: TeksAsli('${g['deskripsi']}', textAlign: TextAlign.center),
        ),
        ListTile(
          leading: const Icon(CupertinoIcons.link),
          title: const Text('Salin link'),
          onTap: () {
            Clipboard.setData(ClipboardData(text: link));
            ScaffoldMessenger.of(context)
                .showSnackBar(notifKaca('Link disalin'));
          },
        ),
        ListTile(
          leading: const Icon(CupertinoIcons.share),
          title: const Text('Bagikan link'),
          onTap: () => SharePlus.instance.share(ShareParams(text: link)),
        ),
        ListTile(
          leading: const Icon(CupertinoIcons.photo),
          title: Text(tr('Ganti foto grup')),
          onTap: () async {
            await widget.gantiFoto();
            if (context.mounted) Navigator.pop(context);
          },
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: Text(daftar == null ? 'Anggota' : '${daftar.length} anggota',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        if (daftar == null)
          const Center(child: CupertinoActivityIndicator())
        else
          for (final (judul, no, foto) in daftar)
            ListTile(
              leading: fotoBulat(foto, 20),
              title: Text(judul),
              subtitle: no == null ? null : TeksAsli(no),
              // Diketuk memunculkan pilihan, kecuali diri sendiri.
              // Yang belum disimpan, judulnya adalah nomornya.
              trailing: judul == tr('Kamu')
                  ? null
                  : const Icon(CupertinoIcons.chat_bubble, color: red),
              onTap: judul == tr('Kamu')
                  ? null
                  : () => pilihanNomor(
                      no ?? judul, no == null ? null : judul),
            ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout, color: red),
          title: const Text('Keluar grup', style: TextStyle(color: red)),
          onTap: keluar,
        ),
      ]),
    );
  }
}
