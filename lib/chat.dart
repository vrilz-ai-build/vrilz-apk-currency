import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, Platform;
import 'dart:typed_data';
import 'teks.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'bahasa.dart';
import 'cadangan.dart';
import 'developer.dart';
import 'foto.dart';
import 'balas.dart';
import 'belum.dart';
import 'wallpaper.dart';
import 'grup.dart';
import 'pratinjau.dart';
import 'privasi.dart';
import 'kaca.dart';
import 'kontak.dart';
import 'antrean.dart';
import 'lokal.dart';
import 'main.dart';
import 'stiker.dart';
import 'suara.dart';
import 'waktu.dart';

SupabaseClient get db => Supabase.instance.client;
const idAi = '__ai__';
// Versi yang tampil di Pengaturan. Ganti setiap rilis baru.
const versiApk = '1.0';

Future<List<String>> nomorSaya() async => [
      for (final r in await denganCadangan(
          'nomor',
          () => db
              .from('nomor')
              .select('number')
              .eq('user_id', db.auth.currentUser!.id)))
        r['number'] as String
    ];

Map<String, dynamic>? _profil;

/// Profil terakhir yang tersimpan, tanpa menunggu server.
Future<Map<String, dynamic>?> profilTersimpan() async {
  if (_profil?['user_id'] == db.auth.currentUser?.id && _profil != null) {
    return _profil;
  }
  return _profil = (await bacaCadangan('profil_saya'))?.firstOrNull;
}

/// Profil dari server; kalau offline atau gagal, pakai salinan di HP.
Future<Map<String, dynamic>> profilSaya() async => _profil =
    (await denganCadangan('profil_saya', () async => [await _profilServer()]))
        .first;

Future<Map<String, dynamic>> _profilServer() async {
  final uid = db.auth.currentUser!.id;
  final ada = await db.from('profil').select().eq('user_id', uid).maybeSingle();
  if (ada != null) {
    try {
      final p = await db
          .from('foto_privasi')
          .select('mode,foto')
          .eq('user_id', uid)
          .maybeSingle();
      // Foto sendiri tetap tampil walaupun disembunyikan dari orang lain.
      if (p != null) return {...ada, 'foto': p['foto'], 'foto_mode': p['mode']};
    } catch (e) {
      debugPrint('Gagal memuat privasi foto: $e');
    }
    return ada;
  }
  final nama = db.auth.currentUser?.userMetadata?['full_name'] as String? ?? tr('Pengguna');
  await db.from('profil').insert({'user_id': uid, 'nama': nama});
  return {'user_id': uid, 'nama': nama, 'foto': null, 'centang_biru': true};
}

String? urlFoto(String? path, String bucket) =>
    path == null ? null : db.storage.from(bucket).getPublicUrl(path);

/// Kalimat yang aman ditampilkan. Rincian teknis hanya masuk log.
String pesanRamah(Object e) {
  // String berarti kalimat buatan aplikasi sendiri.
  if (e is String) return e;
  debugPrint('Error: $e');
  final teks = '$e';
  if (teks.contains('SocketException') ||
      teks.contains('Failed host lookup') ||
      teks.contains('TimeoutException')) {
    return tr('Tidak ada koneksi internet');
  }
  // P0001 = pesan yang sengaja dibuat di server untuk dibaca pengguna.
  if (e is PostgrestException && e.code == 'P0001') return e.message;
  return tr('Ada gangguan, coba lagi sebentar lagi.');
}

void pesanError(BuildContext c, Object e) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c).showSnackBar(notifKaca(pesanRamah(e)));
}

/// Jam kirim kecil di bawah pesan, misalnya 19.10.
Widget jamPesan(Map<String, dynamic> p, bool aku) {
  final w = waktuPesan(p);
  if (w == null) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(right: 4),
    child: Text(formatJam(w),
        style: TextStyle(
            color: aku ? Colors.white70 : Colors.black45, fontSize: 10)),
  );
}

Widget fotoBulat(String? path, [double r = 20]) => CircleAvatar(
      radius: r,
      // Di-decode kecil saja: foto asli 1440px boros memori untuk bulatan ini.
      foregroundImage: path == null
          ? null
          : ResizeImage(GambarSimpan('avatars', path),
              width: (r * 6).round()),
      child: Icon(CupertinoIcons.person_fill, size: r),
    );

Future<String?> unggah(String bucket, XFile file) async {
  final uid = db.auth.currentUser!.id;
  final (isi, akhiran, tipe, video) = await siapkanFoto(file);
  final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$akhiran';
  if (bucket == 'chat') {
    await unggahChat(path, isi, tipe);
  } else {
    await db.storage.from(bucket).uploadBinary(path, isi,
        fileOptions: FileOptions(contentType: tipe, upsert: true));
  }
  // Video foto live disimpan di sebelah fotonya: nama sama, akhiran .mp4.
  if (video != null) {
    final mp4 = path.replaceFirst(RegExp(r'jpg$'), 'mp4');
    if (bucket == 'chat') {
      await unggahChat(mp4, video, 'video/mp4');
    } else {
      await db.storage.from(bucket).uploadBinary(mp4, video,
          fileOptions:
              const FileOptions(contentType: 'video/mp4', upsert: true));
    }
  }
  return path;
}

Future<XFile?> pilihFoto(BuildContext context) async {
  if (Platform.isWindows) {
    return ImagePicker().pickImage(source: ImageSource.gallery);
  }
  // Popup hanya mengembalikan pilihan sumber; foto diambil setelah popup tertutup.
  final sumber = await showCupertinoModalPopup<ImageSource>(
      context: context,
      builder: (c) => CupertinoActionSheet(
            actions: [
              CupertinoActionSheetAction(
                  onPressed: () => Navigator.pop(c, ImageSource.camera),
                  child: Text(tr('Kamera'))),
              CupertinoActionSheetAction(
                  onPressed: () => Navigator.pop(c, ImageSource.gallery),
                  child: Text(tr('Galeri'))),
            ],
            cancelButton: CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
          ));
  if (sumber == null) return null;
  return ImagePicker()
      .pickImage(source: sumber);
}

/// Tanda pin dan favorit di ujung kanan baris chat atau grup.
List<Widget> tandaChat(bool pin, bool favorit) => [
      if (favorit)
        const Padding(
            padding: EdgeInsets.only(left: 6),
            child: Icon(CupertinoIcons.star_fill,
                size: 16, color: Color(0xFFF5B301))),
      if (pin)
        const Padding(
            padding: EdgeInsets.only(left: 6),
            child: Icon(CupertinoIcons.pin_fill,
                size: 16, color: Colors.black45)),
    ];

/// Halaman tab yang memuat ulang datanya diam-diam saat dibuka lagi.
abstract class Segar {
  void segarkan();
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  static int tab = 0;
  final kunci = List.generate(4, (_) => GlobalKey());

  Widget halaman(int i) => switch (i) {
        0 => Home(key: kunci[0]),
        1 => ChatPage(key: kunci[1]),
        2 => StatusPage(key: kunci[2]),
        _ => Pengaturan(key: kunci[3]),
      };

  void pindah(int i) {
    if (i == tab) return;
    setState(() {
      tab = i;
    });
    muatAktif();
    final s = kunci[i].currentState;
    if (s is Segar) (s as Segar).segarkan();
  }
  StreamSubscription<List<Map<String, dynamic>>>? penerima;
  StreamSubscription<List<Map<String, dynamic>>>? penerimaGrup;
  List<Map<String, dynamic>>? masuk;
  List<Map<String, dynamic>> masukGrup = [];
  String? nomorAktif, nomorUtama;

