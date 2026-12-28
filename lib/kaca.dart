import 'dart:io' show Platform;
import 'dart:ui';
import 'teks.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'bahasa.dart';
import 'belum.dart';
import 'suara.dart';

BoxDecoration hiasanKaca([double r = 24]) => BoxDecoration(
      gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white.withAlpha(215), Colors.white.withAlpha(95)]),
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: Colors.white, width: 1.2),
      boxShadow: const [
        BoxShadow(color: Color(0x1AC8102E), blurRadius: 18, offset: Offset(0, 8))
      ],
    );

// kartu tanpa blur supaya daftar tetap lancar di-scroll
Widget tileKaca(Widget child) => Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      decoration: hiasanKaca(),
      child: Material(type: MaterialType.transparency, child: child),
    );

Widget _bola(double x, double y, double d, Color c) => Align(
      alignment: Alignment(x, y),
      child: Container(
        width: d,
        height: d,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [c, c.withAlpha(0)])),
      ),
    );

// latar warna supaya efek kaca kelihatan, tema jadi tembus hanya di sini
class Latar extends StatelessWidget {
  const Latar({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xFFFBF6F7),
        child: Stack(fit: StackFit.expand, children: [
          _bola(-1.6, -0.7, 380, const Color(0x55C8102E)),
          _bola(1.8, 0.1, 340, const Color(0x44FF8A65)),
          _bola(-0.8, 1.2, 400, const Color(0x40B0126E)),
          Theme(
            data: Theme.of(context).copyWith(
              scaffoldBackgroundColor: Colors.transparent,
              appBarTheme: const AppBarTheme(
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  scrolledUnderElevation: 0),
              dividerColor: Colors.transparent,
            ),
            child: child,
          ),
        ]),
      );
}

/// Bar bawah kaca. Ditahan atau digeser, pilihannya jadi lensa bening.
class NavKaca extends StatefulWidget {
  const NavKaca(
      {super.key,
      required this.tab,
      required this.items,
      required this.onTap,
      this.belum = 0});
  final int tab;
  final List<(IconData, String)> items;
  final ValueChanged<int> onTap;
  final int belum; // pesan belum dibaca, tampil di tab Chat

  @override
  State<NavKaca> createState() => _NavKacaState();
}

class _NavKacaState extends State<NavKaca> {
  double? geser; // posisi lensa selama ditahan, null kalau dilepas

  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  void _ikuti(double x, double lebar) {
    final akhir = widget.items.length - 1;
    var p = ((x - 6) / ((lebar - 12) / widget.items.length) - 0.5)
        .clamp(0.0, akhir.toDouble())
        .toDouble();
    if (_rtl) p = akhir - p;
    if (p.round() != (geser?.round() ?? widget.tab)) {
      HapticFeedback.selectionClick();
    }
    setState(() => geser = p);
  }

  void _lepas() {
    final p = geser;
    if (p == null) return;
    setState(() => geser = null);
    widget.onTap(p.round());
  }

