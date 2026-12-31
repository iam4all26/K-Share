import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'main.dart';
import 'scan.dart';
import 'settings.dart';
import 'transfer.dart';
import 'widgets.dart';

Widget tabs(List<String> names, int selected, void Function(int) onPick) => SegmentedButton<int>(
      showSelectedIcon: false,
      segments: [
        for (var i = 0; i < names.length; i++) ButtonSegment(value: i, label: Text(names[i]))
      ],
      selected: {selected},
      onSelectionChanged: (v) => onPick(v.first),
    );

Widget helpButton(BuildContext context) => IconButton(
    tooltip: 'Hotspot help',
    onPressed: () => Navigator.push(
        context, MaterialPageRoute(builder: (_) => const HotspotPage())),
    icon: const Icon(Icons.help_outline));

/// Receive: QR code, connection code or IP address.
class HostPage extends StatefulWidget {
  const HostPage({super.key});
  @override
  State<HostPage> createState() => _HostState();
}

class _HostState extends State<HostPage> {
  List<String> addresses = [];
  String problem = '';
  bool moved = false;
  int tab = 0;

  @override
  void initState() {
    super.initState();
    link.approve = approve;
    link.addListener(changed);
    start();
  }

  Future<void> start() async {
    try {
      await link.host();
      final a = await localAddresses();
      if (mounted) setState(() => addresses = a);
    } catch (e) {
      if (mounted) setState(() => problem = 'Could not start: $e');
    }
  }

  void changed() {
    if (link.connected && !moved && mounted) {
      moved = true;
      toShare(context);
    }
  }

  Future<bool> approve(String from) async {
    if (!mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Allow connection?'),
        content: Text('The phone at $from wants to connect. Both phones can then send files.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Decline')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Allow')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  void dispose() {
    link.removeListener(changed);
    link.approve = null;
    if (!moved) link.stopHosting();
    super.dispose();
  }

  Widget value(String label, String text) => Card(
        color: surface(context),
        child: ListTile(
          title: Text(label),
          subtitle: Text(text,
              style: const TextStyle(
                  fontSize: 30, fontWeight: FontWeight.w800, color: purple)),
          trailing: IconButton(
              tooltip: 'Copy',
              onPressed: () => Clipboard.setData(ClipboardData(text: text)),
              icon: const Icon(Icons.copy)),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Receive'), actions: [helpButton(context)]),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          tabs(const ['QR Code', 'Code', 'IP Address'], tab, (v) => setState(() => tab = v)),
          const SizedBox(height: 20),
          if (tab == 0 && addresses.isNotEmpty)
            Center(
                child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: purple, width: 3),
                  borderRadius: BorderRadius.circular(24)),
              child: QrImageView(data: qrData(addresses, link.code), size: 230),
            )),
          if (tab != 2) value('Code', link.code),
          if (tab != 1)
            for (final a in addresses) value('IP address', a),
          const SizedBox(height: 16),
          Text(
              problem.isNotEmpty
                  ? problem
                  : addresses.isEmpty
                      ? 'Connect to Wi-Fi or turn on your hotspot'
                      : 'Waiting for the other phone',
              textAlign: TextAlign.center),
        ]),
      );
}

/// Send: scan the QR code, pick a nearby phone or type the address.
class JoinPage extends StatefulWidget {
  const JoinPage({super.key});
  @override
  State<JoinPage> createState() => _JoinState();
}

class _JoinState extends State<JoinPage> {
  final ip = TextEditingController(), code = TextEditingController();
  List<String> found = [];
  String status = '';
  bool searching = false, connecting = false;
  int tab = 0;

  @override
  void initState() {
    super.initState();
    search();
  }

  @override
  void dispose() {
    ip.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> search() async {
    setState(() => searching = true);
    var result = <String>[];
    try {
      result = await findReceivers();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      searching = false;
      found = result;
      if (result.length == 1) ip.text = result.first;
    });
  }

  Future<void> connect() async {
    setState(() {
      connecting = true;
      status = 'Waiting for the other phone to allow it';
    });
    final problem = await link.join(ip.text.trim(), code.text.trim());
    if (!mounted) return;
    if (problem == null) return toShare(context);
    setState(() {
      connecting = false;
      status = problem;
    });
  }

  Future<void> scan() async {
    final result = await Navigator.push<(List<String>, String)>(
        context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (result == null || !mounted) return;
    final (addresses, scanned) = result;
    code.text = scanned;
    for (final a in addresses) {
      ip.text = a;
      await connect();
      if (!mounted || link.connected || !status.startsWith('Could not connect')) return;
    }
  }

  Widget field(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: label)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Send'), actions: [helpButton(context)]),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          tabs(const ['Scan QR', 'Nearby', 'Manual'], tab, (v) => setState(() => tab = v)),
          const SizedBox(height: 20),
          if (tab == 0) ...[
            const Icon(Icons.qr_code_scanner, size: 180, color: purple),
            const Text('Scan the QR code on the receiving phone', textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton(
                onPressed: connecting ? null : scan, child: const Text('Open scanner')),
          ],
          if (tab == 1) ...[
            TextButton.icon(
                onPressed: searching ? null : search,
                icon: const Icon(Icons.refresh),
                label: Text(searching ? 'Searching' : 'Search again')),
            if (searching) const LinearProgressIndicator(color: gold),
            if (!searching && found.isEmpty)
              const Text('No phone found. Open Receive on the other phone.',
                  textAlign: TextAlign.center),
            for (final a in found)
              Card(
                color: surface(context),
                child: ListTile(
                  leading: const Icon(Icons.phone_android, color: purple),
                  title: Text(a),
                  trailing: Icon(ip.text == a ? Icons.check_circle : Icons.chevron_right),
                  onTap: () => setState(() => ip.text = a),
                ),
              ),
          ],
          if (tab == 2) field(ip, 'IP address'),
          if (tab != 0) ...[
            const SizedBox(height: 8),
            field(code, '6 digit code'),
            FilledButton(
                onPressed: connecting ? null : connect,
                child: Text(connecting ? 'Connecting' : 'Connect')),
          ],
          const SizedBox(height: 14),
          Text(status, textAlign: TextAlign.center),
        ]),
      );
}
