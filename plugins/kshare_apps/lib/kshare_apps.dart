import 'package:flutter/services.dart';

const _channel = MethodChannel('kshare_apps');

Future<List<Map>> installedApps() async =>
    (await _channel.invokeListMethod<Map>('apps')) ?? [];

Future<List<int>?> storageSpace() => _channel.invokeListMethod<int>('storage');

Future<Uint8List?> videoThumbnail(String path) =>
    _channel.invokeMethod<Uint8List>('thumb', path);
