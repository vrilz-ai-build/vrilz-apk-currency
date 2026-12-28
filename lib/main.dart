import 'dart:convert';
import 'dart:io';
import 'teks.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'bahasa.dart';
import 'chat.dart';
import 'developer.dart';
import 'kaca.dart';
import 'hd.dart';
import 'lokal.dart';

const red = Color(0xFFC8102E);
const redDark = Color(0xFF7A0A1C);
const ink = Color(0xFF1C1B1F);
const redGradient = LinearGradient(
  colors: [red, redDark],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

BoxDecoration card() => hiasanKaca();

Widget logo(double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: redGradient,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(Icons.document_scanner_rounded,
          color: Colors.white, size: size * 0.5),
    );

// diisi otomatis dari GitHub Secrets saat build
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  await muatBahasa();
  // lengkapi teks baru untuk bahasa yang sudah dipilih sebelumnya
  lengkapiBahasa(bahasa.value)
      .then((_) => gambarUlang())
      .catchError((Object e) => debugPrint('Bahasa: $e'));
  // Ganti bahasa: semua digambar ulang, halaman yang terbuka tidak dimuat ulang.
  bahasa.addListener(() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => gambarUlang()));
  await muatDeveloperTersimpan();
  runApp(ValueListenableBuilder(
      valueListenable: bahasa,
      builder: (_, kode, __) => MaterialApp(
      builder: (_, child) => Directionality(
          textDirection: kananKeKiri.contains(kode) ? TextDirection.rtl : TextDirection.ltr,
          child: child!),
      title: 'VrilzzSert',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: red)
            .copyWith(primary: red, surface: Colors.white),
        scaffoldBackgroundColor: Colors.white,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
          minimumSize: const Size(0, 56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        )),
      ),
      home: const AuthGate(),
    )));
}

void gambarUlang() {
  void tandai(Element e) {
    e.markNeedsBuild();
    e.visitChildren(tandai);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(tandai);
}

// belum login -> halaman login, sudah login -> halaman utama
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: Supabase.instance.client.auth.onAuthStateChange,
        builder: (context, _) =>
            Supabase.instance.client.auth.currentSession == null
                ? const Login()
                : const Shell(),
      );
}

// Windows: browser mengembalikan kode login ke server kecil di komputer ini.
HttpServer? _serverLogin;

Future<void> loginWindows() async {
  await _serverLogin?.close(force: true);
  final server =
      await HttpServer.bind(InternetAddress.loopbackIPv4, 43823);
  _serverLogin = server;
  try {
    final auth = Supabase.instance.client.auth;
    await auth.signInWithOAuth(OAuthProvider.google,
        redirectTo: 'http://127.0.0.1:43823');
    final req = await server
        .firstWhere((r) => r.uri.queryParameters.containsKey('code'))
        .timeout(const Duration(minutes: 5));
    req.response.headers.contentType = ContentType.html;
    req.response.write('<h2>Login selesai. Kembali ke aplikasi.</h2>');
    await req.response.close();
    await auth.exchangeCodeForSession(req.uri.queryParameters['code']!);
  } finally {
    await server.close(force: true);
  }
}

// ID klien "Web" dari Google Cloud, diisi dari GitHub Secrets saat build.
const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
Future<void>? _siapGoogle;

/// Pilih akun Google langsung di dalam aplikasi, tanpa browser.
Future<void> loginAndroid() async {
  final google = GoogleSignIn.instance;
  await (_siapGoogle ??=
      google.initialize(serverClientId: googleWebClientId));
  final akun = await google.authenticate();
  final token = akun.authentication.idToken;
  if (token == null) throw 'Token Google kosong';
  await Supabase.instance.client.auth
      .signInWithIdToken(provider: OAuthProvider.google, idToken: token);
}

class Login extends StatelessWidget {
  const Login({super.key});

