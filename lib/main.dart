import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'bahasa.dart';
import 'chat.dart';
import 'kaca.dart';
import 'hd.dart';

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
  runApp(ValueListenableBuilder(
      valueListenable: bahasa,
      builder: (_, kode, __) => MaterialApp(
      key: ValueKey(kode),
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

class Login extends StatelessWidget {
  const Login({super.key});

  Future<void> login(BuildContext context) async {
    try {
      if (Platform.isWindows) {
        await loginWindows();
      } else {
        await Supabase.instance.client.auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: 'scansoal://login',
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Login gagal: $e')));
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
  String? get foto => profil?['foto'] == null ? null : urlFoto(profil!['foto'], 'avatars');

  @override
  void initState() {
    super.initState();
    profilSaya().then((p) {
      if (mounted) setState(() => profil = p);
    });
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
        foregroundImage: foto == null ? null : NetworkImage(foto!),
        child: Icon(Icons.person_rounded, color: red, size: r),
      );

  List<(String, String, IconData, Widget)> get fitur => [
        ('Scan Soal', 'Foto, langsung dijawab', Icons.document_scanner_rounded,
            const ScanPage()),
        (tr('Tebak Kata'), tr('Teka-teki ngeselin'), Icons.psychology_rounded,
            Game(title: tr('Tebak Kata'), soal: tebakKata)),
        (tr('Tebak Gambar'), tr('Baca emojinya'), Icons.emoji_emotions_rounded,
            Game(title: tr('Tebak Gambar'), soal: tebakGambar)),
        ('HD-in', tr('Foto dan video'), Icons.hd_rounded,
            halaman('HD-in', const HdPage())),
      ];

  Widget menuSamping(BuildContext context) => Drawer(
        child: ListView(padding: EdgeInsets.zero, children: [
          UserAccountsDrawerHeader(
            decoration: const BoxDecoration(gradient: redGradient),
            currentAccountPicture: avatar(36),
            accountName: Text(nama),
            accountEmail: Text(email),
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

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFFAF5F6),
        drawer: menuSamping(context),
        body: ListView(padding: EdgeInsets.zero, children: [
          Container(
            padding: EdgeInsets.fromLTRB(
                8, MediaQuery.paddingOf(context).top + 8, 20, 32),
            decoration: const BoxDecoration(
              gradient: redGradient,
              borderRadius:
                  BorderRadius.vertical(bottom: Radius.circular(36)),
            ),
            child: Column(children: [
              Row(children: [
                Builder(
                  builder: (c) => IconButton(
                    onPressed: () => Scaffold.of(c).openDrawer(),
                    icon: const Icon(Icons.more_vert_rounded,
                        color: Colors.white),
                  ),
                ),
                const Text('VrilzzSert',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Row(children: [
                  avatar(32),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Halo, $nama',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700)),
                          Text(email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70)),
                        ]),
                  ),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: Text(tr('Mau ngapain hari ini?'),
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800, color: ink)),
          ),
          for (final f in fitur)
            Container(
              margin: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              decoration: card(),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                      gradient: redGradient,
                      borderRadius: BorderRadius.circular(16)),
                  child: Icon(f.$3, color: Colors.white),
                ),
                title: Text(f.$1,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: ink)),
                subtitle: Text(f.$2),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => buka(context, f.$4),
              ),
            ),
          const SizedBox(height: 110),
        ]),
      );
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
    } on FunctionException catch (e) {
      final d = e.details;
      answer = 'Gagal: ${d is Map ? d['error'] ?? d['message'] : d}';
    } catch (e) {
      answer = 'Gagal: $e';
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
  late List<Soal> soal = [...widget.soal]..shuffle();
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
        banner(
            'Skor $skor',
            selesai ? 'Selesai!' : 'Soal ${i + 1} dari ${soal.length}',
            Icons.emoji_events_rounded),
        const SizedBox(height: 16),
        if (selesai)
          FilledButton(
              onPressed: () => setState(() {
                    soal.shuffle();
                    i = 0;
                    skor = 0;
                  }),
              child: const Text('Main lagi'))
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
              hintText: 'Jawaban (${bersih(soal[i].$2).length} huruf)',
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
      ]),
    );
  }
}
