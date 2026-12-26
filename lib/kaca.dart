import 'dart:ui';
import 'package:flutter/material.dart';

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
