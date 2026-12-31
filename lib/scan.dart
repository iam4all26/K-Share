import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Text stored in the QR code on the Receive screen.
String qrData(List<String> addresses, String code) =>
    jsonEncode({'app': 'kshare', 'ip': addresses, 'code': code});

/// Returns the addresses and code from a K-Share QR code.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanState();
}

class _ScanState extends State<ScanPage> {
  bool done = false;

  void detect(BarcodeCapture capture) {
    for (final b in capture.barcodes) {
      if (done) return;
      try {
        final data = jsonDecode(b.rawValue ?? '') as Map<String, dynamic>;
        if (data['app'] != 'kshare') continue;
        final ips = (data['ip'] as List).cast<String>();
        final code = data['code'] as String;
        done = true;
        Navigator.pop(context, (ips, code));
      } catch (_) {
        // Some other QR code.
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Scan QR Code')),
        body: Column(children: [
          Expanded(child: MobileScanner(onDetect: detect)),
          const SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('Point the camera at the code on the Receive screen. '
                  'If the camera stays black, allow camera access in Settings.'),
            ),
          ),
        ]),
      );
}