  Future<void> muatAktif() async {
    try {
      final c = await muatCatatan();
      final n = await nomorSaya();
      final pilihan = c.getString('nomor_aktif');
      await muatNomorGrup();
      if (mounted) {
        setState(() {
          nomorUtama = n.firstOrNull;
          nomorAktif = n.contains(pilihan) ? pilihan : n.firstOrNull;
        });
      }
    } catch (e) {
      debugPrint('Gagal memuat nomor: $e');
    }
  }

  /// Jumlah semua pesan belum dibaca, chat pribadi ditambah grup.
  int jumlahBelum() {
    final c = catatan;
    final saya = nomorAktif;
    if (c == null) return 0;
    var n = 0;
    if (saya != null && masuk != null) {
      final isi = masuk!.where((p) => !tersembunyi(p)).toList();
      for (final v in hitungBelum(isi, saya).values) {
        n += v;
      }
    }
    final uid = db.auth.currentUser?.id;
    for (final p in masukGrup) {
      final sampai = c.getInt(kunciGrup(p['grup_id']));
      if (sampai != null &&
          grupDiNomor(p['grup_id'], saya, nomorUtama) &&
          p['user_id'] != uid &&
          idPesan(p) > sampai &&
          !tersembunyi(p)) {
        n++;
      }
    }
    return n;
  }

