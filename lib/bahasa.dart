import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'semua_teks.dart';

const _lain =
    '日本語,한국어,Basa Jawa,Basa Sunda,हिन्दी,ไทย,Tiếng Việt,Filipino,Français,Deutsch,Português,Русский,Türkçe,Italiano,Nederlands,Polski,Українська,Română,Ελληνικά,Čeština,Magyar,Svenska,Norsk,Dansk,Suomi,Български,Српски,Hrvatski,Slovenčina,Slovenščina,Lietuvių,Latviešu,Eesti,Shqip,Македонски,Bosanski,Íslenska,Gaeilge,Cymraeg,Català,Euskara,Galego,Malti,Беларуская,עברית,فارسی,اردو,پښتو,سنڌي,کوردی,ئۇيغۇرچە,বাংলা,ਪੰਜਾਬੀ,ગુજરાતી,मराठी,தமிழ்,తెలుగు,ಕನ್ನಡ,മലയാളം,ଓଡ଼ିଆ,অসমীয়া,नेपाली,සිංහල,မြန်မာ,ខ្មែរ,ລາວ,Монгол,Қазақ,Oʻzbek,Кыргыз,Тоҷикӣ,Türkmen,Azərbaycan,ქართული,Հայերեն,አማርኛ,ትግርኛ,Soomaali,Kiswahili,Hausa,Yorùbá,Igbo,isiZulu,isiXhosa,Afrikaans,Malagasy,Kinyarwanda,Māori,Samoa,Hawaiʻi,Haitian Creole,Esperanto,Latina,Basa Bali,Bahasa Minang,Bahasa Banjar,Basa Bugis,Basa Aceh,Madhura';

const kananKeKiri = {'ar', 'עברית', 'فارسی', 'اردو', 'پښتو', 'سنڌي', 'کوردی', 'ئۇيغۇرچە'};

Map<String, String> _ai = {};

final daftarBahasa = <String, String>{
  'id': 'Indonesia',
  'en': 'English',
  'ms': 'Melayu',
  'ar': 'العربية',
  'es': 'Español',
  'zh': '中文',
  for (final n in _lain.split(',')) n: n,
};
final bahasa = ValueNotifier('id');

const _tetap = ['en', 'ms', 'ar', 'es', 'zh'];
final _isian = RegExp(r'\{\d+\}');
List<(RegExp, String)>? _pola;

Future<void> muatBahasa() async {
  final p = await SharedPreferences.getInstance();
  final kode = p.getString('bahasa') ?? 'id';
  bahasa.value = daftarBahasa.containsKey(kode) ? kode : 'id';
  _ai = Map<String, String>.from(jsonDecode(p.getString('kata_$kode') ?? '{}'));
}

/// Teks tetap: tabel bawaan dulu, lalu hasil terjemahan AI yang tersimpan.
String? _cari(String s) {
  final i = _tetap.indexOf(bahasa.value);
  return (i >= 0 ? (_kata[s]?[i]) : null) ?? _ai[s];
}

String tr(String s) {
  if (bahasa.value == 'id') return s;
  final ada = _cari(s);
  if (ada != null) return ada;
  // Teks yang ada bagian berubah-ubahnya, misalnya "Halo, {0}".
  _pola ??= [
    for (final k in semuaTeks)
      if (k.contains(_isian) && k.replaceAll(_isian, '').trim().length >= 3)
        (
          RegExp('^${k.split(_isian).map(RegExp.escape).join('(.*?)')}\$',
              dotAll: true),
          k
        )
  ];
  for (final (pola, kunci) in _pola!) {
    final cocok = pola.firstMatch(s);
    final hasil = cocok == null ? null : _cari(kunci);
    if (hasil == null) continue;
    var n = 0;
    final isi = <String, String>{
      for (final m in _isian.allMatches(kunci))
        m[0]!: cocok!.group(++n)!
    };
    return hasil.replaceAllMapped(
        _isian, (m) => _cari(isi[m[0]] ?? '') ?? isi[m[0]] ?? m[0]!);
  }
  return s;
}

