import 'dart:io';
import 'package:flutter/material.dart';
import 'package:kshare_apps/kshare_apps.dart';
import 'library.dart';
import 'main.dart';
import 'transfer.dart';

Color surface(BuildContext c) =>
    Theme.of(c).brightness == Brightness.dark ? const Color(0xFF17122E) : Colors.white;

/// Rounded thumbnail for photos and videos, or an icon.
Widget preview(String path) {
  final ext = path.split('.').last.toLowerCase();
  bool isKind(String k) => kinds[k]!.split(' ').contains(ext);
  final fallback = ColoredBox(
      color: purple.withAlpha(60),
      child: Icon(
          isKind('Videos')
              ? Icons.movie
              : isKind('Music')
                  ? Icons.music_note
                  : Icons.description,
          color: purple));
  if (isKind('Photos')) {
    return Image.file(File(path),
        fit: BoxFit.cover, cacheWidth: 240, errorBuilder: (_, __, ___) => fallback);
  }
  if (!isKind('Videos')) return fallback;
  return FutureBuilder<Object?>(
    future: library.thumbs.putIfAbsent(path, () => videoThumbnail(path)),
    builder: (_, s) => s.data == null
        ? fallback
        : Image.memory(s.data as dynamic, fit: BoxFit.cover, gaplessPlayback: true),
  );
}

Widget tick(bool on) => Icon(on ? Icons.check_circle : Icons.circle_outlined,
    color: on ? purple : Colors.white70, shadows: const [Shadow(blurRadius: 4)]);

Widget ring(Meter m, double size) => SizedBox(
      width: size,
      height: size,
      child: Stack(fit: StackFit.expand, children: [
        CircularProgressIndicator(
            value: m.value,
            color: purple,
            backgroundColor: purple.withAlpha(50),
            strokeWidth: size / 12,
            strokeCap: StrokeCap.round),
        Center(
            child: Text('${((m.value ?? 0) * 100).floor()}%',
                style: TextStyle(fontSize: size / 5, fontWeight: FontWeight.w800))),
      ]),
    );

/// Bottom tray: selection, progress and the gold Send button.
class SendBar extends StatelessWidget {
  const SendBar({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([library, link]),
        builder: (context, _) {
          final busy = [link.out, link.into].where((m) => m.value != null).toList();
          if (library.selected.isEmpty && busy.isEmpty) return const SizedBox.shrink();
          return Material(
            color: surface(context),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final m in busy)
                    Row(children: [
                      ring(m, 46),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(m.text, maxLines: 2, overflow: TextOverflow.ellipsis)),
                      IconButton(onPressed: link.cancel, icon: const Icon(Icons.close)),
                    ]),
                  if (library.selected.isNotEmpty)
                    Row(children: [
                      IconButton(onPressed: library.clear, icon: const Icon(Icons.delete_outline)),
                      Expanded(
                          child: Text(
                              '${library.selected.length} selected\n(${sizeText(library.bytes)})')),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: gold, foregroundColor: dark),
                        onPressed: link.sending
                            ? null
                            : () => link.connected
                                ? library.send()
                                : openPage(context, const JoinPage()),
                        icon: const Icon(Icons.send_rounded),
                        label: Text(link.connected ? 'Send' : 'Connect'),
                      ),
                    ]),
                ]),
              ),
            ),
          );
        },
      );
}