  // Selama aplikasi terbuka, pesan yang masuk ditandai sudah sampai.
  @override
  void initState() {
    super.initState();
    penerima = db
        .from('pesan')
        .stream(primaryKey: ['id'])
        .order('id', ascending: false)
        .limit(500)
        .listen((isi) async {
      if (mounted) setState(() => masuk = isi);
      // Nomor bisa baru dibuat atau diganti, jadi dibaca ulang.
      muatAktif();
      if (!isi.any((p) => p['diterima'] == null)) return;
      try {
        await db.rpc('tandai_diterima');
      } catch (e) {
        debugPrint('Gagal menandai diterima: $e');
      }
    }, onError: (_) {});
    penerimaGrup = db
        .from('pesan_grup')
        .stream(primaryKey: ['id'])
        .order('id', ascending: false)
        .limit(500)
        .listen((isi) {
      if (mounted) setState(() => masukGrup = isi);
    }, onError: (_) {});
    muatAktif();
    muatDeveloper().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    penerimaGrup?.cancel();
    penerima?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Latar(
        child: Scaffold(
          extendBody: true,
          body: IndexedStack(index: tab, children: [
            // Semua tab disiapkan dari awal supaya langsung muncul.
            for (var i = 0; i < 4; i++) halaman(i),
          ]),
          bottomNavigationBar: ValueListenableBuilder(
            valueListenable: sudahBaca,
            builder: (_, __, ___) => NavKaca(
              tab: tab,
              onTap: pindah,
              belum: jumlahBelum(),
              items: [
                (CupertinoIcons.house_fill, tr('Beranda')),
                (CupertinoIcons.chat_bubble_2_fill, 'Chat'),
                (Icons.donut_large, tr('Status')),
                (CupertinoIcons.gear_solid, tr('Pengaturan')),
              ],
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

class _ChatPageState extends State<ChatPage> implements Segar {
  @override
  void segarkan() => _cekPerubahan();

  /// Daftar hanya diganti kalau nomor aktif atau kontak memang berubah.
  Future<void> _cekPerubahan() async {
    try {
      final n = await nomorSaya();
      final k = await denganCadangan('kontak', () => db.from('kontak').select());
      final pilihan =
          (await SharedPreferences.getInstance()).getString('nomor_aktif');
      final baru = n.contains(pilihan) ? pilihan : n.firstOrNull;
      final kontakBaru = {
        for (final r in k) r['number'] as String: r['nama'] as String
      };
      if (baru == aktif &&
          n.join() == nomor.join() &&
          mapEquals(kontakBaru, kontak)) {
        return;
      }
      await _terapkan(n, k);
      ubahGrup.value++;
    } catch (e) {
      debugPrint('Gagal cek perubahan: $e');
    }
  }

  List<String> nomor = [];
  String? aktif;
  Map<String, String> kontak = {};
  Map<String, String?> fotoNomor = {};
  final cari = TextEditingController();
  int saring = 0; // 0 semua, 1 belum dibaca, 2 favorit, 3 grup
  Set<String> favorit = {};
  Set<String> arsip = {};
  bool lihatArsip = false;
  late final stream = denganLokal(
      'pesan',
      db
      .from('pesan')
      .stream(primaryKey: ['id'])
      .order('id', ascending: false)
      .limit(500));
  @override
  void initState() {
    super.initState();
    mulaiAntrean();
    muat();
  }

  /// Nomor sudah diketahui; sebelum itu tombol "Daftar" tidak ditampilkan.
  bool sudahMuat = false;

  Future<void> _terapkan(List<String> n, List<Map<String, dynamic>> k) async {
    final pilihan =
        (await SharedPreferences.getInstance()).getString('nomor_aktif');
    final c = await muatCatatan();
    if (!mounted) return;
    setState(() {
      sudahMuat = true;
      nomor = n;
      final baru = n.contains(pilihan) ? pilihan : n.firstOrNull;
      if (baru != aktif) lihatArsip = false;
      aktif = baru;
      // Pin, favorit, dan arsip disimpan terpisah untuk tiap nomor.
      // Data lama (belum per nomor) ikut nomor pertama.
      Set<String> ambil(String jenis) => {
            ...?(c.getStringList('${jenis}_$aktif') ??
                (aktif == n.firstOrNull ? c.getStringList(jenis) : null))
          };
      favorit = ambil('favorit');
      sematan = ambil('sematan');
      arsip = ambil('arsip');
      kontak = {
        for (final r in k) r['number'] as String: r['nama'] as String
      };
    });
  }

  Future<void> muat() async {
    try {
      // Tampilkan salinan di HP dulu, jangan menunggu server.
      final nomorLama = sudahMuat ? null : await bacaCadangan('nomor');
      if (nomorLama != null) {
        await _terapkan([for (final r in nomorLama) r['number'] as String],
            await bacaCadangan('kontak') ?? []);
      }
      final n = await nomorSaya();
      final k = await denganCadangan('kontak', () => db.from('kontak').select());
      await _terapkan(n, k);
      await muatDeveloper();
      if (!mounted) return;
      unawaited(muatSemua());
      final f = await denganCadangan('foto_nomor', fotoNomorTerlihat);
      if (!mounted) return;
      setState(() => fotoNomor = {
            // Dibalik supaya foto khusus (urutan awal) yang menang.
            for (final r in f.reversed)
              if (r['foto'] != null)
                r['number'] as String: r['foto'] as String?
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
        text: awal.isEmpty ? '+62 ' : awal);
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

  /// Pilih dari kontak tersimpan, lalu langsung buka chatnya.
  Future<void> daftarKontak() async {
    final isi = await pilihKontak(context);
    final k = isi == null ? null : bacaKontak(isi);
    if (k != null && mounted) await chatKontak(context, k);
  }

  Set<String> sematan = {};

  Future<void> ubahSematan(String kunci) async {
    setState(() {
      if (!sematan.remove(kunci)) sematan.add(kunci);
    });
    await (await muatCatatan()).setStringList('sematan_$aktif', sematan.toList());
  }

  Future<void> ubahArsip(String kunci) async {
    setState(() {
      if (!arsip.remove(kunci)) arsip.add(kunci);
      if (arsip.isEmpty) lihatArsip = false;
    });
    await (await muatCatatan()).setStringList('arsip_$aktif', arsip.toList());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(notifKaca(tr(
          arsip.contains(kunci) ? 'Chat diarsipkan' : 'Dikeluarkan dari arsip')));
    }
  }

  /// Popup saat chat orang atau grup ditahan. Kunci grup diawali 'g_'.
  void menuTahan(String kunci) {
    HapticFeedback.mediumImpact();
    final grup = kunci.startsWith('g_');
    showCupertinoModalPopup(
        context: context,
        builder: (c) => CupertinoActionSheet(
              title: Text(grup ? 'Grup' : kontak[kunci] ?? kunci),
              actions: [
                for (final (label, merah, jalan) in [
                  (sematan.contains(kunci) ? 'Lepas pin' : 'Pin chat', false,
                      () => ubahSematan(kunci)),
                  (favorit.contains(kunci) ? 'Hapus favorit' : 'Jadikan favorit',
                      false, () => ubahFavorit(kunci)),
                  (arsip.contains(kunci) ? 'Keluarkan dari arsip' : 'Arsipkan',
                      false, () => ubahArsip(kunci)),
                  ('Hapus chat', true, () => hapusChat(kunci)),
                ])
                  CupertinoActionSheetAction(
                      isDestructiveAction: merah,
                      onPressed: () {
                        Navigator.pop(c);
                        jalan();
                      },
                      child: Text(tr(label))),
              ],
              cancelButton: CupertinoActionSheetAction(
                  onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
            ));
  }

  Future<void> hapusChat(String kunci) async {
    final yakin = await showCupertinoDialog<bool>(
        context: context,
        builder: (c) => CupertinoAlertDialog(
              title: Text(tr('Hapus chat')),
              content: const Text(
                  'Pesan hilang dari HP ini saja. Lawan chat tetap punya.'),
              actions: [
                CupertinoDialogAction(
                    onPressed: () => Navigator.pop(c),
                    child: Text(tr('Batal'))),
                CupertinoDialogAction(
                    isDestructiveAction: true,
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Hapus')),
              ],
            ));
    if (yakin != true) return;
    try {
      final grup = kunci.startsWith('g_');
      final q = db.from(grup ? 'pesan_grup' : 'pesan').select('id');
      final r = await (grup
              ? q.eq('grup_id', kunci.substring(2))
              : q.or('and(dari.eq."$aktif",ke.eq."$kunci"),'
                  'and(dari.eq."$kunci",ke.eq."$aktif")'))
          .order('id', ascending: false)
          .limit(1);
      final sampai = r.isEmpty ? 0 : r.first['id'] as int;
      await bersihkanChat(
          grup ? kunciGrup(kunci.substring(2)) : kunciPribadi(aktif!, kunci),
          sampai);
      if (grup) {
        await (await muatCatatan())
            .setInt(kunciGrup(kunci.substring(2)), sampai);
        ubahGrup.value++;
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  /// Tahan chat atau grup untuk menambah / menghapus dari favorit.
  Future<void> ubahFavorit(String kunci) async {
    setState(() {
      if (!favorit.remove(kunci)) favorit.add(kunci);
    });
    await (await muatCatatan()).setStringList('favorit_$aktif', favorit.toList());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(notifKaca(tr(favorit.contains(kunci)
              ? 'Ditambahkan ke favorit'
              : 'Dihapus dari favorit')));
    }
  }

  void tanyaAi([String awal = '']) => Navigator.push(
      context, CupertinoPageRoute(builder: (_) => RoomAi(awal: awal)));

  Future<void> buatStatus() async {
    try {
      final foto = await pilihFoto(context);
      if (foto == null) return;
      final path =
          await unggah('cerita', foto).timeout(const Duration(seconds: 60));
      await db
          .from('cerita')
          .insert({'foto': path, 'user_id': db.auth.currentUser!.id});
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(notifKaca(tr('Story dibagikan')));
      }
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  void menu(List<(String, VoidCallback)> aksi) => showCupertinoModalPopup(
      context: context,
      builder: (c) => CupertinoActionSheet(
            actions: [
              for (final (label, jalan) in aksi)
                CupertinoActionSheetAction(
                    onPressed: () {
                      Navigator.pop(c);
                      jalan();
                    },
                    child: Text(tr(label))),
            ],
            cancelButton: CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
          ));

  Widget tombolBulat(IconData ikon, VoidCallback tekan, {bool utama = false}) =>
      Material(
        color: utama ? red : Colors.white,
        shape: CircleBorder(
            side: BorderSide(color: utama ? red : const Color(0x22000000))),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: tekan,
          child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(ikon, color: utama ? Colors.white : ink)),
        ),
      );

  /// Tombol atas, judul besar, kolom cari, dan pilihan saringan.
  Widget kepala() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            tombolBulat(CupertinoIcons.refresh, () {
              ubahGrup.value++;
              muat();
            }),
            const Spacer(),
            tombolBulat(CupertinoIcons.camera_fill, buatStatus),
            const SizedBox(width: 10),
            tombolBulat(
                CupertinoIcons.add,
                () => menu([
                      ('Daftar kontak', () => daftarKontak()),
                      ('Simpan kontak', () => tambah()),
                      ('Grup baru / gabung grup', () => menuGrup(context)),
                    ]),
                utama: true),
          ]),
          const SizedBox(height: 10),
          const Text('Chat',
              style: TextStyle(
                  fontSize: 34, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 8),
          CupertinoTextField(
            controller: cari,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            placeholder: tr('Tanya VrilzzHub Meta atau cari'),
            prefix: const Padding(
                padding: EdgeInsets.only(left: 14),
                child: Icon(CupertinoIcons.search, color: Colors.black54)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
            decoration: BoxDecoration(
                color: const Color(0x0F000000),
                borderRadius: BorderRadius.circular(28)),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // Saat digeser, pilihan jalan sampai tepi layar, tidak terpotong.
            clipBehavior: Clip.none,
            child: Row(children: [
              for (final (i, label) in const [
                'Semua',
                'Belum dibaca',
                'Favorit',
                'Grup'
              ].indexed)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () => setState(() => saring = i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                          color: saring == i
                              ? const Color(0xFFF9DDE1)
                              : Colors.white,
                          border: Border.all(color: const Color(0x22000000)),
                          borderRadius: BorderRadius.circular(22)),
                      child: Text(tr(label),
                          style: TextStyle(
                              color: saring == i ? redDark : Colors.black54,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final kata = cari.text.trim().toLowerCase();
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        bottom: false,
        child: ValueListenableBuilder(
            valueListenable: sudahBaca,
            builder: (_, __, ___) => StreamBuilder<List<Map<String, dynamic>>>(
                stream: stream,
                builder: (context, snap) {
                  final terakhir = <String, String>{};
                  final waktu = <String, DateTime>{};
                  for (final p in snap.data ?? <Map<String, dynamic>>[]) {
                    if (tersembunyi(p)) continue;
                    final lawan = p['dari'] == aktif
                        ? p['ke'] as String
                        : p['ke'] == aktif
                            ? p['dari'] as String
                            : null;
                    if (lawan == null) continue;
                    // Stream urut dari yang terbaru, jadi ambil yang pertama.
                    terakhir.putIfAbsent(lawan, () => p['isi']);
                    final t = DateTime.tryParse('${p['waktu']}');
                    if (t != null) waktu.putIfAbsent(lawan, () => t);
                  }
                  final belum = snap.hasData && aktif != null
                      ? hitungBelum(
                          snap.data!.where((p) => !tersembunyi(p)).toList(), aktif!)
                      : <String, int>{};
                  final tampil = [
                    if (aktif != null && saring != 3)
                      for (final n in {
                        ...terakhir.keys,
                        if (kata.isNotEmpty) ...kontak.keys
                      })
                        if ((saring != 1 || belum[n] != null) &&
                            (saring != 2 || favorit.contains(n)) &&
                            '${kontak[n] ?? ''} $n'.toLowerCase().contains(kata) &&
                            // Saat mencari, chat arsip tetap ikut ketemu.
                            (kata.isNotEmpty ||
                                arsip.contains(n) == lihatArsip))
                          if (terakhir.containsKey(n) ||
                              kata.isNotEmpty ||
                              !chatDihapus(kunciPribadi(aktif!, n)))
                            n
                  ];
                  return ListView(
                      padding: const EdgeInsets.only(bottom: 110),
                      children: [
                        kepala(),
                        if (kata.isNotEmpty)
                          ListTile(
                            leading: const Icon(Icons.auto_awesome, color: red),
                            title: Text(
                                '${tr('Tanya VrilzzHub Meta')}: ${cari.text.trim()}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            onTap: () {
                              final tanya = cari.text.trim();
                              cari.clear();
                              setState(() {});
                              tanyaAi(tanya);
                            },
                          ),
                        if (lihatArsip)
                          ListTile(
                            leading: const Icon(CupertinoIcons.back, color: red),
                            title: Text(tr('Diarsipkan'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                            onTap: () => setState(() => lihatArsip = false),
                          ),
                        if (!lihatArsip &&
                            arsip.isNotEmpty &&
                            saring == 0 &&
                            kata.isEmpty)
                          ListTile(
                            leading: const Icon(CupertinoIcons.archivebox,
                                color: red),
                            title: Text(tr('Diarsipkan'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            trailing: Text('${arsip.length}',
                                style: const TextStyle(color: Colors.black54)),
                            onTap: () => setState(() => lihatArsip = true),
                          ),
                        if (saring == 0 && kata.isEmpty && !lihatArsip)
                          ListTile(
                            leading: const CircleAvatar(
                                backgroundColor: red,
                                child: Icon(Icons.auto_awesome,
                                    color: Colors.white)),
                            title: Row(children: [
                              const Text('VrilzzHub Meta',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                              GestureDetector(
                                  onTap: () =>
                                      profilAsisten(context, mulai: tanyaAi),
                                  child: const Padding(
                                      padding: EdgeInsets.only(left: 4),
                                      child: centangDev)),
                            ]),
                            subtitle: Text(tr('Asisten AI • tanya apa saja')),
                            onTap: tanyaAi,
                          ),
                        if (sudahMuat && aktif == null)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: FilledButton(
                                onPressed: daftar,
                                child: Text(tr('Daftar, dapatkan nomor'))),
                          ),
                        if (aktif != null)
                          DaftarGrup(
                              cari: kata,
                              hanyaBelum: saring == 1,
                              hanyaFavorit: saring == 2,
                              aktif: aktif,
                              utama: nomor.firstOrNull,
                              favorit: favorit,
                              arsip: arsip,
                              lihatArsip: lihatArsip,
                              sematan: sematan,
                              tahan: menuTahan,
                              orang: [
                                for (final n in tampil)
                                  (
                                    kunci: n,
                                    waktu: waktu[n] ??
                                        DateTime.fromMillisecondsSinceEpoch(0),
                                    baris: ListTile(
                            key: ValueKey(n),
                            leading: fotoBulat(fotoNomor[n], 26),
                            title: Row(children: [
                              Flexible(
                                  child: TeksAsli(kontak[n] ?? n,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700))),
                              if (nomorDev.contains(n))
                                GestureDetector(
                                    onTap: () => profilDeveloper(context,
                                        nama: kontak[n] ?? n,
                                        foto: fotoBulat(fotoNomor[n], 44)),
                                    child: const Padding(
                                        padding: EdgeInsets.only(left: 4),
                                        child: centangDev)),
                            ]),
                            subtitle: TeksAsli(terakhir[n] ?? '',
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              ...tandaChat(sematan.contains(n), favorit.contains(n)),
                              if (belum[n] != null) angkaBelum(belum[n]!),
                              if (!kontak.containsKey(n))
                                TextButton(
                                    onPressed: () => tambah(n),
                                    child: Text(tr('Simpan'))),
                            ]),
                            onLongPress: () => menuTahan(n),
                            onTap: () => Navigator.push(
                                context,
                                CupertinoPageRoute(
                                    builder: (_) => Room(
                                        saya: aktif!,
                                        dia: n,
                                        nama: kontak[n] ?? n,
                                        foto: fotoNomor[n]))),
                          )
                                  )
                              ]),
                        if (saring == 2 && favorit.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(32),
                            child: TeksAsli(
                                tr('Tahan chat atau grup untuk menjadikannya favorit.'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.black54)),
                          ),
                      ]);
                })),
      ),
    );
  }
}

class StatusPage extends StatefulWidget {
  const StatusPage({super.key});
  @override
  State<StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<StatusPage> implements Segar {
  @override
  void segarkan() {} // status baru sudah masuk sendiri lewat stream

  List<Map<String, dynamic>> cerita = [];
  Map<String, String> namaOrang = {};
  bool mengirim = false;
  late final StreamSubscription<List<Map<String, dynamic>>> pantau;

  @override
  void initState() {
    super.initState();
    muat();
    pantau = db
        .from('cerita')
        .stream(primaryKey: ['id'])
        .listen((_) => muat(), onError: (_) {});
  }

  @override
  void dispose() {
    pantau.cancel();
    super.dispose();
  }

  void _terapkan(
      List<Map<String, dynamic>> c, List<Map<String, dynamic>> r) {
    if (!mounted) return;
    setState(() {
      cerita = c;
      namaOrang = {
        for (final p in r) p['user_id'] as String: p['nama'] as String
      };
    });
    // Unduh gambarnya sekarang, supaya status bisa dilihat tanpa internet.
    for (final x in c) {
      final foto = x['foto'];
      if (foto is String) {
        berkasMedia('cerita', foto).then((_) {}, onError: (_) {});
      }
    }
  }

  Future<void> muat() async {
    try {
      // Tampilkan salinan di HP dulu. Yang sudah lewat 24 jam disembunyikan.
      final lama = cerita.isEmpty ? await bacaCadangan('cerita') : null;
      if (lama != null) {
        final batas = DateTime.now().subtract(const Duration(hours: 24));
        _terapkan([
          for (final x in lama)
            if (DateTime.tryParse('${x['dibuat']}')?.isAfter(batas) ?? true) x
        ], await bacaCadangan('profil_nama') ?? []);
      }
      final c = await denganCadangan('cerita',
          () => db.from('cerita').select().order('dibuat', ascending: true));
      final r = await denganCadangan(
          'profil_nama', () => db.from('profil').select('user_id,nama'));
      _terapkan(c, r);
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  Future<void> tambahCerita() async {
    final foto = await pilihFoto(context);
    if (foto == null || !mounted) return;
    setState(() => mengirim = true);
    try {
      final path =
          await unggah('cerita', foto).timeout(const Duration(seconds: 60));
      await db
          .from('cerita')
          .insert({'foto': path, 'user_id': db.auth.currentUser!.id});
      await muat();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(notifKaca(tr('Story dibagikan')));
      }
    } catch (e) {
      if (mounted) pesanError(context, e);
    } finally {
      if (mounted) setState(() => mengirim = false);
    }
  }

  Widget baris(List<Map<String, dynamic>> list, String nama, bool milik) =>
      tileKaca(ListTile(
        leading: Container(
          padding: const EdgeInsets.all(2.5),
          decoration: const BoxDecoration(shape: BoxShape.circle, color: red),
          child: CircleAvatar(
              backgroundImage:
                  GambarSimpan('cerita', list.last['foto'] as String)),
        ),
        title: TeksAsli(nama),
        subtitle: milik ? Text(tr('Ketuk untuk lihat')) : null,
        onTap: () => Navigator.push(
            context,
            CupertinoPageRoute(
                builder: (_) => LihatCerita(
                    list: list,
                    nama: nama,
                    milik: milik,
                    namaOrang: namaOrang))),
      ));

  @override
  Widget build(BuildContext context) {
    final orang = <String, List<Map<String, dynamic>>>{};
    for (final c in cerita) {
      orang.putIfAbsent(c['user_id'] as String, () => []).add(c);
    }
    final milikku = orang.remove(db.auth.currentUser!.id);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Status'))),
      body: RefreshIndicator(
        onRefresh: muat,
        child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 110),
            children: [
              tileKaca(ListTile(
                leading: const CircleAvatar(
                    backgroundColor: red,
                    child: Icon(Icons.add, color: Colors.white)),
                title: Text(tr('Tambah status')),
                subtitle: Text(mengirim
                    ? tr('Mengirim...')
                    : tr('Hilang setelah 24 jam')),
                onTap: mengirim ? null : tambahCerita,
              )),
              if (mengirim) const LinearProgressIndicator(),
              if (milikku != null) baris(milikku, tr('Status saya'), true),
              const Divider(height: 1),
              for (final e in orang.entries)
                baris(e.value, namaOrang[e.key] ?? tr('Pengguna'), false),
            ]),
      ),
    );
  }
}

class LihatCerita extends StatefulWidget {
  const LihatCerita(
      {super.key,
      required this.list,
      required this.nama,
      required this.milik,
      required this.namaOrang});
  final List<Map<String, dynamic>> list;
  final String nama;
  final bool milik;
  final Map<String, String> namaOrang;
  @override
  State<LihatCerita> createState() => _LihatCeritaState();
}

class _LihatCeritaState extends State<LihatCerita>
    with SingleTickerProviderStateMixin {
  // Tiap status tampil 10 detik, lalu pindah sendiri.
  late final jalan = AnimationController(
      vsync: this, duration: const Duration(seconds: 10))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) pindah(1);
    });
  int posisi = 0;
  bool siap = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => tampilkan(0));
  }

  @override
  void dispose() {
    jalan.dispose();
    super.dispose();
  }

  /// Hitungan 10 detik baru mulai setelah gambarnya selesai dimuat.
  Future<void> tampilkan(int i) async {
    if (!mounted) return;
    jalan.reset();
    setState(() {
      posisi = i;
      siap = false;
    });
    catat(i);
    final foto = widget.list[i]['foto'];
    if (foto is String) {
      await precacheImage(GambarSimpan('cerita', foto), context,
          onError: (_, __) {});
    }
    if (!mounted || posisi != i) return;
    siap = true;
    jalan.forward();
  }

  void pindah(int arah) {
    final i = posisi + arah;
    if (i >= widget.list.length) {
      Navigator.pop(context);
    } else {
      tampilkan(i < 0 ? 0 : i);
    }
  }

  void jeda() => jalan.stop();

  void lanjut() {
    if (siap && mounted) jalan.forward();
  }

  // Catat bahwa status orang lain sudah kita lihat.
  Future<void> catat(int i) async {
    if (widget.milik) return;
    try {
      await db.from('cerita_dilihat').upsert(
          {'cerita_id': widget.list[i]['id']},
          onConflict: 'cerita_id,user_id', ignoreDuplicates: true);
    } catch (e) {
      debugPrint('Gagal mencatat dilihat: $e');
    }
  }

  Future<void> daftarPelihat(dynamic id) async {
    try {
      final r = await db
          .from('cerita_dilihat')
          .select('user_id')
          .eq('cerita_id', id);
      if (!mounted) return;
      await showModalBottomSheet(
          context: context,
          builder: (_) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
                  ListTile(title: Text('${r.length} ${tr('dilihat')}')),
                  for (final p in r)
                    ListTile(
                      leading: const Icon(CupertinoIcons.person_fill),
                      title: TeksAsli(
                          widget.namaOrang[p['user_id']] ?? tr('Pengguna')),
                    ),
                ]),
              ));
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  /// Satu garis untuk tiap status, terisi sesuai waktu.
  Widget garis() => AnimatedBuilder(
      animation: jalan,
      builder: (_, __) => Row(children: [
            for (var i = 0; i < widget.list.length; i++)
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: LinearProgressIndicator(
                          value: i < posisi
                              ? 1
                              : i == posisi
                                  ? jalan.value
                                  : 0,
                          minHeight: 3,
                          borderRadius: BorderRadius.circular(2),
                          color: Colors.white,
                          backgroundColor: Colors.white30))),
          ]));

  @override
  Widget build(BuildContext context) {
    final c = widget.list[posisi];
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(fit: StackFit.expand, children: [
          // Ketuk kiri: sebelumnya. Ketuk kanan: berikutnya. Tahan: jeda.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => pindah(
                d.localPosition.dx < MediaQuery.sizeOf(context).width / 3
                    ? -1
                    : 1),
            onLongPressStart: (_) => jeda(),
            onLongPressEnd: (_) => lanjut(),
            onLongPressCancel: lanjut,
            child: c['foto'] == null
                ? const SizedBox.expand()
                : Image(
                    key: ValueKey(c['foto']),
                    image: GambarSimpan('cerita', c['foto'] as String),
                    fit: BoxFit.contain),
          ),
          Positioned(top: 8, left: 8, right: 8, child: garis()),
          Positioned(
              top: 28,
              left: 16,
              child: TeksAsli(widget.nama,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700))),
          Positioned(
              top: 16,
              right: 10,
              child: IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Colors.white))),
          if (widget.milik)
            Positioned(
                bottom: 16,
                left: 0,
                right: 0,
                child: Center(
                    child: TextButton.icon(
                        onPressed: () async {
                          jeda();
                          await daftarPelihat(c['id']);
                          lanjut();
                        },
                        icon: const Icon(CupertinoIcons.eye,
                            color: Colors.white),
                        label: Text(tr('Lihat yang melihat'),
                            style: const TextStyle(color: Colors.white))))),
        ]),
      ),
    );
  }
}

