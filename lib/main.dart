import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const model = 'qwen/qwen3.8-27b';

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

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String answer = 'Tekan "Scan Soal" untuk mulai.';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    // pintasan: tekan lama ikon aplikasi
    const actions = QuickActions();
    actions.initialize((type) {
      if (type == 'scan') {
        WidgetsBinding.instance.addPostFrameCallback((_) => scan(ImageSource.camera));
      }
    });
    actions.setShortcutItems(const [
      ShortcutItem(type: 'scan', localizedTitle: 'Scan Soal'),
    ]);
  }

  Future<String> getKey() async =>
      (await SharedPreferences.getInstance()).getString('key') ?? '';

  Future<void> editKey() async {
    final c = TextEditingController(text: await getKey());
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('API key Groq'),
        content: TextField(controller: c, obscureText: true),
        actions: [
          TextButton(
            onPressed: () async {
              final p = await SharedPreferences.getInstance();
              await p.setString('key', c.text.trim());
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> scan(ImageSource source) async {
    if (busy) return;
    final key = await getKey();
    if (key.isEmpty) return editKey();
    setState(() => busy = true);
    try {
      final img = await ImagePicker()
          .pickImage(source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 75);
      if (img == null) return;
      setState(() => answer = 'Sedang menjawab...');
      final b64 = base64Encode(await img.readAsBytes());
      final res = await http
          .post(
            Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $key',
            },
            body: jsonEncode({
              'model': model,
              'messages': [
                {
                  'role': 'user',
                  'content': [
                    {
                      'type': 'text',
                      'text':
                          'Jawab semua soal di foto ini dalam bahasa Indonesia. Tulis jawabannya dulu, lalu penjelasan singkat. Kalau foto tidak jelas, bilang terus terang.'
                    },
                    {
                      'type': 'image_url',
                      'image_url': {
                        'url': 'data:${img.mimeType ?? 'image/jpeg'};base64,$b64'
                      }
                    },
                  ]
                }
              ]
            }),
          )
          .timeout(const Duration(seconds: 90));
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (res.statusCode != 200) {
        throw data['error']?['message'] ?? 'HTTP ${res.statusCode}';
      }
      final raw = data['choices']?[0]?['message']?['content'] as String? ?? '';
      // buang bagian "berpikir" kalau ikut terkirim
      final text = raw.replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '').trim();
      setState(() => answer = text.isEmpty ? 'Tidak ada jawaban.' : text);
    } catch (e) {
      setState(() => answer = 'Gagal: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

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
            IconButton(onPressed: editKey, icon: const Icon(Icons.key_rounded)),
            IconButton(
                onPressed: () => Supabase.instance.client.auth.signOut(),
                icon: const Icon(Icons.logout_rounded)),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: card(),
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    SizedBox(
                      height: 3,
                      child: busy ? const LinearProgressIndicator() : null,
                    ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: SingleChildScrollView(
                          key: ValueKey(answer),
                          padding: const EdgeInsets.all(22),
                          child: SizedBox(
                            width: double.infinity,
                            child: SelectableText(answer,
                                style: const TextStyle(
                                    fontSize: 16, height: 1.6, color: ink)),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy ? null : () => scan(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_rounded),
                    label: Text(busy ? 'Memproses...' : 'Scan Soal'),
                  ),
                ),
                const SizedBox(width: 12),
                IconButton.outlined(
                  onPressed: busy ? null : () => scan(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_rounded),
                  style: IconButton.styleFrom(
                    fixedSize: const Size(56, 56),
                    foregroundColor: red,
                    side: const BorderSide(color: Color(0xFFF0CDD2)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18)),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      );
}
