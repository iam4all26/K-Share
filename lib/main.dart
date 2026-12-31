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

Future<bool> storageAccess() async =>
    await Permission.manageExternalStorage.request().isGranted ||
    await Permission.storage.request().isGranted;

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
          onPressed: () async {
            final ok = await storageAccess();
            if (!context.mounted) return;
            if (!ok) {
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Allow file access to use K-Share.')));
              return;
            }
            Navigator.push(context, MaterialPageRoute(builder: (_) => page));
          },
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
            tile(context, 'Send', Icons.send_rounded, purple, Colors.white, const SendPage()),
            const SizedBox(width: 14),
            tile(context, 'Receive', Icons.download_rounded, gold, dark, const ReceivePage()),
          ]),
          const SizedBox(height: 24),
          const Text(
              'For the fastest transfer, turn on a 5 GHz hotspot on one phone and connect the other to it.',
              textAlign: TextAlign.center),
        ]),
      );
}

mixin ProgressState<T extends StatefulWidget> on State<T> {
  String status = '';
  double? value;
  final _clock = Stopwatch()..start();
  int _lastMs = 0, _lastDone = 0;

  void progress(String name, int done, int total) {
    final ms = _clock.elapsedMilliseconds;
    if ((ms - _lastMs < 400 && done < total) || !mounted) return;
    final speed = (done - _lastDone).clamp(0, total) / block / ((ms - _lastMs + 1) / 1000);
    _lastMs = ms;
    _lastDone = done;
    setState(() {
      value = total == 0 ? 1 : done / total;
      status = '$name\n${sizeText(done)} of ${sizeText(total)}  (${(value! * 100).floor()}%)\n${speed.toStringAsFixed(1)} MB/s';
    });
  }

  void say(String s) {
    if (mounted) setState(() => status = s);
  }

  List<Widget> get progressView => [
        if (value != null) LinearProgressIndicator(value: value, color: gold, minHeight: 8),
        const SizedBox(height: 10),
        Text(status, textAlign: TextAlign.center),
      ];
}

class ReceivePage extends StatefulWidget {
  const ReceivePage({super.key});
  @override
  State<ReceivePage> createState() => _ReceiveState();
}

class _ReceiveState extends State<ReceivePage> with ProgressState {
  late final Receiver receiver =
      Receiver(
      approve: approve,
      onLink: (v) {
        if (!mounted) return;
        setState(() {
          connected = v;
          value = null;
          status = v ? 'Ready to receive files.' : 'Disconnected. Waiting for sender';
        });
      },
      onProgress: progress,
      onStatus: (s) {
        value = null;
        say(s);
      });
  List<String> addresses = [];
  bool connected = false;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    start();
  }

  Future<void> start() async {
    try {
      await receiver.start();
      final a = await localAddresses();
      if (mounted) setState(() => addresses = a);
      say(a.isEmpty ? 'Connect to Wi-Fi or turn on your hotspot, then reopen.' : 'Waiting for sender');
    } catch (e) {
      say('Could not start receiving: $e');
    }
  }

  Future<bool> approve(String from) async {
    if (!mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Allow connection?'),
        content: Text('The phone at $from wants to connect and send files.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Decline')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Accept')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  void dispose() {
    receiver.stop();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Receive')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          if (connected)
            const Text('Connected',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 32, color: gold))
          else ...[
          const Text('Connection code', textAlign: TextAlign.center),
          Text(receiver.code,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 48, color: gold, fontWeight: FontWeight.bold)),
          const Text('IP address', textAlign: TextAlign.center),
          for (final a in addresses)
            Text(a, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24)),
          ],
          const SizedBox(height: 24),
          ...progressView,
          if (value != null && value! < 1)
            TextButton(onPressed: receiver.cancel, child: const Text('Cancel transfer')),
        ]),
      );
}

class SendPage extends StatefulWidget {
  const SendPage({super.key});
  @override
  State<SendPage> createState() => _SendState();
}

class _SendState extends State<SendPage> with ProgressState {
  final ip = TextEditingController(), code = TextEditingController();
  final selected = <String>{};
  Directory dir = Directory(root);
  List<FileSystemEntity> entries = [];
  bool busy = false;
  bool connecting = false;
  final sizes = <String, int>{};