/// Menerjemahkan semua teks yang belum ada, dicicil supaya tidak terlalu besar.
/// Tiap cicilan langsung disimpan, jadi kalau putus tinggal dilanjutkan.
Future<void> lengkapiBahasa(String kode) async {
  if (kode == 'id') return;
  final p = await SharedPreferences.getInstance();
  final simpan =
      Map<String, String>.from(jsonDecode(p.getString('kata_$kode') ?? '{}'));
  final i = _tetap.indexOf(kode);
  final kurang = {...semuaTeks, ..._kata.keys}
      .where((k) => !simpan.containsKey(k) && !(i >= 0 && _kata.containsKey(k)))
      .toList();
  for (var a = 0; a < kurang.length; a += 40) {
    final asal = kurang.sublist(a, a + 40 > kurang.length ? kurang.length : a + 40);
    // Kalau kena batas pemakaian AI, tunggu sebentar lalu coba lagi.
    late List hasil;
    for (var coba = 1;; coba++) {
      try {
        final res = await Supabase.instance.client.functions.invoke('obrolan',
            body: {'action': 'ui', 'lang': daftarBahasa[kode], 'text': jsonEncode(asal)});
        final teks = res.data['hasil'] as String;
        hasil = jsonDecode(
            teks.substring(teks.indexOf('['), teks.lastIndexOf(']') + 1)) as List;
        if (hasil.length != asal.length) throw 'tidak lengkap';
        break;
      } catch (e) {
        if (coba == 4) rethrow;
        await Future.delayed(Duration(seconds: 15 * coba));
      }
    }
    for (var j = 0; j < asal.length; j++) {
      final h = '${hasil[j]}';
      // {0} dan kawan-kawan tidak boleh hilang.
      final utuh = _isian.allMatches(asal[j]).every((m) => h.contains(m[0]!));
      simpan[asal[j]] = utuh ? h : asal[j];
    }
    await p.setString('kata_$kode', jsonEncode(simpan));
    if (bahasa.value == kode) _ai = Map.of(simpan);
  }
}

Future<void> _ganti(BuildContext context, String kode) async {
  final p = await SharedPreferences.getInstance();
  if (!context.mounted) return;
  final nav = Navigator.of(context, rootNavigator: true);
  showCupertinoDialog(
      context: context,
      builder: (_) =>
          const CupertinoAlertDialog(content: CupertinoActivityIndicator()));
  try {
    await lengkapiBahasa(kode);
    nav.pop();
  } catch (e) {
    debugPrint('Terjemahan gagal: $e');
    nav.pop();
    if (!context.mounted) return;
    showCupertinoDialog(
        context: context,
        barrierDismissible: true,
        builder: (_) => CupertinoAlertDialog(
            content: const Text(
                'Gagal menerjemahkan, coba lagi sebentar lagi.')));
    return;
  }
  _ai = Map<String, String>.from(jsonDecode(p.getString('kata_$kode') ?? '{}'));
  await p.setString('bahasa', kode);
  bahasa.value = kode;
}

void pilihBahasa(BuildContext context) => showCupertinoModalPopup(
    context: context,
    builder: (c) => CupertinoActionSheet(actions: [
          for (final e in daftarBahasa.entries)
            CupertinoActionSheetAction(
                onPressed: () {
                  Navigator.pop(c);
                  _ganti(context, e.key);
                },
                child: Text(e.value)),
        ]));

