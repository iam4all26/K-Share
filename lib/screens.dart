import 'package:flutter/material.dart';
import 'category.dart';
import 'library.dart';
import 'main.dart';
import 'transfer.dart';
import 'ui.dart';
import 'viewer.dart';
import 'widgets.dart';

String clock(int s) => [s ~/ 3600, s ~/ 60 % 60, s % 60]
    .map((n) => n.toString().padLeft(2, '0'))
    .join(':');

/// Live progress of one direction.
class Progressing extends StatelessWidget {
  const Progressing(this.m, {super.key, required this.sending});
  final Meter m;
  final bool sending;

  Widget stat(IconData icon, String value, String label) => Expanded(
        child: ListTile(
            leading: Icon(icon, color: gold), title: Text(value), subtitle: Text(label)),
      );

  @override
  Widget build(BuildContext context) => Column(children: [
        const SizedBox(height: 10),
        ring(m, 180),
        const SizedBox(height: 14),
        Text('${sending ? 'Sending' : 'Receiving'} ${m.index} of ${m.count} files',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        Text('${sizeText(m.done)} of ${sizeText(m.total)}'),
        const SizedBox(height: 14),
        Card(
          color: surface(context),
          child: ListTile(
            leading: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                    width: 52, height: 52, child: preview(m.path.isEmpty ? m.name : m.path))),
            title: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(sizeText(m.fileSize)),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                  value: m.fileSize == 0 ? 1 : (m.fileDone / m.fileSize).clamp(0.0, 1.0),
                  color: gold,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(4)),
            ]),
          ),
        ),
        Row(children: [
          stat(Icons.bolt, '${m.speed.toStringAsFixed(1)} MB/s', 'Speed'),
          stat(
              Icons.schedule,
              m.speed <= 0 ? '--' : clock(((m.total - m.done) / (m.speed * block)).ceil()),
              'Time left'),
        ]),
      ]);
}

/// Progress while files move, then the result.
class TransferPage extends StatefulWidget {
  const TransferPage({super.key});
  static bool open = false;
  @override
  State<TransferPage> createState() => _TransferState();
}

class _TransferState extends State<TransferPage> {
  final before = library.history.length;

  @override
  void initState() {
    super.initState();
    TransferPage.open = true;
  }

  @override
  void dispose() {
    TransferPage.open = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: header('Transfer'),
        body: ListenableBuilder(
          listenable: Listenable.merge([link, library]),
          builder: (context, _) {
            final busy = link.out.value != null || link.into.value != null;
            final done = library.history.take(library.history.length - before).toList();
            return ListView(padding: const EdgeInsets.all(20), children: [
              if (link.out.value != null) Progressing(link.out, sending: true),
              if (link.into.value != null) Progressing(link.into, sending: false),
              if (busy)
                FilledButton(onPressed: link.cancel, child: const Text('Cancel'))
              else ...[
                const SizedBox(height: 40),
                Icon(done.isEmpty ? Icons.error : Icons.check_circle,
                    size: 130, color: done.isEmpty ? gold : Colors.green),
                const SizedBox(height: 16),
                Text(done.isEmpty ? 'Transfer not completed' : 'Transfer Complete!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                Text(
                    done.isEmpty
                        ? link.note
                        : '${done.fold<int>(0, (a, r) => a + r.paths.length)} files, '
                            '${sizeText(done.fold<int>(0, (a, r) => a + r.size))}',
                    textAlign: TextAlign.center),
                const SizedBox(height: 30),
                if (done.isNotEmpty)
                  FilledButton(
                      onPressed: () => showFiles(context, done.first),
                      child: const Text('View Files')),
                const SizedBox(height: 10),
                FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: dark),
                    onPressed: () {
                      library.clear();
                      Navigator.pop(context);
                    },
                    child: const Text('Done')),
              ],
            ]);
          },
        ),
      );
}

class ConnectedPage extends StatelessWidget {
  const ConnectedPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: header('Connected'),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Spacer(),
            const Icon(Icons.check_circle, size: 150, color: Colors.green),
            const SizedBox(height: 20),
            const Text('Connected Successfully!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const Text('You can now send or receive files', textAlign: TextAlign.center),
            const Spacer(),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Got it')),
          ]),
        ),
      );
}

void showFiles(BuildContext context, Record r) => showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (context) => ListView(children: [
        for (final p in r.paths)
          ListTile(
            leading: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(width: 48, height: 48, child: preview(p))),
            title: Text(p.split('/').last),
            subtitle: Text(p, maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () => openMedia(context, p, r.paths),
          ),
      ]),
    );

class HistoryView extends StatelessWidget {
  HistoryView({super.key});

  Widget page(BuildContext context, int filter) {
    final list =
        library.history.where((r) => filter == 0 || r.sent == (filter == 1)).toList();
    if (list.isEmpty) return const Center(child: Text('No transfers yet'));
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: list.length,
      itemBuilder: (_, n) {
        final r = list[n];
        final day = dayName(r.time);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (n == 0 || dayName(list[n - 1].time) != day)
            Padding(
                padding: const EdgeInsets.all(8),
                child: Text(day, style: const TextStyle(fontWeight: FontWeight.w700))),
          Card(
            color: surface(context),
            child: ListTile(
              leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(width: 50, height: 50, child: preview(r.paths.first))),
              title: Text(
                  r.paths.length == 1
                      ? r.paths.first.split('/').last
                      : '${r.paths.length} files',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              subtitle: Text('${r.sent ? 'Sent' : 'Received'}, ${sizeText(r.size)}, '
                  '${TimeOfDay.fromDateTime(r.time).format(context)}'),
              trailing: IconButton(
                  tooltip: 'Remove from history',
                  onPressed: () => library.remove(r),
                  icon: const Icon(Icons.close)),
              onTap: () => showFiles(context, r),
            ),
          ),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Column(children: [
          pills(context, const ['All', 'Sent', 'Received']),
          Expanded(
              child: TabBarView(children: [for (var i = 0; i < 3; i++) page(context, i)])),
        ]),
      );
}
