import 'teks.dart';
import 'package:flutter/material.dart' hide Text;
import 'pratinjau.dart';

enum Risiko { aman, curiga, bahaya }

/// Situs yang dianggap tepercaya (termasuk subdomainnya). Boleh ditambah.
const _tepercaya = [
  'vrilzhub.xyz', 'google.com', 'youtube.com', 'youtu.be', 'whatsapp.com',
  'wa.me', 'instagram.com', 'facebook.com', 'tiktok.com', 'x.com',
  't.me', 'discord.com', 'discord.gg', 'roblox.com', 'github.com',
  'wikipedia.org', 'shopee.co.id', 'tokopedia.com', 'go.id', 'ac.id',
];

/// Siapa saja bisa membuat halaman di sini, jadi tidak otomatis tepercaya.
const _bebasIsi = ['sites.google.com', 'forms.google.com', 'docs.google.com'];

const _pemendek = [
  'bit.ly', 'tinyurl.com', 's.id', 'cutt.ly', 't.co', 'is.gd', 'rb.gy',
  'shorturl.at', 'linktr.ee',
];

final _judiScam = RegExp(
    r'slot|gacor|maxwin|togel|casino|kasino|judi|poker|sbobet|scatter|'
    r'zeus|jackpot|free-?robux|robux-?free|gratis-?diamond|klaim-?hadiah|'
    r'claim-?reward|giveaway',
    caseSensitive: false);

({Risiko risiko, String alasan}) periksaLink(String link) {
  final u = Uri.tryParse(
      link.toLowerCase().startsWith('www.') ? 'https://$link' : link);
  if (u == null || u.host.isEmpty) {
    return (risiko: Risiko.curiga, alasan: 'Alamat link tidak wajar');
  }
  final host = u.host.toLowerCase();
  bool cocok(String d) => host == d || host.endsWith('.$d');
  final tepercaya = _tepercaya.any(cocok) && !_bebasIsi.any(cocok);
  if (u.userInfo.isNotEmpty) {
    return (risiko: Risiko.bahaya, alasan: 'Alamat asli disamarkan (scam)');
  }
  if (tepercaya) return (risiko: Risiko.aman, alasan: 'Situs tepercaya');
  if (_judiScam.hasMatch('$host${u.path}')) {
    return (risiko: Risiko.bahaya, alasan: 'Terindikasi judi atau scam');
  }
  if (host.startsWith('xn--') || host.contains('.xn--')) {
    return (risiko: Risiko.bahaya, alasan: 'Huruf tiruan di alamat (scam)');
  }
  if (RegExp(r'^[0-9.]+$').hasMatch(host)) {
    return (risiko: Risiko.curiga, alasan: 'Memakai alamat IP langsung');
  }
  if (_pemendek.any(cocok)) {
    return (risiko: Risiko.curiga, alasan: 'Link dipendekkan, tujuan tersembunyi');
  }
  return (risiko: Risiko.curiga, alasan: 'Situs belum dikenal');
}

/// Label kecil di bawah link. Situs tepercaya tidak diberi label.
class BadgeLink extends StatelessWidget {
  const BadgeLink({super.key, required this.link});
  final String link;

  @override
  Widget build(BuildContext context) {
    final h = periksaLink(link);
    if (h.risiko == Risiko.aman) return const SizedBox.shrink();
    final bahaya = h.risiko == Risiko.bahaya;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: bahaya ? const Color(0xFFFFE0E0) : const Color(0xFFFFF1CC),
          borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(bahaya ? Icons.dangerous : Icons.warning_amber_rounded,
            size: 16,
            color: bahaya ? const Color(0xFFB00020) : const Color(0xFF8A5A00)),
        const SizedBox(width: 6),
        Flexible(
            child: Text(h.alasan,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: bahaya
                        ? const Color(0xFFB00020)
                        : const Color(0xFF8A5A00)))),
      ]),
    );
  }
}

/// Buka link; yang mencurigakan minta persetujuan dulu.
Future<void> bukaAman(BuildContext context, String link) async {
  final h = periksaLink(link);
  if (h.risiko != Risiko.aman) {
    final lanjut = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: Text(h.risiko == Risiko.bahaya
                  ? 'Link berbahaya'
                  : 'Link mencurigakan'),
              content: Text('${h.alasan}.\n\n$link\n\n'
                  'Kalau dibuka, pemilik situs bisa melihat alamat IP kamu.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Batal')),
                TextButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Tetap buka')),
              ],
            ));
    if (lanjut != true) return;
  }
  await bukaLink(link);
}
