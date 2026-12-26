import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

class NavKaca extends StatelessWidget {
  const NavKaca(
      {super.key,
      required this.tab,
      required this.items,
      required this.onTap});
  final int tab;
  final List<(IconData, String)> items;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(36),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                height: 70,
                padding: const EdgeInsets.all(6),
                decoration: hiasanKaca(36),
                child: Stack(children: [
                  AnimatedAlign(
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOutBack,
                    alignment: AlignmentDirectional(
                        -1 + 2 * tab / (items.length - 1), 0),
                    child: FractionallySizedBox(
                      widthFactor: 1 / items.length,
                      heightFactor: 1,
                      child: Container(decoration: hiasanKaca(30)),
                    ),
                  ),
                  Row(children: [
                    for (final (i, e) in items.indexed)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onTap(i),
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(e.$1,
                                    color: i == tab
                                        ? const Color(0xFFC8102E)
                                        : const Color(0xFF1C1B1F)),
                                Text(e.$2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: i == tab
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                        color: i == tab
                                            ? const Color(0xFFC8102E)
                                            : const Color(0xFF1C1B1F))),
                              ]),
                        ),
                      ),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      );
}

const _merah = Color(0xFFC8102E);

/// Kaca cair: latar di belakangnya diburamkan, dengan kilau di tepinya.
Widget kacaCair({required Widget child, double r = 30}) => DecoratedBox(
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r),
          boxShadow: const [
            BoxShadow(
                color: Color(0x1F000000), blurRadius: 18, offset: Offset(0, 6))
          ]),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withAlpha(190),
                      Colors.white.withAlpha(80),
                      Colors.white.withAlpha(150),
                    ]),
                borderRadius: BorderRadius.circular(r),
                border: Border.all(color: Colors.white.withAlpha(230))),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );

/// Header chat melayang: tombol kembali, kapsul foto + nama, dan aksi.
PreferredSizeWidget headerKaca(BuildContext context,
        {required Widget foto,
        required String nama,
        VoidCallback? onTap,
        List<Widget> aksi = const []}) =>
    PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        // Header buram yang memudar: banyak lapis blur tipis bertingkat, jadi
        // tidak ada satu tepi tegas. Makin ke atas makin buram.
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: -18,
            child: IgnorePointer(
              child: Stack(fit: StackFit.expand, children: [
                for (var i = 0; i < 10; i++)
                  Align(
                    alignment: Alignment.topCenter,
                    child: FractionallySizedBox(
                      widthFactor: 1,
                      heightFactor: 1 - i * 0.07,
                      child: ClipRect(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                              sigmaX: 0.5 + i * 0.35,
                              sigmaY: 0.5 + i * 0.35,
                              tileMode: TileMode.clamp),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withAlpha(190),
                        Colors.white.withAlpha(120),
                        Colors.white.withAlpha(0),
                      ],
                      stops: const [0, 0.6, 1],
                    ),
                  ),
                ),
              ]),
            ),
          ),
          SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            child: Row(children: [
              kacaCair(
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
                    child: InkWell(
                      onTap: onTap,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          foto,
                          const SizedBox(width: 10),
                          Flexible(
                              child: Text(nama,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700))),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
              if (aksi.isNotEmpty) ...[
                const SizedBox(width: 8),
                kacaCair(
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

/// Kolom kirim pesan bergaya liquid glass.
Widget inputKaca(
        {required TextEditingController teks,
        required FocusNode fokus,
        required String petunjuk,
        required Widget kamera,
        required VoidCallback kirim}) =>
    Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: kacaCair(
            child: CupertinoTextField(
                controller: teks,
                focusNode: fokus,
                placeholder: petunjuk,
                decoration: null,
                minLines: 1,
                maxLines: 5,
                suffix: kamera,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
          ),
        ),
        const SizedBox(width: 8),
        kacaCair(
            child: SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                    onPressed: kirim,
                    icon: const Icon(CupertinoIcons.arrow_up,
                        color: _merah)))),
      ]),
    );
