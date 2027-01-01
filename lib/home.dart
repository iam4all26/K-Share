import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'category.dart';
import 'library.dart';
import 'main.dart';
import 'screens.dart';
import 'settings.dart';
import 'transfer.dart';
import 'ui.dart';
import 'web.dart';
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
  bool? allowed;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final ok = await Permission.manageExternalStorage.request().isGranted ||
        await Permission.storage.request().isGranted;
    if (!mounted) return;
    setState(() => allowed = ok);
    if (ok) await library.load();
  }

  Widget card({required Widget child, VoidCallback? onTap}) => Container(
        decoration: BoxDecoration(
            color: surface(context),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(color: purple.withAlpha(30), blurRadius: 18, offset: const Offset(0, 6))
            ]),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
              borderRadius: BorderRadius.circular(22), onTap: onTap, child: child),
        ),
      );

  Widget storageCard() {
    if (allowed == false) {
      return card(
          onTap: load,
          child: const Padding(
              padding: EdgeInsets.all(18),
              child: Row(children: [
                Icon(Icons.lock_open_rounded, color: purple, size: 34),
                SizedBox(width: 14),
                Expanded(child: Text('Allow file access to see and share your files')),
                Text('Allow',
                    style: TextStyle(color: purple, fontWeight: FontWeight.w700)),
              ])));
    }
    final s = library.storage;
    if (s == null) return card(child: const ListTile(title: Text('Reading storage')));
    final used = s[0] - s[1];
    int sum(String k) => library.totals[k] ?? 0;
    final counting = library.totals.isEmpty;
    final parts = <(String, int, Color)>[
      ('Videos', sum('Videos'), purple),
      ('Photos', sum('Photos'), gold),
      ('Music', sum('Music'), const Color(0xFFFF5C8A)),
      ('Documents', sum('Documents'), const Color(0xFF22B8CF)),
      ('Apps', sum('Apps'), const Color(0xFF37C871)),
    ];
    final other = used - parts.fold<int>(0, (a, p) => a + p.$2);
    parts.add((
      counting ? 'Used' : 'Other',
      other < 0 ? 0 : other,
      const Color(0xFF8E8AA8)
    ));
    if (counting) parts.removeWhere((p) => p.$2 == 0);
    return card(
      onTap: () => go(context, const LibraryPage(tab: 14)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(sizeText(used),
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            Expanded(child: Text('  used of ${sizeText(s[0])}')),
            Text('${(used / s[0] * 100).round()}%',
                style: const TextStyle(color: purple, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ColoredBox(
              color: purple.withAlpha(30),
              child: LayoutBuilder(
                builder: (_, box) => Row(children: [
                  for (final p in parts)
                    Container(height: 14, width: box.maxWidth * p.$2 / s[0], color: p.$3),
                  const Spacer(),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (library.scanning)
            const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text('Analysing your files',
                    style: TextStyle(fontSize: 11, color: Colors.grey))),
          Wrap(spacing: 16, runSpacing: 8, children: [
            for (final p in parts)
              Row(mainAxisSize: MainAxisSize.min, children: [
                CircleAvatar(radius: 4, backgroundColor: p.$3),
                const SizedBox(width: 6),
                Text('${p.$1} ${sizeText(p.$2)}', style: const TextStyle(fontSize: 11)),
              ]),
          ]),
        ]),
      ),
    );
  }

  Widget home() => ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
        storageCard(),
        const SizedBox(height: 16),
        TextField(
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => go(context, LibraryPage(tab: 1, query: v)),
            decoration: const InputDecoration(
                hintText: 'Search files', prefixIcon: Icon(Icons.search), isDense: true)),
        const SizedBox(height: 16),
        card(
          onTap: () => openPage(context, const PcPage()),
          child: const ListTile(
              leading: Icon(Icons.computer_rounded, color: purple, size: 32),
              title: Text('Connect to PC'),
              subtitle: Text('Share through the computer browser'),
              trailing: Icon(Icons.chevron_right)),
        ),
        const SizedBox(height: 16),
        GridView.count(
            crossAxisCount: 3,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: [
              for (final (name, icon, page) in const [
                ('Apps', Icons.apps_rounded, 0),
                ('Photos', Icons.image_rounded, 1),
                ('Videos', Icons.smart_display_rounded, 3),
                ('Music', Icons.music_note_rounded, 5),
                ('Documents', Icons.description_rounded, 6),
                ('Files', Icons.folder_rounded, 14),
              ])
                card(
                  onTap: () => go(context, LibraryPage(tab: page)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(icon, size: 34, color: purple),
                    const SizedBox(height: 8),
                    Text(name,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ]),
                ),
            ]),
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
      if (busy.isNotEmpty) OutlinedButton(onPressed: () => confirmCancel(context), child: const Text('Cancel')),
      if (link.connected)
        TextButton(onPressed: () => confirmDisconnect(context), child: const Text('Disconnect')),
    ]);
  }

  Widget navItem(int i, IconData icon, String label) => Expanded(
        child: InkResponse(
          onTap: () => setState(() => tab = i),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: tab == i ? purple : Colors.grey),
              Text(label,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: tab == i ? FontWeight.w700 : FontWeight.w500,
                      color: tab == i ? purple : Colors.grey)),
            ]),
          ),
        ),
      );

  Future<void> back() async {
    if (tab != 0) return setState(() => tab = 0);
    final yes = await warn(
        context,
        transferring ? 'Files are still transferring' : 'Close K-Share?',
        'Closing will disconnect and stop any transfer. To keep it running, '
            'press your phone\'s Home button instead.',
        'Disconnect and close');
    if (!yes) return;
    await link.disconnect();
    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([library, link]),
        builder: (context, _) => PopScope(
          canPop: tab == 0 && !link.connected,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) back();
          },
          child: Scaffold(
          appBar: header(const ['K-Share', 'Transfer', 'History', 'Settings'][tab], actions: [
            if (tab == 0)
              IconButton(onPressed: load, icon: const Icon(Icons.refresh_rounded)),
          ]),
          body: [home, transfer, () => HistoryView(), () => const SettingsView()][tab](),
          floatingActionButton: tab < 2 && !link.connected ? floating(context) : null,
          floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
          bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
            if (tab != 1) const SendBar(),
            Material(
              color: surface(context),
              elevation: 12,
              child: SafeArea(
                top: false,
                child: Row(children: [
                  navItem(0, Icons.home_rounded, 'Home'),
                  navItem(1, Icons.swap_horiz_rounded, 'Transfer'),
                  navItem(2, Icons.history_rounded, 'History'),
                  navItem(3, Icons.settings_rounded, 'Settings'),
                ]),
              ),
            ),
          ]),
        ),
        ),
      );
}