/// Tombol kamera di dalam kolom pesan: pilih, unggah, lalu kirim.
class TombolFoto extends StatefulWidget {
  const TombolFoto({super.key, required this.kirim});
  final Future<void> Function(String path) kirim;
  @override
  State<TombolFoto> createState() => _TombolFotoState();
}

class _TombolFotoState extends State<TombolFoto> {
  bool sibuk = false;

  Future<void> pilih() async {
    try {
      // Langsung buka kamera. Windows tidak punya, jadi pakai galeri.
      final file = await ImagePicker().pickImage(
          source:
              Platform.isWindows ? ImageSource.gallery : ImageSource.camera);
      if (file == null || !mounted) return;
      setState(() => sibuk = true);
      final path =
          await unggah('chat', file).timeout(const Duration(seconds: 60));
      await widget.kirim(path!);
    } catch (e) {
      if (mounted) pesanError(context, e);
    } finally {
      if (mounted) setState(() => sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) => sibuk
      ? const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: CupertinoActivityIndicator())
      : IconButton(
          onPressed: pilih, icon: const Icon(CupertinoIcons.camera, color: red));
}

/// Foto di dalam gelembung chat (bucket privat, pakai link sementara).
class FotoChat extends StatefulWidget {
  const FotoChat({super.key, required this.path, this.isi = ''});
  final String path;
  final String isi; // isi pesan, berisi nama stiker
  @override
  State<FotoChat> createState() => _FotoChatState();
}

class _FotoChatState extends State<FotoChat> {
  // Foto disimpan di HP, jadi tetap tampil tanpa internet.
  late final url = berkasMedia('chat', widget.path);

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.path.contains('.stiker.') ? 140 : 220,
        height: widget.path.contains('.stiker.') ? 140 : 220,
        child: FutureBuilder<String>(
          future: url,
          builder: (context, snap) {
            if (snap.hasError) return const Icon(Icons.broken_image_outlined);
            if (!snap.hasData) return const CupertinoActivityIndicator();
            return GestureDetector(
              // Stiker tidak dibuka layar penuh, tapi bisa disimpan.
              onTap: widget.path.contains('.stiker.')
                  ? () => tawariFavorit(context, widget.path, widget.isi)
                  : () => Navigator.push(
                  context,
                  CupertinoPageRoute(
                      builder: (_) => Scaffold(
                            backgroundColor: Colors.black,
                            appBar: AppBar(
                                backgroundColor: Colors.black,
                                foregroundColor: Colors.white),
                            body: Center(
                                child: widget.path.endsWith('.live.jpg')
                                    ? FotoLive(
                                        foto: snap.data!,
                                        video: db.storage
                                            .from('chat')
                                            .createSignedUrl(
                                                widget.path.replaceFirst(
                                                    RegExp(r'jpg$'), 'mp4'),
                                                86400))
                                    : InteractiveViewer(
                                        child: Image.file(File(snap.data!)))),
                          ))),
              child: Stack(fit: StackFit.expand, children: [
                ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: widget.path.contains('.stiker.')
                        ? Image.file(File(snap.data!),
                            fit: BoxFit.contain, gaplessPlayback: true)
                        : widget.path.endsWith('.gif')
                        ? GambarDiam(snap.data!)
                        : Image.file(File(snap.data!),
                            fit: BoxFit.cover,
                            cacheWidth: 660,
                            gaplessPlayback: true)),
                if (widget.path.endsWith('.gif') &&
                    !widget.path.contains('.stiker.'))
                  const Positioned(
                      top: 6,
                      left: 6,
                      child: Icon(Icons.gif_box, color: Colors.white)),
                if (widget.path.endsWith('.live.jpg'))
                  const Positioned(
                      top: 6,
                      left: 6,
                      child: Icon(Icons.motion_photos_on, color: Colors.white)),
              ]),
            );
          },
        ),
      );
}

