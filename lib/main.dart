import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'connect.dart';
import 'home.dart';
import 'background.dart';
import 'category.dart';
import 'screens.dart';
import 'transfer.dart';

export 'connect.dart';

const purple = Color(0xFF7351FF);
const gold = Color(0xFFF6C101);
const dark = Color(0xFF0B0B14);
const root = '/storage/emulated/0';
final link = Link();

const lavender = Color(0xFFEDE8FF);

final navigator = GlobalKey<NavigatorState>();
final themeMode = ValueNotifier(ThemeMode.system);

Future<void> setTheme(ThemeMode mode) async {
  themeMode.value = mode;
  await (await SharedPreferences.getInstance()).setInt('theme', mode.index);
}

ThemeData appTheme(Brightness b) {
  final isDark = b == Brightness.dark;
  final back = isDark ? dark : Colors.white;
  final scheme = ColorScheme.fromSeed(seedColor: purple, brightness: b).copyWith(
      primary: purple, onPrimary: Colors.white, surface: back, surfaceTint: Colors.transparent);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Poppins',
    scaffoldBackgroundColor: back,
    splashFactory: NoSplash.splashFactory,
    highlightColor: purple.withAlpha(18),
    appBarTheme: const AppBarTheme(
        backgroundColor: purple,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
            fontFamily: 'Poppins', fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white)),
    listTileTheme: ListTileThemeData(
        titleTextStyle: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: scheme.onSurface),
        subtitleTextStyle: const TextStyle(fontFamily: 'Poppins', fontSize: 11.5, color: Colors.grey)),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            minimumSize: const Size(64, 50),
            shape: const StadiumBorder(),
            textStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600))),
    inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: purple.withAlpha(20),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none)),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  watchBackground();
  final saved = (await SharedPreferences.getInstance()).getInt('theme');
  if (saved != null) themeMode.value = ThemeMode.values[saved];
  runApp(ValueListenableBuilder(
    valueListenable: themeMode,
    builder: (_, mode, __) => MaterialApp(
      title: 'K-Share',
      navigatorKey: navigator,
      debugShowCheckedModeBanner: false,
      themeMode: mode,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      home: const Home(),
    ),
  ));
}

Future<void> openPage(BuildContext context, Widget page) async {
  final ok = await Permission.manageExternalStorage.request().isGranted ||
      await Permission.storage.request().isGranted;
  if (!context.mounted) return;
  if (!ok) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Allow file access to use K-Share.')));
    return;
  }
  Navigator.push(context, MaterialPageRoute(builder: (_) => page));
}

void toShare(BuildContext context) => Navigator.pushReplacement(
    context, MaterialPageRoute(builder: (_) => const LibraryPage()));

