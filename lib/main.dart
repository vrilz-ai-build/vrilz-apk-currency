import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'hd.dart';

const red = Color(0xFFC8102E);
const redDark = Color(0xFF7A0A1C);
const ink = Color(0xFF1C1B1F);
const redGradient = LinearGradient(
  colors: [red, redDark],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

BoxDecoration card() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: const Color(0xFFF3E6E8)),
      boxShadow: const [
        BoxShadow(color: Color(0x14C8102E), blurRadius: 24, offset: Offset(0, 10)),
      ],
    );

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
  runApp(MaterialApp(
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
    ));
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
                : const Home(),
      );
}

class Login extends StatelessWidget {
  const Login({super.key});

  Future<void> login(BuildContext context) async {
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'scansoal://login',
      );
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
                const Text('Foto soalnya, pahami jawabannya.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: Colors.black54)),
                const Spacer(),
                FilledButton.icon(
                  onPressed: () => login(context),
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('Masuk dengan Google'),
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

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  bool busy = false;
  String answer = '';

  @override
  void initState() {
    super.initState();
    const actions = QuickActions();
    actions.initialize((type) {
      if (type == 'scan') {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => scan(ImageSource.camera));
      }
    });
    actions.setShortcutItems(const [
      ShortcutItem(type: 'scan', localizedTitle: 'Scan Soal'),
    ]);
  }

  Future<void> scan(ImageSource source) async {
    if (busy) return;
    setState(() {
      busy = true;
      tab = 0;
    });
    try {
      final img = await ImagePicker().pickImage(
          source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 75);
      if (img == null) return;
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

  Widget scanPage() => ListView(padding: const EdgeInsets.all(20), children: [
        banner('Ada PR?', 'Foto soalnya, pahami jawabannya.',
            Icons.auto_awesome_rounded),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: busy ? null : () => scan(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_rounded),
              label: const Text('Kamera'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: busy ? null : () => scan(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_rounded),
              label: const Text('Galeri'),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: card(),
          child: busy
              ? const Column(children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Lagi mikir...'),
                ])
              : SelectableText(
                  answer.isEmpty ? 'Jawaban muncul di sini.' : answer,
                  style:
                      const TextStyle(fontSize: 16, height: 1.6, color: ink)),
        ),
      ]);

  Widget menu(String title, String sub, IconData icon, List<Soal> soal) =>
      Container(
        margin: const EdgeInsets.only(top: 16),
        decoration: card(),
        child: ListTile(
          contentPadding: const EdgeInsets.all(18),
          leading: Icon(icon, color: red, size: 36),
          title: Text(title,
              style: const TextStyle(fontWeight: FontWeight.w800, color: ink)),
          subtitle: Text(sub),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => Game(title: title, soal: soal))),
        ),
      );

  Widget gamePage() => ListView(padding: const EdgeInsets.all(20), children: [
        banner('Istirahat dulu', 'Asah otak sambil ketawa.',
            Icons.sports_esports_rounded),
        menu('Tebak Kata', 'Teka-teki agak ngeselin', Icons.psychology_rounded,
            tebakKata),
        menu('Tebak Gambar', 'Baca emojinya', Icons.emoji_emotions_rounded,
            tebakGambar),
      ]);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          titleSpacing: 20,
          title: Row(children: [
            logo(36),
            const SizedBox(width: 12),
            const Text('VrilzzSert',
                style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
          ]),
          actions: [
            IconButton(
                onPressed: () => Supabase.instance.client.auth.signOut(),
                icon: const Icon(Icons.logout_rounded)),
            const SizedBox(width: 8),
          ],
        ),
        body: IndexedStack(
            index: tab, children: [scanPage(), gamePage(), const HdPage()]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.document_scanner_rounded), label: 'Scan'),
            NavigationDestination(
                icon: Icon(Icons.sports_esports_rounded), label: 'Game'),
            NavigationDestination(icon: Icon(Icons.hd_rounded), label: 'HD'),
          ],
        ),
      );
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
