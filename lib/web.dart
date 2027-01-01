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

const webPort = 45871;

/// A small web server for a PC browser, active while the PC screen is open.
class WebShare extends ChangeNotifier {
  HttpServer? _server;
  String code = '', note = 'Waiting for the computer';
  int _wrong = 0;
  List<(String, String)> _shared = []; // path, name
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
      final items = await expand(library.selected.keys);
      _shared = [
        for (final e in items.entries)
          (e.key, library.appNames[e.key] ?? e.value.split('/').last)
      ];
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode([
        for (final (p, name) in _shared) {'name': name, 'size': File(p).lengthSync()}
      ]));
      _say('Computer connected');
    } else if (path == '/get') {
      final i = int.tryParse(r.uri.queryParameters['i'] ?? '') ?? -1;
      if (i < 0 || i >= _shared.length) {
        res.statusCode = HttpStatus.notFound;
      } else {
        final (p, name) = _shared[i];
        final file = File(p);
        final size = await file.length();
        res.headers
          ..contentType = ContentType.binary
          ..contentLength = size
          ..set('content-disposition',
              "attachment; filename*=UTF-8''${Uri.encodeComponent(name)}");
        _say('Sending $name');
        await res.addStream(file.openRead());
        link.onDone?.call(true, [p], size);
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

  @override
  Widget build(BuildContext context) => Scaffold(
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
