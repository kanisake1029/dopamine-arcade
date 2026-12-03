import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'fx.dart';
import 'repo.dart';
import 'screens/home.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Repo.i.init();
  Sfx.init();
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
