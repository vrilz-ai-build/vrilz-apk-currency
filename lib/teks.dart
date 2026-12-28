import 'package:flutter/widgets.dart' as w;
import 'bahasa.dart' show tr;

/// Isi buatan pengguna (pesan, nama): tampil apa adanya.
typedef TeksAsli = w.Text;

/// Pengganti Text bawaan: teks aplikasi otomatis ikut bahasa di Pengaturan.
class Text extends w.StatelessWidget {
  const Text(this.data,
      {super.key, this.style, this.textAlign, this.maxLines, this.overflow, this.softWrap});
  final String data;
  final w.TextStyle? style;
  final w.TextAlign? textAlign;
  final int? maxLines;
  final w.TextOverflow? overflow;
  final bool? softWrap;

  @override
  w.Widget build(w.BuildContext context) => w.Text(tr(data),
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
      softWrap: softWrap);
}
