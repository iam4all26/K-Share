import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';

const port = 45870;
const block = 1024 * 1024;
const saveDir = '/storage/emulated/0/K-Share';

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

  Future<Uint8List> take(int n, [int seconds = 30]) async {
    final out = BytesBuilder(copy: false);
    while (out.length < n) {
      final c = await next(seconds);
      final need = n - out.length;
      if (c.length > need) {
        unread(c.sublist(need));
        out.add(c.sublist(0, need));
      } else {
        out.add(c);
      }
    }
    return out.takeBytes();
  }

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

String sizeText(int b) {
  if (b < 1024) return '$b B';
  if (b < block) return '${(b / 1024).toStringAsFixed(0)} KB';
  if (b < 1024 * block) return '${(b / block).toStringAsFixed(1)} MB';
  return '${(b / block / 1024).toStringAsFixed(2)} GB';
}


const _groups = {
  'kshare-images': 'jpg jpeg png gif webp heic bmp',
  'kshare-videos': 'mp4 mkv mov avi 3gp webm',
  'kshare-audio': 'mp3 m4a wav aac ogg opus flac amr',
  'kshare-documents': 'pdf doc docx xls xlsx ppt pptx txt csv epub',
  'kshare-zips': 'zip rar 7z tar gz',
  'kshare-apks': 'apk apks xapk',
};

/// Single files are grouped by type. Sent folders keep their structure.
String _folderFor(List<String> parents, String name) {
  if (parents.isNotEmpty) return [saveDir, 'kshare-folders', ...parents].join('/');
  final ext = name.split('.').last.toLowerCase();
  for (final g in _groups.entries) {
    if (g.value.split(' ').contains(ext)) return '$saveDir/${g.key}';
  }
  return '$saveDir/kshare-others';
}

/// Progress of one direction.
class Meter {
  double? value;
  String text = '', name = '', path = '';
  int done = 0, total = 0, index = 0, count = 0, fileDone = 0, fileSize = 0;
  double speed = 0;
  final _clock = Stopwatch()..start();
  int _ms = 0, _done = 0;

  void start() {
    _ms = _clock.elapsedMilliseconds;
    _done = 0;
    done = 0;
    speed = 0;
    name = '';
    path = '';
    value = 0;
  }

  bool update(String verb, String name, int done, int total) {
    this.name = name;
    this.done = done;
    this.total = total;
    final ms = _clock.elapsedMilliseconds;
    if (ms - _ms < 400 && done < total) return false;
    speed = (done - _done) / block / ((ms - _ms + 1) / 1000);
    _ms = ms;
    _done = done;
    value = total == 0 ? 1 : done / total;
    text = '$verb $name\n${sizeText(done)} of ${sizeText(total)} at ${speed.toStringAsFixed(1)} MB/s';
    return true;
  }
}

class _Incoming {
  _Incoming(this.files) : total = files.fold<int>(0, (a, f) => a + (f['s'] as int));
  final List<Map<String, dynamic>> files;
  final int total;
  int index = 0, left = 0, done = 0;
  String dir = '', name = '';
  File? part;
  RandomAccessFile? out;
  final paths = <String>[];
}

const _header = 1, _data = 2, _ack = 3, _bye = 4;

/// One connection that both phones send and receive over.
class Link extends ChangeNotifier {
  Socket? _socket;
  ServerSocket? _server;
  Future<void> _tail = Future.value();
  Completer<void>? _waiting;
  Future<bool> Function(String from)? approve;
  String code = '', note = '';
  String? _host, _trusted;
  String _hostCode = '';
  bool connected = false, sending = false, _asking = false;
  int _wrong = 0;
  final out = Meter(), into = Meter();
  void Function(bool sent, List<String> paths, int size)? onDone;

  Future<void> host() async {
    if (_server != null) return;
    code = (100000 + Random.secure().nextInt(900000)).toString();
    _wrong = 0;
    _host = null;
    _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _server!.listen(_accept);
  }

  Future<void> stopHosting() async {
    final s = _server;
    _server = null;
    _trusted = null;
    await s?.close();
  }

