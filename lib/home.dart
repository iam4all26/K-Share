import 'dart:io';
import 'package:flutter/material.dart';
import 'package:kshare_apps/kshare_apps.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'main.dart';
import 'transfer.dart';

const _types = {
  'Videos': 'mp4 mkv mov avi 3gp webm',
  'Photos': 'jpg jpeg png gif webp heic',
  'Audio': 'mp3 m4a wav aac ogg opus flac amr',
  'Docs': 'pdf doc docx xls xlsx ppt pptx txt csv epub zip rar 7z apk',
};

String _name(String path) => path.split('/').last;

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final selected = <String>{};
  final sizes = <String, int>{};
  final found = <String, List<String>>{for (final k in _types.keys) k: <String>[]};
  Directory dir = Directory(root);
  List<FileSystemEntity> entries = [];
  bool allowed = false, scanning = false, loadingApps = true;
  List<Map> apps = [];
  final appNames = <String, String>{};
  final thumbs = <String, Future<Object?>>{};

  Future<void> loadApps() async {
    try {
      final list = await installedApps();
      list.sort((a, b) =>
          (a['name'] as String).toLowerCase().compareTo((b['name'] as String).toLowerCase()));
      for (final a in list) {
        appNames[a['path'] as String] = '${a['name']}.apk';
        sizes[a['path'] as String] = a['size'] as int;
      }
      apps = list;
    } catch (_) {
      snack('Could not list apps.');
    }
    if (mounted) setState(() => loadingApps = false);
  }

  Widget appsTab() {
    if (apps.isEmpty) return Center(child: Text(loadingApps ? 'Loading apps' : 'No apps found'));
    return ListView.builder(
      itemCount: apps.length,
      itemBuilder: (_, i) {
        final a = apps[i];
        final path = a['path'] as String;
        final split = a['split'] as bool;
        return CheckboxListTile(
          secondary: Image.memory(a['icon'], width: 44, height: 44, gaplessPlayback: true),
          title: Text(a['name'] as String),
          subtitle: Text(split ? 'Split app, cannot be shared yet' : sizeText(a['size'] as int)),
          value: selected.contains(path),
          onChanged: split ? null : (v) => toggle(path, v!),
        );
      },
    );
  }

  Widget preview(String path, IconData icon) {
    final fallback = CircleAvatar(backgroundColor: purple, child: Icon(icon, color: Colors.white));
    final ext = path.split('.').last.toLowerCase();
    Widget? image;
    if (_types['Photos']!.split(' ').contains(ext)) {
      image = Image.file(File(path),
          fit: BoxFit.cover, cacheWidth: 144, errorBuilder: (_, __, ___) => fallback);
    } else if (_types['Videos']!.split(' ').contains(ext)) {
      image = FutureBuilder<Object?>(
        future: thumbs.putIfAbsent(path, () => videoThumbnail(path)),
        builder: (_, s) => s.data == null
            ? fallback
            : Image.memory(s.data as dynamic, fit: BoxFit.cover, gaplessPlayback: true),
      );
    }
    return image == null
        ? fallback
        : ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 48, height: 48, child: image));
  }

  @override
  void initState() {
    super.initState();
    link.addListener(keepAwake);
    load();
  }

  void keepAwake() => WakelockPlus.toggle(enable: link.connected);

  Future<void> load() async {
    final ok = await Permission.manageExternalStorage.request().isGranted ||
        await Permission.storage.request().isGranted;
    if (!mounted) return;
    setState(() => allowed = ok);
    if (!ok) return;
    open(dir);
    scan();
    loadApps();
  }

  Future<void> scan() async {
    if (scanning) return;
    setState(() => scanning = true);
    for (final l in found.values) {
      l.clear();
    }
    final queue = [Directory(root)];
    while (queue.isNotEmpty) {
      try {
        await for (final e in queue.removeLast().list(followLinks: false)) {
          final n = _name(e.path);
          if (n.startsWith('.') || e.path == '$root/Android') continue;
          if (e is Directory) queue.add(e);
          if (e is! File) continue;
          final ext = n.split('.').last.toLowerCase();
          for (final t in _types.entries) {
            if (t.value.split(' ').contains(ext)) {
              sizes[e.path] = (await e.stat()).size;
              found[t.key]!.add(e.path);
            }
          }
        }
      } catch (_) {
        // Folder cannot be read.
      }
    }
    for (final l in found.values) {
      l.sort((a, b) => _name(a).toLowerCase().compareTo(_name(b).toLowerCase()));
    }
    if (mounted) setState(() => scanning = false);
  }

  Future<void> open(Directory d) async {
    try {
      final list = await d.list().where((e) => !_name(e.path).startsWith('.')).toList();
      list.sort((a, b) {
        if ((a is Directory) != (b is Directory)) return a is Directory ? -1 : 1;
        return _name(a.path).toLowerCase().compareTo(_name(b.path).toLowerCase());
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

  void snack(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  void toggle(String path, bool on) =>
      setState(() => on ? selected.add(path) : selected.remove(path));

  Future<void> send() async {
    try {
      final items = await expand(selected);
      for (final p in items.keys.toList()) {
        final name = appNames[p];
        if (name != null) items[p] = name;
      }
      if (items.isEmpty) return snack('There are no files in that selection.');
      await link.send(items);
    } catch (e) {
      snack('Could not send: $e');
    }
  }

  Widget fileTile(String path, IconData icon) => CheckboxListTile(
        secondary: preview(path, icon),
        title: Text(_name(path), maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(sizeText(sizes[path] ?? 0)),
        value: selected.contains(path),
        onChanged: (v) => toggle(path, v!),
      );

  Widget category(String key, IconData icon) {
    final list = found[key]!;
    if (list.isEmpty) return Center(child: Text(scanning ? 'Searching' : 'Nothing found'));
    return ListView.builder(
        itemCount: list.length, itemBuilder: (_, i) => fileTile(list[i], icon));
  }

  Widget videos() {
    final folders = <String, List<String>>{};
    for (final p in found['Videos']!) {
      folders.putIfAbsent(File(p).parent.path, () => []).add(p);
    }
    if (folders.isEmpty) return Center(child: Text(scanning ? 'Searching' : 'No videos'));
    return ListView(children: [
      for (final f in folders.entries)
        ExpansionTile(
          leading: const Icon(Icons.folder, color: gold),
          title: Text(_name(f.key)),
          subtitle: Text('${f.value.length} video(s)'),
          children: [for (final p in f.value) fileTile(p, Icons.movie)],
        ),
    ]);
  }

  Widget files() => ListView(children: [
        if (dir.path != root)
          ListTile(
              leading: const Icon(Icons.arrow_upward),
              title: Text('Back from ${_name(dir.path)}'),
              onTap: () => open(dir.parent)),
        for (final e in entries)
          if (e is Directory)
            ListTile(
                leading: const Icon(Icons.folder, size: 40, color: gold),
                title: Text(_name(e.path)),
                trailing: Checkbox(
                    value: selected.contains(e.path), onChanged: (v) => toggle(e.path, v!)),
                onTap: () => open(e))
          else
            fileTile(e.path, Icons.description),
      ]);

  Widget meter(Meter m) => m.value == null
      ? const SizedBox.shrink()
      : Column(children: [
          LinearProgressIndicator(value: m.value, color: gold, minHeight: 6),
          Text(m.text, textAlign: TextAlign.center),
          const SizedBox(height: 8),
        ]);

  Widget statusBar() {
    final bytes = selected.fold<int>(0, (a, p) => a + (sizes[p] ?? 0));
    if (!link.connected && selected.isEmpty) return const SizedBox.shrink();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
                child: Text(link.connected
                    ? link.note
                    : '${selected.length} selected, ${sizeText(bytes)}')),
            if (selected.isNotEmpty)
              TextButton(onPressed: () => setState(selected.clear), child: const Text('Clear')),
            if (link.connected)
              TextButton(onPressed: link.disconnect, child: const Text('Disconnect')),
          ]),
          meter(link.out),
          meter(link.into),
          if (link.out.value != null || link.into.value != null)
            TextButton(onPressed: link.cancel, child: const Text('Cancel transfer')),
          if (link.connected)
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                  onPressed: selected.isEmpty || link.sending ? null : send,
                  child: Text('Send ${selected.length} item(s), ${sizeText(bytes)}')),
            ),
        ]),
      ),
    );
  }

  @override
  void dispose() {
    link.removeListener(keepAwake);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 6,
        child: ListenableBuilder(
          listenable: link,
          builder: (context, _) => Scaffold(
            appBar: AppBar(
              title: const Text('K-Share'),
              actions: [
                IconButton(
                    tooltip: 'Refresh',
                    onPressed: allowed ? () { open(dir); scan(); loadApps(); } : load,
                    icon: const Icon(Icons.refresh)),
                PopupMenuButton<ThemeMode>(
                  tooltip: 'Theme',
                  icon: const Icon(Icons.brightness_6),
                  initialValue: themeMode.value,
                  onSelected: setTheme,
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: ThemeMode.system, child: Text('System')),
                    PopupMenuItem(value: ThemeMode.light, child: Text('Light')),
                    PopupMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                  ],
                ),
              ],
              bottom: const TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
                Tab(text: 'Apps'),
                Tab(text: 'Videos'),
                Tab(text: 'Photos'),
                Tab(text: 'Audio'),
                Tab(text: 'Docs'),
                Tab(text: 'Files'),
              ]),
            ),
            body: allowed
                ? TabBarView(children: [
                    appsTab(),
                    videos(),
                    category('Photos', Icons.image),
                    category('Audio', Icons.music_note),
                    category('Docs', Icons.description),
                    files(),
                  ])
                : Center(
                    child: FilledButton(onPressed: load, child: const Text('Allow file access'))),
            floatingActionButton: link.connected
                ? null
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    FloatingActionButton.extended(
                        heroTag: 'send',
                        backgroundColor: purple,
                        foregroundColor: Colors.white,
                        onPressed: () => openPage(context, const JoinPage()),
                        icon: const Icon(Icons.send_rounded),
                        label: const Text('Send')),
                    const SizedBox(height: 10),
                    FloatingActionButton.extended(
                        heroTag: 'receive',
                        backgroundColor: gold,
                        foregroundColor: dark,
                        onPressed: () => openPage(context, const HostPage()),
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Receive')),
                  ]),
            bottomNavigationBar: statusBar(),
          ),
        ),
      );
}
