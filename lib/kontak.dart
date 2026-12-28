import 'teks.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'package:flutter/material.dart' hide Text;
import 'package:shared_preferences/shared_preferences.dart';
import 'bahasa.dart';
import 'chat.dart';
import 'main.dart';
import 'privasi.dart';

// Kartu kontak dikirim sebagai pesan teks biasa: "👤 Kontak: nama • nomor".
final _polaKontak = RegExp(r'^👤 Kontak: (.+) • (\+?[\d ]+)$');

typedef Kontak = ({String nama, String nomor});

Kontak? bacaKontak(String isi) {
  final m = _polaKontak.firstMatch(isi);
  return m == null ? null : (nama: m[1]!, nomor: m[2]!);
}

/// Pilih satu kontak yang sudah disimpan. Mengembalikan isi pesannya.
Future<String?> pilihKontak(BuildContext context) async {
  final data = db.from('kontak').select().order('nama', ascending: true);
  return showModalBottomSheet<String>(
      context: context,
      builder: (c) => SizedBox(
          height: 360,
          child: FutureBuilder(
              future: data,
              builder: (_, snap) {
                if (snap.hasError) {
                  return Center(child: Text(pesanRamah(snap.error!)));
                }
                final isi = snap.data;
                if (isi == null) {
                  return const Center(child: CupertinoActivityIndicator());
                }
                if (isi.isEmpty) {
                  return Center(child: Text(tr('Belum ada kontak tersimpan')));
                }
                return ListView(children: [
                  for (final r in isi)
                    ListTile(
                      leading: const Icon(CupertinoIcons.person_crop_circle,
                          size: 36, color: red),
                      title: TeksAsli(r['nama'] as String),
                      subtitle: TeksAsli(r['number'] as String),
                      onTap: () => Navigator.pop(
                          c, '👤 Kontak: ${r['nama']} • ${r['number']}'),
                    ),
                ]);
              })));
}

/// Buka chat pribadi dengan nomor tertentu.
Future<void> chatKontak(BuildContext context, Kontak kontak) async {
  try {
    final milik = await nomorSaya();
    final pilihan =
        (await SharedPreferences.getInstance()).getString('nomor_aktif');
    final saya = milik.contains(pilihan) ? pilihan : milik.firstOrNull;
    if (saya == null) throw 'Kamu belum punya nomor';
    if (milik.contains(kontak.nomor)) throw 'Ini nomor kamu sendiri';
    // Pakai nama simpanan sendiri kalau nomor ini sudah ada di kontak.
    final simpanan = await db
        .from('kontak')
        .select('nama')
        .eq('number', kontak.nomor)
        .limit(1);
    final foto = await fotoNomorTerlihat();
    final punya = foto
        .where((r) => r['number'] == kontak.nomor && r['foto'] != null)
        .firstOrNull;
    if (!context.mounted) return;
    await Navigator.push(
        context,
        CupertinoPageRoute(
            builder: (_) => Room(
                saya: saya,
                dia: kontak.nomor,
                nama: simpanan.isEmpty
                    ? kontak.nama
                    : simpanan.first['nama'] as String,
                foto: punya?['foto'] as String?)));
  } catch (e) {
    if (context.mounted) pesanError(context, e);
  }
}

/// Kartu kontak di dalam gelembung. Diketuk untuk chat orangnya.
class KartuKontak extends StatelessWidget {
  const KartuKontak({super.key, required this.kontak});
  final Kontak kontak;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => chatKontak(context, kontak),
        child: Container(
          width: 220,
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: const Color(0xFFF3E6E8),
              borderRadius: BorderRadius.circular(16)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const Icon(CupertinoIcons.person_crop_circle,
                  size: 36, color: red),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    TeksAsli(kontak.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: ink, fontWeight: FontWeight.w700)),
                    Text(kontak.nomor,
                        style: const TextStyle(
                            color: Colors.black54, fontSize: 12)),
                  ])),
            ]),
            const Divider(height: 18, color: Colors.black12),
            Text(tr('Kirim pesan'),
                style:
                    const TextStyle(color: red, fontWeight: FontWeight.w700)),
          ]),
        ),
      );
}
