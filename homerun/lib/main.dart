import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fx.dart';
import 'screens/title.dart';
import 'theme.dart';

class Store {
  static late SharedPreferences p;
  static int get w => p.getInt('w') ?? 0;
  static int get l => p.getInt('l') ?? 0;
  static int get d => p.getInt('d') ?? 0;
  static int get rushes => p.getInt('rushes') ?? 0;
  static int get rushBest => p.getInt('rushBest') ?? 0;
  static void add(String k, int v) => p.setInt(k, (p.getInt(k) ?? 0) + v);
  static void maxOf(String k, int v) {
    if (v > (p.getInt(k) ?? 0)) p.setInt(k, v);
  }

  static void saveSettings() {
    p.setBool('sound', Settings.sound);
    p.setBool('vib', Settings.vib);
    p.setBool('auto', Settings.autoStop);
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  Store.p = await SharedPreferences.getInstance();
  Settings.sound = Store.p.getBool('sound') ?? true;
  Settings.vib = Store.p.getBool('vib') ?? true;
  Settings.autoStop = Store.p.getBool('auto') ?? false;
  Sfx.init();
  await initPachi();
  // 演出フォントを先読み（初回の文字化け防止）
  try {
    await GoogleFonts.pendingFonts([pachiFont(10), pachiFont(10, brush: true), T.dopa(10)]).timeout(const Duration(seconds: 5));
  } catch (_) {}
  runApp(const HomerunApp());
}

class HomerunApp extends StatelessWidget {
  const HomerunApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ホームラン劇場',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      builder: (context, child) => FxLayer(child: child!),
      home: const TitleScreen(),
    );
  }
}