  Widget _tombol(int i, (IconData, String) e, int aktif) {
    final warna =
        i == aktif ? const Color(0xFFC8102E) : const Color(0xFF1C1B1F);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onTap(i),
      // Isi di bawah lensa ikut membesar.
      child: AnimatedScale(
        scale: geser != null && i == aktif ? 1.18 : 1,
        duration: const Duration(milliseconds: 150),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Stack(clipBehavior: Clip.none, children: [
            Icon(e.$1, color: warna),
            if (i == 1 && widget.belum > 0)
              Positioned(
                  left: 14, top: -5, child: angkaBelum(widget.belum)),
          ]),
          Text(e.$2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: i == aktif ? FontWeight.w700 : FontWeight.w400,
                  color: warna)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final akhir = items.length - 1;
    final posisi = geser;
    final aktif = posisi?.round() ?? widget.tab;
    // Buram bertahap yang sama dengan bagian bawah chat pribadi dan grup.
    // Bar tetap di bawah saat keyboard muncul.
    return MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: Builder(
        builder: (context) => bawahChat(context, [
          Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: SizedBox(
          height: 70,
          child: LayoutBuilder(builder: (_, ukuran) {
            final lebar = (ukuran.maxWidth - 12) / items.length;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (d) =>
                  _ikuti(d.localPosition.dx, ukuran.maxWidth),
              onHorizontalDragUpdate: (d) =>
                  _ikuti(d.localPosition.dx, ukuran.maxWidth),
              onHorizontalDragEnd: (_) => _lepas(),
              onHorizontalDragCancel: _lepas,
              onLongPressStart: (d) =>
                  _ikuti(d.localPosition.dx, ukuran.maxWidth),
              onLongPressMoveUpdate: (d) =>
                  _ikuti(d.localPosition.dx, ukuran.maxWidth),
              onLongPressEnd: (_) => _lepas(),
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(36),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: hiasanKaca(36),
                        child: Stack(fit: StackFit.expand, children: [
                          if (posisi == null)
                            AnimatedAlign(
                              duration: const Duration(milliseconds: 350),
                              curve: Curves.easeOutBack,
                              alignment: AlignmentDirectional(
                                  -1 + 2 * widget.tab / akhir, 0),
                              child: FractionallySizedBox(
                                widthFactor: 1 / items.length,
                                heightFactor: 1,
                                child: Container(decoration: hiasanKaca(30)),
                              ),
                            ),
                          Row(children: [
                            for (final (i, e) in items.indexed)
                              Expanded(child: _tombol(i, e, aktif)),
                          ]),
                        ]),
                      ),
                    ),
                  ),
                ),
                // Lensa: bening, lebih besar dari bar, tanpa warna abu-abu.
                if (posisi != null)
                  Positioned(
                    left: 6 + (_rtl ? akhir - posisi : posisi) * lebar - 7,
                    width: lebar + 14,
                    top: -7,
                    bottom: -7,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(42),
                          gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white.withAlpha(90),
                                Colors.white.withAlpha(0),
                                Colors.white.withAlpha(60),
                              ]),
                          border: Border.all(color: Colors.white, width: 1.5),
                          boxShadow: const [
                            BoxShadow(
                                color: Color(0x30C8102E),
                                blurRadius: 14,
                                blurStyle: BlurStyle.outer)
                          ],
                        ),
                      ),
                    ),
                  ),
              ]),
            );
          }),
        ),
      ),
        ]),
      ),
    );
  }
}

const _merah = Color(0xFFC8102E);

/// Kaca cair buram. Pakai .grouped supaya semua kaca di satu BackdropGroup
/// berbagi satu kali pengambilan latar, jauh lebih ringan daripada satu-satu.
Widget kacaCair(
        {required Widget child, double r = 30, bool bening = false}) {
  // Di PC blur-nya tidak terlihat, jadi kacanya dibuat lebih pekat.
  if (Platform.isWindows) bening = false;
  return DecoratedBox(
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r),
          boxShadow: const [
            BoxShadow(
                color: Color(0x1F000000),
                blurRadius: 14,
                // Bayangan hanya di luar, tidak menggelapkan isi kaca.
                // Tanpa offset: kalau digeser, sisa celahnya tampak putih.
                blurStyle: BlurStyle.outer)
          ]),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r),
        child: BackdropFilter.grouped(
          filter: ImageFilter.blur(
              sigmaX: 24, sigmaY: 24, tileMode: TileMode.mirror),
          child: DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withAlpha(bening ? 110 : 195),
                      Colors.white.withAlpha(bening ? 60 : 145),
                      Colors.white.withAlpha(bening ? 60 : 175),
                    ]),
                borderRadius: BorderRadius.circular(r),
                border: Border.all(color: Colors.white.withAlpha(150))),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
}

/// Notifikasi di bawah layar dengan tampilan kaca.
SnackBar notifKaca(String teks) => SnackBar(
    backgroundColor: Colors.transparent,
    elevation: 0,
    behavior: SnackBarBehavior.floating,
    padding: EdgeInsets.zero,
    clipBehavior: Clip.none,
    content: kacaCair(
        r: 22,
        child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Text(teks,
                style: const TextStyle(
                    color: Color(0xFF1C1B1F),
                    fontSize: 14,
                    fontWeight: FontWeight.w500)))));

/// Shader buram bertahap untuk bagian atas chat. Di HP yang tidak mendukung
/// shader, bagian atas cukup memudar dengan gradasi.
class _BuramAtas extends StatefulWidget {
  const _BuramAtas({this.tinggi, this.balik = false});
  /// Tinggi area buram (logis). Kosong = tinggi status bar + 82.
  final double? tinggi;
  /// true = paling buram di bawah.
  final bool balik;
  @override
  State<_BuramAtas> createState() => _BuramAtasState();
}