  Future<void> login(BuildContext context) async {
    try {
      if (Platform.isWindows) {
        await loginWindows();
      } else if (Platform.isAndroid && googleWebClientId.isNotEmpty) {
        await loginAndroid();
      } else {
        // Halaman Google dibuka menempel di dalam aplikasi (Custom Tab),
        // bukan pindah ke aplikasi Chrome.
        final res = await Supabase.instance.client.auth.getOAuthSignInUrl(
          provider: OAuthProvider.google,
          redirectTo: 'scansoal://login',
        );
        await launchUrl(Uri.parse('${res.url}'),
            mode: LaunchMode.inAppBrowserView);
      }
    } catch (e) {
      // Pengguna menutup pilihan akun: bukan error.
      if (e is GoogleSignInException &&
          e.code == GoogleSignInExceptionCode.canceled) {
        debugPrint('Login dibatalkan: $e');
        return;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(notifKaca(
                // SEMENTARA untuk mencari penyebab, hapus kalau login sudah beres.
                '${tr('Login gagal, coba lagi.')} [${e is GoogleSignInException ? 'Google: ${e.code.name} ${e.description ?? ''}' : e is AuthException ? 'Supabase: ${e.message}' : e.runtimeType}]'));
        debugPrint('Login gagal: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                Center(child: logo(96)),
                const SizedBox(height: 28),
                const Text('VrilzzSert',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 34, fontWeight: FontWeight.w800, color: ink)),
                const SizedBox(height: 8),
                Text(tr('Foto soalnya, pahami jawabannya.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: Colors.black54)),
                const Spacer(),
                FilledButton.icon(
                  onPressed: () => login(context),
                  icon: const Icon(Icons.login_rounded),
                  label: Text(tr('Masuk dengan Google')),
                ),
              ],
            ),
          ),
        ),
      );
}

Widget banner(String title, String sub, IconData icon) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          gradient: redGradient, borderRadius: BorderRadius.circular(24)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: const TextStyle(
                    color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(sub, style: const TextStyle(color: Colors.white70)),
          ]),
        ),
        Icon(icon, color: Colors.white, size: 48),
      ]),
    );

void buka(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));

