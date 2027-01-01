import 'dart:io';
import 'package:flutter/material.dart';
import 'package:kshare_apps/kshare_apps.dart';
import 'library.dart';
import 'main.dart';
import 'transfer.dart';
import 'web.dart';

Color surface(BuildContext c) =>
    Theme.of(c).brightness == Brightness.dark ? const Color(0xFF17122E) : Colors.white;

/// Rounded thumbnail for photos and videos, or an icon.
Widget preview(String path) {
  final ext = path.split('.').last.toLowerCase();
  bool isKind(String k) => kinds[k]!.split(' ').contains(ext);
  final (icon, color) = switch (ext) {
    'pdf' => (Icons.picture_as_pdf_rounded, const Color(0xFFE5484D)),
    'doc' || 'docx' => (Icons.article_rounded, const Color(0xFF2B6CD9)),
    'xls' || 'xlsx' || 'csv' => (Icons.table_chart_rounded, const Color(0xFF1E9E5A)),
    'ppt' || 'pptx' => (Icons.slideshow_rounded, const Color(0xFFE8710A)),
    'txt' => (Icons.notes_rounded, const Color(0xFF64748B)),
    'epub' => (Icons.menu_book_rounded, const Color(0xFF9B51FF)),
    'zip' || 'rar' || '7z' || 'tar' || 'gz' => (Icons.folder_zip_rounded, const Color(0xFFC99700)),
    'apk' || 'apks' || 'xapk' => (Icons.android_rounded, const Color(0xFF37C871)),
    _ => (
        isKind('Videos')
            ? Icons.movie_rounded
            : isKind('Music')
                ? Icons.music_note_rounded
                : Icons.insert_drive_file_rounded,
        purple
      ),
  };
  final fallback = ColoredBox(color: color.withAlpha(35), child: Icon(icon, color: color));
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
    color: on ? purple : Colors.grey);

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
                            : () => webShare.running && !link.connected
                                ? Navigator.pop(context)
                                : link.connected
                                ? library.send()
                                : openPage(context, const JoinPage()),
                        icon: const Icon(Icons.send_rounded),
                        label: Text(link.connected
                            ? 'Send'
                            : webShare.running
                                ? 'Done'
                                : 'Connect'),
                      ),
                    ]),
                ]),
              ),
            ),
          );
        },
      );
}
