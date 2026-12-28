import 'teks.dart';
import 'package:flutter/material.dart' hide Text;
import 'bahasa.dart';

const _hari = [
  'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu' //
];
const _bulan = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', //
  'Agustus', 'September', 'Oktober', 'November', 'Desember'
];

/// Waktu kirim sebuah pesan dalam jam HP, null kalau tidak tercatat.
DateTime? waktuPesan(Map<String, dynamic> p) =>
    DateTime.tryParse('${p['dibuat'] ?? p['created_at'] ?? p['waktu']}')
        ?.toLocal();

/// Contoh: 19.10
String formatJam(DateTime w) =>
    '${w.hour.toString().padLeft(2, '0')}.${w.minute.toString().padLeft(2, '0')}';

/// Hari ini, Kemarin, nama hari (masih dalam 7 hari), lalu tanggal lengkap.
String labelHari(DateTime w, [DateTime? sekarang]) {
  final n = sekarang ?? DateTime.now();
  // Dihitung per tanggal kalender, bukan per 24 jam.
  final selisih = DateTime.utc(n.year, n.month, n.day)
      .difference(DateTime.utc(w.year, w.month, w.day))
      .inDays;
  if (selisih == 0) return tr('Hari ini');
  if (selisih == 1) return tr('Kemarin');
  if (selisih > 1 && selisih < 7) return tr(_hari[w.weekday - 1]);
  return '${w.day} ${tr(_bulan[w.month - 1])} ${w.year}';
}

/// Menaruh label tanggal di atas pesan pertama tiap hari.
/// [isi] urut dari yang terbaru, sama seperti ListView yang reverse.
Widget denganTanggal(
    List<Map<String, dynamic>> isi, int i, Widget pesan) {
  final w = waktuPesan(isi[i]);
  final lama = i + 1 < isi.length ? waktuPesan(isi[i + 1]) : null;
  final baru = w != null &&
      (lama == null || !DateUtils.isSameDay(w, lama));
  return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (baru)
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(color: Color(0x1A000000), blurRadius: 2)
                  ]),
              child: Text(labelHari(w),
                  style: const TextStyle(
                      color: Colors.black54,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ),
          ),
        pesan,
      ]);
}
