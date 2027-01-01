import 'dart:io';
import 'package:flutter/material.dart';
import 'package:kshare_apps/kshare_apps.dart';
import 'library.dart';
import 'main.dart';
import 'ui.dart';
import 'viewer.dart';
import 'transfer.dart';
import 'widgets.dart';

const sorts = ['Newest', 'Oldest', 'Name A-Z', 'Name Z-A', 'Largest', 'Smallest'];

List<Item> sorted(Iterable<Item> items, String by) {
  int name(Item a, Item b) => a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return items.toList()
    ..sort((a, b) => switch (by) {
          'Oldest' => a.date.compareTo(b.date),
          'Name A-Z' => name(a, b),
          'Name Z-A' => name(b, a),
          'Largest' => b.size.compareTo(a.size),
          'Smallest' => a.size.compareTo(b.size),
          _ => b.date.compareTo(a.date),
        });
}

String dayName(DateTime d) {
  final now = DateTime.now();
  final days = DateTime.utc(now.year, now.month, now.day)
      .difference(DateTime.utc(d.year, d.month, d.day))
      .inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return '${d.day}/${d.month}/${d.year}';
}

/// Every category on one swipeable screen.
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, this.tab = 0, this.query = '', this.folder, this.kind});
  final int tab;
  final String query;
  final String? folder, kind;
  @override
  State<LibraryPage> createState() => _LibraryState();
}

class FolderPage extends LibraryPage {
  const FolderPage(String kind, String folder, {super.key}) : super(kind: kind, folder: folder);
}

class _LibraryState extends State<LibraryPage> with TickerProviderStateMixin {
  // Pages: Apps, Photos, Albums, Videos, Folders, Music, 8 document types, Files
  static const docs = {
    'All': '',
    'PDF': 'pdf',
    'Word': 'doc docx',
    'Excel': 'xls xlsx csv',
    'Slides': 'ppt pptx',
    'Text': 'txt epub',
    'ZIP': 'zip rar 7z',
    'APK': 'apk',
  };
  static const names = ['Apps', 'Photos', 'Videos', 'Music', 'Documents', 'Files'];
  static const first = [0, 1, 3, 5, 6, 14];
  static const groupOf = [0, 1, 1, 2, 2, 3, 4, 4, 4, 4, 4, 4, 4, 4, 5];
  late final controller = TabController(length: 15, vsync: this, initialIndex: widget.tab);
  late final top = TabController(length: 6, vsync: this, initialIndex: groupOf[widget.tab]);
  late final docTabs = TabController(length: 8, vsync: this);
  String sort = 'Newest';
  late String query = widget.query;

  @override
  void initState() {
    super.initState();
    top.index; // create the controllers now, not in dispose
    docTabs.index;
    controller.addListener(() {
      top.animateTo(groupOf[controller.index]);
      final doc = controller.index - 6;
      if (doc >= 0 && doc < 8) docTabs.animateTo(doc);
      setState(() {});
    });
  }

  @override
  void dispose() {
    controller.dispose();
    top.dispose();
    docTabs.dispose();
    super.dispose();
  }

