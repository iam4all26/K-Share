import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'main.dart';
import 'scan.dart';
import 'settings.dart';
import 'transfer.dart';
import 'ui.dart';
import 'widgets.dart';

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
  Widget build(BuildContext context) {
    final status = Text(
        problem.isNotEmpty
            ? problem
            : addresses.isEmpty
                ? 'Connect to Wi-Fi or turn on your hotspot'
                : 'Waiting for the other phone',
        textAlign: TextAlign.center);
    Widget page(List<Widget> children) =>
        ListView(padding: const EdgeInsets.all(20), children: [...children, status]);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: header('Receive', actions: [helpButton(context)]),
        body: Column(children: [
          pills(context, const ['QR Code', 'Code', 'IP Address']),
          Expanded(
            child: TabBarView(children: [
              page([
                if (addresses.isNotEmpty)
                  Center(
                      child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: purple, width: 3),
                        borderRadius: BorderRadius.circular(24)),
                    child: QrImageView(data: qrData(addresses, link.code), size: 230),
                  )),
                value('Code', link.code),
              ]),
              page([value('Code', link.code)]),
              page([for (final a in addresses) value('IP address', a)]),
            ]),
          ),
        ]),
      ),
    );
  }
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
  Widget build(BuildContext context) {
    Widget page(List<Widget> children) => ListView(
        padding: const EdgeInsets.all(20),
        children: [...children, const SizedBox(height: 14), Text(status, textAlign: TextAlign.center)]);
    final join = [
      field(code, '6 digit code'),
      FilledButton(
          onPressed: connecting ? null : connect,
          child: Text(connecting ? 'Connecting' : 'Connect')),
    ];
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: header('Send', actions: [helpButton(context)]),
        body: Column(children: [
          pills(context, const ['Scan QR', 'Nearby', 'Manual']),
          Expanded(
            child: TabBarView(children: [
              page([
                const Icon(Icons.qr_code_scanner_rounded, size: 170, color: purple),
                const Text('Scan the QR code on the receiving phone',
                    textAlign: TextAlign.center),
                const SizedBox(height: 20),
                FilledButton(
                    onPressed: connecting ? null : scan, child: const Text('Open scanner')),
              ]),
              page([
                TextButton.icon(
                    onPressed: searching ? null : search,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(searching ? 'Searching' : 'Search again')),
                if (searching) const LinearProgressIndicator(color: gold),
                if (!searching && found.isEmpty)
                  const Text('No phone found. Open Receive on the other phone.',
                      textAlign: TextAlign.center),
                for (final a in found)
                  Card(
                    color: surface(context),
                    child: ListTile(
                      leading: const Icon(Icons.phone_android_rounded, color: purple),
                      title: Text(a),
                      trailing:
                          Icon(ip.text == a ? Icons.check_circle : Icons.chevron_right),
                      onTap: () => setState(() => ip.text = a),
                    ),
                  ),
                const SizedBox(height: 10),
                ...join,
              ]),
              page([field(ip, 'IP address'), ...join]),
            ]),
          ),
        ]),
      ),
    );
  }
}