Widget halaman(String title, Widget body) =>
    Scaffold(appBar: AppBar(title: Text(title)), body: SafeArea(child: body));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> implements Segar {
  @override
  void segarkan() {
    profilSaya().then((p) {
      if (mounted) setState(() => profil = p);
    });
  }

  final user = Supabase.instance.client.auth.currentUser;
  Map<String, dynamic>? profil;
  String get nama => profil?['nama'] as String? ?? tr('Pengguna');
  String get email => user?.email ?? '';
  String? get foto => profil?['foto'] as String?;

  @override
  void initState() {
    super.initState();
    profilTersimpan().then((p) {
      if (mounted && p != null) setState(() => profil ??= p);
    });
    profilSaya().then((p) {
      if (mounted) setState(() => profil = p);
    }, onError: (Object e) => debugPrint('Profil belum termuat: $e'));
    if (Platform.isWindows) return;
    const actions = QuickActions();
    actions.initialize((type) {
      if (type == 'scan') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) buka(context, const ScanPage(langsung: true));
        });
      }
    });
    actions.setShortcutItems(const [
      ShortcutItem(type: 'scan', localizedTitle: 'Scan Soal'),
    ]);
  }

  Widget avatar(double r) => CircleAvatar(
        radius: r,
        backgroundColor: Colors.white,
        foregroundImage:
            foto == null ? null : GambarSimpan('avatars', foto!),
        child: Icon(Icons.person_rounded, color: red, size: r),
      );

  List<(String, String, IconData, Widget)> get fitur => [
        ('Scan Soal', 'Foto, langsung dijawab', Icons.document_scanner_rounded,
            const ScanPage()),
        (tr('Tebak Kata'), tr('Teka-teki ngeselin'), Icons.psychology_rounded,
            Game(title: tr('Tebak Kata'), soal: tebakKata)),
        (tr('Tebak Gambar'), 'Kepalanya ditutup', Icons.emoji_emotions_rounded,
            const TebakHewan()),
        ('HD-in', tr('Foto dan video'), Icons.hd_rounded,
            halaman('HD-in', const HdPage())),
        ('Cak Lontong', 'Jawabannya di luar nalar', Icons.lightbulb_rounded,
            const Game(title: 'Cak Lontong', soal: cakLontong)),
        ('Ubot', 'WA & Telegram', Icons.smart_toy_rounded,
            const UbotPage()),
        (
          'Buy VPS',
          'Coming Soon',
          Icons.dns_rounded,
          halaman('Buy VPS', const Center(child: Text('Segera hadir')))
        ),
      ];

  Widget menuSamping(BuildContext context) => Drawer(
        child: ListView(padding: EdgeInsets.zero, children: [
          UserAccountsDrawerHeader(
            decoration: const BoxDecoration(gradient: redGradient),
            currentAccountPicture: avatar(36),
            accountName: TeksAsli(nama),
            accountEmail: TeksAsli(email),
          ),
          for (final f in fitur)
            ListTile(
              leading: Icon(f.$3, color: red),
              title: Text(f.$1),
              onTap: () {
                Navigator.pop(context);
                buka(context, f.$4);
              },
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout_rounded),
            title: Text(tr('Keluar')),
            onTap: () => Supabase.instance.client.auth.signOut(),
          ),
        ]),
      );

  /// Kartu menu: ikon di atas, judul dan keterangan di bawah.
  Widget petak((String, String, IconData, Widget) f,
          {bool utama = false, double tinggi = 144}) =>
      Container(
        height: tinggi,
        decoration: utama
            ? BoxDecoration(
                gradient: redGradient,
                borderRadius: BorderRadius.circular(28),
                boxShadow: const [
                    BoxShadow(
                        color: Color(0x40C8102E),
                        blurRadius: 24,
                        offset: Offset(0, 12))
                  ])
            : hiasanKaca(28),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: () => buka(context, f.$4),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(f.$3,
                        size: utama ? 44 : 30,
                        color: utama ? Colors.white : red),
                    const Spacer(),
                    Text(f.$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: utama ? 26 : 17,
                            fontWeight: FontWeight.w800,
                            color: utama ? Colors.white : ink)),
                    Text(f.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13,
                            color: utama ? Colors.white : Colors.black54)),
                  ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        drawer: menuSamping(context),
        body: SafeArea(
          bottom: false,
          child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
              children: [
                Row(children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('VrilzzSert',
                              style: TextStyle(
                                  color: red, fontWeight: FontWeight.w700)),
                          Text('Halo, $nama',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 32,
                                  letterSpacing: -0.8,
                                  fontWeight: FontWeight.w800,
                                  color: ink)),
                        ]),
                  ),
                  const SizedBox(width: 12),
                  Builder(
                    builder: (c) => GestureDetector(
                        onTap: () => Scaffold.of(c).openDrawer(),
                        child: avatar(26)),
                  ),
                ]),
                const SizedBox(height: 24),
                petak(fitur[0], utama: true, tinggi: 190),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: petak(fitur[1])),
                  const SizedBox(width: 14),
                  Expanded(child: petak(fitur[2])),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: petak(fitur[4])),
                  const SizedBox(width: 14),
                  Expanded(child: petak(fitur[3])),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: petak(fitur[5])),
                  const SizedBox(width: 14),
                  Expanded(child: petak(fitur[6])),
                ]),
              ]),
        ),
      );
}

/// Menu Ubot: WhatsApp di kiri, Telegram di kanan. Belum aktif (belum ada VPS).
class UbotPage extends StatelessWidget {
  const UbotPage({super.key});