  Future<void> _accept(Socket s) async {
    s.done.ignore();
    final r = Reader(s);
    try {
      final from = s.remoteAddress.address;
      final hello = jsonDecode(await r.line(10)) as Map<String, dynamic>;
      if (hello['probe'] == true) {
        s.write('KSHARE\n');
        await s.flush();
        await s.close();
      } else if (hello['code'] != code) {
        s.write('BADCODE\n');
        await s.flush();
        if (++_wrong >= 5) await stopHosting();
      } else {
        if (from != _trusted) {
          if (connected || _asking || approve == null) return s.destroy();
          _asking = true;
          final ok = await approve!(from);
          _asking = false;
          if (!ok) {
            s.write('NO\n');
            await s.flush();
            return s.destroy();
          }
          _trusted = from;
        }
        if (_socket != null) _drop(_socket!);
        s.write('OK\n');
        await s.flush();
        _attach(s, r);
        return;
      }
      s.destroy();
    } catch (_) {
      _asking = false;
      s.destroy();
    }
  }

  /// Returns null on success, otherwise the reason.
  Future<String?> join(String address, String code) async {
    Socket? s;
    try {
      await stopHosting();
      s = await Socket.connect(address, port, timeout: const Duration(seconds: 8));
      s.done.ignore();
      final r = Reader(s);
      s.write('${jsonEncode({'code': code})}\n');
      final answer = await r.line(60);
      if (answer != 'OK') {
        s.destroy();
        return answer == 'BADCODE' ? 'Wrong code. Check the other phone.' : 'The other phone declined.';
      }
      _host = address;
      _hostCode = code;
      _attach(s, r);
      return null;
    } catch (e) {
      s?.destroy();
      return 'Could not connect: $e';
    }
  }

  void _attach(Socket s, Reader r) {
    _socket = s;
    _tail = Future.value();
    connected = true;
    note = 'Connected. Either phone can send.';
    notifyListeners();
    _read(s, r);
  }

  /// Writes are queued so that data and replies never mix.
  Future<void> _frame(Socket s, int type, List<int> body) {
    final frame = Uint8List(5 + body.length)..[0] = type;
    ByteData.sublistView(frame).setUint32(1, body.length);
    frame.setRange(5, frame.length, body);
    return _tail = _tail.then((_) async {
      if (!identical(s, _socket)) throw const SocketException('Connection closed');
      s.add(frame);
      await s.flush();
    });
  }

  Future<void> _read(Socket s, Reader r) async {
    _Incoming? job;
    var goodbye = false;

    // Finishes complete files and opens the next one.
    Future<void> advance() async {
      final j = job!;
      while (j.left == 0) {
        if (j.out != null) {
          await j.out!.close();
          j.out = null;
          final saved = _freeFile(j.dir, j.name).path;
          await j.part!.rename(saved);
          j.paths.add(saved);
          j.part = null;
        }
        if (j.index == j.files.length) {
          job = null;
          into.value = null;
          note = 'Received ${j.files.length} file(s), ${sizeText(j.total)}, into the K-Share folder.';
          onDone?.call(false, j.paths, j.total);
          notifyListeners();
          _frame(s, _ack, const []).ignore();
          return;
        }
        final f = j.files[j.index++];
        final parts = _safeParts(f['n'] as String);
        j.name = parts.isEmpty ? 'file' : parts.removeLast();
        j.dir = _folderFor(parts, j.name);
        await Directory(j.dir).create(recursive: true);
        j.left = f['s'] as int;
        j.part = File('${j.dir}/.${j.name}.part');
        j.out = await j.part!.open(mode: FileMode.write);
      }
    }

    try {
      while (true) {
        final h = await r.take(5, 86400);
        final length = ByteData.sublistView(h).getUint32(1);
        if (length > 4 * block) throw const FormatException('Frame too big');
        final body = await r.take(length);
        if (h[0] == _header) {
          final list = (jsonDecode(utf8.decode(body)) as List).cast<Map<String, dynamic>>();
          job = _Incoming(list);
          into.start();
          await advance();
        } else if (h[0] == _data && job != null) {
          final j = job!;
          if (body.length > j.left) throw const FormatException('Too much data');
          await j.out!.writeFrom(body);
          j.left -= body.length;
          j.done += body.length;
          into
            ..index = j.index
            ..count = j.files.length
            ..fileSize = j.files[j.index - 1]['s'] as int
            ..fileDone = into.fileSize - j.left;
          if (into.update('Receiving', j.name, j.done, j.total)) notifyListeners();
          await advance();
        } else if (h[0] == _ack) {
          if (_waiting?.isCompleted == false) _waiting!.complete();
        } else if (h[0] == _bye) {
          goodbye = true;
          break;
        }
      }
    } catch (_) {
      // The connection ended.
    } finally {
      try {
        await job?.out?.close();
        await job?.part?.delete();
      } catch (_) {}
      if (identical(s, _socket)) {
        _drop(s);
        if (goodbye) {
          _host = null;
          await stopHosting();
        } else {
          await _rejoin();
        }
      }
    }
  }

