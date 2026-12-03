import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'fx.dart';
import 'repo.dart';
import 'screens/home.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Repo.i.init();
  Sfx.init();
  // 演出フォントを先読み（初回の豆腐・ガタつき防止）
  try {
    await GoogleFonts.pendingFonts([...pachiFontsToPreload, T.dopa(10)]).timeout(const Duration(seconds: 5));
  } catch (_) {}
  runApp(const DopabenApp());
}

class DopabenApp extends StatelessWidget {
  const DopabenApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ドパ勉',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      builder: (context, child) => FxLayer(child: child!),
      home: const HomeScreen(),
    );
  }
}
