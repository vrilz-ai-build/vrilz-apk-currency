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
  const muda = Color(0xFFFFF1F3);
  const garis = Color(0xFFF6D3D9);

  Widget baris(IconData ikon, String judul, String isi) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: garis),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x14C8102E),
                  blurRadius: 16,
                  offset: Offset(0, 6))
            ]),
        child: Row(children: [
          Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                  gradient: redGradient,
                  borderRadius: BorderRadius.circular(14)),
              child: Icon(ikon, color: Colors.white, size: 22)),
          const SizedBox(width: 14),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(judul,
                    style: const TextStyle(
                        color: ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(isi,
                    style: const TextStyle(
                        color: Colors.black54, fontSize: 13, height: 1.4)),
              ])),
        ]),
      );

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(36))),
    builder: (c) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // Foto dengan cincin merah dan lencana centang di pojoknya.
        Stack(clipBehavior: Clip.none, children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: redGradient,
                boxShadow: [
                  BoxShadow(
                      color: Color(0x40C8102E),
                      blurRadius: 28,
                      offset: Offset(0, 10))
                ]),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                  shape: BoxShape.circle, color: Colors.white),
              child: SizedBox.square(
                  dimension: 108, child: FittedBox(child: foto)),
            ),
          ),
          const Positioned(
              right: 2,
              bottom: 2,
              child: CircleAvatar(
                  radius: 17,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.verified, color: Colors.blue, size: 30))),
        ]),
        const SizedBox(height: 14),
        TeksAsli(nama,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 26, fontWeight: FontWeight.w900, color: ink)),
        const SizedBox(height: 4),
        const Text('Developer VrilzzSert',
            style: TextStyle(
                color: redDark, fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
              gradient: redGradient, borderRadius: BorderRadius.circular(24)),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.workspace_premium_rounded,
                color: Colors.white, size: 18),
            SizedBox(width: 6),
            Flexible(
                child: Text('Pengembang Pertama',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800))),
          ]),
        ),
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
              color: muda, borderRadius: BorderRadius.circular(20)),
          child: const Text(
              'Orang pertama di balik VrilzzSert. Aplikasi ini dibangun '
              'supaya ngobrol, berbagi momen, dan bertanya terasa lebih '
              'seru dalam satu tempat. Punya ide atau nemu bug? Kirim '
              'pesan saja.',
              textAlign: TextAlign.center,
              style: TextStyle(color: ink, height: 1.6)),
        ),
        const SizedBox(height: 16),
        baris(Icons.verified_user_rounded, 'Akun resmi',
            'Akun resmi developer yang terverifikasi'),
        baris(Icons.code_rounded, 'Pembuat aplikasi',
            'Merancang dan mengembangkan VrilzzSert.'),
        baris(Icons.forum_rounded, 'Terbuka untuk masukan',
            'Kirim ide atau laporan bug lewat chat.'),
        const SizedBox(height: 8),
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
