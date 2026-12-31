import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const port = 45870;
const block = 1024 * 1024;
const saveDir = '/storage/emulated/0/Download/K-Share';

typedef Progress = void Function(String name, int done, int total);

/// Reads header lines and raw bytes from one socket, with backpressure.
class Reader {
  Reader(Stream<Uint8List> s) : _it = StreamIterator(s);
  final StreamIterator<Uint8List> _it;
  Uint8List _rest = Uint8List(0);

  Future<Uint8List> next([int seconds = 30]) async {
    if (_rest.isNotEmpty) {
      final r = _rest;
      _rest = Uint8List(0);
      return r;
    }
    if (!await _it.moveNext().timeout(Duration(seconds: seconds))) {
      throw const SocketException('Connection closed');
    }
    return _it.current;
  }

  void unread(Uint8List b) => _rest = b;

  Future<String> line([int seconds = 30]) async {
    final out = BytesBuilder();
    while (true) {
      final c = await next(seconds);
      final i = c.indexOf(10);
      out.add(i < 0 ? c : c.sublist(0, i));
      if (out.length > 4 * block) throw const FormatException('Header too big');
      if (i >= 0) {
        unread(c.sublist(i + 1));
        return utf8.decode(out.takeBytes());
      }
    }
  }
}

Future<List<String>> localAddresses() async {
  final list = await NetworkInterface.list(type: InternetAddressType.IPv4);
  return [
    for (final n in list)
      if (!n.name.startsWith('rmnet') && !n.name.startsWith('ccmni'))
        for (final a in n.addresses) a.address
  ];
}

/// Asks every address on the local subnet whether K-Share is receiving there.
Future<List<String>> findReceivers() async {
  final own = await localAddresses();
  final hosts = <String>{
    for (final a in own)
      for (var i = 1; i < 255; i++) '${a.substring(0, a.lastIndexOf('.'))}.$i'
  }..removeAll(own);
  final list = hosts.toList();
  final found = <String>[];
  Future<void> probe(String host) async {
    Socket? s;
    try {
      s = await Socket.connect(host, port, timeout: const Duration(milliseconds: 900));
      s.done.ignore();
      s.write('{"probe":true}\n');
      await s.flush();
      if (await Reader(s).line(2) == 'KSHARE') found.add(host);
    } catch (_) {
      // Nothing is receiving at this address.
    } finally {
      s?.destroy();
    }
  }

  for (var i = 0; i < list.length; i += 48) {
    await Future.wait(list.skip(i).take(48).map(probe));
  }
  return found;
}

String _safeName(String raw) {
  var n = raw.replaceAll(RegExp(r'[\x00-\x1f:*?"<>|]'), '_');
  if (n.isEmpty || n == '.' || n == '..') n = 'file';
  return n;
}

/// Cleans each part of a relative path, so nothing can escape the save folder.
List<String> _safeParts(String raw) =>
    [for (final p in raw.split(RegExp(r'[/\\]'))) if (p.isNotEmpty) _safeName(p)];

File _freeFile(String dir, String name) {
  final dot = name.lastIndexOf('.');
  final base = dot > 0 ? name.substring(0, dot) : name;
  final ext = dot > 0 ? name.substring(dot) : '';
  var f = File('$dir/$name');
  for (var i = 1; f.existsSync(); i++) {
    f = File('$dir/$base ($i)$ext');
  }
  return f;
}

class Cancel {
  bool cancelled = false;
  Socket? socket;
  void cancel() {
    cancelled = true;
    socket?.destroy();
  }
}

