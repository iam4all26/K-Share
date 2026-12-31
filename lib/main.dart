import 'dart:io';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'scan.dart';
import 'transfer.dart';

const purple = Color(0xFF7351FF);
const gold = Color(0xFFF6C101);
const dark = Color(0xFF0B0B14);
const root = '/storage/emulated/0';
final link = Link();

const card = Color(0xFF1C1640);
const lavender = Color(0xFFEDE8FF);

void main() => runApp(MaterialApp(
      title: 'K-Share',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: dark,
        appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, elevation: 0),
        colorScheme: ColorScheme.fromSeed(seedColor: purple, brightness: Brightness.dark)
            .copyWith(primary: purple, onPrimary: Colors.white, secondary: gold),
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                minimumSize: const Size(64, 52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)))),
        inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: card,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
      ),
      home: const Home(),
    ));

/// Purple gradient page used by every screen.
class Shell extends StatelessWidget {
  const Shell({super.key, required this.title, required this.body, this.actions});
  final String title;
  final Widget body;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF26105E), dark])),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              actions: actions),
          body: body,
        ),
      );
}

Widget panel({required Widget child, Color color = card, VoidCallback? onTap, double pad = 16}) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: EdgeInsets.all(pad), child: child)),
      ),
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
    context, MaterialPageRoute(builder: (_) => const SharePage()));

class Home extends StatelessWidget {
  const Home({super.key});

