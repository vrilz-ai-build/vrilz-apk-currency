import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'teks.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'lokal.dart';

/// Siapkan file sebelum diunggah. GIF tetap GIF, motion photo dipisah jadi foto
/// dan video. Mengembalikan isi foto, ekstensi, tipe MIME, dan videonya.
Future<(Uint8List, String, String, Uint8List?)> siapkanFoto(XFile file) async {
  final asli = await file.readAsBytes();
  final teks = latin1.decode(asli);
  if (teks.startsWith('GIF8')) return (asli, 'gif', 'image/gif', null);

  // Motion photo Android: JPEG yang di belakangnya ditempeli video MP4 asli.
  final jpeg = asli.length > 2 && asli[0] == 0xFF && asli[1] == 0xD8;
  final awal = jpeg ? teks.lastIndexOf('ftyp') - 4 : -1;
  final video = awal > 0 && !Platform.isWindows
      ? Uint8List.sublistView(asli, awal)
      : null;

  if (Platform.isWindows) {
    final png = teks.startsWith('\x89PNG');
    return (asli, png ? 'png' : 'jpg', png ? 'image/png' : 'image/jpeg', null);
  }
  final kecil = await FlutterImageCompress.compressWithList(asli,
      minWidth: 1440, minHeight: 1440, quality: 80);
  return (kecil, video == null ? 'jpg' : 'live.jpg', 'image/jpeg', video);
}

/// Layar penuh foto live: video main sekali begitu dibuka, tahan untuk ulang.
class FotoLive extends StatefulWidget {
  const FotoLive({super.key, required this.foto, required this.video});
  final String foto;
  final Future<String> video;
  @override
  State<FotoLive> createState() => _FotoLiveState();
}

class _FotoLiveState extends State<FotoLive> {
  VideoPlayerController? pemutar;
  bool main = false;

  @override
  void initState() {
    super.initState();
    muat();
  }

  Future<void> muat() async {
    try {
      final c = VideoPlayerController.networkUrl(Uri.parse(await widget.video));
      pemutar = c;
      await c.initialize();
      // Selesai diputar, kembali ke foto diam.
      c.addListener(() {
        if (main && c.value.position >= c.value.duration && mounted) {
          setState(() => main = false);
        }
      });
      if (mounted) await putar(true);
    } catch (e) {
      debugPrint('Video foto live gagal dimuat: $e');
    }
  }

  @override
  void dispose() {
    pemutar?.dispose();
    super.dispose();
  }

  Future<void> putar(bool ya) async {
    final c = pemutar;
    if (c == null || !c.value.isInitialized) return;
    if (ya) {
      await c.seekTo(Duration.zero);
      await c.play();
    } else {
      await c.pause();
    }
    if (mounted) setState(() => main = ya);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onLongPressStart: (_) => putar(true),
        onLongPressEnd: (_) => putar(false),
        onLongPressCancel: () => putar(false),
        child: Stack(alignment: Alignment.center, children: [
          Image(image: gambarDari(widget.foto)),
          if (main)
            Positioned.fill(
                child: Center(
                    child: AspectRatio(
                        aspectRatio: pemutar!.value.aspectRatio,
                        child: VideoPlayer(pemutar!)))),
          const Positioned(
              top: 8, left: 8, child: Chip(label: Text('LIVE'))),
        ]),
      );
}

/// Hanya bingkai pertama, supaya GIF tidak bergerak di daftar chat.
class GambarDiam extends StatefulWidget {
  const GambarDiam(this.url, {super.key});
  final String url;
  @override
  State<GambarDiam> createState() => _GambarDiamState();
}

class _GambarDiamState extends State<GambarDiam> {
  ImageInfo? bingkai;
  late final ImageStream aliran =
      gambarDari(widget.url).resolve(ImageConfiguration.empty);
  late final ImageStreamListener pendengar =
      ImageStreamListener((info, _) {
    aliran.removeListener(pendengar);
    if (mounted) {
      setState(() => bingkai = info);
    } else {
      info.dispose();
    }
  }, onError: (e, _) => debugPrint('Gambar gagal dimuat: $e'));

  @override
  void initState() {
    super.initState();
    aliran.addListener(pendengar);
  }

  @override
  void dispose() {
    aliran.removeListener(pendengar);
    bingkai?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RawImage(image: bingkai?.image, fit: BoxFit.cover);
}