class Room extends StatefulWidget {
  const Room(
      {super.key,
      required this.saya,
      required this.dia,
      required this.nama,
      this.foto});
  final String saya, dia, nama;
  final String? foto;
  @override
  State<Room> createState() => _RoomState();
}

class _RoomState extends State<Room> {
  final teks = TextEditingController();
  late final stream = denganLokal(
      'pesan',
      db
      .from('pesan')
      .stream(primaryKey: ['id'])
      .order('id', ascending: false)
      .limit(500));
  bool centangBiruSaya = false; // tunggu profil dimuat
  Balasan? balasan;
  final fokus = FocusNode();
  List<Map<String, dynamic>> semuaPesan = [];

  String namaPengirim(String dari) =>
      dari == widget.saya ? tr('Kamu') : widget.nama;

  void balas(Map<String, dynamic> p) {
    setState(() => balasan = (dari: p['dari'] as String, isi: p['isi'] as String));
    fokus.requestFocus();
  }

  @override
  void initState() {
    super.initState();
    profilSaya().then((p) => setState(() => centangBiruSaya = p['centang_biru'] as bool));
  }

  bool menandai = false;

  Future<void> tandaiDibaca(List<Map<String, dynamic>> isi) async {
    if (!centangBiruSaya || menandai || !mounted) return;
    if (!isi.any((p) => p['ke'] == widget.saya && p['dibaca'] == null)) return;
    menandai = true;
    try {
      await db.rpc('tandai_dibaca',
          params: {'pengirim': widget.dia, 'penerima': widget.saya});
    } catch (e) {
      debugPrint('Gagal menandai dibaca: $e');
    } finally {
      menandai = false;
    }
  }

