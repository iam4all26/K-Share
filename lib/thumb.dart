import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kshare_apps/kshare_apps.dart';

/// Loads small thumbnails a few at a time, newest request first.
/// Anything scrolled off screen is dropped from the queue.
class FileThumb extends StatefulWidget {
  const FileThumb(this.path, {super.key, required this.fallback});
  final String path;
  final Widget fallback;
  @override
  State<FileThumb> createState() => _ThumbState();
}

final _cache = <String, Uint8List?>{};
final _queue = <_ThumbState>[];
int _running = 0;

void _pump() {
  while (_running < 3 && _queue.isNotEmpty) {
    final state = _queue.removeLast();
    final path = state.widget.path;
    _running++;
    videoThumbnail(path).catchError((_) => null).then((data) {
      _cache[path] = data;
      if (_cache.length > 500) _cache.remove(_cache.keys.first);
      if (state.mounted) state.refresh();
    }).whenComplete(() {
      _running--;
      _pump();
    });
  }
}

class _ThumbState extends State<FileThumb> {
  void refresh() => setState(() {});

  void request() {
    if (_cache.containsKey(widget.path)) return;
    _queue.add(this);
    _pump();
  }

  @override
  void initState() {
    super.initState();
    request();
  }

  @override
  void didUpdateWidget(FileThumb old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      _queue.remove(this);
      request();
    }
  }

  @override
  void dispose() {
    _queue.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _cache[widget.path];
    return data == null
        ? widget.fallback
        : Image.memory(data, fit: BoxFit.cover, gaplessPlayback: true);
  }
}
