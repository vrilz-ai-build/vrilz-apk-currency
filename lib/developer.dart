import 'teks.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:shared_preferences/shared_preferences.dart';
import 'chat.dart' show db;
import 'main.dart';

/// Nomor milik akun developer. Diisi dari server, jadi tidak bisa dipalsukan
/// lewat ganti nama, dan email developer tidak ikut tersimpan di aplikasi.
Set<String> nomorDev = {};

Future<void> muatDeveloperTersimpan() async {
  final p = await SharedPreferences.getInstance();
  nomorDev = {...?p.getStringList('nomor_dev')};
}

Future<void> muatDeveloper() async {
  try {
    final r = await db.rpc('nomor_developer') as List;
    if (r.isEmpty) return;
    nomorDev = {for (final n in r) n as String};
    final p = await SharedPreferences.getInstance();
    await p.setStringList('nomor_dev', nomorDev.toList());
  } catch (e) {
    debugPrint('nomor_developer gagal: $e');
  }
}

const centangDev = Icon(Icons.verified, color: Colors.blue, size: 18);

/// Kartu profil developer, muncul saat nama atau centang diketuk.
void profilDeveloper(BuildContext context,
    {required String nama, required Widget foto}) {
  const emas = Color(0xFFFFD77A);

  Widget petak(IconData ikon, String judul) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white12)),
          child: Column(children: [
            Icon(ikon, color: emas, size: 24),
            const SizedBox(height: 8),
            Text(judul,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
          ]),
        ),
      );

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    backgroundColor: const Color(0xFF14090C),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(36))),
    builder: (c) => SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // Sampul merah, foto menumpang di tepi bawahnya.
        SizedBox(
          height: 204,
          child: Stack(alignment: Alignment.topCenter, children: [
            Container(
              height: 144,
              width: double.infinity,
              decoration: const BoxDecoration(
                  gradient: LinearGradient(
                      colors: [red, redDark, Color(0xFF2A0309)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight)),
              child: Stack(children: [
                Positioned(
                    right: -24,
                    top: -18,
                    child: Icon(Icons.code_rounded,
                        size: 150,
                        color: Colors.white.withValues(alpha: 0.10))),
                const Positioned(
                    left: 24,
                    top: 36,
                    child: Text('VrilzzSert',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2))),
              ]),
            ),
            Positioned(
              top: 10,
              child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                      color: Colors.white38,
                      borderRadius: BorderRadius.circular(3))),
            ),
            Positioned(
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                        colors: [emas, red],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight),
                    boxShadow: [
                      BoxShadow(color: Color(0x80C8102E), blurRadius: 28)
                    ]),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                      shape: BoxShape.circle, color: Color(0xFF14090C)),
                  child: SizedBox.square(
                      dimension: 106, child: FittedBox(child: foto)),
                ),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(
                  child: TeksAsli(nama,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: Colors.white))),
              const SizedBox(width: 6),
              const Icon(Icons.verified, color: Colors.blue, size: 24),
            ]),
            const SizedBox(height: 6),
            const Text('Developer VrilzzSert',
                style: TextStyle(color: Colors.white60, fontSize: 14)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: emas.withValues(alpha: 0.6)),
                  color: emas.withValues(alpha: 0.12)),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.workspace_premium_rounded, color: emas, size: 18),
                SizedBox(width: 6),
                Flexible(
                    child: Text('Pengembang Pertama',
                        style: TextStyle(
                            color: emas,
                            fontSize: 13,
                            fontWeight: FontWeight.w800))),
              ]),
            ),
            const SizedBox(height: 20),
            const Text(
                'Orang pertama di balik VrilzzSert. Aplikasi ini dibangun '
                'supaya ngobrol, berbagi momen, dan bertanya terasa lebih '
                'seru dalam satu tempat. Punya ide atau nemu bug? Kirim '
                'pesan saja.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, height: 1.6)),
            const SizedBox(height: 20),
            Row(children: [
              petak(Icons.chat_bubble_rounded, 'Ngobrol'),
              const SizedBox(width: 10),
              petak(Icons.auto_awesome_rounded, 'Momen'),
              const SizedBox(width: 10),
              petak(Icons.psychology_rounded, 'Tanya AI'),
            ]),
            const SizedBox(height: 16),
            const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.verified_user_rounded, color: Colors.blue, size: 18),
              SizedBox(width: 8),
              Flexible(
                  child: Text('Akun resmi developer yang terverifikasi',
                      style: TextStyle(color: Colors.white54, fontSize: 12))),
            ]),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: red, foregroundColor: Colors.white),
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Tutup')),
            ),
          ]),
        ),
      ]),
    ),
  );
}

/// Kartu profil VrilzzHub Meta. [mulai] dijalankan setelah kartu ditutup.
void profilAsisten(BuildContext context, {VoidCallback? mulai}) {
  Widget baris(IconData ikon, String judul, String isi) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
              radius: 19,
              backgroundColor: const Color(0xFFF9DDE1),
              child: Icon(ikon, color: redDark, size: 20)),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(judul,
                    style: const TextStyle(
                        color: ink, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                TeksAsli(isi,
                    style: const TextStyle(
                        color: Colors.black54, fontSize: 13, height: 1.4)),
              ])),
        ]),
      );

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircleAvatar(
              radius: 44,
              backgroundColor: red,
              child: Icon(Icons.auto_awesome, color: Colors.white, size: 40)),
          const SizedBox(height: 12),
          const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Flexible(
                child: Text('VrilzzHub Meta',
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: ink))),
            SizedBox(width: 6),
            centangDev,
          ]),
          const SizedBox(height: 4),
          const Text('Asisten AI resmi VrilzzSert',
              style: TextStyle(color: redDark, fontWeight: FontWeight.w700)),
          const SizedBox(height: 18),
          const Text(
              'Lagi buntu, bingung mulai dari mana, atau cuma ada satu hal '
              'kecil yang mengganjal? Taruh saja di sini. Tidak perlu '
              'kalimat yang rapi, dan tidak ada pertanyaan yang terlalu '
              'sepele. Kita urai pelan-pelan, satu per satu.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black87, height: 1.6)),
          const SizedBox(height: 20),
          baris(Icons.favorite_border, 'Santai saja',
              'Boleh tanya ulang sampai benar-benar paham.'),
          baris(Icons.lightbulb_outline, 'Teman cari jalan',
              'Bantu cari ide, merapikan tulisan, dan menjawab soal.'),
          baris(Icons.info_outline, 'Jujur ya',
              'Aku bot AI dan bisa keliru. Cek lagi untuk hal yang penting.'),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: red),
                onPressed: () {
                  Navigator.pop(c);
                  mulai?.call();
                },
                child: const Text('Mulai ngobrol')),
          ),
        ]),
      ),
    ),
  );
}