  Widget pilihan(BuildContext context, String judul, IconData ikon,
          Color warna) =>
      Container(
        height: 200,
        decoration: card(),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(notifKaca('$judul segera hadir')),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(ikon, size: 48, color: warna),
                    const SizedBox(height: 12),
                    Text(judul,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: ink)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                          color: const Color(0xFFF9DDE1),
                          borderRadius: BorderRadius.circular(12)),
                      child: const Text('Coming Soon',
                          style: TextStyle(
                              color: redDark,
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                    ),
                  ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => halaman(
      'Ubot',
      ListView(padding: const EdgeInsets.all(20), children: [
        banner('Ubot', 'Pilih bot yang mau dipakai.', Icons.smart_toy_rounded),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
              child: pilihan(context, 'Bot WhatsApp', Icons.chat_rounded,
                  const Color(0xFF25D366))),
          const SizedBox(width: 14),
          Expanded(
              child: pilihan(context, 'Bot Telegram', Icons.send_rounded,
                  const Color(0xFF229ED9))),
        ]),
      ]));
}

class ScanPage extends StatefulWidget {
  const ScanPage({super.key, this.langsung = false});
  final bool langsung;
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool busy = false;
  String answer = '';

  @override
  void initState() {
    super.initState();
    if (widget.langsung) scan(ImageSource.camera);
  }

  Future<void> scan(ImageSource source) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      // Windows tidak punya kamera lewat image_picker: pilih dari file
      final img = await ImagePicker().pickImage(
          source: Platform.isWindows ? ImageSource.gallery : source, maxWidth: 1280, maxHeight: 1280, imageQuality: 75);
      if (img == null || !mounted) return;
      setState(() => answer = '');
      final b64 = base64Encode(await img.readAsBytes());
      final res = await Supabase.instance.client.functions.invoke('jawab',
          body: {'image': 'data:${img.mimeType ?? 'image/jpeg'};base64,$b64'});
      answer = res.data['answer'] as String? ?? 'Tidak ada jawaban.';
    } catch (e) {
      debugPrint('Scan gagal: $e');
      answer = tr('Gagal menjawab, coba lagi sebentar lagi.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget isi() => ListView(padding: const EdgeInsets.all(20), children: [
        banner(tr('Ada PR?'), tr('Foto soalnya, pahami jawabannya.'),
            Icons.auto_awesome_rounded),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: busy ? null : () => scan(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_rounded),
              label: Text(tr('Kamera')),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: busy ? null : () => scan(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_rounded),
              label: Text(tr('Galeri')),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: card(),
          child: busy
              ? Column(children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text(tr('Lagi mikir...')),
                ])
              : SelectableText(
                  answer.isEmpty ? tr('Jawaban muncul di sini.') : answer,
                  style:
                      const TextStyle(fontSize: 16, height: 1.6, color: ink)),
        ),
      ]);

  @override
  Widget build(BuildContext context) => halaman('Scan Soal', isi());
}

typedef Soal = (String, String);

const tebakKata = <Soal>[
  ('Punya gigi banyak tapi nggak pernah makan', 'sisir'),
  ('Punya leher tapi nggak punya kepala', 'botol'),
  ('Makin dipakai mengeringkan, dia makin basah', 'handuk'),
  ('Punya jarum tapi nggak bisa menjahit', 'jam'),
  ('Ayam apa yang paling luas?', 'ayam semesta'),
  ('Diinjak-injak malah bikin kamu maju', 'pedal'),
];

// Jawabannya sengaja ngeselin, ala teka-teki Cak Lontong.
const cakLontong = <Soal>[
  ('Makin malam makin berat, padahal tidak ditimbang', 'mata'),
  ('Benda yang kalau dibuka pasti tidak tertutup', 'pintu'),
  ('Orang masuk kamar mandi biasanya karena ada di ...', 'luar'),
  ('Sebelum makan, nasi harus di...', 'ambil'),
  ('Kenapa ayam menyeberang jalan? Karena tidak bisa ...', 'terbang'),
  ('Supaya tidak ketinggalan kereta, kita harus naik ...', 'kereta'),
  ('Lampu merah artinya berhenti, lampu mati artinya ...', 'gelap'),
  ('Ikan hidup di air, kalau di piring artinya sudah ...', 'matang'),
];

