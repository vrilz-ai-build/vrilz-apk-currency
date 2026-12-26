import 'package:flutter/material.dart';
import 'chat.dart' show db;
import 'main.dart';

/// Nomor milik akun developer. Diisi dari server, jadi tidak bisa dipalsukan
/// lewat ganti nama, dan email developer tidak ikut tersimpan di aplikasi.
Set<String> nomorDev = {};

Future<void> muatDeveloper() async {
  try {
    final r = await db.rpc('nomor_developer') as List;
    nomorDev = {for (final n in r) n as String};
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