class Receiver {
  Receiver({required this.approve, required this.onProgress, required this.onStatus});
  final Future<bool> Function(String from, int count, int bytes) approve;
  final Progress onProgress;
  final void Function(String) onStatus;
  final code = (100000 + Random.secure().nextInt(900000)).toString();
  ServerSocket? _server;
  Socket? _active;
  int _wrong = 0;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _active?.destroy();
  }

  Future<void> start() async {
    await Directory(saveDir).create(recursive: true);
    _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _server!.listen(_handle);
  }

  Future<void> stop() async {
    _active?.destroy();
    await _server?.close();
  }

  Future<void> _handle(Socket s) async {
    s.done.ignore();
    final r = Reader(s);
    final String from;
    final Map<String, dynamic> head;
    try {
      from = s.remoteAddress.address;
      head = jsonDecode(await r.line(10)) as Map<String, dynamic>;
      if (head['probe'] == true) {
        s.write('KSHARE\n');
        await s.flush();
        await s.close();
        s.destroy();
        return;
      }
    } catch (_) {
      s.destroy();
      return;
    }
    if (_active != null) {
      s.destroy();
      return;
    }
    _active = s;
    _cancelled = false;
    File? part;
    RandomAccessFile? out;
    try {
      if (head['code'] != code) {
        s.write('BADCODE\n');
        await s.flush();
        if (++_wrong >= 5) {
          onStatus('Too many wrong codes. Go back and open Receive again.');
          await _server?.close();
        }
        return;
      }
      final files = (head['files'] as List).cast<Map<String, dynamic>>();
      final total = files.fold<int>(0, (a, f) => a + (f['s'] as int));
      if (!await approve('The phone at $from', files.length, total)) {
        s.write('NO\n');
        await s.flush();
        return;
      }
      s.write('OK\n');
      await s.flush();
      var done = 0;
      final clock = Stopwatch()..start();
      for (final f in files) {
        final parts = _safeParts(f['n'] as String);
        final name = parts.isEmpty ? 'file' : parts.removeLast();
        final dir = [saveDir, ...parts].join('/');
        await Directory(dir).create(recursive: true);
        var left = f['s'] as int;
        part = File('$dir/.$name.part');
        out = await part.open(mode: FileMode.write);
        final buf = BytesBuilder(copy: false);
        while (left > 0) {
          var c = await r.next();
          if (c.length > left) {
            r.unread(c.sublist(left));
            c = c.sublist(0, left);
          }
          buf.add(c);
          left -= c.length;
          done += c.length;
          if (buf.length >= block || left == 0) {
            await out!.writeFrom(buf.takeBytes());
            onProgress(name, done, total);
          }
        }
        await out!.close();
        out = null;
        await part.rename(_freeFile(dir, name).path);
        part = null;
      }
      s.write('DONE\n');
      await s.flush();
      final secs = max(clock.elapsedMilliseconds, 1) / 1000;
      onStatus('Saved ${files.length} file(s) to Download/K-Share. '
          'Average ${(total / block / secs).toStringAsFixed(1)} MB/s');
    } catch (e) {
      onStatus(_cancelled ? 'Cancelled.' : 'Transfer failed: $e');
    } finally {
      await out?.close();
      if (part != null && await part.exists()) await part.delete();
      await s.close().catchError((_) {});
      s.destroy();
      _active = null;
    }
  }
}

/// Turns the selection into {path on this phone: path to create on the receiver}.
Future<Map<String, String>> expand(Iterable<String> selected) async {
  final out = <String, String>{};
  final folders = <String>[];
  for (final p in selected) {
    if (await FileSystemEntity.isDirectory(p)) {
      folders.add(p);
    } else {
      out[p] = p.split('/').last;
    }
  }
  for (final d in folders) {
    final base = d.substring(0, d.lastIndexOf('/') + 1);
    await for (final e in Directory(d).list(recursive: true, followLinks: false)) {
      final rel = e.path.substring(base.length);
      if (e is File && !rel.split('/').any((s) => s.startsWith('.'))) out[e.path] = rel;
    }
  }
  return out;
}

Future<String> sendFiles(String host, String code, Map<String, String> items, Progress onProgress, Cancel cancel) async {
  final s = await Socket.connect(host, port, timeout: const Duration(seconds: 8));
  s.done.ignore();
  cancel.socket = s;
  try {
    if (cancel.cancelled) throw const SocketException('Cancelled');
    final r = Reader(s);
    final files = [for (final p in items.keys) File(p)];
    final names = items.values.toList();
    final sizes = [for (final f in files) await f.length()];
    final total = sizes.fold<int>(0, (a, b) => a + b);
    s.write('${jsonEncode({
      'code': code,
      'files': [
        for (var i = 0; i < files.length; i++)
          {'n': names[i], 's': sizes[i]}
      ]
    })}\n');
    await s.flush();
    final answer = await r.line(60);
    if (answer == 'BADCODE') return 'Wrong code. Check the receiving phone.';
    if (answer != 'OK') return 'The receiver declined.';
    var done = 0;
    final clock = Stopwatch()..start();
    final buffer = Uint8List(block);
    for (var i = 0; i < files.length; i++) {
      final name = names[i];
      final input = await files[i].open();
      try {
        var left = sizes[i];
        while (left > 0) {
          if (cancel.cancelled) throw const SocketException('Cancelled');
          final n = await input.readInto(buffer, 0, min(block, left));
          if (n <= 0) throw FileSystemException('File changed while sending', files[i].path);
          s.add(Uint8List.fromList(Uint8List.sublistView(buffer, 0, n)));
          await s.flush();
          left -= n;
          done += n;
          onProgress(name, done, total);
        }
      } finally {
        await input.close();
      }
    }
    if (await r.line(60) != 'DONE') return 'The receiver did not confirm.';
    final secs = max(clock.elapsedMilliseconds, 1) / 1000;
    return 'Sent. Average ${(total / block / secs).toStringAsFixed(1)} MB/s';
  } finally {
    s.destroy();
  }
}
