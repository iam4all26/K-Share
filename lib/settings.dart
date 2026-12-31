import 'package:flutter/material.dart';
import 'package:kshare_apps/kshare_apps.dart';
import 'library.dart';
import 'main.dart';
import 'widgets.dart';

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  Widget item(BuildContext context, IconData icon, String title, String sub, VoidCallback? tap) =>
      Card(
        color: surface(context),
        child: ListTile(
          leading: Icon(icon, color: purple),
          title: Text(title),
          subtitle: Text(sub),
          trailing: tap == null ? null : const Icon(Icons.chevron_right),
          onTap: tap,
        ),
      );

  void appearance(BuildContext context) => showDialog<void>(
        context: context,
        builder: (c) => SimpleDialog(title: const Text('Appearance'), children: [
          for (final m in ThemeMode.values)
            ListTile(
              title: Text(const ['System', 'Light', 'Dark'][m.index]),
              trailing: themeMode.value == m ? const Icon(Icons.check, color: purple) : null,
              onTap: () {
                setTheme(m);
                Navigator.pop(c);
              },
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(12), children: [
        ListenableBuilder(
          listenable: themeMode,
          builder: (context, _) => item(context, Icons.brightness_6, 'Appearance',
              const ['System', 'Light', 'Dark'][themeMode.value.index], () => appearance(context)),
        ),
        item(context, Icons.folder, 'Saved files', 'Internal storage/K-Share', null),
        item(
            context,
            Icons.wifi_tethering,
            'Hotspot help',
            'Share without a router',
            () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const HotspotPage()))),
        item(context, Icons.delete_outline, 'Clear history', 'Your files are not deleted', () {
          for (final r in List.of(library.history)) {
            library.remove(r);
          }
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('History cleared')));
        }),
        item(context, Icons.info_outline, 'About K-Share', 'Kainuwa Digital Africa', null),
      ]);
}

class HotspotPage extends StatelessWidget {
  const HotspotPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Hotspot Help')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          const Icon(Icons.wifi_tethering, size: 130, color: purple),
          const Text('Use Hotspot',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 20),
          for (final (i, step) in const [
            'Turn on the hotspot on one phone from Settings.',
            'Connect the other phone to that hotspot.',
            'Tap Receive on one phone and Send on the other.',
          ].indexed)
            ListTile(
                leading: CircleAvatar(
                    backgroundColor: purple,
                    child: Text('${i + 1}', style: const TextStyle(color: Colors.white))),
                title: Text(step)),
          const SizedBox(height: 20),
          const FilledButton(onPressed: openSettings, child: Text('Open Settings')),
        ]),
      );
}
