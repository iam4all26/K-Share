import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:kshare_apps/kshare_apps.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'main.dart';
import 'screens.dart';
import 'transfer.dart';

const kinds = {
  'Photos': 'jpg jpeg png gif webp heic',
  'Videos': 'mp4 mkv mov avi 3gp webm',
  'Music': 'mp3 m4a wav aac ogg opus flac amr',
  'Documents': 'pdf doc docx xls xlsx ppt pptx txt csv epub zip rar 7z apk',
};

class Item {
  Item(this.path, this.size, this.date);
  final String path;
  final int size;
  final DateTime date;
  String get name => path.split('/').last;
}

class Record {
  Record(this.sent, this.paths, this.size, this.time);
  final bool sent;
  final List<String> paths;
  final int size;
  final DateTime time;
  Map<String, Object> toJson() =>
      {'sent': sent, 'paths': paths, 'size': size, 'time': time.millisecondsSinceEpoch};
  static Record fromJson(Map j) => Record(j['sent'], (j['paths'] as List).cast<String>(),
      j['size'], DateTime.fromMillisecondsSinceEpoch(j['time']));
}

/// Files, apps and the current selection, shared by all screens.
class Library extends ChangeNotifier {
  final files = <String, List<Item>>{for (final k in kinds.keys) k: <Item>[]};
  final selected = <String, int>{};
  final appNames = <String, String>{};
  final thumbs = <String, Future<Object?>>{};
  List<Map> apps = [];
  final durations = <String, Future<int?>>{};
  List<int>? storage;
  List<Record> history = [];
  bool scanning = false, _receiving = false, _busy = false;

  Future<void> _save() async => (await SharedPreferences.getInstance())
      .setString('history', jsonEncode(history));

  Future<void> loadHistory() async {
    final text = (await SharedPreferences.getInstance()).getString('history');
    if (text == null) return;
    history = [for (final j in jsonDecode(text) as List) Record.fromJson(j)];
    notifyListeners();
  }

  void remove(Record r) {
    history.remove(r);
    _save();
    notifyListeners();
  }

  Library() {
    loadHistory();
    link.onDone = (sent, paths, size) {
      if (paths.isEmpty) return;
      history.insert(0, Record(sent, List.of(paths), size, DateTime.now()));
      _save();
      notifyListeners();
    };
    link.addListener(() {
      final busy = link.out.value != null || link.into.value != null;
      if (busy && !_busy && !TransferPage.open) {
        navigator.currentState?.push(MaterialPageRoute(builder: (_) => const TransferPage()));
      }
      _busy = busy;
      WakelockPlus.toggle(enable: link.connected);
      final now = link.into.value != null;
      if (_receiving && !now) load();
      _receiving = now;
    });
  }

  int get bytes => selected.values.fold(0, (a, b) => a + b);

  void toggle(String path, int size) {
    selected.containsKey(path) ? selected.remove(path) : selected[path] = size;
    notifyListeners();
  }

  void clear() {
    selected.clear();
    notifyListeners();
  }

  Future<void> load() async {
    if (scanning) return;
    scanning = true;
    notifyListeners();
    final found = <String, List<Item>>{for (final k in kinds.keys) k: <Item>[]};
    final queue = [Directory(root)];
    while (queue.isNotEmpty) {
      try {
        await for (final e in queue.removeLast().list(followLinks: false)) {
          final name = e.path.split('/').last;
          if (name.startsWith('.') || e.path == '$root/Android') continue;
          if (e is Directory) queue.add(e);
          if (e is! File) continue;
          final ext = name.split('.').last.toLowerCase();
          for (final k in kinds.entries) {
            if (k.value.split(' ').contains(ext)) {
              final s = await e.stat();
              found[k.key]!.add(Item(e.path, s.size, s.modified));
            }
          }
        }
      } catch (_) {
        // Folder cannot be read.
      }
    }
    files.addAll(found);
    try {
      storage = await storageSpace();
      apps = await installedApps();
      apps.sort((a, b) =>
          (a['name'] as String).toLowerCase().compareTo((b['name'] as String).toLowerCase()));
      for (final a in apps) {
        appNames[a['path'] as String] = '${a['name']}.apk';
      }
    } catch (_) {
      // Apps or storage are unavailable on this phone.
    }
    scanning = false;
    notifyListeners();
  }

  Future<void> send() async {
    final items = await expand(selected.keys);
    for (final p in items.keys.toList()) {
      final name = appNames[p];
      if (name != null) items[p] = name;
    }
    if (items.isNotEmpty) await link.send(items);
  }
}

final library = Library();
