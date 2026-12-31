import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'home.dart';
import 'screens.dart';
import 'scan.dart';
import 'transfer.dart';

const purple = Color(0xFF7351FF);
const gold = Color(0xFFF6C101);
const dark = Color(0xFF0B0B14);
const root = '/storage/emulated/0';
final link = Link();

const lavender = Color(0xFFEDE8FF);

final navigator = GlobalKey<NavigatorState>();
final themeMode = ValueNotifier(ThemeMode.system);

Future<void> setTheme(ThemeMode mode) async {
  themeMode.value = mode;
  await (await SharedPreferences.getInstance()).setInt('theme', mode.index);
}

ThemeData appTheme(Brightness b) {
  final isDark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: purple, brightness: b)
      .copyWith(primary: purple, onPrimary: Colors.white);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: isDark ? dark : const Color(0xFFF7F5FF),
    appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, elevation: 0),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            minimumSize: const Size(64, 52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)))),
    inputDecorationTheme: InputDecorationTheme(
        filled: true,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final saved = (await SharedPreferences.getInstance()).getInt('theme');
  if (saved != null) themeMode.value = ThemeMode.values[saved];
  runApp(ValueListenableBuilder(
    valueListenable: themeMode,
    builder: (_, mode, __) => MaterialApp(
      title: 'K-Share',
      navigatorKey: navigator,
      debugShowCheckedModeBanner: false,
      themeMode: mode,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      home: const Home(),
    ),
  ));
}

/// Purple gradient page used by every screen.
class Shell extends StatelessWidget {
  const Shell({super.key, required this.title, required this.body, this.actions});
  final String title;
  final Widget body;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            actions: actions),
        body: body,
      );
}

Widget panel({required Widget child, Color? color, VoidCallback? onTap, double pad = 16}) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Builder(builder: (context) => Material(
        color: color ?? Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: EdgeInsets.all(pad), child: child)),
      )),
    );

Future<void> openPage(BuildContext context, Widget page) async {
  final ok = await Permission.manageExternalStorage.request().isGranted ||
      await Permission.storage.request().isGranted;
  if (!context.mounted) return;
  if (!ok) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Allow file access to use K-Share.')));
    return;
  }
  Navigator.push(context, MaterialPageRoute(builder: (_) => page));
}

void toShare(BuildContext context) => Navigator.pushReplacement(
    context, MaterialPageRoute(builder: (_) => const ConnectedPage()));

class HostPage extends StatefulWidget {
  const HostPage({super.key});
  @override
  State<HostPage> createState() => _HostState();
}

class _HostState extends State<HostPage> {
  List<String> addresses = [];
  String problem = '';
  bool moved = false;

  @override
  void initState() {
    super.initState();
    link.approve = approve;
    link.addListener(changed);
    start();
  }

  Future<void> start() async {
    try {
      await link.host();
      final a = await localAddresses();
      if (mounted) setState(() => addresses = a);
    } catch (e) {
      if (mounted) setState(() => problem = 'Could not start: $e');
    }
  }

  void changed() {
    if (link.connected && !moved && mounted) {
      moved = true;
      toShare(context);
    }
  }

  Future<bool> approve(String from) async {
    if (!mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Allow connection?'),
        content: Text('The phone at $from wants to connect. Both phones will be able to send files.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Decline')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Allow')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  void dispose() {
    link.removeListener(changed);
    link.approve = null;
    if (!moved) link.stopHosting();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Shell(
        title: 'Receive',
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Icon(Icons.wifi_tethering, size: 64, color: gold),
          const SizedBox(height: 16),
          panel(
            color: Colors.white,
            pad: 20,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (addresses.isNotEmpty)
                Center(child: QrImageView(data: qrData(addresses, link.code), size: 210)),
              const Text('Connection Code',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: dark, fontWeight: FontWeight.w600)),
              panel(
                color: lavender,
                child: Text(link.code,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 46,
                        letterSpacing: 4,
                        color: Color(0xFF2E147A),
                        fontWeight: FontWeight.w800)),
              ),
              const Text('IP Address', textAlign: TextAlign.center, style: TextStyle(color: dark)),
              for (final a in addresses)
                Text(a,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, color: dark, fontWeight: FontWeight.w700)),
            ]),
          ),
          panel(
              child: Text(problem.isEmpty ? 'Scan the QR code or enter this code on the other phone' : problem,
                  textAlign: TextAlign.center)),
          OutlinedButton(
              onPressed: () => Navigator.maybePop(context), child: const Text('Cancel')),
        ]),
      );
}

class JoinPage extends StatefulWidget {
  const JoinPage({super.key});
  @override
  State<JoinPage> createState() => _JoinState();
}

class _JoinState extends State<JoinPage> {
  final ip = TextEditingController(), code = TextEditingController();
  List<String> found = [];
  String status = '';
  bool searching = false, connecting = false;

  @override
  void initState() {
    super.initState();
    search();
  }

  @override
  void dispose() {
    ip.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> search() async {
    setState(() => searching = true);
    var result = <String>[];
    try {
      result = await findReceivers();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      searching = false;
      found = result;
      if (result.length == 1) ip.text = result.first;
      status = result.isEmpty
          ? 'No phone found. Open Receive on the other phone, or type its IP.'
          : 'Enter the code shown on the other phone.';
    });
  }

  Future<void> connect() async {
    setState(() {
      connecting = true;
      status = 'Waiting for the other phone to allow it';
    });
    final problem = await link.join(ip.text.trim(), code.text.trim());
    if (!mounted) return;
    if (problem == null) return toShare(context);
    setState(() {
      connecting = false;
      status = problem;
    });
  }

  Future<void> scan() async {
    final result = await Navigator.push<(List<String>, String)>(
        context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (result == null || !mounted) return;
    final (addresses, scanned) = result;
    code.text = scanned;
    for (final a in addresses) {
      ip.text = a;
      await connect();
      if (!mounted || link.connected || !status.startsWith('Could not connect')) return;
    }
  }

  @override
  Widget build(BuildContext context) => Shell(
        title: 'Connect',
        body: ListView(padding: const EdgeInsets.all(20), children: [
          FilledButton.icon(
              onPressed: connecting ? null : scan,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Scan QR Code')),
          const SizedBox(height: 16),
          Row(children: [
            const Expanded(
                child: Text('Nearby Devices',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
            TextButton.icon(
                onPressed: searching ? null : search,
                icon: const Icon(Icons.refresh),
                label: Text(searching ? 'Searching' : 'Refresh')),
          ]),
          if (searching) const LinearProgressIndicator(color: gold),
          const SizedBox(height: 8),
          for (final a in found)
            panel(
              color: ip.text == a ? purple.withAlpha(90) : null,
              onTap: () => setState(() => ip.text = a),
              child: Row(children: [
                const Icon(Icons.phone_android, color: gold),
                const SizedBox(width: 12),
                Expanded(child: Text(a)),
                Icon(ip.text == a ? Icons.check_circle : Icons.chevron_right),
              ]),
            ),
          TextField(
              controller: ip,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'IP address')),
          const SizedBox(height: 12),
          TextField(
              controller: code,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '6 digit code')),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: connecting ? null : connect,
              child: Text(connecting ? 'Connecting' : 'Connect')),
          const SizedBox(height: 14),
          Text(status, textAlign: TextAlign.center),
        ]),
      );
}