class _BuramAtasState extends State<_BuramAtas> {
  static FragmentProgram? _program;
  FragmentShader? _datar, _tegak;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    if (!ImageFilter.isShaderFilterSupported) return;
    try {
      _program ??= await FragmentProgram.fromAsset('shaders/buram.frag');
      if (!mounted) return;
      setState(() {
        _datar = _program!.fragmentShader();
        _tegak = _program!.fragmentShader();
      });
    } catch (e) {
      debugPrint('Shader buram gagal dimuat: $e');
    }
  }

  @override
  void dispose() {
    _datar?.dispose();
    _tegak?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final datar = _datar, tegak = _tegak;
    if (datar == null || tegak == null) return const SizedBox.expand();
    final skala = MediaQuery.devicePixelRatioOf(context);
    final tinggi =
        (widget.tinggi ?? MediaQuery.paddingOf(context).top + 82) * skala;
    // Dua tahap (mendatar lalu tegak) supaya halus tapi tetap ringan.
    Widget tahap(FragmentShader s, double x, double y) {
      // Nomor 0 dan 1 (ukuran) diisi Flutter.
      s
        ..setFloat(2, tinggi)
        ..setFloat(3, 16 * skala)
        ..setFloat(4, x)
        ..setFloat(5, y)
        ..setFloat(6, widget.balik ? 1 : 0);
      return ClipRect(
          child: BackdropFilter(
              filter: ImageFilter.shader(s),
              child: const SizedBox.expand()));
    }

    return Stack(
        fit: StackFit.expand,
        children: [tahap(datar, 1, 0), tahap(tegak, 0, 1)]);
  }
}

/// Header chat melayang: tombol kembali, kapsul foto + nama, dan aksi.
PreferredSizeWidget headerKaca(BuildContext context,
        {required Widget foto,
        required String nama,
        VoidCallback? onTap,
        bool centang = false,
        List<Widget> aksi = const []}) =>
    PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        // Buram bertahap: makin ke atas makin buram, seperti WA di iPhone.
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: MediaQuery.paddingOf(context).top + 82,
            child: const IgnorePointer(child: _BuramAtas()),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: -18,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    // Banyak titik supaya pudarnya halus, tanpa garis.
                    colors: [
                      for (final a in const [110, 90, 65, 38, 16, 0])
                        Colors.white.withAlpha(a)
                    ],
                    stops: const [0, 0.25, 0.48, 0.68, 0.85, 1],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            child: Row(children: [
              kacaCair(
                  bening: true,
                  child: SizedBox(
                      width: 48,
                      height: 48,
                      child: IconButton(
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(CupertinoIcons.back)))),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  // Kapsul hanya selebar nama, tidak memanjang.
                  child: kacaCair(
                  bening: true,
                    child: InkWell(
                      onTap: onTap,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          foto,
                          const SizedBox(width: 10),
                          Flexible(
                              child: TeksAsli(nama,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700))),
                          if (centang) ...const [
                            SizedBox(width: 4),
                            Icon(Icons.verified, color: Colors.blue, size: 17),
                          ],
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
              if (aksi.isNotEmpty) ...[
                const SizedBox(width: 8),
                kacaCair(
                  bening: true,
                    child: SizedBox(
                        height: 48,
                        child: Row(
                            mainAxisSize: MainAxisSize.min, children: aksi))),
              ],
            ]),
          ),
        ),
        ]),
      ),
    );

/// Bagian bawah chat yang melayang di atas pesan dan naik bersama keyboard.
Widget bawahChat(BuildContext context, List<Widget> isi) => Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      // Buram bertahap di bawah, kebalikan dari header: makin ke bawah
      // makin buram, plus pudar putih tipis.
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          top: -26,
          child: LayoutBuilder(
            builder: (_, k) => IgnorePointer(
              child: Stack(fit: StackFit.expand, children: [
                _BuramAtas(tinggi: k.maxHeight, balik: true),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        for (final a in const [110, 90, 65, 38, 16, 0])
                          Colors.white.withAlpha(a)
                      ],
                      stops: const [0, 0.25, 0.48, 0.68, 0.85, 1],
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
        SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, children: isi)),
      ]),
    );

Widget _bulat(Widget child) => kacaCair(
    r: 24, bening: true, child: SizedBox(width: 48, height: 48, child: child));

