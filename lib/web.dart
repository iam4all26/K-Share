import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'category.dart';
import 'library.dart';
import 'main.dart';
import 'transfer.dart';
import 'ui.dart';
import 'web_page.dart';
import 'widgets.dart';
import 'zip.dart';

const webPort = 45871;

/// A small web server for a PC browser, active while the PC screen is open.
class WebShare extends ChangeNotifier {
  HttpServer? _server;
  String code = '', note = 'Waiting for the computer';
  int _wrong = 0;
  // Each download: name and its files (path, name inside, size). A folder becomes a zip.
  List<(String, List<(String, String, int)>, bool)> _shared = [];
  final _batch = <String>[];
  bool get running => _server != null;

  Future<void> start() async {
    if (running) return;
    code = (100000 + Random.secure().nextInt(900000)).toString();
    _wrong = 0;
    note = 'Waiting for the computer';
    _server = await HttpServer.bind(InternetAddress.anyIPv4, webPort);
    _server!.listen((r) => _handle(r).catchError((_) {}));
    notifyListeners();
  }

  Future<void> stop() async {
    final s = _server;
    _server = null;
    _finish();
    await s?.close(force: true);
    notifyListeners();
  }

  Future<void> _collect() async {
    final list = <(String, List<(String, String, int)>, bool)>[];
    void single(String p, String name) =>
        list.add((name, [(p, name, File(p).lengthSync())], false));
    for (final p in library.selected.keys.toList()) {
      if (!await FileSystemEntity.isDirectory(p)) {
        single(p, library.appNames[p] ?? p.split('/').last);
        continue;
      }
      final entries = [
        for (final e in (await expand([p])).entries) (e.key, e.value, File(e.key).lengthSync())
      ];
      if (entries.isEmpty) continue;
      if (entries.length < 65535 && zipLength(entries) < 0xFFFFFFFF) {
        list.add(('${p.split('/').last}.zip', entries, true));
      } else {
        // Too big for a simple zip: offer the files one by one.
        for (final e in entries) {
          single(e.$1, e.$2.split('/').last);
        }
      }
    }
    _shared = list;
  }

  void _say(String text) {
    note = text;
    notifyListeners();
  }

  void _finish() {
    if (_batch.isEmpty) return;
    final size = _batch.fold<int>(0, (a, p) => a + File(p).lengthSync());
    link.onDone?.call(false, List.of(_batch), size);
    _say('Received ${_batch.length} file(s) from the computer');
    _batch.clear();
    library.load();
  }

  Future<void> _handle(HttpRequest r) async {
    final res = r.response;
    final path = r.uri.path;
    if (path == '/') {
      res.headers.contentType = ContentType.html;
      res.write(webPage);
    } else if (r.uri.queryParameters['code'] != code) {
      res.statusCode = HttpStatus.forbidden;
      await res.close();
      if (++_wrong >= 5) {
        _say('Too many wrong codes. Reopen this screen.');
        await stop();
      }
      return;
    } else if (path == '/list') {
      await _collect();
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode([
        for (final (name, entries, zip) in _shared)
          {'name': name, 'size': zip ? zipLength(entries) : entries.first.$3}
      ]));
      _say('Computer connected');
    } else if (path == '/get') {
      final i = int.tryParse(r.uri.queryParameters['i'] ?? '') ?? -1;
      if (i < 0 || i >= _shared.length) {
        res.statusCode = HttpStatus.notFound;
      } else {
        final (name, entries, zip) = _shared[i];
        final size = zip ? zipLength(entries) : entries.first.$3;
        res.headers
          ..contentType = ContentType.binary
          ..contentLength = size
          ..set('content-disposition',
              "attachment; filename*=UTF-8''${Uri.encodeComponent(name)}");
        _say('Sending $name');
        await res.addStream(zip ? zipStream(entries) : File(entries.first.$1).openRead());
        link.onDone?.call(true, [for (final e in entries) e.$1], size);
        _say('Sent $name');
      }
    } else if (path == '/up' && r.method == 'POST') {
      final name = r.uri.queryParameters['name'] ?? 'file';
      _say('Receiving $name');
      _batch.add(await saveStream(name, r, r.contentLength));
      res.write('ok');
    } else if (path == '/done') {
      _finish();
      res.write('ok');
    } else {
      res.statusCode = HttpStatus.notFound;
    }
    await res.close();
  }
}

final webShare = WebShare();

class PcPage extends StatefulWidget {
  const PcPage({super.key});
  @override
  State<PcPage> createState() => _PcState();
}

class _PcState extends State<PcPage> {
  List<String> addresses = [];
  String problem = '';

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    start();
  }

  Future<void> start() async {
    try {
      await webShare.start();
      final a = await localAddresses();
      if (mounted) setState(() => addresses = a);
    } catch (e) {
      if (mounted) setState(() => problem = 'Could not start: $e');
    }
  }

  @override
  void dispose() {
    webShare.stop();
    WakelockPlus.toggle(enable: link.connected);
    super.dispose();
  }

  Widget box(String label, String value) => Card(
        color: surface(context),
        child: ListTile(
          title: Text(label),
          subtitle: SelectableText(value,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: purple)),
        ),
      );

  Future<void> back() async {
    final yes = await warn(context, 'Disconnect the computer?',
        'Leaving this screen stops any upload or download on the computer.', 'Leave');
    if (yes && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: webShare,
        builder: (context, child) => PopScope(
          // Nothing to lose until a computer has connected.
          canPop: webShare.note == 'Waiting for the computer',
          onPopInvokedWithResult: (popped, _) {
            if (!popped) back();
          },
          child: child!,
        ),
        child: page(context),
      );

  Widget page(BuildContext context) => Scaffold(
        appBar: header('Connect to PC'),
        body: ListenableBuilder(
          listenable: Listenable.merge([webShare, library]),
          builder: (context, _) => ListView(padding: const EdgeInsets.all(20), children: [
            const Icon(Icons.computer_rounded, size: 110, color: purple),
            const Text(
                'Connect the computer to the same Wi-Fi or to this phone\'s hotspot, '
                'then type this address in its browser.',
                textAlign: TextAlign.center),
            const SizedBox(height: 14),
            for (final a in addresses) box('Address', 'http://$a:$webPort'),
            box('Code', webShare.code),
            const SizedBox(height: 10),
            FilledButton(
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const LibraryPage())),
                child: Text('Choose files for the PC (${library.selected.length})')),
            const SizedBox(height: 14),
            Text(problem.isEmpty ? webShare.note : problem, textAlign: TextAlign.center),
            const Text('Keep this screen open while transferring.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: Colors.grey)),
          ]),
        ),
      );
}
