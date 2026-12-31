import 'dart:io';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'category.dart';
import 'library.dart';
import 'main.dart';
import 'screens.dart';
import 'transfer.dart';
import 'widgets.dart';

void go(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final ok = await Permission.manageExternalStorage.request().isGranted ||
        await Permission.storage.request().isGranted;
    if (ok) await library.load();
  }

  Widget card({required Widget child, VoidCallback? onTap}) => Material(
        color: surface(context),
        elevation: 2,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: child),
      );

  Widget category(String name, IconData icon) => card(
        onTap: () => go(context, name == 'Files' ? const FilesPage() : CategoryPage(name)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 34, color: purple),
          const SizedBox(height: 8),
          Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ]),
      );

  Widget actions() => Row(children: [
        for (final (label, icon, bg, fg, page) in [
          ('Send', Icons.send_rounded, purple, Colors.white, const JoinPage() as Widget),
          ('Receive', Icons.download_rounded, gold, dark, const HostPage()),
        ])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: bg, foregroundColor: fg),
                onPressed: () => openPage(context, page),
                icon: Icon(icon),
                label: Text(label),
              ),
            ),
          ),
      ]);

  Widget storageCard() {
    final s = library.storage;
    if (s == null) return const SizedBox.shrink();
    final used = s[0] - s[1];
    final part = used / s[0];
    return card(
      onTap: () => go(context, const FilesPage()),
      child: ListTile(
        contentPadding: const EdgeInsets.all(14),
        leading: Stack(alignment: Alignment.center, children: [
          CircularProgressIndicator(
              value: part, color: gold, backgroundColor: purple.withAlpha(60), strokeWidth: 6),
          Text('${(part * 100).round()}%', style: const TextStyle(fontSize: 10)),
        ]),
        title: const Text('Internal Storage'),
        subtitle: Text('${sizeText(used)} / ${sizeText(s[0])}'),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }

  Widget home() => ListView(padding: const EdgeInsets.all(16), children: [
        Image.asset('assets/icon/app_icon.png', height: 150),
        const Text('Share More. Faster. Anywhere.',
            textAlign: TextAlign.center,
            style: TextStyle(fontStyle: FontStyle.italic, fontWeight: FontWeight.w600)),
        const SizedBox(height: 14),
        TextField(
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => go(context, CategoryPage('Search', query: v)),
            decoration: const InputDecoration(
                hintText: 'Search files...', prefixIcon: Icon(Icons.search))),
        const SizedBox(height: 14),
        GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: [
              category('Apps', Icons.apps),
              category('Photos', Icons.image),
              category('Videos', Icons.smart_display),
              category('Music', Icons.music_note),
              category('Documents', Icons.description),
              category('Files', Icons.folder),
            ]),
        const SizedBox(height: 14),
        storageCard(),
        const SizedBox(height: 14),
        actions(),
      ]);

  Widget transfer() {
    final busy = [link.out, link.into].where((m) => m.value != null).toList();
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(link.note.isEmpty ? 'Not connected' : link.note, textAlign: TextAlign.center),
      for (final m in busy) ...[
        const SizedBox(height: 24),
        Center(child: ring(m, 170)),
        const SizedBox(height: 14),
        Text(m.text, textAlign: TextAlign.center),
      ],
      const SizedBox(height: 24),
      if (busy.isNotEmpty) OutlinedButton(onPressed: link.cancel, child: const Text('Cancel')),
      if (link.connected)
        TextButton(onPressed: link.disconnect, child: const Text('Disconnect'))
      else
        actions(),
    ]);
  }

  Widget more() => ListView(children: [
        const ListTile(title: Text('Appearance')),
        for (final m in ThemeMode.values)
          ListTile(
              title: Text(const ['System', 'Light', 'Dark'][m.index]),
              trailing: themeMode.value == m ? const Icon(Icons.check, color: purple) : null,
              onTap: () async {
                await setTheme(m);
                if (mounted) setState(() {});
              }),
        const Divider(),
        const ListTile(
            leading: Icon(Icons.wifi_tethering),
            title: Text('Use hotspot'),
            subtitle: Text('1. Turn on the hotspot on one phone.\n'
                '2. Connect the other phone to it.\n'
                '3. Tap Receive on one and Send on the other.')),
        const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('About K-Share'),
            subtitle: Text('Kainuwa Digital Africa')),
      ]);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([library, link]),
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: const Text('K-Share'), actions: [
            IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
          ]),
          body: [home, transfer, () => HistoryView(key: ValueKey(library.history.length)), more][tab](),
          bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
            if (tab != 1) const SendBar(),
            NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
                NavigationDestination(icon: Icon(Icons.swap_horiz), label: 'Transfer'),
                NavigationDestination(icon: Icon(Icons.history), label: 'History'),
                NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
              ],
            ),
          ]),
        ),
      );
}

/// Folder browser; whole folders can be selected.
class FilesPage extends StatefulWidget {
  const FilesPage({super.key, this.path = root});
  final String path;
  @override
  State<FilesPage> createState() => _FilesState();
}

class _FilesState extends State<FilesPage> {
  late final Future<List<(FileSystemEntity, int)>> list = read();

  Future<List<(FileSystemEntity, int)>> read() async {
    final all = await Directory(widget.path)
        .list()
        .where((e) => !e.path.split('/').last.startsWith('.'))
        .toList();
    all.sort((a, b) {
      if ((a is Directory) != (b is Directory)) return a is Directory ? -1 : 1;
      return a.path.toLowerCase().compareTo(b.path.toLowerCase());
    });
    return [for (final e in all) (e, e is File ? (await e.stat()).size : 0)];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(widget.path == root ? 'Files' : widget.path.split('/').last)),
        body: FutureBuilder(
          future: list,
          builder: (_, s) => s.data == null
              ? Center(child: Text(s.hasError ? 'Cannot open this folder' : 'Loading'))
              : ListenableBuilder(
                  listenable: library,
                  builder: (context, _) => ListView(children: [
                    for (final (e, size) in s.data!)
                      ListTile(
                        leading: Icon(e is Directory ? Icons.folder : Icons.description,
                            color: e is Directory ? gold : purple),
                        title: Text(e.path.split('/').last),
                        subtitle: e is File ? Text(sizeText(size)) : null,
                        trailing: IconButton(
                            onPressed: () => library.toggle(e.path, size),
                            icon: tick(library.selected.containsKey(e.path))),
                        onTap: e is Directory
                            ? () => go(context, FilesPage(path: e.path))
                            : () => library.toggle(e.path, size),
                      ),
                  ]),
                ),
        ),
        bottomNavigationBar: const SendBar(),
      );
}