  /// Tap opens the photo. Once something is selected, tap selects instead.
  Widget pick(String path, int size, Widget child) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (library.selected.isEmpty) {
          openMedia(context, path, [for (final i in items('Photos')) i.path]);
        } else {
          library.toggle(path, size);
        }
      },
      onLongPress: () => library.toggle(path, size),
      child: child);

  // Sorting thousands of files is done once, not on every tap.
  final _sorted = <String, ((List<Item>, String, String), List<Item>)>{};
  List<Item>? _grouped;
  Map<String, List<Item>> _groups = {};

  List<Item> items(String kind) {
    final source = library.files[kind] ?? const <Item>[];
    final key = (source, sort, query);
    final saved = _sorted[kind];
    if (saved != null && saved.$1 == key) return saved.$2;
    final text = query.toLowerCase();
    final list = sorted(
        source.where((i) =>
            (widget.folder == null || File(i.path).parent.path == widget.folder) &&
            (text.isEmpty || i.name.toLowerCase().contains(text))),
        sort);
    _sorted[kind] = (key, list);
    return list;
  }

  void tapRow(Item i, String kind) =>
      openAny(context, i.path, [for (final x in items(kind)) x.path]);

  Widget row(Item i, String kind) => ListTile(
        leading: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 52, height: 52, child: preview(i.path))),
        title: Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${sizeText(i.size)}, ${dayName(i.date)}'),
        trailing: IconButton(
            onPressed: () => library.toggle(i.path, i.size),
            icon: tick(library.selected.containsKey(i.path))),
        onTap: () => tapRow(i, kind),
      );

  Widget photos(List<Item> list) {
    if (!identical(list, _grouped)) {
      final dated = sort == 'Newest' || sort == 'Oldest';
      _groups = {};
      for (final i in list) {
        _groups.putIfAbsent(dated ? dayName(i.date) : sort, () => []).add(i);
      }
      _grouped = list;
    }
    final groups = _groups;
    return CustomScrollView(slivers: [
      for (final g in groups.entries) ...[
        SliverToBoxAdapter(
            child: ListTile(
                title: Text('${g.key}, ${g.value.length} items'),
                trailing: TextButton(
                    onPressed: () => library.selectAll(g.value),
                    child: const Text('Select all')))),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4, mainAxisSpacing: 5, crossAxisSpacing: 5),
            itemCount: g.value.length,
            itemBuilder: (_, n) {
              final i = g.value[n];
              final on = library.selected.containsKey(i.path);
              return pick(
                  i.path,
                  i.size,
                  Container(
                    foregroundDecoration: on
                        ? BoxDecoration(
                            border: Border.all(color: purple, width: 3),
                            borderRadius: BorderRadius.circular(10))
                        : null,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(fit: StackFit.expand, children: [
                        preview(i.path),
                        Positioned(
                            top: 0,
                            right: 0,
                            child: GestureDetector(
                                onTap: () => library.toggle(i.path, i.size),
                                child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(on ? Icons.check_circle : Icons.circle_outlined,
                                        size: 20, color: on ? purple : Colors.white)))),
                      ]),
                    ),
                  ));
            },
          ),
        ),
      ],
    ]);
  }

  Widget videos(List<Item> list) => ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
        itemCount: list.length,
        itemBuilder: (_, n) {
          final i = list[n];
          return InkWell(
            onTap: () => tapRow(i, 'Videos'),
            onLongPress: () => library.toggle(i.path, i.size),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                      width: 88,
                      height: 88,
                      child: Stack(fit: StackFit.expand, children: [
                        preview(i.path),
                        const Icon(Icons.play_circle_fill, size: 30, color: Colors.white70),
                      ])),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(i.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    FutureBuilder<int?>(
                        future: library.durations
                            .putIfAbsent(i.path, () => videoDuration(i.path)),
                        builder: (_, s) {
                          final ms = s.data;
                          final length = ms == null
                              ? ''
                              : '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}, ';
                          return Text('$length${sizeText(i.size)}',
                              style: const TextStyle(fontSize: 11.5, color: Colors.grey));
                        }),
                    Text('${dayName(i.date)}, ${i.path.split('.').last.toUpperCase()}',
                        style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                  ]),
                ),
                IconButton(
                    onPressed: () => library.toggle(i.path, i.size),
                    icon: tick(library.selected.containsKey(i.path))),
              ]),
            ),
          );
        },
      );

  Widget folders(String kind, List<Item> list) {
    final map = <String, List<Item>>{};
    for (final i in list) {
      map.putIfAbsent(File(i.path).parent.path, () => []).add(i);
    }
    return ListView(children: [
      for (final f in map.entries)
        ListTile(
          leading: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(width: 60, height: 60, child: preview(f.value.first.path))),
          title: Text(f.key.split('/').last),
          subtitle: Text('${f.value.length} items'),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => FolderPage(kind, f.key))),
        ),
    ]);
  }

  Widget apps() => GridView.builder(
        padding: const EdgeInsets.all(8),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 5, mainAxisSpacing: 6, crossAxisSpacing: 6, childAspectRatio: .66),
        itemCount: library.apps.length,
        itemBuilder: (_, n) {
          final a = library.apps[n];
          final path = a['path'] as String;
          final split = a['split'] as bool;
          final on = library.selected.containsKey(path);
          return Opacity(
            opacity: split ? .45 : 1,
            child: Material(
              color: surface(context),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: on ? purple : Colors.transparent, width: 2)),
              child: InkWell(
                onTap: split ? null : () => library.toggle(path, a['size'] as int),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Image.memory(a['icon'], width: 38, height: 38, gaplessPlayback: true),
                  const SizedBox(height: 6),
                  Text(a['name'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10)),
                  Text(split ? 'Split app' : sizeText(a['size'] as int),
                      style: const TextStyle(fontSize: 9, color: Colors.grey)),
                ]),
              ),
            ),
          );
        },
      );

  Widget listOf(String kind, Widget Function(List<Item>) build) {
    final list = items(kind);
    if (list.isEmpty) {
      return Center(child: Text(library.scanning ? 'Searching' : 'Nothing found'));
    }
    return build(list);
  }

  Widget rows(List<Item> list, String kind) =>
      ListView.builder(
          padding: const EdgeInsets.only(bottom: 90),
          itemCount: list.length,
          itemBuilder: (_, n) => row(list[n], kind));

  Widget page(int i) => switch (i) {
        0 => apps(),
        1 => listOf('Photos', photos),
        2 => listOf('Photos', (l) => folders('Photos', l)),
        3 => listOf('Videos', videos),
        4 => listOf('Videos', (l) => folders('Videos', l)),
        5 => listOf('Music', (l) => rows(l, 'Music')),
        >= 6 && < 14 => documents(docs.values.elementAt(i - 6)),
        _ => const FilesView(),
      };

  Widget documents(String types) {
    final wanted = types.split(' ');
    final list = items('Documents')
        .where((i) => types.isEmpty || wanted.contains(i.name.split('.').last.toLowerCase()))
        .toList();
    if (list.isEmpty) {
      return Center(child: Text(library.scanning ? 'Searching' : 'Nothing found'));
    }
    return rows(list, 'Documents');
  }

  PopupMenuButton<String> sortButton() => PopupMenuButton<String>(
        icon: const Icon(Icons.sort_rounded),
        initialValue: sort,
        onSelected: (v) => setState(() => sort = v),
        itemBuilder: (_) => [for (final s in sorts) PopupMenuItem(value: s, child: Text(s))],
      );

  @override
  Widget build(BuildContext context) {
    if (widget.folder != null) {
      return Scaffold(
        appBar: header(widget.folder!.split('/').last, actions: [sortButton()]),
        body: ListenableBuilder(
            listenable: library,
            builder: (_, __) =>
                listOf(widget.kind!, widget.kind == 'Photos' ? photos : videos)),
        bottomNavigationBar: const SendBar(),
      );
    }
    final n = controller.index;
    return Scaffold(
      appBar: header(
        'Library',
        actions: [sortButton()],
        bottom: TabBar(
          controller: top,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: gold,
          indicatorWeight: 3,
          dividerColor: Colors.transparent,
          onTap: (i) => controller.animateTo(first[i]),
          tabs: [for (final name in names) Tab(text: name)],
        ),
      ),
      body: Column(children: [
        if (n >= 1 && n <= 4)
          Row(children: [
            for (final (i, label) in (n <= 2
                ? [(1, 'All photos'), (2, 'Albums')]
                : [(3, 'All videos'), (4, 'Folders')]))
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        backgroundColor: n == i ? purple : purple.withAlpha(28),
                        foregroundColor:
                            n == i ? Colors.white : Theme.of(context).colorScheme.onSurface),
                    onPressed: () => controller.animateTo(i),
                    child: Text(label),
                  ),
                ),
              ),
          ]),
        if (n >= 6 && n < 14)
          Container(
            height: 42,
            margin: const EdgeInsets.fromLTRB(8, 10, 8, 4),
            child: TabBar(
              controller: docTabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicator:
                  BoxDecoration(color: purple, borderRadius: BorderRadius.circular(30)),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelColor: Colors.white,
              unselectedLabelColor: Theme.of(context).colorScheme.onSurface,
              onTap: (i) => controller.animateTo(6 + i),
              tabs: [for (final name in docs.keys) Tab(text: name)],
            ),
          ),
        Expanded(
          child: ListenableBuilder(
            listenable: library,
            builder: (_, __) => TabBarView(
                controller: controller, children: [for (var i = 0; i < 15; i++) page(i)]),
          ),
        ),
      ]),
      floatingActionButton:
          library.selected.isEmpty && !link.connected ? floating(context) : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      bottomNavigationBar: const SendBar(),
    );
  }
}