const tebakGambar = <Soal>[
  ('🏠 🤒', 'rumah sakit'),
  ('📚 🐛', 'kutu buku'),
  ('🐐 ⚫', 'kambing hitam'),
  ('🦶 5️⃣', 'kaki lima'),
  ('🐴 🌊', 'kuda laut'),
  ('🌸 ☀️', 'bunga matahari'),
];

class Game extends StatefulWidget {
  const Game({super.key, required this.title, required this.soal});
  final String title;
  final List<Soal> soal;
  @override
  State<Game> createState() => _GameState();
}

class _GameState extends State<Game> {
  List<Soal> soal = [];
  bool memuat = true;

  @override
  void initState() {
    super.initState();
    muatSoal();
  }

  /// Minta soal baru ke AI. Soal yang sudah pernah keluar dicatat dan dibuang.
  Future<void> muatSoal() async {
    setState(() {
      memuat = true;
      soal = [];
      i = 0;
      info = '';
      input.clear();
    });
    final p = await SharedPreferences.getInstance();
    final kunci = 'soal_${widget.title}';
    final pernah = p.getStringList(kunci) ?? [];
    // Soal dibandingkan utuh (bukan pakai bersih), supaya soal emoji tidak dianggap sama.
    String samakan(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    final sudah = {...pernah, for (final s in widget.soal) s.$1}.map(samakan).toSet();
    var baru = <Soal>[];
    try {
      final contoh = widget.soal.take(3).map((s) => [s.$1, s.$2]).toList();
      final res = await Supabase.instance.client.functions.invoke('obrolan',
          body: {
            'action': 'chat',
            'text': 'Buat 10 soal BARU untuk game "${widget.title}" berbahasa '
                'Indonesia, gayanya seperti contoh: ${jsonEncode(contoh)}. '
                'Jawaban hanya huruf a-z dan spasi. Jangan ulangi soal ini: '
                '${jsonEncode(pernah.reversed.take(40).toList())}. '
                'Balas HANYA JSON array [["soal","jawaban"]].'
          }).timeout(const Duration(seconds: 30));
      final teks = res.data['hasil'] as String;
      final data = jsonDecode(teks.substring(
          teks.indexOf('['), teks.lastIndexOf(']') + 1)) as List;
      for (final d in data) {
        final Soal s = ('${d[0]}', '${d[1]}'.trim());
        if (RegExp(r'^[a-zA-Z ]+$').hasMatch(s.$2) && sudah.add(samakan(s.$1))) {
          baru.add(s);
        }
      }
    } catch (e) {
      debugPrint('Soal AI gagal: $e');
    }
    if (!mounted) return;
    setState(() {
      soal = baru..shuffle();
      memuat = false;
    });
    await p.setStringList(kunci, [...pernah, for (final s in soal) s.$1]);
  }
  final input = TextEditingController();
  int i = 0, skor = 0;
  String info = '';

  String bersih(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z]'), '');

  void next() => setState(() {
        i++;
        info = '';
        input.clear();
      });

  void cek() {
    if (bersih(input.text) == bersih(soal[i].$2)) {
      skor += 10;
      next();
    } else {
      setState(() => info = 'Salah! Coba lagi 😜');
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selesai = i >= soal.length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (memuat)
          const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()))
        else ...[
        banner(
            'Skor $skor',
            soal.isEmpty
                ? 'AI belum balas, cek internet lalu coba lagi'
                : selesai
                    ? 'Selesai!'
                    : 'Soal ${i + 1} dari ${soal.length}',
            Icons.emoji_events_rounded),
        const SizedBox(height: 16),
        if (selesai)
          FilledButton(
              onPressed: muatSoal,
              child: Text(soal.isEmpty ? 'Coba lagi' : 'Soal baru'))
        else ...[
          Container(
            padding: const EdgeInsets.all(28),
            decoration: card(),
            child: Text(soal[i].$1,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w700, color: ink)),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: input,
            onSubmitted: (_) => cek(),
            decoration: InputDecoration(
              hintText: tr('Jawaban (${bersih(soal[i].$2).length} huruf)'),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
            ),
          ),
          const SizedBox(height: 8),
          Text(info, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          FilledButton(onPressed: cek, child: const Text('Jawab')),
          TextButton(
              onPressed: () => setState(
                  () => info = 'Huruf depan: ${soal[i].$2[0].toUpperCase()}'),
              child: const Text('Minta bantuan')),
          TextButton(onPressed: next, child: const Text('Lewati')),
        ],
        ],
      ]),
    );
  }
}

