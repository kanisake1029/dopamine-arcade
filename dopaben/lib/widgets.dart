import 'dart:math';

import 'package:flutter/material.dart';

import 'pachi.dart';
import 'theme.dart';

/// 判定（模試スロットで使う）
const judgeLetters = ['E', 'D', 'C', 'B', 'A'];
const judgeColors = [Color(0xFF6B7290), Color(0xFF2F6BD6), Color(0xFF16A85A), Color(0xFFE0244A), Color(0xFFFFFFFF)];

/// 判定文字のパチ文字パレット（E銀 D青 C緑 B赤 A虹）
const judgePals = [Pal.silver, Pal.blue, Pal.green, Pal.red, Pal.rainbow];

const nPeople = 100000;
double _erf(double x) {
  final s = x.sign;
  x = x.abs();
  final t = 1 / (1 + .3275911 * x);
  return s * (1 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - .284496736) * t + .254829592) * t * exp(-x * x));
}

int rankOf(double dev) => max(1, (nPeople * (1 - .5 * (1 + _erf((dev - 50) / 10 / sqrt2)))).ceil());
String fmtRank(num r) {
  final s = r.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '$b位';
}

Pal devPal(double v) => v >= 70 ? Pal.rainbow : v >= 63 ? Pal.gold : v >= 56 ? Pal.red : v >= 50 ? Pal.green : v >= 45 ? Pal.blue : Pal.silver;

Color devColor(double v) => v >= 70 ? C.gold : v >= 63 ? const Color(0xFFFF8A9E) : v >= 56 ? const Color(0xFF8DFFBC) : v >= 50 ? const Color(0xFF9FD4FF) : Colors.white;

/// 数字がくるくる変わる表示
class RollingNumber extends StatelessWidget {
  final double value;
  final String Function(double) format;
  final TextStyle style;
  final Duration duration;

  /// 指定するとTextの代わりにこれで描く（パチ文字にしたいとき）
  final Widget Function(String)? builder;
  const RollingNumber({super.key, required this.value, required this.format, this.style = const TextStyle(), this.duration = const Duration(milliseconds: 700), this.builder});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: value),
        duration: duration,
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => builder?.call(format(v)) ?? Text(format(v), style: style),
      );
}