  Future<void> kirim() async {
    final isi = teks.text.trim();
    if (isi.isEmpty) return;
    teks.clear();
    final b = balasan;
    setState(() => balasan = null);
    try {
      await kirimBaris('pesan',
          {'dari': widget.saya, 'ke': widget.dia, 'isi': isi, ...kolomBalas(b)});
    } catch (e) {
      teks.text = isi;
      if (mounted) setState(() => balasan = b);
      if (mounted) pesanError(context, e);
    }
  }

  Future<void> kirimFoto(String path) => kirimBaris('pesan',
      {'dari': widget.saya, 'ke': widget.dia, 'isi': '📷 Foto', 'foto': path});

  Future<void> kirimSuara(String path) async {
    final b = balasan;
    setState(() => balasan = null);
    try {
      await kirimBaris('pesan', {
        'dari': widget.saya,
        'ke': widget.dia,
        'isi': '🎤 Pesan suara',
        'audio': path,
        ...kolomBalas(b),
      });
    } catch (e) {
      if (mounted) setState(() => balasan = b);
      rethrow;
    }
  }

  Future<void> kirimFile(String path) => kirimBaris('pesan', {
        'dari': widget.saya,
        'ke': widget.dia,
        'isi': '📄 ${path.split('/').last}',
        'file': path
      });

  Future<void> kirimKontak(String isi) =>
      kirimBaris('pesan', {'dari': widget.saya, 'ke': widget.dia, 'isi': isi});

  Future<void> kirimStiker(String path, String nama) => kirimBaris('pesan',
      {'dari': widget.saya, 'ke': widget.dia, 'isi': '💟 $nama', 'foto': path});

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
                content: TeksAsli(res.data['hasil'] as String? ?? '-'),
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

