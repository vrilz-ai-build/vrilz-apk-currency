import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'teks.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'package:image_picker/image_picker.dart';
import 'bahasa.dart';
import 'belum.dart';
import 'chat.dart';
import 'kaca.dart';
import 'main.dart';

/// Berubah setiap wallpaper diganti.
final _gantiWallpaper = ValueNotifier(0);
final _ingat = <String, Uint8List>{};

Uint8List? _gambar(String kunci) {
  final s = catatan?.getString('wp_$kunci');
  if (s == null) return null;
  return _ingat[kunci] ??= base64Decode(s);
}

bool _buram(String kunci) => catatan?.getBool('wpburam_$kunci') ?? false;

/// Gambar wallpaper, jelas atau buram.
Widget _isiWallpaper(Uint8List foto, bool buram) {
  final gambar = Image.memory(foto,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true);
  if (!buram) return gambar;
  return ClipRect(
      child: ImageFiltered(
          imageFilter: ImageFilter.blur(
              sigmaX: 18, sigmaY: 18, tileMode: TileMode.clamp),
          child: gambar));
}

/// Latar satu chat: wallpaper pilihan, atau latar bawaan kalau belum diganti.
class LatarChat extends StatefulWidget {
  const LatarChat({super.key, required this.kunci, required this.child});
  final String kunci;
  final Widget child;
  @override
  State<LatarChat> createState() => _LatarChatState();
}

class _LatarChatState extends State<LatarChat> {
  @override
  void initState() {
    super.initState();
    muatCatatan().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => BackdropGroup(
      child: ValueListenableBuilder(
          valueListenable: _gantiWallpaper,
          builder: (_, __, ___) {
            final foto = _gambar(widget.kunci);
            if (foto == null) return Latar(child: widget.child);
            return Stack(fit: StackFit.expand, children: [
              ColoredBox(
                  color: Colors.white,
                  child: _isiWallpaper(foto, _buram(widget.kunci))),
              widget.child,
            ]);
          }));
}

void menuWallpaper(BuildContext context, String kunci) {
  final ada = _gambar(kunci);
  showCupertinoModalPopup(
      context: context,
      builder: (c) => CupertinoActionSheet(
            title: Text(tr('Wallpaper chat')),
            actions: [
              CupertinoActionSheetAction(
                  onPressed: () {
                    Navigator.pop(c);
                    _pilih(context, kunci);
                  },
                  child: Text(tr('Pilih dari galeri'))),
              if (ada != null) ...[
                CupertinoActionSheetAction(
                    onPressed: () {
                      Navigator.pop(c);
                      _pratinjau(context, kunci, ada);
                    },
                    child: Text(tr('Atur jelas / buram'))),
                CupertinoActionSheetAction(
                    isDestructiveAction: true,
                    onPressed: () async {
                      Navigator.pop(c);
                      await catatan?.remove('wp_$kunci');
                      await catatan?.remove('wpburam_$kunci');
                      _ingat.remove(kunci);
                      _gantiWallpaper.value++;
                    },
                    child: Text(tr('Hapus wallpaper'))),
              ],
            ],
            cancelButton: CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(c), child: Text(tr('Batal'))),
          ));
}

Future<void> _pilih(BuildContext context, String kunci) async {
  try {
    // Dikecilkan supaya tidak memenuhi memori.
    final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1080,
        maxHeight: 1920,
        imageQuality: 75);
    if (f == null) return;
    final foto = await f.readAsBytes();
    if (context.mounted) _pratinjau(context, kunci, foto);
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}

void _pratinjau(BuildContext context, String kunci, Uint8List foto) =>
    Navigator.push(
        context,
        CupertinoPageRoute(
            fullscreenDialog: true,
            builder: (_) => _Pratinjau(kunci: kunci, foto: foto)));

class _Pratinjau extends StatefulWidget {
  const _Pratinjau({required this.kunci, required this.foto});
  final String kunci;
  final Uint8List foto;
  @override
  State<_Pratinjau> createState() => _PratinjauState();
}

class _PratinjauState extends State<_Pratinjau> {
  late bool buram = _buram(widget.kunci);

  Future<void> pasang() async {
    final c = await muatCatatan();
    await c.setString('wp_${widget.kunci}', base64Encode(widget.foto));
    await c.setBool('wpburam_${widget.kunci}', buram);
    _ingat[widget.kunci] = widget.foto;
    _gantiWallpaper.value++;
    if (mounted) Navigator.pop(context);
  }

  Widget contoh(String teks, bool aku) => Align(
        alignment: aku ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
              color: aku ? red : Colors.white,
              borderRadius: BorderRadius.circular(20)),
          child: Text(teks,
              style: TextStyle(color: aku ? Colors.white : ink, fontSize: 15)),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: Stack(fit: StackFit.expand, children: [
          _isiWallpaper(widget.foto, buram),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(children: [
                Row(children: [
                  kacaCair(
                      child: TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(tr('Batal'),
                              style: const TextStyle(color: ink)))),
                  const Spacer(),
                  kacaCair(
                      child: TextButton(
                          onPressed: pasang,
                          child: Text(tr('Pasang'),
                              style: const TextStyle(
                                  color: red, fontWeight: FontWeight.w800)))),
                ]),
                const Spacer(),
                contoh(tr('Begini tampilan chatnya'), false),
                contoh(tr('Keren juga'), true),
                const Spacer(),
                kacaCair(
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: CupertinoSlidingSegmentedControl<bool>(
                      groupValue: buram,
                      onValueChanged: (v) => setState(() => buram = v ?? false),
                      children: {
                        false: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            child: Text(tr('Jelas'))),
                        true: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            child: Text(tr('Buram'))),
                      },
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      );
}
