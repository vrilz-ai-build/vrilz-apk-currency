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

// Pesan suara. Rekaman disimpan sebagai AAC (m4a) mono 44,1 kHz 96 kbps dengan
// peredam bising dan gema, lalu diunggah ke bucket privat "chat" seperti foto,
// dan diputar lewat link sementara.

/// Satu perekam untuk seluruh aplikasi.
final _perekam = AudioRecorder();

/// Durasi rekaman yang sedang berjalan, null kalau tidak merekam. Dibaca kolom pesan.
final statusRekam = ValueNotifier<Duration?>(null);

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
  return true;
}

/// Berhenti merekam dan mengembalikan path berkas hasilnya.
Future<String?> selesaiRekam() => _perekam.stop();

/// Batalkan rekaman yang sedang berjalan tanpa menyimpannya.
Future<void> batalRekam() async {
  if (await _perekam.isRecording()) await _perekam.cancel();
}

String _akhiran(String path) => path.endsWith('.wav') ? 'wav' : 'm4a';

String _tipe(String akhiran) => akhiran == 'wav' ? 'audio/wav' : 'audio/mp4';

/// Unggah rekaman ke bucket privat "chat" dan kembalikan path-nya.
Future<String> unggahSuara(String berkas) async {
  final uid = db.auth.currentUser!.id;
  final akhiran = _akhiran(berkas);
  final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$akhiran';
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
  final baru = '$uid/${DateTime.now().millisecondsSinceEpoch}.$akhiran';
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
      path = await unggahSuara(berkas);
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
            color: aktif ? red : Colors.transparent),
        child: Icon(aktif ? CupertinoIcons.mic_fill : CupertinoIcons.mic,
            color: aktif ? Colors.white : red),
      ),
    );
  }
}

/// Pemutar pesan suara di gelembung: putar atau jeda, garis posisi, dan waktu.
class PemutarSuara extends StatefulWidget {
  const PemutarSuara({super.key, required this.path, required this.aku});
  final String path;
  final bool aku; // gelembung sendiri berwarna merah, jadi kontrolnya putih
  @override
  State<PemutarSuara> createState() => _PemutarSuaraState();
}

class _PemutarSuaraState extends State<PemutarSuara> {
  // Link sementara diingat supaya tidak diminta ulang setiap gelembung dibangun.
  static final _link = <String, Future<String>>{};
  // Hanya satu pesan suara yang berbunyi dalam satu waktu.
  static _PemutarSuaraState? _aktif;

  AudioPlayer? _pemutar;
  StreamSubscription<Duration>? _posisiSub;
  StreamSubscription<PlayerState>? _statusSub;
  Duration _durasi = Duration.zero, _posisi = Duration.zero;
  bool _putar = false, _memuat = false;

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
      _durasi = (await p.setUrl(url)) ?? Duration.zero;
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
    return Row(mainAxisSize: MainAxisSize.min, children: [
      GestureDetector(
        onTap: _ketuk,
        child: SizedBox(
          width: 34,
          height: 34,
          child: _memuat
              ? Center(child: CupertinoActivityIndicator(color: warna))
              : Icon(
                  _putar ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                  size: 34,
                  color: warna),
        ),
      ),
      const SizedBox(width: 6),
      SizedBox(
        width: 100,
        child: CupertinoSlider(
          value: nilai,
          activeColor: warna,
          onChanged: _pemutar == null || maks <= 0
              ? null
              : (v) => unawaited(
                  _pemutar!.seek(Duration(milliseconds: (v * maks).round()))),
        ),
      ),
      const SizedBox(width: 6),
      Text('${formatDurasi(_posisi)} / ${formatDurasi(_durasi)}',
          style: TextStyle(
              color: widget.aku ? Colors.white70 : Colors.black45,
              fontSize: 11)),
    ]);
  }
}