  @override
  Widget build(BuildContext context) => LatarChat(
        kunci: kunciPribadi(widget.saya, widget.dia),
        child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: headerKaca(context,
            foto: fotoBulat(widget.foto, 18), nama: widget.nama,
            centang: nomorDev.contains(widget.dia),
            onTap: nomorDev.contains(widget.dia)
                ? () => profilDeveloper(context,
                    nama: widget.nama, foto: fotoBulat(widget.foto, 44))
                : null,
            aksi: [
              IconButton(
                  onPressed: () => menuWallpaper(context, kunciPribadi(widget.saya, widget.dia)),
                  icon: const Icon(CupertinoIcons.photo)),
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
                        if (((p['dari'] == widget.saya &&
                                    p['ke'] == widget.dia) ||
                                (p['dari'] == widget.dia &&
                                    p['ke'] == widget.saya)) &&
                            !tersembunyi(p))
                          p
                    ];
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      tandaiDibaca(isi);
                      if (snap.hasData) {
                        tandaiSampai(kunciPribadi(widget.saya, widget.dia),
                            idTerbaru(isi));
                      }
                    });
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
                          final aku = p['dari'] == widget.saya;
                          final stiker = adalahStiker(p);
                          final dibaca = p['dibaca'] != null;
                          final sampai = dibaca || p['diterima'] != null;
                          // Centang terkirim atau dibaca.
                          final tanda = Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Icon(sampai ? Icons.done_all : Icons.done,
                                size: 15,
                                color: dibaca && centangBiruSaya
                                    ? Colors.lightBlueAccent
                                    : Colors.white70),
                          );
                          final kotak = Container(
                                constraints: const BoxConstraints(maxWidth: 280),
                                margin: const EdgeInsets.only(top: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                    color: stiker
                                        ? Colors.transparent
                                        : aku ? red : Colors.white,
                                    borderRadius: BorderRadius.circular(20)),
                                child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      kepalaPesan(p, aku && !stiker, namaPengirim),
                                      isiPesan(p, aku,
                                          bawah: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                jamPesan(p, aku),
                                                if (aku) tanda,
                                              ])),
                                      if (p['audio'] == null)
                                        labelStiker(
                                            stiker,
                                            Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  jamPesan(p, aku || stiker),
                                                  if (aku) tanda,
                                                ])),
                                    ]),
                              );
                          final baris = geserBalas(
                            key: ValueKey(p['id']),
                            balas: () => balas(p),
                            child: Align(
                            alignment: aku
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: GestureDetector(
                              onLongPress: () => menuPesan(context, p,
                                  pesan: kotak,
                                  segarkan: () => setState(() {}),
                                  aku: aku,
                                  balas: () => balas(p),
                                  terjemahkan: terjemahkan),
                              child: denganReaksi(p, aku, kotak),
                            ),
                          ));
                          return KeyedSubtree(
                              key: ValueKey(p['id']),
                              child: denganTanggal(isi, i, baris));
                        });
                  }),
        bottomNavigationBar: bawahChat(context, [
            AntreanChat(
                cocok: (t, d) =>
                    t == 'pesan' &&
                    d['dari'] == widget.saya &&
                    d['ke'] == widget.dia),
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

class RoomAi extends StatefulWidget {
  const RoomAi({super.key, this.awal = ''});
  final String awal; // pertanyaan dari kolom cari
  @override
  State<RoomAi> createState() => _RoomAiState();
}

class _RoomAiState extends State<RoomAi> {
  final teks = TextEditingController();
  // terbaru di depan: aku, teks, foto (base64)
  List<Map<String, dynamic>> pesan = [];
  final kunci = 'chat_ai_${db.auth.currentUser!.id}';
  Uint8List? foto;
  bool busy = false, siap = false;

  @override
  void initState() {
    super.initState();
    muat();
  }

  Future<void> muat() async {
    final s = (await SharedPreferences.getInstance()).getString(kunci);
    if (!mounted) return;
    setState(() {
      if (s != null) pesan = List<Map<String, dynamic>>.from(jsonDecode(s));
      siap = true;
    });
    if (widget.awal.isNotEmpty) {
      teks.text = widget.awal;
      await kirim();
    }
  }

  Future<void> simpan() async {
    if (pesan.length > 60) pesan.removeRange(60, pesan.length);
    // hanya 10 foto terbaru yang disimpan supaya memori tidak bengkak
    var n = 0;
    for (final p in pesan) {
      if (p['foto'] != null && ++n > 10) p.remove('foto');
    }
    await (await SharedPreferences.getInstance())
        .setString(kunci, jsonEncode(pesan));
  }

  Future<void> ambilFoto() async {
    final sumber = await showCupertinoModalPopup<ImageSource>(
        context: context,
        builder: (c) => CupertinoActionSheet(
              actions: [
                CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(c, ImageSource.camera),
                    child: Text(tr('Kamera'))),
                CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(c, ImageSource.gallery),
                    child: Text(tr('Galeri'))),
              ],
              cancelButton: CupertinoActionSheetAction(
                  onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
            ));
    if (sumber == null) return;
    final f = await ImagePicker().pickImage(
        source: Platform.isWindows ? ImageSource.gallery : sumber, maxWidth: 1024, maxHeight: 1024, imageQuality: 70);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    if (!mounted) return;
    foto = bytes;
    await kirim(); // langsung terkirim, teks yang sudah diketik ikut jadi caption
  }

  Future<void> kirim() async {
    final isi = teks.text.trim();
    if ((isi.isEmpty && foto == null) || busy || !siap) return;
    final b64 = foto == null ? null : base64Encode(foto!);
    teks.clear();
    setState(() {
      pesan.insert(0, {
        'aku': true,
        'teks': isi,
        'waktu': DateTime.now().toIso8601String(),
        if (b64 != null) 'foto': b64
      });
      foto = null;
      busy = true;
    });
    await simpan();
    try {
      final res = await db.functions.invoke('obrolan', body: {
        'action': 'chat',
        'text': isi,
        if (b64 != null) 'image': 'data:image/jpeg;base64,$b64',
      });
      pesan.insert(0, {
        'aku': false,
        'teks': res.data['hasil'] ?? '...',
        'waktu': DateTime.now().toIso8601String()
      });
    } catch (e) {
      pesan.insert(0, {
        'aku': false,
        'teks': pesanRamah(e),
        'waktu': DateTime.now().toIso8601String()
      });
    }
    await simpan();
    if (mounted) setState(() => busy = false);
  }

  Future<void> hapus() async {
    setState(() => pesan.clear());
    await simpan();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF7F1F2),
        appBar: AppBar(
            title: InkWell(
              onTap: () => profilAsisten(context),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text('VrilzzHub Meta')),
                SizedBox(width: 6),
                centangDev,
              ]),
            ),
            actions: [
              IconButton(
                  onPressed: busy ? null : hapus,
                  icon: const Icon(CupertinoIcons.trash)),
            ]),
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
                    final p = pesan[busy ? i - 1 : i];
                    final aku = p['aku'] as bool;
                    final isi = p['teks'] as String;
                    final gelembung = Align(
                      alignment:
                          aku ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 280),
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                            color: aku ? red : Colors.white,
                            borderRadius: BorderRadius.circular(20)),
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (p['foto'] != null)
                                ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.memory(base64Decode(p['foto']),
                                        width: 220,
                                        height: 220,
                                        fit: BoxFit.cover,
                                        gaplessPlayback: true)),
                              if (isi.isNotEmpty)
                                TeksAsli(isi,
                                    style: TextStyle(
                                        color: aku ? Colors.white : ink)),
                              jamPesan(p, aku),
                            ]),
                      ),
                    );
                    return denganTanggal(pesan, busy ? i - 1 : i, gelembung);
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
                        suffix: IconButton(
                            onPressed: busy ? null : ambilFoto,
                            icon: const Icon(CupertinoIcons.camera, color: red)),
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

class _PengaturanState extends State<Pengaturan> implements Segar {
  @override
  void segarkan() {
    muatNomor();
    profilSaya().then((p) {
      if (mounted) setState(() => profil = p);
    });
  }

  Map<String, dynamic>? profil;
  List<String> nomor = [];
  String? aktif;

