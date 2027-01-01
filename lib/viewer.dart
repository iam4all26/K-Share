import 'dart:io';
import 'package:flutter/material.dart';
import 'package:kshare_apps/kshare_apps.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'library.dart';
import 'main.dart';
import 'widgets.dart';

bool _isKind(String path, String kind) =>
    kinds[kind]!.split(' ').contains(path.split('.').last.toLowerCase());

/// Media opens inside the app; other files open in a phone app (APKs install).
Future<void> openAny(BuildContext context, String path, [List<String>? siblings]) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!File(path).existsSync()) {
    messenger.showSnackBar(const SnackBar(content: Text('This file is no longer there.')));
    return;
  }
  if (openMedia(context, path, siblings)) return;
  try {
    await openFile(path);
  } catch (_) {
    messenger.showSnackBar(
        const SnackBar(content: Text('No app on this phone can open this file.')));
  }
}

/// Opens a photo, video or song inside the app. False for other files.
bool openMedia(BuildContext context, String path, [List<String>? siblings]) {
  final photo = _isKind(path, 'Photos');
  if (!photo && !_isKind(path, 'Videos') && !_isKind(path, 'Music')) return false;
  final list = [
    for (final p in siblings ?? [path])
      if (photo ? _isKind(p, 'Photos') : _isKind(p, 'Videos') || _isKind(p, 'Music')) p
  ];
  final index = list.indexOf(path);
  Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => photo ? PhotoViewer(list, index) : PlayerPage(list, index)));
  return true;
}

AppBar _bar(String path, [List<Widget>? actions]) => AppBar(
      automaticallyImplyLeading: false,
      backgroundColor: Colors.black,
      title: Text(path.split('/').last,
          overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
      actions: actions,
    );

Widget _select(String path) => ListenableBuilder(
      listenable: library,
      builder: (_, __) => IconButton(
          tooltip: 'Select to send',
          onPressed: () => library.toggle(path, File(path).lengthSync()),
          icon: Icon(
              library.selected.containsKey(path) ? Icons.check_circle : Icons.circle_outlined,
              color: Colors.white)),
    );

class PhotoViewer extends StatefulWidget {
  const PhotoViewer(this.paths, this.index, {super.key});
  final List<String> paths;
  final int index;
  @override
  State<PhotoViewer> createState() => _PhotoState();
}

class _PhotoState extends State<PhotoViewer> {
  late int index = widget.index;
  late final pages = PageController(initialPage: widget.index);
  final zoom = TransformationController();
  bool zoomed = false;

  @override
  void dispose() {
    pages.dispose();
    zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: _bar(widget.paths[index], [_select(widget.paths[index])]),
        body: PageView.builder(
          controller: pages,
          physics: zoomed ? const NeverScrollableScrollPhysics() : null,
          itemCount: widget.paths.length,
          onPageChanged: (i) => setState(() {
            index = i;
            zoom.value = Matrix4.identity();
          }),
          itemBuilder: (_, i) => InteractiveViewer(
            transformationController: i == index ? zoom : null,
            maxScale: 5,
            panEnabled: zoomed,
            onInteractionEnd: (_) =>
                setState(() => zoomed = zoom.value.getMaxScaleOnAxis() > 1.05),
            child: Center(
                child: Image.file(File(widget.paths[i]),
                    cacheWidth: 2160,
                    errorBuilder: (_, __, ___) => const Text('Cannot show this image',
                        style: TextStyle(color: Colors.white)))),
          ),
        ),
      );
}

class PlayerPage extends StatefulWidget {
  const PlayerPage(this.paths, this.index, {super.key});
  final List<String> paths;
  final int index;
  @override
  State<PlayerPage> createState() => _PlayerState();
}

class _PlayerState extends State<PlayerPage> {
  late int index = widget.index;
  VideoPlayerController? player;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    load(index);
  }

  Future<void> load(int i) async {
    final old = player;
    final next = VideoPlayerController.file(File(widget.paths[i]));
    setState(() {
      index = i;
      player = next;
      failed = false;
    });
    await old?.dispose();
    try {
      await next.initialize();
      if (mounted && identical(player, next)) await next.play();
    } catch (_) {
      if (mounted && identical(player, next)) failed = true;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    player?.dispose();
    WakelockPlus.toggle(enable: link.connected);
    super.dispose();
  }

  String time(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final p = player!;
    final audio = _isKind(widget.paths[index], 'Music');
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _bar(widget.paths[index], [_select(widget.paths[index])]),
      body: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: p,
          builder: (_, v, __) => Column(children: [
            Expanded(
              child: Center(
                child: failed
                    ? const Text('This file cannot be played',
                        style: TextStyle(color: Colors.white))
                    : !v.isInitialized
                        ? const CircularProgressIndicator(color: gold)
                        : audio
                            ? const Icon(Icons.music_note_rounded, size: 180, color: purple)
                            : AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(p)),
              ),
            ),
            if (v.isInitialized) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: VideoProgressIndicator(p,
                    allowScrubbing: true,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    colors: const VideoProgressColors(playedColor: gold)),
              ),
              Text('${time(v.position)} / ${time(v.duration)}',
                  style: const TextStyle(color: Colors.white70)),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(
                    color: Colors.white,
                    iconSize: 40,
                    onPressed: index > 0 ? () => load(index - 1) : null,
                    icon: const Icon(Icons.skip_previous_rounded)),
                IconButton(
                    color: gold,
                    iconSize: 68,
                    onPressed: () => v.isPlaying ? p.pause() : p.play(),
                    icon: Icon(v.isPlaying
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_fill_rounded)),
                IconButton(
                    color: Colors.white,
                    iconSize: 40,
                    onPressed:
                        index < widget.paths.length - 1 ? () => load(index + 1) : null,
                    icon: const Icon(Icons.skip_next_rounded)),
              ]),
              const SizedBox(height: 12),
            ],
          ]),
        ),
      ),
    );
  }
}
