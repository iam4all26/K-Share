import 'dart:io';
import 'package:flutter/material.dart';
import 'package:kshare_apps/kshare_apps.dart';
import 'library.dart';
import 'main.dart';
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

/// One category, one folder of a category, or search results.
class CategoryPage extends StatefulWidget {
  const CategoryPage(this.kind, {super.key, this.folder, this.query = ''});
  final String kind;
  final String? folder;
  final String query;
  @override
  State<CategoryPage> createState() => _CategoryState();
}

class _CategoryState extends State<CategoryPage> {
  String sort = 'Newest';
  late String query = widget.query;
  bool byFolder = false;

  Widget pick(String path, int size, Widget child) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => library.toggle(path, size),
      child: child);

  List<Item> get items {
    final all = widget.kind == 'Search'
        ? library.files.values.expand((l) => l)
        : library.files[widget.kind] ?? <Item>[];
    return sorted(
        all.where((i) =>
            (widget.folder == null || File(i.path).parent.path == widget.folder) &&
            i.name.toLowerCase().contains(query.toLowerCase())),
        sort);
  }

  Widget row(Item i) => ListTile(
        leading: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 52, height: 52, child: preview(i.path))),
        title: Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${sizeText(i.size)}, ${dayName(i.date)}'),
        trailing: tick(library.selected.containsKey(i.path)),
        onTap: () => library.toggle(i.path, i.size),
      );

  Widget photos(List<Item> list) {
    final groups = <String, List<Item>>{};
    final dated = sort == 'Newest' || sort == 'Oldest';
    for (final i in list) {
      groups.putIfAbsent(dated ? dayName(i.date) : sort, () => []).add(i);
    }
    return CustomScrollView(slivers: [
      for (final g in groups.entries) ...[
        SliverToBoxAdapter(
            child: ListTile(
                title: Text('${g.key}, ${g.value.length} items'),
                trailing: TextButton(
                    onPressed: () {
                      for (final i in g.value) {
                        if (!library.selected.containsKey(i.path)) library.toggle(i.path, i.size);
                      }
                    },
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
                        if (on) Positioned(top: 4, right: 4, child: tick(true)),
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
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: list.length,
        itemBuilder: (_, n) {
          final i = list[n];
          return pick(
              i.path,
              i.size,
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: 170,
                    child: Stack(fit: StackFit.expand, children: [
                      preview(i.path),
                      const Icon(Icons.play_circle_fill, size: 56, color: Colors.white70),
                      Positioned(
                          right: 10,
                          bottom: 44,
                          child: FutureBuilder<int?>(
                              future: library.durations
                                  .putIfAbsent(i.path, () => videoDuration(i.path)),
                              builder: (_, s) => s.data == null
                                  ? const SizedBox.shrink()
                                  : Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                          color: Colors.black87,
                                          borderRadius: BorderRadius.circular(8)),
                                      child: Text(
                                          '${s.data! ~/ 60000}:${(s.data! ~/ 1000 % 60).toString().padLeft(2, '0')}',
                                          style: const TextStyle(color: Colors.white))))),
                      Positioned(
                          top: 10, right: 10, child: tick(library.selected.containsKey(i.path))),
                      Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: ColoredBox(
                              color: Colors.black54,
                              child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Text('${i.name}  ${sizeText(i.size)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.white))))),
                    ]),
                  ),
                ),
              ));
        },
      );

  Widget folders(List<Item> list) {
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
              MaterialPageRoute(builder: (_) => CategoryPage(widget.kind, folder: f.key))),
        ),
    ]);
  }

  Widget apps() => GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: .85),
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
                  Image.memory(a['icon'], width: 52, height: 52, gaplessPlayback: true),
                  const SizedBox(height: 8),
                  Text(a['name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(split ? 'Split app' : sizeText(a['size'] as int),
                      style: const TextStyle(fontSize: 12)),
                ]),
              ),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final toggles = widget.folder == null &&
        (widget.kind == 'Photos' || widget.kind == 'Videos');
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.folder?.split('/').last ?? widget.kind),
        actions: [
          if (widget.kind != 'Apps')
            PopupMenuButton<String>(
              icon: const Icon(Icons.sort),
              initialValue: sort,
              onSelected: (v) => setState(() => sort = v),
              itemBuilder: (_) =>
                  [for (final s in sorts) PopupMenuItem(value: s, child: Text(s))],
            ),
        ],
      ),
      body: Column(children: [
        if (widget.kind != 'Apps')
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: TextFormField(
                initialValue: query,
                onChanged: (v) => setState(() => query = v),
                decoration: const InputDecoration(
                    hintText: 'Search', prefixIcon: Icon(Icons.search), isDense: true)),
          ),
        if (toggles)
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text('All ${widget.kind.toLowerCase()}')),
              ButtonSegment(
                  value: true, label: Text(widget.kind == 'Photos' ? 'Albums' : 'Folders')),
            ],
            selected: {byFolder},
            onSelectionChanged: (v) => setState(() => byFolder = v.first),
          ),
        Expanded(
          child: ListenableBuilder(
            listenable: library,
            builder: (context, _) {
              if (widget.kind == 'Apps') return apps();
              final list = items;
              if (list.isEmpty) {
                return Center(child: Text(library.scanning ? 'Searching' : 'Nothing found'));
              }
              if (byFolder) return folders(list);
              if (widget.kind == 'Photos') return photos(list);
              if (widget.kind == 'Videos') return videos(list);
              return ListView.builder(
                  itemCount: list.length, itemBuilder: (_, n) => row(list[n]));
            },
          ),
        ),
      ]),
      bottomNavigationBar: const SendBar(),
    );
  }
}