  Widget tile(BuildContext context, String label, String hint, IconData icon, Color color,
          Color ink, Widget page) =>
      Expanded(
        child: panel(
          color: color,
          pad: 20,
          onTap: () => openPage(context, link.connected ? const SharePage() : page),
          child: Column(children: [
            Icon(icon, size: 48, color: ink),
            const SizedBox(height: 10),
            Text(label, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: ink)),
            Text(hint, style: TextStyle(fontSize: 12, color: ink)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Shell(
        title: 'K-Share',
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Image.asset('assets/icon/app_icon.png', height: 170),
          const SizedBox(height: 8),
          const Text('Share Anything. Anywhere Nearby.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 16)),
          const SizedBox(height: 22),
          ListenableBuilder(
            listenable: link,
            builder: (context, _) => panel(
              onTap: link.connected ? () => openPage(context, const SharePage()) : null,
              child: Row(children: [
                Icon(link.connected ? Icons.check_circle : Icons.wifi_tethering, color: gold),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(link.connected
                        ? 'Connected. Tap to open sharing'
                        : 'Not connected. Use the same Wi-Fi or hotspot')),
                if (link.connected) const Icon(Icons.chevron_right),
              ]),
            ),
          ),
          Row(children: [
            tile(context, 'Send', 'Connect to a phone', Icons.send_rounded, purple, Colors.white,
                const JoinPage()),
            const SizedBox(width: 12),
            tile(context, 'Receive', 'Show my code', Icons.download_rounded, gold, dark,
                const HostPage()),
          ]),
          const SizedBox(height: 24),
          const Text('Kainuwa Digital Africa',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
        ]),
      );
}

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
              color: ip.text == a ? purple : card,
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

class SharePage extends StatefulWidget {
  const SharePage({super.key});
  @override
  State<SharePage> createState() => _ShareState();
}

class _ShareState extends State<SharePage> {
  final selected = <String>{};
  final sizes = <String, int>{};
  Directory dir = Directory(root);
  List<FileSystemEntity> entries = [];

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    open(dir);
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    super.dispose();
  }

  String nameOf(FileSystemEntity e) => e.path.split('/').last;

  void toggle(String path, bool on) =>
      setState(() => on ? selected.add(path) : selected.remove(path));

  Future<void> open(Directory d) async {
    try {
      final list = await d.list().where((e) => !nameOf(e).startsWith('.')).toList();
      list.sort((a, b) {
        if ((a is Directory) != (b is Directory)) return a is Directory ? -1 : 1;
        return nameOf(a).toLowerCase().compareTo(nameOf(b).toLowerCase());
      });
      for (final f in list.whereType<File>()) {
        sizes[f.path] = (await f.stat()).size;
      }
      if (mounted) {
        setState(() {
          dir = d;
          entries = list;
        });
      }
    } catch (_) {
      snack('Cannot open this folder.');
    }
  }

  void snack(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void selectAll() {
    final files = [for (final e in entries) if (e is File) e.path];
    setState(() {
      files.every(selected.contains) ? selected.removeAll(files) : selected.addAll(files);
    });
  }

  Future<void> send() async {
    try {
      final items = await expand(selected);
      if (items.isEmpty) return snack('There are no files in that selection.');
      await link.send(items);
    } catch (e) {
      snack('Could not send: $e');
    }
  }

  Widget meter(Meter m) => m.value == null
      ? const SizedBox.shrink()
      : panel(
          child: Row(children: [
            SizedBox(
              width: 64,
              height: 64,
              child: Stack(fit: StackFit.expand, children: [
                CircularProgressIndicator(
                    value: m.value, color: gold, backgroundColor: purple, strokeWidth: 6),
                Center(child: Text('${(m.value! * 100).floor()}%')),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(m.text, maxLines: 3, overflow: TextOverflow.ellipsis)),
          ]),
        );

  Widget fileIcon(String name) {
    final ext = name.split('.').last.toLowerCase();
    bool any(String list) => list.split(' ').contains(ext);
    final icon = any('jpg jpeg png gif webp heic')
        ? Icons.image
        : any('mp4 mkv mov avi 3gp webm')
            ? Icons.movie
            : any('mp3 m4a wav aac ogg opus')
                ? Icons.music_note
                : any('apk apks xapk')
                    ? Icons.android
                    : any('zip rar 7z')
                        ? Icons.folder_zip
                        : Icons.description;
    return CircleAvatar(backgroundColor: purple, child: Icon(icon, color: Colors.white));
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: dir.path == root,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) open(dir.parent);
        },
        child: Shell(
          title: dir.path == root ? 'Share Files' : nameOf(dir),
          actions: [
            IconButton(
                tooltip: 'Select all', onPressed: selectAll, icon: const Icon(Icons.select_all)),
          ],
          body: Column(children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                itemCount: entries.length,
                itemBuilder: (_, i) {
                  final e = entries[i];
                  if (e is Directory) {
                    return panel(
                        pad: 0,
                        child: ListTile(
                        leading: const Icon(Icons.folder, size: 40, color: gold),
                        title: Text(nameOf(e)),
                        trailing: Checkbox(
                            value: selected.contains(e.path),
                            onChanged: (v) => toggle(e.path, v!)),
                        onTap: () => open(e)));
                  }
                  return panel(
                      pad: 0,
                      child: CheckboxListTile(
                      secondary: fileIcon(nameOf(e)),
                      title: Text(nameOf(e)),
                      subtitle: Text(sizeText(sizes[e.path] ?? 0)),
                      value: selected.contains(e.path),
                      onChanged: (v) => toggle(e.path, v!)));
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: ListenableBuilder(
                  listenable: link,
                  builder: (context, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Icon(link.connected ? Icons.check_circle : Icons.link_off, color: gold),
                          const SizedBox(width: 8),
                          Expanded(child: Text(link.note)),
                          if (link.connected)
                            TextButton(
                                onPressed: link.disconnect, child: const Text('Disconnect')),
                        ]),
                        meter(link.out),
                        meter(link.into),
                        if (link.out.value != null || link.into.value != null)
                          OutlinedButton(onPressed: link.cancel, child: const Text('Cancel')),
                        FilledButton(
                            onPressed: link.connected && !link.sending && selected.isNotEmpty
                                ? send
                                : null,
                            child: Text('Send ${selected.length} item(s)')),
                      ]),
                ),
              ),
            ),
          ]),
        ),
      );
}
