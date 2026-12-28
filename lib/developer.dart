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
        {required String nama, required Widget foto}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [red, redDark])),
              child: foto,
            ),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(
                  child: Text(nama,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: ink))),
              const SizedBox(width: 6),
              centangDev,
            ]),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                  color: const Color(0xFFF9DDE1),
                  borderRadius: BorderRadius.circular(20)),
              child: const Text('Developer VrilzzSert • Pengembang Pertama',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: redDark,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 16),
            const Text(
                'Orang pertama di balik VrilzzSert. Aplikasi ini dibangun '
                'supaya ngobrol, berbagi momen, dan bertanya terasa lebih '
                'seru dalam satu tempat. Punya ide atau nemu bug? Kirim '
                'pesan saja.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black87, height: 1.5)),
            const SizedBox(height: 16),
            const Row(children: [
              Icon(Icons.verified_user_outlined, color: red, size: 20),
              SizedBox(width: 10),
              Expanded(
                  child: Text('Akun resmi developer yang terverifikasi',
                      style: TextStyle(color: Colors.black54, fontSize: 13))),
            ]),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: red),
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Tutup')),
            ),
          ]),
        ),
      ),
    );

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