/// Kolom kirim: tombol +, kapsul teks dengan stiker, kamera, dan mikrofon.
/// Saat ada teks, kamera dan mikrofon berganti jadi tombol kirim.
Widget inputKaca(
        {required TextEditingController teks,
        required FocusNode fokus,
        required String petunjuk,
        required Widget tambah,
        required VoidCallback stiker,
        required Widget kamera,
        required Widget mikrofon,
        required VoidCallback kirim}) =>
    Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: kacaCair(
            r: 24,
            bening: true,
            child: ValueListenableBuilder<Duration?>(
              valueListenable: statusRekam,
              builder: (_, rekam, __) => rekam != null
                  ? _indikatorRekam(rekam)
                  : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      SizedBox(width: 48, height: 48, child: tambah),
                      Expanded(
                        child: CupertinoTextField(
                            controller: teks,
                            focusNode: fokus,
                            placeholder: tr(petunjuk),
                            decoration: null,
                            minLines: 1,
                            maxLines: 5,
                            padding: const EdgeInsets.fromLTRB(4, 14, 4, 14)),
                      ),
                      SizedBox(
                          width: 44,
                          height: 48,
                          child: IconButton(
                              onPressed: stiker,
                              icon: const CustomPaint(
                                  size: Size(24, 24),
                                  painter: _IkonStiker()))),
                    ]),
            ),
          ),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: teks,
          builder: (_, nilai, __) {
            final kosong = nilai.text.trim().isEmpty;
            return Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const SizedBox(width: 6),
                  _geserKamera(kosong, _bulat(kamera)),
                  // Mikrofon dan tombol kirim bertukar dengan efek membesar.
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (anak, animasi) => ScaleTransition(
                        scale: animasi,
                        child: FadeTransition(opacity: animasi, child: anak)),
                    child: kosong
                        ? KeyedSubtree(
                            key: const ValueKey('mikrofon'), child: mikrofon)
                        : IconButton.filled(
                            key: const ValueKey('kirim'),
                            onPressed: kirim,
                            style: IconButton.styleFrom(
                                backgroundColor: _merah,
                                foregroundColor: Colors.white,
                                fixedSize: const Size(48, 48)),
                            icon: const Icon(CupertinoIcons.paperplane_fill)),
                  ),
                ]);
          },
        ),
      ]),
    );

/// Kamera bergeser ke kanan sambil memudar, lalu hilang. Kolom teks ikut
/// melebar pelan-pelan. Kebalikannya saat teks dikosongkan lagi.
/// Tombolnya tetap ada di pohon widget, jadi proses unggah foto tidak putus.
Widget _geserKamera(bool tampil, Widget kamera) => TweenAnimationBuilder<double>(
      tween: Tween<double>(end: tampil ? 1 : 0),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOutCubic,
      child: Padding(padding: const EdgeInsets.only(right: 6), child: kamera),
      builder: (_, t, anak) => ClipRect(
        // Saat diam tidak dipotong, supaya bayangan kacanya utuh.
        clipBehavior: t == 1 ? Clip.none : Clip.hardEdge,
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: t,
          heightFactor: 1,
          child: IgnorePointer(
            ignoring: !tampil,
            child: Visibility(
              visible: t > 0,
              maintainState: true,
              child: Opacity(opacity: t, child: anak),
            ),
          ),
        ),
      ),
    );

/// Ikon stiker: kotak membulat dengan pojok kanan bawah terkelupas.
class _IkonStiker extends CustomPainter {
  const _IkonStiker();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final kuas = Paint()
      ..color = const Color(0xFF1C1B1F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
        Path()
          ..moveTo(21, 13)
          ..lineTo(21, 10)
          ..cubicTo(21, 5.5, 18.5, 3, 14, 3)
          ..lineTo(10, 3)
          ..cubicTo(5.5, 3, 3, 5.5, 3, 10)
          ..lineTo(3, 14)
          ..cubicTo(3, 18.5, 5.5, 21, 10, 21)
          ..lineTo(13, 21)
          // tepi luar kelupasan
          ..cubicTo(17, 20, 20, 17, 21, 13)
          // lipatan dalam
          ..cubicTo(15.5, 12.5, 12.5, 15.5, 13, 21),
        kuas);
  }

  @override
  bool shouldRepaint(_IkonStiker lama) => false;
}

/// Indikator saat merekam: titik merah, durasi, dan petunjuk untuk melepas.
Widget _indikatorRekam(Duration d) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
      child: Row(children: [
        const Icon(CupertinoIcons.circle_fill, size: 10, color: _merah),
        const SizedBox(width: 8),
        Text(formatDurasi(d),
            style: const TextStyle(
                color: Color(0xFF1C1B1F),
                fontSize: 15,
                fontWeight: FontWeight.w500)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(tr('Lepas untuk kirim'),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF8A8286), fontSize: 13)),
        ),
      ]),
    );
