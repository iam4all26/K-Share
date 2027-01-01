import 'package:flutter/services.dart';

const _channel = MethodChannel('kshare_apps');

Future<List<Map>> installedApps() async =>
    (await _channel.invokeListMethod<Map>('apps')) ?? [];

Future<List<int>?> storageSpace() => _channel.invokeListMethod<int>('storage');

Future<void> openFile(String path) => _channel.invokeMethod<void>('open', path);

Future<void> showStatus(String text, int percent) =>
    _channel.invokeMethod<void>('status', {'text': text, 'percent': percent});

Future<void> hideStatus() => _channel.invokeMethod<void>('hideStatus');

Future<void> vibrate() => _channel.invokeMethod<void>('vibrate');

Future<void> openSettings() => _channel.invokeMethod<void>('settings');

Future<int?> videoDuration(String path) => _channel.invokeMethod<int>('duration', path);

Future<Uint8List?> videoThumbnail(String path) =>
    _channel.invokeMethod<Uint8List>('thumb', path);