const _kata = <String, List<String>>{
  'Hari ini': ['Today', 'Hari ini', 'اليوم', 'Hoy', '今天'],
  'Kemarin': ['Yesterday', 'Semalam', 'أمس', 'Ayer', '昨天'],
  'Senin': ['Monday', 'Isnin', 'الاثنين', 'Lunes', '星期一'],
  'Selasa': ['Tuesday', 'Selasa', 'الثلاثاء', 'Martes', '星期二'],
  'Rabu': ['Wednesday', 'Rabu', 'الأربعاء', 'Miércoles', '星期三'],
  'Kamis': ['Thursday', 'Khamis', 'الخميس', 'Jueves', '星期四'],
  'Jumat': ['Friday', 'Jumaat', 'الجمعة', 'Viernes', '星期五'],
  'Sabtu': ['Saturday', 'Sabtu', 'السبت', 'Sábado', '星期六'],
  'Minggu': ['Sunday', 'Ahad', 'الأحد', 'Domingo', '星期日'],
  'Januari': ['January', 'Januari', 'يناير', 'enero', '1月'],
  'Februari': ['February', 'Februari', 'فبراير', 'febrero', '2月'],
  'Maret': ['March', 'Mac', 'مارس', 'marzo', '3月'],
  'April': ['April', 'April', 'أبريل', 'abril', '4月'],
  'Mei': ['May', 'Mei', 'مايو', 'mayo', '5月'],
  'Juni': ['June', 'Jun', 'يونيو', 'junio', '6月'],
  'Juli': ['July', 'Julai', 'يوليو', 'julio', '7月'],
  'Agustus': ['August', 'Ogos', 'أغسطس', 'agosto', '8月'],
  'September': ['September', 'September', 'سبتمبر', 'septiembre', '9月'],
  'Oktober': ['October', 'Oktober', 'أكتوبر', 'octubre', '10月'],
  'November': ['November', 'November', 'نوفمبر', 'noviembre', '11月'],
  'Desember': ['December', 'Disember', 'ديسمبر', 'diciembre', '12月'],
  'Beranda': ['Home', 'Utama', 'الرئيسية', 'Inicio', '首页'],
  'Status': ['Status', 'Status', 'الحالة', 'Estados', '动态'],
  'Pengaturan': ['Settings', 'Tetapan', 'الإعدادات', 'Ajustes', '设置'],
  'Bahasa': ['Language', 'Bahasa', 'اللغة', 'Idioma', '语言'],
  'AKUN': ['ACCOUNT', 'AKAUN', 'الحساب', 'CUENTA', '账户'],
  'PRIVASI & KEAMANAN': ['PRIVACY & SECURITY', 'PRIVASI & KESELAMATAN', 'الخصوصية والأمان', 'PRIVACIDAD Y SEGURIDAD', '隐私与安全'],
  'Tampilkan centang biru': ['Show blue ticks', 'Papar tanda biru', 'إظهار العلامات الزرقاء', 'Mostrar ticks azules', '显示蓝色对勾'],
  'Kalau dimatikan, orang yang kamu ajak chat cuma lihat centang abu-abu (terkirim), tidak tahu kamu sudah baca.': ['If off, people only see grey ticks and won\'t know you read their messages.', 'Jika dimatikan, orang lain hanya nampak tanda kelabu.', 'عند الإيقاف لن يعرف الآخرون أنك قرأت رسائلهم.', 'Si se desactiva, no sabrán que leíste sus mensajes.', '关闭后，对方不会知道你已读。'],
  'AJAK TEMAN': ['INVITE FRIENDS', 'AJAK RAKAN', 'دعوة الأصدقاء', 'INVITAR AMIGOS', '邀请好友'],
  'Bagikan aplikasi': ['Share app', 'Kongsi aplikasi', 'مشاركة التطبيق', 'Compartir app', '分享应用'],
  'Keluar': ['Sign out', 'Log keluar', 'تسجيل الخروج', 'Cerrar sesión', '退出登录'],
  'Nama kamu': ['Your name', 'Nama anda', 'اسمك', 'Tu nombre', '你的名字'],
  'Nama': ['Name', 'Nama', 'الاسم', 'Nombre', '名字'],
  'Simpan': ['Save', 'Simpan', 'حفظ', 'Guardar', '保存'],
  'Batal': ['Cancel', 'Batal', 'إلغاء', 'Cancelar', '取消'],
  'Daftar kontak': ['Contacts', 'Senarai kenalan', 'قائمة جهات الاتصال', 'Lista de contactos', '联系人列表'],
  'Edit kontak': ['Edit contact', 'Edit kenalan', 'تعديل جهة الاتصال', 'Editar contacto', '编辑联系人'],
  'Arsipkan': ['Archive', 'Arkibkan', 'أرشفة', 'Archivar', '归档'],
  'Keluarkan dari arsip': ['Unarchive', 'Nyaharkib', 'إلغاء الأرشفة', 'Desarchivar', '取消归档'],
  'Diarsipkan': ['Archived', 'Diarkibkan', 'المؤرشفة', 'Archivados', '已归档'],
  'Chat diarsipkan': ['Chat archived', 'Sembang diarkibkan', 'تمت أرشفة الدردشة', 'Chat archivado', '聊天已归档'],
  'Dikeluarkan dari arsip': ['Chat unarchived', 'Dikeluarkan daripada arkib', 'تم إلغاء الأرشفة', 'Chat desarchivado', '已取消归档'],
  'Tidak ada koneksi internet': ['No internet connection', 'Tiada sambungan internet', 'لا يوجد اتصال بالإنترنت', 'Sin conexión a internet', '没有网络连接'],
  'Simpan kontak': ['Save contact', 'Simpan kenalan', 'حفظ جهة الاتصال', 'Guardar contacto', '保存联系人'],
  'Kamera': ['Camera', 'Kamera', 'الكاميرا', 'Cámara', '相机'],
  'Galeri': ['Gallery', 'Galeri', 'المعرض', 'Galería', '相册'],
  'Daftar, dapatkan nomor': ['Register, get a number', 'Daftar, dapatkan nombor', 'سجّل واحصل على رقم', 'Regístrate y obtén un número', '注册获取号码'],
  '+ Nomor': ['+ Number', '+ Nombor', '+ رقم', '+ Número', '+ 号码'],
  'Asisten AI • tanya apa saja': ['AI assistant • ask anything', 'Pembantu AI • tanya apa sahaja', 'مساعد ذكي • اسأل أي شيء', 'Asistente IA • pregunta lo que sea', 'AI 助手 • 随便问'],
  'Tanya apa saja...': ['Ask anything...', 'Tanya apa sahaja...', 'اسأل أي شيء...', 'Pregunta lo que sea...', '随便问...'],
  'Pesan': ['Message', 'Mesej', 'رسالة', 'Mensaje', '消息'],
  'Salin': ['Copy', 'Salin', 'نسخ', 'Copiar', '复制'],
  'Terjemahkan': ['Translate', 'Terjemah', 'ترجمة', 'Traducir', '翻译'],
  'Terjemahan': ['Translation', 'Terjemahan', 'الترجمة', 'Traducción', '译文'],
  'Tutup': ['Close', 'Tutup', 'إغلاق', 'Cerrar', '关闭'],
  'Story dibagikan': ['Status shared', 'Status dikongsi', 'تمت المشاركة', 'Estado compartido', '动态已发布'],
  'Tambah status': ['Add status', 'Tambah status', 'إضافة حالة', 'Añadir estado', '添加动态'],
  'Hilang setelah 24 jam': ['Disappears after 24 hours', 'Hilang selepas 24 jam', 'تختفي بعد 24 ساعة', 'Desaparece en 24 horas', '24 小时后消失'],
  'Status saya': ['My status', 'Status saya', 'حالتي', 'Mi estado', '我的动态'],
  'Pengguna': ['User', 'Pengguna', 'مستخدم', 'Usuario', '用户'],
  'Masuk dengan Google': ['Sign in with Google', 'Log masuk dengan Google', 'الدخول عبر Google', 'Entrar con Google', '使用 Google 登录'],
  'Foto soalnya, pahami jawabannya.': ['Snap the question, understand the answer.', 'Ambil gambar soalan, fahami jawapan.', 'صوّر السؤال وافهم الإجابة.', 'Fotografía la pregunta y entiende la respuesta.', '拍下题目，看懂答案。'],
  'Mau ngapain hari ini?': ['What will you do today?', 'Nak buat apa hari ini?', 'ماذا ستفعل اليوم؟', '¿Qué harás hoy?', '今天想做什么？'],
  'Ada PR?': ['Got homework?', 'Ada kerja rumah?', 'لديك واجب؟', '¿Tienes tarea?', '有作业吗？'],
  'Lagi mikir...': ['Thinking...', 'Sedang berfikir...', 'جارٍ التفكير...', 'Pensando...', '思考中...'],
  'Jawaban muncul di sini.': ['The answer appears here.', 'Jawapan muncul di sini.', 'تظهر الإجابة هنا.', 'La respuesta aparece aquí.', '答案显示在这里。'],
  'Tebak Kata': ['Word Guess', 'Teka Perkataan', 'خمّن الكلمة', 'Adivina la palabra', '猜词'],
  'Tebak Gambar': ['Picture Guess', 'Teka Gambar', 'خمّن الصورة', 'Adivina la imagen', '看图猜词'],
  'Baca emojinya': ['Read the emojis', 'Baca emojinya', 'اقرأ الرموز', 'Lee los emojis', '看表情猜'],
  'Teka-teki ngeselin': ['Tricky riddles', 'Teka-teki mencabar', 'ألغاز محيّرة', 'Acertijos difíciles', '烧脑谜语'],
  'Foto dan video': ['Photos and videos', 'Foto dan video', 'صور وفيديو', 'Fotos y videos', '照片和视频'],
  'Gabung grup': ['Join group', 'Sertai kumpulan', 'انضم إلى المجموعة', 'Unirse al grupo', '加入群组'],
  'Anda sudah bergabung': ['You have already joined', 'Anda sudah menyertai', 'لقد انضممت بالفعل', 'Ya te has unido', '你已加入'],
  'Undangan grup': ['Group invite', 'Jemputan kumpulan', 'دعوة إلى مجموعة', 'Invitación al grupo', '群组邀请'],
  'Undangan tidak berlaku': ['Invite is not valid', 'Jemputan tidak sah', 'الدعوة غير صالحة', 'Invitación no válida', '邀请无效'],
  'Ganti foto grup': ['Change group photo', 'Tukar foto kumpulan', 'تغيير صورة المجموعة', 'Cambiar foto del grupo', '更换群头像'],
  'Mengirim...': ['Sending...', 'Menghantar...', 'جارٍ الإرسال...', 'Enviando...', '发送中...'],
  'Foto profil diganti': ['Profile photo updated', 'Foto profil ditukar', 'تم تغيير صورة الملف', 'Foto de perfil cambiada', '头像已更换'],
  'Ketuk untuk lihat': ['Tap to view', 'Ketik untuk lihat', 'اضغط للعرض', 'Toca para ver', '点击查看'],
  'Lihat yang melihat': ['See who viewed', 'Lihat siapa yang melihat', 'من شاهد', 'Ver quién lo vio', '查看谁看过'],
  'dilihat': ['views', 'tontonan', 'مشاهدات', 'vistas', '次查看'],
  'Izin mikrofon ditolak': ['Microphone permission denied', 'Kebenaran mikrofon ditolak', 'تم رفض إذن الميكروفون', 'Permiso de micrófono denegado', '麦克风权限被拒绝'],
  'Rekaman terlalu singkat': ['Recording is too short', 'Rakaman terlalu pendek', 'التسجيل قصير جدًا', 'La grabación es demasiado corta', '录音太短'],
  'Lepas untuk kirim': ['Release to send', 'Lepaskan untuk hantar', 'ارفع الإصبع للإرسال', 'Suelta para enviar', '松开发送'],
};
