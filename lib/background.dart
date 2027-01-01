import 'dart:async';
import 'package:kshare_apps/kshare_apps.dart';
import 'package:permission_handler/permission_handler.dart';
import 'main.dart';
import 'transfer.dart';
import 'web.dart';

Timer? _stop;
String _shown = '';
DateTime _last = DateTime(0);
bool _asked = false;

/// Shows the transfer notification while a phone or computer is connected.
void watchBackground() {
  link.addListener(_update);
  webShare.addListener(_update);
}

void _update() {
  if (!link.connected && !webShare.running) {
    // Wait a little: a cancelled transfer reconnects straight away.
    _stop ??= Timer(const Duration(seconds: 10), () {
      _shown = '';
      hideStatus().catchError((_) {});
    });
    return;
  }
  _stop?.cancel();
  _stop = null;
  if (!_asked) {
    _asked = true;
    Permission.notification.request();
  }
  var text = webShare.running && !link.connected ? webShare.note : 'Connected';
  var percent = -1;
  for (final (Meter meter, verb) in [(link.out, 'Sending'), (link.into, 'Receiving')]) {
    final value = meter.value;
    if (value != null) {
      percent = (value * 100).floor();
      text = '$verb ${meter.name}, $percent%';
    }
  }
  final now = DateTime.now();
  if (text == _shown || (percent >= 0 && now.difference(_last).inMilliseconds < 900)) return;
  _shown = text;
  _last = now;
  showStatus(text, percent).catchError((_) {});
}
