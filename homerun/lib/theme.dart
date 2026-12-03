import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// 色・フォント。
/// 「ドパい」のは演出用のディスプレイフォント（M PLUS Rounded 1c）だけ。
/// 問題・解説は読みやすい Noto Sans JP / Noto Serif JP。
class C {
  static const bg = Color(0xFF0B1020);
  static const panel = Color(0xFF141B36);
  static const panel2 = Color(0xFF1B2448);
  static const line = Color(0xFF2A3566);
  static const dim = Color(0xFF8E98C8);
  static const gold = Color(0xFFFFD000);
  static const blue = Color(0xFF3DA5FF);
  static const green = Color(0xFF35E07A);
  static const red = Color(0xFFFF3355);
  static const paper = Color(0xFFFBFAF6);
  static const ink = Color(0xFF1C1F2A);
  static const inkSub = Color(0xFF5B6070);
  static const ok = Color(0xFF16A34A);
  static const ng = Color(0xFFDC2626);
  static const rainbow = [
    Color(0xFFFF004C), Color(0xFFFF8A00), Color(0xFFFFE600), Color(0xFF2BFF00),
    Color(0xFF00E5FF), Color(0xFF3D5CFF), Color(0xFFC300FF), Color(0xFFFF004C),
  ];
}

Color hex(String s) => Color(int.parse('FF${s.replaceFirst('#', '')}', radix: 16));

class T {
  /// 演出用（ドパ）フォント
  static TextStyle dopa(double size, {Color color = Colors.white, double height = 1.15}) =>
      GoogleFonts.mPlusRounded1c(fontSize: size, color: color, height: height, fontWeight: FontWeight.w700);

  /// 本文（読みやすさ重視）
  static TextStyle body(double size, {Color color = C.ink, FontWeight w = FontWeight.w500, double height = 1.7}) =>
      GoogleFonts.notoSansJp(fontSize: size, color: color, fontWeight: w, height: height);

  /// 古文・漢文の問題文用
  static TextStyle serif(double size, {Color color = C.ink, FontWeight w = FontWeight.w600, double height = 1.8}) =>
      GoogleFonts.notoSerifJp(fontSize: size, color: color, fontWeight: w, height: height);
}

ThemeData appTheme() {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true, colorSchemeSeed: C.blue, fontFamily: GoogleFonts.notoSansJp().fontFamily);
  return base.copyWith(
    scaffoldBackgroundColor: C.bg,
    appBarTheme: const AppBarTheme(backgroundColor: C.bg, elevation: 0, centerTitle: false),
  );
}
