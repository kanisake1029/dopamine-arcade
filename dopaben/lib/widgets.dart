import 'dart:math';

import 'package:flutter/material.dart';

import 'theme.dart';

/// 模試判定（ゲーム上の演出）
class Target {
  final String name;
  final double th;
  const Target(this.name, this.th);
}

const targets = [Target('地方国公立', 56), Target('難関私大', 63), Target('最難関国立', 70)];
const judgeLetters = ['E', 'D', 'C', 'B', 'A'];
const judgeColors = [Color(0xFF6B7290), Color(0xFF2F6BD6), Color(0xFF16A85A), Color(0xFFE0244A), Color(0xFFFFFFFF)];

int judgeOf(double dev, double th) {
  final d = dev - th;
  return d >= 0 ? 4 : d >= -3 ? 3 : d >= -6 ? 2 : d >= -9 ? 1 : 0;
}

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

Color devColor(double v) => v >= 70 ? C.gold : v >= 63 ? const Color(0xFFFF8A9E) : v >= 56 ? const Color(0xFF8DFFBC) : v >= 50 ? const Color(0xFF9FD4FF) : Colors.white;

/// 判定ランプ（E〜A）。current が点滅、spin を指定するとそのランプが白く光る（ルーレット中）。
class JudgeLamps extends StatefulWidget {
  final int current;
  final int? spin;
  final double height;
  const JudgeLamps({super.key, required this.current, this.spin, this.height = 24});
  @override
  State<JudgeLamps> createState() => _JudgeLampsState();
}

class _JudgeLampsState extends State<JudgeLamps> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 600))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final on = _c.value < .5;
        return Row(
          children: List.generate(5, (i) {
            final cur = i == widget.current && widget.spin == null;
            final spin = widget.spin == i;
            final lit = i < widget.current;
            Color bg = const Color(0xFF1A2147);
            Color fg = const Color(0xFF3A4478);
            Gradient? grad;
            List<BoxShadow>? glow;
            if (lit) {
              bg = const Color(0xFF2B3780);
              fg = Colors.white70;
            }
            if (cur) {
              fg = Colors.white;
              if (i == 4) {
                grad = LinearGradient(colors: C.rainbow, begin: Alignment(-1 + _c.value * 2, 0), end: Alignment(1 + _c.value * 2, 0), tileMode: TileMode.repeated);
                glow = [const BoxShadow(color: Colors.white, blurRadius: 14)];
              } else {
                bg = judgeColors[i].withValues(alpha: on ? 1 : .55);
                glow = [BoxShadow(color: judgeColors[i].withValues(alpha: on ? .9 : .3), blurRadius: on ? 14 : 4)];
              }
            }
            if (spin) {
              bg = Colors.white;
              fg = Colors.black;
              grad = null;
              glow = [const BoxShadow(color: Colors.white, blurRadius: 14)];
            }
            return Expanded(
              child: Container(
                height: widget.height,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: grad == null ? bg : null, gradient: grad, borderRadius: BorderRadius.circular(6), boxShadow: glow),
                child: Text(judgeLetters[i], style: T.dopa(widget.height * .55, color: fg)),
              ),
            );
          }),
        );
      },
    );
  }
}

/// 数字がくるくる変わる表示
class RollingNumber extends StatelessWidget {
  final double value;
  final String Function(double) format;
  final TextStyle style;
  final Duration duration;
  const RollingNumber({super.key, required this.value, required this.format, required this.style, this.duration = const Duration(milliseconds: 700)});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: value),
        duration: duration,
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text(format(v), style: style),
      );
}