  void _drop(Socket s) {
    if (!identical(s, _socket)) return;
    _socket = null;
    connected = false;
    into.value = null;
    note = 'Disconnected.';
    s.destroy();
    if (_waiting?.isCompleted == false) {
      _waiting!.completeError(const SocketException('Connection closed'));
    }
    notifyListeners();
  }

  /// The phone that joined reconnects once; the other one is still listening.
  Future<void> _rejoin() async {
    final h = _host;
    if (h != null) await join(h, _hostCode);
  }

  Future<void> disconnect() async {
    final s = _socket;
    _host = null;
    if (s != null) {
      try {
        await _frame(s, _bye, const []).timeout(const Duration(seconds: 2));
      } catch (_) {}
      _drop(s);
    }
    await stopHosting();
  }

  Future<void> cancel() async {
    final s = _socket;
    if (s == null) return;
    _drop(s);
    note = 'Cancelled.';
    await _rejoin();
  }

  Future<void> send(Map<String, String> items) async {
    final s = _socket;
    if (s == null || sending) return;
    sending = true;
    out.start();
    notifyListeners();
    try {
      final files = [for (final p in items.keys) File(p)];
      final names = items.values.toList();
      final sizes = [for (final f in files) await f.length()];
      final total = sizes.fold<int>(0, (a, b) => a + b);
      final ack = (_waiting = Completer<void>()).future;
      ack.ignore();
      await _frame(s, _header, utf8.encode(jsonEncode([
        for (var i = 0; i < files.length; i++) {'n': names[i], 's': sizes[i]}
      ])));
      var done = 0;
      final buffer = Uint8List(block);
      for (var i = 0; i < files.length; i++) {
        final input = await files[i].open();
        try {
          var left = sizes[i];
          while (left > 0) {
            final n = await input.readInto(buffer, 0, min(block, left));
            if (n <= 0) throw FileSystemException('File changed while sending', files[i].path);
            await _frame(s, _data, Uint8List.sublistView(buffer, 0, n));
            left -= n;
            done += n;
            out
              ..index = i + 1
              ..count = files.length
              ..path = files[i].path
              ..fileSize = sizes[i]
              ..fileDone = sizes[i] - left;
            if (out.update('Sending', names[i], done, total)) notifyListeners();
          }
        } finally {
          await input.close();
        }
      }
      await ack.timeout(const Duration(seconds: 60));
      note = 'Sent ${files.length} file(s), ${sizeText(total)}.';
      onDone?.call(true, items.keys.toList(), total);
    } catch (e) {
      if (identical(s, _socket)) {
        _drop(s);
        note = 'Could not send: $e';
        await _rejoin();
      }
    }
    sending = false;
    out.value = null;
    notifyListeners();
  }
}

/// Saves one uploaded stream into the K-Share folders and returns the path.
Future<String> saveStream(String raw, Stream<List<int>> data, int length) async {
  final parts = _safeParts(raw);
  final name = parts.isEmpty ? 'file' : parts.last;
  final dir = _folderFor(const [], name);
  await Directory(dir).create(recursive: true);
  final part = File('$dir/.$name.${DateTime.now().microsecondsSinceEpoch}.part');
  final sink = part.openWrite();
  try {
    await sink.addStream(data);
    await sink.close();
    if (length >= 0 && await part.length() != length) {
      throw const FileSystemException('Upload was cut short');
    }
    return (await part.rename(_freeFile(dir, name).path)).path;
  } catch (_) {
    await sink.close().catchError((_) {});
    if (await part.exists()) await part.delete();
    rethrow;
  }
}