/// Hewan gabungan buatan AI: kepalanya ditutup, badannya menipu.
class TebakHewan extends StatefulWidget {
  const TebakHewan({super.key});
  @override
  State<TebakHewan> createState() => _TebakHewanState();
}

class _TebakHewanState extends State<TebakHewan> {
  static const hewan = {
    'monyet': 'monkey', 'gajah': 'elephant', 'kucing': 'cat', 'anjing': 'dog',
    'kuda': 'horse', 'sapi': 'cow', 'singa': 'lion', 'harimau': 'tiger',
    'panda': 'panda', 'jerapah': 'giraffe', 'kelinci': 'rabbit',
    'buaya': 'crocodile', 'bebek': 'duck', 'kambing': 'goat',
  };
  final input = TextEditingController();
  String kepala = '', badan = '', url = '', info = '';
  int skor = 0;
  bool buka = false;

  @override
  void initState() {
    super.initState();
    baru();
  }

  void baru() {
    final nama = hewan.keys.toList()..shuffle();
    setState(() {
      kepala = nama[0];
      badan = nama[1];
      buka = false;
      info = '';
      input.clear();
      final teks = 'a funny hybrid animal with the head of a ${hewan[kepala]} '
          'and the body of a ${hewan[badan]}, full body, front view, sitting, '
          'head centered in the top third of the picture, plain background, photo';
      url = 'https://image.pollinations.ai/prompt/${Uri.encodeComponent(teks)}'
          '?width=768&height=768&seed=${DateTime.now().millisecondsSinceEpoch % 100000}';
    });
  }

  void cek() {
    if (buka) return;
    final benar = input.text.trim().toLowerCase() == kepala;
    setState(() {
      if (benar) {
        skor += 10;
        buka = true;
        info = 'Betul! Kepala $kepala, badan $badan';
      } else {
        info = 'Salah! Jangan ketipu badannya';
      }
    });
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Tebak Gambar • Skor $skor')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: AspectRatio(
              aspectRatio: 1,
              child: Image.network(
                url,
                key: ValueKey(url),
                fit: BoxFit.cover,
                // Penutup baru dipasang setelah gambarnya jadi.
                frameBuilder: (_, gambar, frame, __) => frame == null
                    ? const Center(child: CircularProgressIndicator())
                    : LayoutBuilder(
                        builder: (_, c) => Stack(fit: StackFit.expand, children: [
                          gambar,
                          if (!buka)
                            Positioned(
                              left: 0,
                              right: 0,
                              top: 0,
                              height: c.maxHeight * 0.45,
                              child: const ColoredBox(
                                color: ink,
                                child: Center(
                                    child: Text('?',
                                        style: TextStyle(
                                            fontSize: 64, color: Colors.white))),
                              ),
                            ),
                        ]),
                      ),
                errorBuilder: (_, __, ___) => const Center(
                    child: Text('Gambar gagal. Tunggu 15 detik, lalu ganti gambar.',
                        textAlign: TextAlign.center)),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: input,
            onSubmitted: (_) => cek(),
            decoration: InputDecoration(hintText: tr('Ini kepala hewan apa?')),
          ),
          const SizedBox(height: 8),
          Text(info, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          FilledButton(onPressed: cek, child: const Text('Jawab')),
          TextButton(
              onPressed: () => setState(() {
                    buka = true;
                    info = 'Jawabannya $kepala (badannya $badan)';
                  }),
              child: const Text('Nyerah')),
          TextButton(onPressed: baru, child: const Text('Ganti gambar')),
        ]),
      );
}
