import 'package:flutter/material.dart';
import 'connect.dart';
import 'main.dart';

const deep = Color(0xFF3B14B8);

class _Bubbles extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // x, y (fractions of the header), radius, opacity
    const dots = [
      [.08, .25, 26.0, 22.0], [.22, .85, 10.0, 40.0], [.40, .10, 7.0, 55.0],
      [.58, .70, 18.0, 20.0], [.72, .22, 5.0, 70.0], [.86, .80, 34.0, 18.0],
      [.95, .15, 16.0, 35.0], [.50, .40, 3.0, 80.0], [.31, .48, 4.0, 60.0],
    ];
    for (final d in dots) {
      canvas.drawCircle(Offset(size.width * d[0], size.height * d[1]), d[2],
          Paint()..color = Colors.white.withAlpha(d[3].toInt()));
    }
    canvas.drawCircle(Offset(size.width * .80, size.height * .35), 3,
        Paint()..color = gold);
    canvas.drawCircle(Offset(size.width * .16, size.height * .55), 2,
        Paint()..color = gold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Purple bubble header used by every screen. No back arrow.
PreferredSizeWidget header(String title, {List<Widget>? actions, PreferredSizeWidget? bottom}) =>
    AppBar(
      automaticallyImplyLeading: false,
      title: Text(title),
      actions: actions,
      bottom: bottom,
      toolbarHeight: 64,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(26))),
      flexibleSpace: DecoratedBox(
        decoration: const BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [deep, purple, Color(0xFF9B51FF)])),
        child: CustomPaint(painter: _Bubbles(), child: const SizedBox.expand()),
      ),
    );

/// Rounded tabs without tick marks. Pages below them can be swiped.
Widget pills(BuildContext context, List<String> names, {TabController? controller}) => Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
          color: purple.withAlpha(25), borderRadius: BorderRadius.circular(30)),
      child: TabBar(
        controller: controller,
        indicator: BoxDecoration(color: purple, borderRadius: BorderRadius.circular(30)),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: Colors.white,
        unselectedLabelColor: Theme.of(context).colorScheme.onSurface,
        tabs: [for (final n in names) Tab(text: n, height: 34)],
      ),
    );

/// Floating Send and Receive buttons.
Widget floating(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
      for (final (label, icon, bg, fg, page) in [
        ('Send', Icons.send_rounded, purple, Colors.white, const JoinPage() as Widget),
        ('Receive', Icons.download_rounded, gold, dark, const HostPage()),
      ])
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: FloatingActionButton.extended(
            heroTag: label,
            backgroundColor: bg,
            foregroundColor: fg,
            shape: const StadiumBorder(),
            onPressed: () => openPage(context, page),
            icon: Icon(icon),
            label: Text(label,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
          ),
        ),
    ]);
