import 'dart:async';
import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'bahasa.dart';
import 'chat.dart';
import 'main.dart';
import 'privasi.dart';

// Pesan suara. Rekaman disimpan sebagai AAC (m4a) mono 44,1 kHz 96 kbps dengan
// peredam bising dan gema, lalu diunggah ke bucket privat "chat" seperti foto,
// dan diputar lewat link sementara.

/// Satu perekam untuk seluruh aplikasi.
final _perekam = AudioRecorder();

/// Durasi rekaman yang sedang berjalan, null kalau tidak merekam. Dibaca kolom pesan.
final statusRekam = ValueNotifier<Duration?>(null);

/// Tinggi suara (0..1) selama merekam, untuk garis gelombang.
final gelombangRekam = ValueNotifier<List<double>>(const []);
StreamSubscription<Amplitude>? _ampSub;

const _jumlahBatang = 32;

/// Ringkas rekaman menjadi 32 angka 0..9 (puncak tiap bagian).
String _sandiGelombang(List<double> level) {
  if (level.isEmpty) return '0' * _jumlahBatang;
  return List.generate(_jumlahBatang, (i) {
    final a = i * level.length ~/ _jumlahBatang;
    var b = (i + 1) * level.length ~/ _jumlahBatang;
    if (b <= a) b = a + 1;
    final puncak = level.sublist(a, b).reduce((x, y) => x > y ? x : y);
    return (puncak * 9).round().toString();
  }).join();
}

/// Durasi dan gelombang disimpan di nama berkas: <waktu>_<milidetik>_<32 angka>.
final _polaInfo = RegExp(r'_(\d+)_(\d{32})\.[a-z0-9]+$');

String _infoDari(String path) => _polaInfo.firstMatch(path) == null
    ? ''
    : path.substring(_polaInfo.firstMatch(path)!.start, path.lastIndexOf('.'));

RecordConfig _pengaturan() => Platform.isWindows
    ? RecordConfig(encoder: AudioEncoder.wav, sampleRate: 44100, numChannels: 1)
    : RecordConfig(
        encoder: AudioEncoder.aacLc,
        sampleRate: 44100,
        bitRate: 96000,
        numChannels: 1,
        noiseSuppress: true,
        echoCancel: true,
        autoGain: true,
      );

