import 'dart:io';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'teks.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'main.dart';

class HdPage extends StatefulWidget {
  const HdPage({super.key});
  @override
  State<HdPage> createState() => _HdPageState();
}

class _HdPageState extends State<HdPage> {
  bool busy = false;
  String info = 'Pilih foto atau video. Hasilnya masuk ke galeri.';

  Future<void> hd(bool video) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final picker = ImagePicker();
      final file = video
          ? await picker.pickVideo(source: ImageSource.gallery)
          : await picker.pickImage(
              source: ImageSource.gallery, maxWidth: 2048, maxHeight: 2048);
      if (file == null) return;
      setState(() => info = 'Lagi diproses, jangan tutup aplikasinya...');
      final out = '${Directory.systemTemp.path}/hd_'
          '${DateTime.now().millisecondsSinceEpoch}.${video ? 'mp4' : 'jpg'}';
      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i',
        file.path,
        if (video) ...[
          '-t', '60',
          '-vf',
          "scale='if(gt(iw,ih),1920,-2)':'if(gt(iw,ih),-2,1920)':flags=lanczos,unsharp=5:5:0.8",
          '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20',
          '-pix_fmt', 'yuv420p', '-c:a', 'aac',
        ] else ...[
          '-vf', 'scale=iw*2:ih*2:flags=lanczos,unsharp=5:5:0.8',
          '-q:v', '2',
        ],
        out,
      ]);
      if (!ReturnCode.isSuccess(await session.getReturnCode())) {
        throw 'File ini tidak bisa diproses';
      }
      await Gal.requestAccess();
      video ? await Gal.putVideo(out) : await Gal.putImage(out);
      await File(out).delete();
      info = 'Selesai! Cek galeri kamu.';
    } catch (e) {
      debugPrint('HD gagal: $e');
      info = 'Gagal diproses, coba lagi.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(20), children: [
        banner('HD-in', 'Foto 2x lebih besar, video jadi 1080p.',
            Icons.hd_rounded),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: busy ? null : () => hd(false),
          icon: const Icon(Icons.image_rounded),
          label: const Text('HD-in Foto'),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: busy ? null : () => hd(true),
          icon: const Icon(Icons.movie_rounded),
          label: const Text('HD-in Video (maks. 1 menit)'),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: card(),
          child: Column(children: [
            if (busy) const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text(info, textAlign: TextAlign.center),
          ]),
        ),
      ]);
}
