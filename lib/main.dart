import 'dart:io';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'transfer.dart';

const purple = Color(0xFF7351FF);
const gold = Color(0xFFF6C101);
const dark = Color(0xFF0B0B14);
const root = '/storage/emulated/0';
final link = Link();

void main() => runApp(MaterialApp(
      title: 'K-Share',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: dark,
        appBarTheme: const AppBarTheme(backgroundColor: dark),
        colorScheme: ColorScheme.fromSeed(seedColor: purple, brightness: Brightness.dark)
            .copyWith(primary: purple, onPrimary: Colors.white, secondary: gold),
      ),
      home: const Home(),
    ));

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

  Widget tile(BuildContext context, String label, IconData icon, Color bg, Color fg, Widget page) =>
      Expanded(
        child: FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: bg,
              foregroundColor: fg,
              padding: const EdgeInsets.symmetric(vertical: 36),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))),
          onPressed: () => openPage(context, link.connected ? const SharePage() : page),
          child: Column(children: [Icon(icon, size: 40), const SizedBox(height: 8), Text(label)]),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('K-Share')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Image.asset('assets/icon/app_icon.png', height: 180),
          const SizedBox(height: 24),
          Row(children: [
            tile(context, 'Send', Icons.send_rounded, purple, Colors.white, const JoinPage()),
            const SizedBox(width: 14),
            tile(context, 'Receive', Icons.download_rounded, gold, dark, const HostPage()),
          ]),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: link,
            builder: (context, _) => link.connected
                ? FilledButton.tonalIcon(
                    onPressed: () => openPage(context, const SharePage()),
                    icon: const Icon(Icons.check_circle),
                    label: const Text('Connected. Open sharing'))
                : const Text(
                    'Tap Receive on one phone and Send on the other. Once connected, both can send.',
                    textAlign: TextAlign.center),
          ),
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
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Receive')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Text('Connection code', textAlign: TextAlign.center),
          Text(link.code,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 48, color: gold, fontWeight: FontWeight.bold)),
          const Text('IP address', textAlign: TextAlign.center),
          for (final a in addresses)
            Text(a, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24)),
          const SizedBox(height: 24),
          Text(problem.isEmpty ? 'Waiting for the other phone' : problem,
              textAlign: TextAlign.center),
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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Connect')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          TextButton.icon(
              onPressed: searching ? null : search,
              icon: const Icon(Icons.wifi_find),
              label: Text(searching ? 'Searching' : 'Find phones')),
          for (final a in found)
            ListTile(
                leading: const Icon(Icons.phone_android, color: gold),
                title: Text(a),
                onTap: () => setState(() => ip.text = a)),
          TextField(
              controller: ip,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Other phone IP')),
          TextField(
              controller: code,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Code')),
          const SizedBox(height: 16),
          FilledButton(onPressed: connecting ? null : connect, child: const Text('Connect')),
          const SizedBox(height: 16),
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

  List<Widget> meter(Meter m) => [
        if (m.value != null) ...[
          LinearProgressIndicator(value: m.value, color: gold, minHeight: 6),
          Text(m.text, textAlign: TextAlign.center),
          const SizedBox(height: 8),
        ]
      ];

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: dir.path == root,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) open(dir.parent);
        },
        child: Scaffold(
          appBar: AppBar(title: Text(dir.path == root ? 'Share files' : nameOf(dir)), actions: [
            IconButton(
                tooltip: 'Select all', onPressed: selectAll, icon: const Icon(Icons.select_all)),
          ]),
          body: Column(children: [
            Expanded(
              child: ListView.builder(
                itemCount: entries.length,
                itemBuilder: (_, i) {
                  final e = entries[i];
                  if (e is Directory) {
                    return ListTile(
                        leading: const Icon(Icons.folder, color: gold),
                        title: Text(nameOf(e)),
                        trailing: Checkbox(
                            value: selected.contains(e.path),
                            onChanged: (v) => toggle(e.path, v!)),
                        onTap: () => open(e));
                  }
                  return CheckboxListTile(
                      title: Text(nameOf(e)),
                      subtitle: Text(sizeText(sizes[e.path] ?? 0)),
                      value: selected.contains(e.path),
                      onChanged: (v) => toggle(e.path, v!));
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
                        ...meter(link.out),
                        ...meter(link.into),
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
