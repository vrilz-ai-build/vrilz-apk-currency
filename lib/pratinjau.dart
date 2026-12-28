import 'dart:convert';
import 'teks.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'link_aman.dart';

final _polaLink =
    RegExp(r'(https?://|www\.)[^\s<>"]+', caseSensitive: false);

/// Link pertama di dalam teks pesan, atau null kalau tidak ada.
String? cariLink(String teks) {
  final m = _polaLink.firstMatch(teks);
  if (m == null) return null;
  // Tanda baca di ujung kalimat bukan bagian dari link.
  return m[0]!.replaceFirst(RegExp(r'[.,;:!?)\]]+$'), '');
}

Uri? _keUri(String link) {
  final u = Uri.tryParse(
      link.toLowerCase().startsWith('www.') ? 'https://$link' : link);
  // Alamat IP dan nama lokal tidak diambil.
  if (u == null || !u.host.contains('.')) return null;
  if (RegExp(r'^[0-9.]+$').hasMatch(u.host)) return null;
  return u;
}

Future<void> bukaLink(String link) async {
  final u = _keUri(link);
  if (u == null) return;
  try {
    await launchUrl(u, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('Gagal membuka link: $e');
  }
}

typedef _Info = ({
  String judul,
  String deskripsi,
  String? gambar,
  String situs
});

// Disimpan supaya tidak diambil ulang setiap daftar chat di-scroll.
final _simpanan = <String, Future<_Info?>>{};

Future<_Info?> _ambil(String link) =>
    _simpanan.putIfAbsent(link, () => _unduh(link));

String _bersih(String s) => s
    .replaceAllMapped(RegExp(r'&#(x?)([0-9a-fA-F]+);'), (m) {
      final n = int.tryParse(m[2]!, radix: m[1]!.isEmpty ? 10 : 16);
      return n == null || n > 0x10FFFF ? m[0]! : String.fromCharCode(n);
    })
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .trim();

Future<_Info?> _unduh(String link) async {
  final u = _keUri(link);
  if (u == null) return null;
  final klien = http.Client();
  try {
    final permintaan = http.Request('GET', u)
      ..headers['User-Agent'] =
          'Mozilla/5.0 (compatible; VrilzzSertPreview/1.0)'
      ..headers['Accept'] = 'text/html,image/*';
    final r =
        await klien.send(permintaan).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return null;
    final situs = u.host.replaceFirst('www.', '');
    final jenis = r.headers['content-type'] ?? '';
    // Link langsung ke gambar.
    if (jenis.startsWith('image/')) {
      return (judul: '', deskripsi: '', gambar: u.toString(), situs: situs);
    }
    if (!jenis.contains('html')) return null;

    // Cukup baca bagian <head>, maksimal sekitar 1,5 MB.
    final data = <int>[];
    var ekor = '';
    await for (final potong
        in r.stream.timeout(const Duration(seconds: 10))) {
      data.addAll(potong);
      final cek = ekor + latin1.decode(potong);
      if (cek.contains('</head>') || data.length > 1500000) break;
      ekor = cek.length > 7 ? cek.substring(cek.length - 7) : cek;
    }
    final html = utf8.decode(data, allowMalformed: true);

    final meta = <String, String>{};
    final polaAtribut = RegExp(r'''([a-zA-Z:-]+)\s*=\s*("([^"]*)"|'([^']*)')''');
    for (final tag
        in RegExp(r'''<meta\s(?:[^>"']|"[^"]*"|'[^']*')*>''',
                caseSensitive: false)
            .allMatches(html)) {
      final a = {
        for (final m in polaAtribut.allMatches(tag[0]!))
          m[1]!.toLowerCase(): m[3] ?? m[4] ?? ''
      };
      final kunci = (a['property'] ?? a['name'])?.toLowerCase();
      final isi = a['content'];
      if (kunci != null && isi != null && isi.isNotEmpty) {
        meta.putIfAbsent(kunci, () => _bersih(isi));
      }
    }

    final judul = meta['og:title'] ??
        meta['twitter:title'] ??
        _bersih(RegExp(r'<title[^>]*>([^<]*)</title>', caseSensitive: false)
                .firstMatch(html)?[1] ??
            '');
    final deskripsi = meta['og:description'] ??
        meta['twitter:description'] ??
        meta['description'] ??
        '';
    var gambar = meta['og:image'] ?? meta['twitter:image'];
    if (gambar != null) {
      final g = Uri.tryParse(gambar);
      gambar = g == null
          ? null
          : u.resolveUri(g).toString().replaceFirst('http://', 'https://');
    }
    if (judul.isEmpty && gambar == null) return null;
    return (judul: judul, deskripsi: deskripsi, gambar: gambar, situs: situs);
  } catch (e) {
    debugPrint('Gagal memuat pratinjau: $e');
    _simpanan.remove(link); // boleh dicoba lagi nanti
    return null;
  } finally {
    klien.close();
  }
}

/// Kartu gambar, judul, dan deskripsi di bawah pesan yang berisi link.
class PratinjauLink extends StatefulWidget {
  const PratinjauLink(
      {super.key, required this.link, required this.otomatis});
  final String link;

  /// Link kiriman orang lain tidak dibuka otomatis, supaya pengirimnya
  /// tidak bisa melacak alamat IP penerima.
  final bool otomatis;
  @override
  State<PratinjauLink> createState() => _PratinjauLinkState();
}

class _PratinjauLinkState extends State<PratinjauLink> {
  late Future<_Info?>? data = widget.otomatis ? _ambil(widget.link) : null;

  @override
  void didUpdateWidget(PratinjauLink lama) {
    super.didUpdateWidget(lama);
    if (lama.link != widget.link) {
      data = widget.otomatis ? _ambil(widget.link) : null;
    }
  }

  @override
  Widget build(BuildContext context) => data == null
      ? TextButton(
          onPressed: () => setState(() => data = _ambil(widget.link)),
          child: const Text('Tampilkan pratinjau'))
      : FutureBuilder<_Info?>(
        future: data,
        builder: (_, snap) {
          final info = snap.data;
          if (info == null) return const SizedBox.shrink();
          return GestureDetector(
            onTap: () => bukaAman(context, widget.link),
            child: Container(
              width: 240,
              margin: const EdgeInsets.symmetric(vertical: 4),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                  color: const Color(0xFFF3E6E8),
                  borderRadius: BorderRadius.circular(14)),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (info.gambar != null)
                      Image.network(info.gambar!,
                          width: 240,
                          height: 130,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const SizedBox.shrink()),
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (info.judul.isNotEmpty)
                              TeksAsli(info.judul,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Color(0xFF1C1B1F),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700)),
                            if (info.deskripsi.isNotEmpty)
                              TeksAsli(info.deskripsi,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.black54, fontSize: 12)),
                            const SizedBox(height: 4),
                            TeksAsli(info.situs,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.black45, fontSize: 11)),
                          ]),
                    ),
                  ]),
            ),
          );
        },
      );
}