/// Format durasi, misalnya 0:07 atau 1:23.
String formatDurasi(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Mulai merekam ke berkas sementara. Mengembalikan false bila izin mikrofon ditolak.
Future<bool> mulaiRekam() async {
  if (!await _perekam.hasPermission()) return false;
  final dir = await getTemporaryDirectory();
  final akhiran = Platform.isWindows ? 'wav' : 'm4a';
  await _perekam.start(_pengaturan(),
      path: '${dir.path}/rekam_${DateTime.now().millisecondsSinceEpoch}.$akhiran');
  gelombangRekam.value = const [];
  _ampSub = _perekam
      .onAmplitudeChanged(const Duration(milliseconds: 80))
      .listen((a) {
    // dBFS: sekitar -45 (hening) sampai 0 (paling keras).
    final v = a.current.isFinite ? (a.current + 45) / 45 : 0.0;
    gelombangRekam.value = [...gelombangRekam.value, v.clamp(0.0, 1.0).toDouble()];
  });
  return true;
}

/// Berhenti merekam dan mengembalikan path berkas hasilnya.
Future<String?> selesaiRekam() async {
  await _ampSub?.cancel();
  _ampSub = null;
  return _perekam.stop();
}

/// Batalkan rekaman yang sedang berjalan tanpa menyimpannya.
Future<void> batalRekam() async {
  await _ampSub?.cancel();
  _ampSub = null;
  if (await _perekam.isRecording()) await _perekam.cancel();
}

String _akhiran(String path) => path.endsWith('.wav') ? 'wav' : 'm4a';

String _tipe(String akhiran) => akhiran == 'wav' ? 'audio/wav' : 'audio/mp4';

/// Unggah rekaman ke bucket privat "chat" dan kembalikan path-nya.
Future<String> unggahSuara(String berkas, Duration lama) async {
  final uid = db.auth.currentUser!.id;
  final akhiran = _akhiran(berkas);
  final path = '$uid/${DateTime.now().millisecondsSinceEpoch}'
      '_${lama.inMilliseconds}_${_sandiGelombang(gelombangRekam.value)}.$akhiran';
  await db.storage.from('chat').upload(path, File(berkas),
      fileOptions: FileOptions(contentType: _tipe(akhiran), upsert: true));
  try {
    await File(berkas).delete();
  } catch (_) {}
  return path;
}

/// Salin suara ke path baru supaya penerima pesan yang diteruskan bisa membukanya.
Future<String> salinSuara(String path) async {
  final uid = db.auth.currentUser!.id;
  final akhiran = _akhiran(path);
  final baru =
      '$uid/${DateTime.now().millisecondsSinceEpoch}${_infoDari(path)}.$akhiran';
  final bytes = await db.storage.from('chat').download(path);
  await db.storage.from('chat').uploadBinary(baru, bytes,
      fileOptions: FileOptions(contentType: _tipe(akhiran), upsert: true));
  return baru;
}

/// Hapus berkas di bucket "chat". Gagal menghapus tidak mengganggu alur utama.
Future<void> hapusBerkasChat(List<String> path) async {
  if (path.isEmpty) return;
  try {
    await db.storage.from('chat').remove(path);
  } catch (e) {
    debugPrint('Berkas tidak terhapus: $e');
  }
}

/// Tombol mikrofon di kolom pesan: tahan untuk merekam, lepas untuk mengirim.
class TombolSuara extends StatefulWidget {
  const TombolSuara({super.key, required this.kirim});
  final Future<void> Function(String path) kirim;
  @override
  State<TombolSuara> createState() => _TombolSuaraState();
}

class _TombolSuaraState extends State<TombolSuara> {
  final _jam = Stopwatch();
  Timer? _tik;
  bool _tahan = false; // jari masih menekan tombol
  bool _menyiapkan = false; // perekam sedang dinyalakan
  bool merekam = false, sibuk = false;

  Future<void> _mulai() async {
    _tahan = true;
    if (merekam || sibuk || _menyiapkan) return;
    // Tanda merekam muncul begitu tombol disentuh, tanpa menunggu perekam siap.
    HapticFeedback.mediumImpact();
    statusRekam.value = Duration.zero;
    setState(() => _menyiapkan = true);
    var siap = false;
    Object? galat;
    try {
      siap = await mulaiRekam();
    } catch (e) {
      galat = e;
    }
    if (!mounted) {
      statusRekam.value = null;
      if (siap) unawaited(batalRekam());
      return;
    }
    _menyiapkan = false;
    if (!siap) {
      _tahan = false;
      statusRekam.value = null;
      setState(() {});
      pesanError(context, galat ?? tr('Izin mikrofon ditolak'));
      return;
    }
    _jam
      ..reset()
      ..start();
    _tik = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) statusRekam.value = _jam.elapsed;
    });
    setState(() => merekam = true);
    // Jari sudah lepas sebelum perekam siap: langsung selesai.
    if (!_tahan) await _selesai();
  }

  void _lepas() {
    _tahan = false;
    if (merekam) _selesai();
  }

  Future<void> _selesai() async {
    _tik?.cancel();
    _jam.stop();
    final lama = _jam.elapsed;
    statusRekam.value = null;
    if (mounted) {
      setState(() {
        merekam = false;
        sibuk = true;
      });
    }
    String? path;
    try {
      final berkas = await selesaiRekam();
      if (berkas == null) return;
      if (lama < const Duration(seconds: 1)) {
        try {
          await File(berkas).delete();
        } catch (_) {}
        if (mounted) pesanError(context, tr('Rekaman terlalu singkat'));
        return;
      }
      path = await unggahSuara(berkas, lama);
      await widget.kirim(path);
    } catch (e) {
      if (path != null) unawaited(hapusBerkasChat([path]));
      if (mounted) pesanError(context, e);
    } finally {
      if (mounted) setState(() => sibuk = false);
    }
  }

  @override
  void dispose() {
    _tik?.cancel();
    if (merekam) {
      statusRekam.value = null;
      unawaited(batalRekam());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (sibuk) {
      return const SizedBox(
          width: 48,
          height: 48,
          child: Center(child: CupertinoActivityIndicator()));
    }
    final aktif = merekam || _menyiapkan;
    // Listener bereaksi saat jari menyentuh, tanpa jeda "tekan lama".
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => _mulai(),
      onPointerUp: (_) => _lepas(),
      onPointerCancel: (_) => _lepas(),
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: aktif ? redDark : red),
        child: Icon(aktif ? CupertinoIcons.mic_fill : CupertinoIcons.mic,
            color: Colors.white),
      ),
    );
  }
}