  void refresh() {
    if (mounted) setState(() {});
  }

  Future<void> connect() async {
    setState(() => connecting = true);
    say('Waiting for the receiver to accept');
    final problem = await link.connect(ip.text.trim(), code.text.trim());
    say(problem ?? 'Choose files, then tap Send.');
    if (mounted) setState(() => connecting = false);
  }
  bool searching = false;
  List<String> found = [];

  Future<void> search() async {
    setState(() {
      searching = true;
      found = [];
    });
    List<String> result = [];
    try {
      result = await findReceivers();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      searching = false;
      found = result;
      if (result.length == 1) ip.text = result.first;
    });
    if (!busy) {
      say(result.isEmpty
          ? 'No phone found. Open Receive on the other phone, or type its IP.'
          : 'Enter the code shown on the receiving phone.');
    }
  }

  void selectAll() {
    final files = [for (final e in entries) if (e is File) e.path];
    setState(() {
      files.every(selected.contains) ? selected.removeAll(files) : selected.addAll(files);
    });
  }

  @override
  void initState() {
    super.initState();
    link.addListener(refresh);
    open(dir);
    if (!link.connected) search();
  }

  @override
  void dispose() {
    link.removeListener(refresh);
    WakelockPlus.disable();
    ip.dispose();
    code.dispose();
    super.dispose();
  }

  String nameOf(FileSystemEntity e) => e.path.split('/').last;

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
    } catch (e) {
      say('Cannot open this folder.');
    }
  }

  Future<void> send() async {
    setState(() {
      busy = true;
      value = null;
    });
    WakelockPlus.enable();
    say('Preparing');
    try {
      final items = await expand(selected);
      if (items.isEmpty) {
        say('There are no files in that selection.');
      } else {
        say(await link.send(items, progress));
      }
    } catch (e) {
      say('Could not send: $e');
    }
    WakelockPlus.disable();
    if (mounted) {
      setState(() {
        busy = false;
        value = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !busy && dir.path == root,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && !busy) open(dir.parent);
        },
        child: Scaffold(
          appBar: AppBar(title: Text(dir.path == root ? 'Send' : nameOf(dir)), actions: [
            IconButton(
                tooltip: 'Select all',
                onPressed: busy ? null : selectAll,
                icon: const Icon(Icons.select_all)),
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
                            onChanged: busy
                                ? null
                                : (v) => setState(
                                    () => v! ? selected.add(e.path) : selected.remove(e.path))),
                        onTap: busy ? null : () => open(e));
                  }
                  return CheckboxListTile(
                    title: Text(nameOf(e)),
                    subtitle: Text(sizeText(sizes[e.path] ?? 0)),
                    value: selected.contains(e.path),
                    onChanged: busy
                        ? null
                        : (v) => setState(() => v! ? selected.add(e.path) : selected.remove(e.path)),
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  if (link.connected)
                    Row(children: [
                      const Icon(Icons.check_circle, color: gold),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('Connected')),
                      TextButton(
                          onPressed: busy ? null : link.disconnect, child: const Text('Disconnect')),
                    ])
                  else ...[
                  Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    TextButton.icon(
                        onPressed: searching || busy ? null : search,
                        icon: const Icon(Icons.wifi_find),
                        label: Text(searching ? 'Searching' : 'Find phones')),
                    for (final a in found)
                      ChoiceChip(
                          label: Text(a),
                          selected: ip.text == a,
                          onSelected: busy ? null : (_) => setState(() => ip.text = a)),
                  ]),
                  Row(children: [
                    Expanded(
                        flex: 3,
                        child: TextField(
                            controller: ip,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Receiver IP'))),
                    const SizedBox(width: 12),
                    Expanded(
                        flex: 2,
                        child: TextField(
                            controller: code,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Code'))),
                  ]),
                  ],
                  const SizedBox(height: 10),
                  ...progressView,
                  busy
                      ? OutlinedButton(
                          onPressed: link.cancel, child: const Text('Cancel'))
                      : link.connected
                          ? FilledButton(
                              onPressed: selected.isEmpty ? null : send,
                              child: Text('Send ${selected.length} item(s)'))
                          : FilledButton(
                              onPressed: connecting ? null : connect,
                              child: const Text('Connect')),
                ]),
              ),
            ),
          ]),
        ),
      );
}
