import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';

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

class Receiver {
  Receiver({required this.approve, required this.onProgress, required this.onStatus, required this.onLink});
  final Future<bool> Function(String from) approve;
  final Progress onProgress;
  final void Function(String) onStatus;
  final void Function(bool) onLink;
  final code = (100000 + Random.secure().nextInt(900000)).toString();
  ServerSocket? _server;
  Socket? _active;
  String? _trusted;
  bool _busy = false, _cancelled = false, _asking = false;
  int _wrong = 0;

  Future<void> start() async {
    await Directory(saveDir).create(recursive: true);
    _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _server!.listen(_handle);
  }

  Future<void> stop() async {
    final s = _active;
    _active = null;
    s?.destroy();
    await _server?.close();
  }

  void cancel() {
    _cancelled = true;
    _active?.destroy();
  }

  Future<void> _handle(Socket s) async {
    s.done.ignore();
    final r = Reader(s);
    File? part;
    RandomAccessFile? out;
    try {
      final from = s.remoteAddress.address;
      final hello = jsonDecode(await r.line(10)) as Map<String, dynamic>;
      if (hello['probe'] == true) {
        s.write('KSHARE\n');
        await s.flush();
        await s.close();
        return;
      }
      if (hello['code'] != code) {
        s.write('BADCODE\n');
        await s.flush();
        if (++_wrong >= 5) {
          onStatus('Too many wrong codes. Go back and open Receive again.');
          await _server?.close();
        }
        return;
      }
      if (from != _trusted) {
        if (_busy || _asking) return;
        _asking = true;
        final ok = await approve(from);
        _asking = false;
        if (!ok) {
          s.write('NO\n');
          await s.flush();
          return;
        }
        _trusted = from;
      }
      _active?.destroy();
      _active = s;
      _busy = false;
      s.write('OK\n');
      await s.flush();
      onLink(true);

      while (true) {
        final head = jsonDecode(await r.line(86400)) as Map<String, dynamic>;
        _busy = true;
        _cancelled = false;
        final files = (head['files'] as List).cast<Map<String, dynamic>>();
        final total = files.fold<int>(0, (a, f) => a + (f['s'] as int));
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
        _busy = false;
        s.write('DONE\n');
        await s.flush();
        final secs = max(clock.elapsedMilliseconds, 1) / 1000;
        onStatus('Saved ${files.length} file(s), ${sizeText(total)}, to Download/K-Share. '
            'Average ${(total / block / secs).toStringAsFixed(1)} MB/s');
      }
    } catch (e) {
      if (identical(_active, s) && _busy) {
        onStatus(_cancelled ? 'Cancelled.' : 'Transfer failed: $e');
      }
    } finally {
      await out?.close();
      if (part != null && await part.exists()) await part.delete();
      s.destroy();
      if (identical(_active, s)) {
        _active = null;
        _busy = false;
        onLink(false);
      }
    }
  }
}

String sizeText(int b) {
  if (b < 1024) return '$b B';
  if (b < block) return '${(b / 1024).toStringAsFixed(0)} KB';
  if (b < 1024 * block) return '${(b / block).toStringAsFixed(1)} MB';
  return '${(b / block / 1024).toStringAsFixed(2)} GB';
}

/// The sender's connection. It outlives the Send screen.
class Link extends ChangeNotifier {
  Socket? _socket;
  Completer<String>? _reply;
  String host = '', _code = '';
  bool connected = false, _cancelled = false;

  Future<String> _wait(int seconds) =>
      (_reply = Completer<String>()).future.timeout(Duration(seconds: seconds));

  /// Returns null on success, otherwise the reason.
  Future<String?> connect(String address, String code) async {
    disconnect();
    try {
      final s = await Socket.connect(address, port, timeout: const Duration(seconds: 8));
      _socket = s;
      s.done.ignore();
      s.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter()).listen(
          (line) {
            if (_reply?.isCompleted == false) _reply!.complete(line);
          },
          onDone: () => _lost(s),
          onError: (_) => _lost(s),
          cancelOnError: true);
      final answer = _wait(60);
      s.write('${jsonEncode({'code': code})}\n');
      final a = await answer;
      if (a != 'OK') {
        disconnect();
        return a == 'BADCODE' ? 'Wrong code. Check the receiving phone.' : 'The receiver declined.';
      }
      host = address;
      _code = code;
      connected = true;
      notifyListeners();
      return null;
    } catch (e) {
      disconnect();
      return 'Could not connect: $e';
    }
  }

  void _lost(Socket s) {
    if (!identical(s, _socket)) return;
    if (_reply?.isCompleted == false) {
      _reply!.completeError(const SocketException('Connection closed'));
    }
    disconnect();
  }

  void disconnect() {
    final s = _socket;
    _socket = null;
    connected = false;
    s?.destroy();
    notifyListeners();
  }

  void cancel() {
    _cancelled = true;
    final s = _socket;
    if (s != null) _lost(s);
  }

  Future<String> send(Map<String, String> items, Progress onProgress) async {
    final s = _socket;
    if (s == null) return 'Not connected.';
    _cancelled = false;
    try {
      final files = [for (final p in items.keys) File(p)];
      final names = items.values.toList();
      final sizes = [for (final f in files) await f.length()];
      final total = sizes.fold<int>(0, (a, b) => a + b);
      final answer = _wait(86400);
      answer.ignore();
      s.write('${jsonEncode({
        'files': [
          for (var i = 0; i < files.length; i++) {'n': names[i], 's': sizes[i]}
        ]
      })}\n');
      var done = 0;
      final clock = Stopwatch()..start();
      final buffer = Uint8List(block);
      for (var i = 0; i < files.length; i++) {
        final input = await files[i].open();
        try {
          var left = sizes[i];
          while (left > 0) {
            final n = await input.readInto(buffer, 0, min(block, left));
            if (!identical(s, _socket)) throw const SocketException('Connection closed');
            if (n <= 0) throw FileSystemException('File changed while sending', files[i].path);
            s.add(Uint8List.fromList(Uint8List.sublistView(buffer, 0, n)));
            await s.flush();
            left -= n;
            done += n;
            onProgress(names[i], done, total);
          }
        } finally {
          await input.close();
        }
      }
      if (await answer.timeout(const Duration(seconds: 60)) != 'DONE') {
        throw const SocketException('No confirmation');
      }
      final secs = max(clock.elapsedMilliseconds, 1) / 1000;
      return 'Sent ${sizeText(total)}. Average ${(total / block / secs).toStringAsFixed(1)} MB/s';
    } catch (e) {
      // A half-sent stream cannot be reused, so open a fresh connection.
      final why = _cancelled ? 'Cancelled.' : 'Could not send: $e';
      await connect(host, _code);
      return why;
    }
  }
}