/// Pemutar pesan suara di gelembung: putar atau jeda, garis posisi, dan waktu.
class PemutarSuara extends StatefulWidget {
  const PemutarSuara(
      {super.key, required this.path, required this.aku, this.bawah});
  final String path;
  final bool aku; // gelembung sendiri berwarna merah, jadi kontrolnya putih
  final Widget? bawah; // jam dan centang, sejajar dengan durasi
  @override
  State<PemutarSuara> createState() => _PemutarSuaraState();
}

class _PemutarSuaraState extends State<PemutarSuara> {
  // Link sementara diingat supaya tidak diminta ulang setiap gelembung dibangun.
  static final _link = <String, Future<String>>{};
  // Hanya satu pesan suara yang berbunyi dalam satu waktu.
  static _PemutarSuaraState? _aktif;
  // Foto profil pengirim, diingat per akun.
  static final _foto = <String, Future<String?>>{};

  Future<String?> _fotoPengirim() {
    // Folder pertama di path adalah id pengunggah.
    final uid = widget.path.split('/').first;
    return _foto.putIfAbsent(uid, () async {
      try {
        final khusus = (await fotoKhusus())[uid];
        if (khusus != null) return khusus;
        final r = await db
            .from('profil')
            .select('foto')
            .eq('user_id', uid)
            .maybeSingle();
        return r?['foto'] as String?;
      } catch (_) {
        _foto.remove(uid);
        return null;
      }
    });
  }

  AudioPlayer? _pemutar;
  StreamSubscription<Duration>? _posisiSub;
  StreamSubscription<PlayerState>? _statusSub;
  Duration _durasi = Duration.zero, _posisi = Duration.zero;
  bool _putar = false, _memuat = false;
  late final List<double> _batang;

  @override
  void initState() {
    super.initState();
    final m = _polaInfo.firstMatch(widget.path);
    if (m != null) {
      _durasi = Duration(milliseconds: int.parse(m[1]!));
      _batang = [for (final c in m[2]!.split('')) int.parse(c) / 9];
    } else {
      // Pesan lama tanpa data gelombang: pola tetap dari nama berkas.
      var x = widget.path.hashCode;
      _batang = List.generate(_jumlahBatang, (_) {
        x = (x * 75 + 74) % 65537;
        return 0.2 + (x % 70) / 100;
      });
    }
  }

  Future<AudioPlayer> _siapkan() async {
    final ada = _pemutar;
    if (ada != null) return ada;
    final url = await _link.putIfAbsent(widget.path, () async {
      try {
        return await db.storage.from('chat').createSignedUrl(widget.path, 86400);
      } catch (_) {
        _link.remove(widget.path); // gagal: coba lagi nanti
        rethrow;
      }
    });
    final p = AudioPlayer();
    try {
      _durasi = (await p.setUrl(url)) ?? _durasi;
    } catch (_) {
      unawaited(p.dispose());
      rethrow;
    }
    _pemutar = p;
    _posisiSub = p.positionStream.listen((d) {
      if (mounted) setState(() => _posisi = d);
    });
    _statusSub = p.playerStateStream.listen((s) {
      final selesai = s.processingState == ProcessingState.completed;
      if (mounted) {
        setState(() {
          _putar = s.playing && !selesai;
          if (selesai) _posisi = Duration.zero;
        });
      }
      if (selesai) {
        unawaited(p.pause());
        unawaited(p.seek(Duration.zero));
      }
    });
    return p;
  }

  Future<void> _ketuk() async {
    if (_memuat) return;
    setState(() => _memuat = true);
    try {
      final p = await _siapkan();
      if (_putar) {
        await p.pause();
        return;
      }
      final lain = _aktif;
      if (lain != null && lain != this) await lain._pemutar?.pause();
      _aktif = this;
      // play() baru selesai saat bunyi berhenti, jadi tidak ditunggu di sini.
      unawaited(p.play());
    } catch (e) {
      if (mounted) pesanError(context, e);
    } finally {
      if (mounted) setState(() => _memuat = false);
    }
  }