/// Folder browser; whole folders can be selected.
class FilesView extends StatefulWidget {
  const FilesView({super.key});
  @override
  State<FilesView> createState() => _FilesState();
}

class _FilesState extends State<FilesView> with AutomaticKeepAliveClientMixin {
  String path = root;
  List<(FileSystemEntity, int)> list = [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    open(root);
  }

  Future<void> open(String next) async {
    try {
      final all = await Directory(next)
          .list()
          .where((e) => !e.path.split('/').last.startsWith('.'))
          .toList();
      all.sort((a, b) {
        if ((a is Directory) != (b is Directory)) return a is Directory ? -1 : 1;
        return a.path.toLowerCase().compareTo(b.path.toLowerCase());
      });
      final read = [for (final e in all) (e, e is File ? (await e.stat()).size : 0)];
      if (mounted) {
        setState(() {
          path = next;
          list = read;
        });
      }
    } catch (_) {
      // Folder cannot be opened.
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return PopScope(
      canPop: path == root,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) open(Directory(path).parent.path);
      },
      child: ListenableBuilder(
        listenable: library,
        builder: (context, _) => ListView(padding: const EdgeInsets.only(bottom: 90), children: [
          if (path != root)
            ListTile(
                leading: const Icon(Icons.arrow_upward_rounded),
                title: Text(path.split('/').last),
                onTap: () => open(Directory(path).parent.path)),
          for (final (e, size) in list)
            ListTile(
              leading: Icon(e is Directory ? Icons.folder_rounded : Icons.description_rounded,
                  size: 34, color: e is Directory ? gold : purple),
              title: Text(e.path.split('/').last),
              subtitle: e is File ? Text(sizeText(size)) : null,
              trailing: IconButton(
                  onPressed: () => library.toggle(e.path, size),
                  icon: tick(library.selected.containsKey(e.path))),
              onTap: e is Directory
                  ? () => open(e.path)
                  : () => openAny(context, e.path, [for (final x in list) x.$1.path]),
            ),
        ]),
      ),
    );
  }
}