  Future<void> muatNomor() async {
    try {
      // Pertama kali: tampilkan nomor yang tersimpan di HP dulu.
      final lama = nomor.isEmpty ? await bacaCadangan('nomor') : null;
      if (lama != null) {
        final pilihan =
            (await SharedPreferences.getInstance()).getString('nomor_aktif');
        final daftar = [for (final r in lama) r['number'] as String];
        if (!mounted) return;
        setState(() {
          nomor = daftar;
          aktif = daftar.contains(pilihan) ? pilihan : daftar.firstOrNull;
        });
      }
      final n = await nomorSaya();
      final p = (await SharedPreferences.getInstance()).getString('nomor_aktif');
      if (!mounted) return;
      setState(() {
        nomor = n;
        aktif = n.contains(p) ? p : n.firstOrNull;
      });
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  Future<void> pakaiNomor(String n) async {
    await (await SharedPreferences.getInstance()).setString('nomor_aktif', n);
    if (mounted) setState(() => aktif = n);
  }

  Future<void> tambahNomor() async {
    try {
      final n = await db.rpc('buat_nomor') as String;
      await pakaiNomor(n);
      await muatNomor();
    } catch (e) {
      if (mounted) pesanError(context, e);
    }
  }

  @override
  void initState() {
    super.initState();
    profilTersimpan().then((p) {
      if (mounted && p != null) setState(() => profil ??= p);
    });
    muatNomor();
    profilSaya().then((p) {
      if (mounted) setState(() => profil = p);
    }, onError: (Object e) => debugPrint('Profil belum termuat: $e'));
  }

  Future<void> gantiFoto() async {
    final foto = await pilihFoto(context);
    if (foto == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(notifKaca(tr('Mengirim...')));
    try {
      final path = await unggah('avatars', foto)
          .timeout(const Duration(seconds: 60));
      // Lewat server supaya pengaturan privasinya tetap berlaku.
      await db.rpc('atur_foto', params: {'p_foto': path});
      final baru = await profilSaya();
      if (!mounted) return;
      setState(() => profil = baru);
      ScaffoldMessenger.of(context).showSnackBar(
          notifKaca(tr('Foto profil diganti')));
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
    final lama = profil!;
    final baru = {...lama, 'centang_biru': v};
    setState(() => profil = baru);
    try {
      await db
          .from('profil')
          .update({'centang_biru': v}).eq('user_id', db.auth.currentUser!.id);
      // Perbarui salinan di HP, supaya tombolnya tidak balik ke posisi lama.
      _profil = baru;
      await denganCadangan('profil_saya', () async => [baru]);
    } catch (e) {
      if (!mounted) return;
      setState(() => profil = lama);
      pesanError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
            backgroundColor: Colors.transparent,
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
                      : GambarSimpan('avatars', profil!['foto'] as String),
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
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Flexible(
                child: TextButton(
                    onPressed: gantiNama,
                    child: TeksAsli(profil?['nama'] as String? ?? '...',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, color: ink)))),
            if (nomor.any(nomorDev.contains))
              IconButton(
                  onPressed: () => profilDeveloper(context,
                      nama: profil?['nama'] as String? ?? 'Developer',
                      foto: fotoBulat(profil?['foto'] as String?, 44)),
                  icon: centangDev),
          ]),
          CupertinoListSection.insetGrouped(
              backgroundColor: Colors.transparent,
              decoration: hiasanKaca(20),
              header: Text(tr('AKUN')),
              children: [
                CupertinoListTile(
                    title: TeksAsli(db.auth.currentUser?.email ?? '')),
              ]),
          CupertinoListSection.insetGrouped(
              backgroundColor: Colors.transparent,
              decoration: hiasanKaca(20),
              header: const Text('NOMOR SAYA'),
              children: [
                for (final n in nomor)
                  CupertinoListTile(
                    title: TeksAsli(n),
                    trailing: n == aktif
                        ? const Icon(CupertinoIcons.check_mark, color: red)
                        : null,
                    onTap: () => pakaiNomor(n),
                  ),
                if (nomor.length < 2)
                  CupertinoListTile(
                    title: const Text('+ Nomor', style: TextStyle(color: red)),
                    onTap: tambahNomor,
                  ),
              ]),
          CupertinoListSection.insetGrouped(
              backgroundColor: Colors.transparent,
              decoration: hiasanKaca(20),
              header: const Text('CADANGAN CHAT'),
              children: [
                CupertinoListTile(
                    title: const Text('Cadangkan chat'),
                    trailing: const CupertinoListTileChevron(),
                    onTap: () => buatCadangan(context)),
                CupertinoListTile(
                    title: const Text('Pulihkan chat'),
                    trailing: const CupertinoListTileChevron(),
                    onTap: () => pulihkanCadangan(context)),
              ]),
          CupertinoListSection.insetGrouped(
              backgroundColor: Colors.transparent,
              decoration: hiasanKaca(20),
              header: Text(tr('PRIVASI & KEAMANAN')),
              children: [
                CupertinoListTile(
                    title: Text(tr('Tampilkan centang biru')),
                    // Tombol baru ditampilkan setelah nilai aslinya diketahui.
                    trailing: profil == null
                        ? const CupertinoActivityIndicator()
                        : CupertinoSwitch(
                            value: profil!['centang_biru'] as bool? ?? true,
                            onChanged: ubahPrivasi)),
                CupertinoListTile(
                  title: Text(tr('Foto profil')),
                  additionalInfo:
                      Text(tr(modeFoto[profil?['foto_mode'] ?? 'semua']!)),
                  trailing: const CupertinoListTileChevron(),
                  onTap: () async {
                    if (!await aturPrivasiFoto(context)) return;
                    final p = await profilSaya();
                    if (mounted) setState(() => profil = p);
                  },
                ),
              ]),
          CupertinoListSection.insetGrouped(
              backgroundColor: Colors.transparent,
              decoration: hiasanKaca(20),children: [
            CupertinoListTile(
              title: Text(tr('Stiker saya')),
              trailing: const CupertinoListTileChevron(),
              onTap: () => Navigator.push(context,
                  CupertinoPageRoute(builder: (_) => const HalamanStiker())),
            ),
            CupertinoListTile(
              title: Text(tr('Bahasa')),
              additionalInfo: Text(daftarBahasa[bahasa.value]!),
              trailing: const CupertinoListTileChevron(),
              onTap: () => pilihBahasa(context),
            ),
          ]),
          CupertinoListSection.insetGrouped(
              backgroundColor: Colors.transparent,
              decoration: hiasanKaca(20),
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
                CupertinoListTile(
                  title: Text(tr('Join Discord')),
                  leading:
                      const Icon(Icons.discord, color: Color(0xFF5865F2)),
                  trailing: const CupertinoListTileChevron(),
                  onTap: () => bukaLink('https://discord.gg/xYsWGXTSe9'),
                ),
              ]),
          CupertinoListSection.insetGrouped(
              backgroundColor: Colors.transparent,
              decoration: hiasanKaca(20),children: const [
            CupertinoListTile(
                title: Text('Versi aplikasi'),
                additionalInfo: Text(versiApk)),
          ]),
          CupertinoListSection.insetGrouped(
              backgroundColor: Colors.transparent,
              decoration: hiasanKaca(20),children: [
            CupertinoListTile(
                title: Text(tr('Keluar'), style: TextStyle(color: red)),
                onTap: () => db.auth.signOut()),
          ]),
        ]),
      );
}