  static const _lebarGelombang = 140.0;

  void _geser(double x) {
    final p = _pemutar;
    if (p == null || _durasi <= Duration.zero) return;
    final v = ((x - 6) / (_lebarGelombang - 12)).clamp(0.0, 1.0);
    unawaited(p.seek(_durasi * v));
  }

  @override
  void dispose() {
    if (_aktif == this) _aktif = null;
    unawaited(_posisiSub?.cancel());
    unawaited(_statusSub?.cancel());
    unawaited(_pemutar?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final warna = widget.aku ? Colors.white : red;
    final maks = _durasi.inMilliseconds.toDouble();
    final nilai = maks <= 0
        ? 0.0
        : (_posisi.inMilliseconds / maks).clamp(0.0, 1.0).toDouble();
    final redup = widget.aku ? Colors.white70 : Colors.black45;
    // Foto, tombol, dan gelombang satu garis tengah; durasi dan jam di bawahnya.
    return SizedBox(
      width: 40 + 8 + 30 + 6 + _lebarGelombang,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          FutureBuilder<String?>(
              future: _fotoPengirim(),
              builder: (_, f) => fotoBulat(f.data, 20)),
          const SizedBox(width: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _ketuk,
            child: SizedBox(
              width: 30,
              height: 40,
              child: _memuat
                  ? Center(child: CupertinoActivityIndicator(color: warna))
                  : Icon(
                      _putar
                          ? CupertinoIcons.pause_fill
                          : CupertinoIcons.play_fill,
                      size: 28,
                      color: warna),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _geser(d.localPosition.dx),
            onHorizontalDragUpdate: (d) => _geser(d.localPosition.dx),
            child: CustomPaint(
              size: const Size(_lebarGelombang, 40),
              painter: _Gelombang(_batang, nilai, warna),
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(left: 40 + 8 + 30 + 6 + 6),
          child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                    formatDurasi(_posisi > Duration.zero ? _posisi : _durasi),
                    style: TextStyle(color: redup, fontSize: 11)),
                if (widget.bawah != null) widget.bawah!,
              ]),
        ),
      ]),
    );
  }
}

/// Garis-garis naik turun; bagian yang sudah diputar berwarna penuh.
class _Gelombang extends CustomPainter {
  _Gelombang(this.batang, this.posisi, this.warna);
  final List<double> batang;
  final double posisi;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    const tepi = 6.0; // ruang untuk titik posisi
    final lebar = size.width - tepi * 2;
    final jarak = lebar / batang.length;
    final kuas = Paint()
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < batang.length; i++) {
      final x = tepi + jarak * (i + 0.5);
      // Bagian hening tinggal titik kecil.
      final t = batang[i] * (size.height - 6);
      kuas.color = (i + 0.5) / batang.length <= posisi
          ? warna
          : warna.withValues(alpha: 0.4);
      canvas.drawLine(Offset(x, (size.height - t) / 2),
          Offset(x, (size.height + t) / 2 + 0.1), kuas);
    }
    canvas.drawCircle(Offset(tepi + lebar * posisi, size.height / 2), 6,
        Paint()..color = warna);
  }

  @override
  bool shouldRepaint(_Gelombang lama) =>
      lama.posisi != posisi || lama.warna != warna || lama.batang != batang;
}

/// Gelombang berjalan di kolom pesan selama merekam.
class GelombangRekam extends StatelessWidget {
  const GelombangRekam({super.key, required this.warna});
  final Color warna;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<double>>(
        valueListenable: gelombangRekam,
        builder: (_, level, __) => CustomPaint(
          size: const Size(double.infinity, 20),
          painter: _GelombangJalan(level, warna),
        ),
      );
}

class _GelombangJalan extends CustomPainter {
  _GelombangJalan(this.level, this.warna);
  final List<double> level;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final kuas = Paint()
      ..color = warna
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    var x = size.width - 2;
    // Suara terbaru di kanan, yang lama bergeser ke kiri.
    for (var i = level.length - 1; i >= 0 && x > 0; i--, x -= 5) {
      final t = 2 + level[i] * (size.height - 4);
      canvas.drawLine(Offset(x, (size.height - t) / 2),
          Offset(x, (size.height + t) / 2), kuas);
    }
  }

  @override
  bool shouldRepaint(_GelombangJalan lama) => lama.level != level;
}
