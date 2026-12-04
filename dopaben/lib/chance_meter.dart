import 'package:flutter/material.dart';

import 'growth.dart';
import 'pachi.dart';
import 'theme.dart';

const _segColors = [Color(0xFF2E8BFF), Color(0xFF18D860), Color(0xFFFF1A3A), Color(0xFFFFC400), Color(0xFFE8E8E8)];

/// 「次の模試の期待度」メーター。保留玉＋期待度名＋7段のゲージ。
/// 育成モードの正解でたまり、模試の保留・確変の抽選に効く。
class ChanceMeter extends StatefulWidget {
  final int points;
  final double changing; // 保留変化中の震え（0〜1）
  final GlobalKey? orbKey;
  final bool dark; // 暗い背景用（HUD・カード）
  const ChanceMeter({super.key, required this.points, this.changing = 0, this.orbKey, this.dark = true});
  @override
  State<ChanceMeter> createState() => _ChanceMeterState();
}

class _ChanceMeterState extends State<ChanceMeter> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 10))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.points;
    final lv = chanceLevelOf(p);
    final next = lv + 1 < chanceSteps.length ? chanceSteps[lv + 1] : null;
    final sub = widget.dark ? C.dim : C.inkSub;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final t = _c.value * 10;
        return Row(children: [
          HoldOrb(key: widget.orbKey, level: lv, t: t, size: 20, changing: widget.changing),
          const SizedBox(width: 6),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('次の模試の期待度 ', style: T.body(10.5, color: sub, height: 1.1)),
                SizedBox(
                  height: 22,
                  child: FittedBox(
                    child: PachiText(chanceNames[lv], size: 18, pal: lv == 0 ? Pal.silver : levelPals[lv], t: t, depth: .06, shine: lv >= 3, jitter: lv >= 4 ? .008 : 0),
                  ),
                ),
                const Spacer(),
                Text(next == null ? 'MAX' : 'あと${next - p}', style: T.body(10.5, color: sub, height: 1.1)),
              ]),
              const SizedBox(height: 3),
              // 7段ゲージ（青→緑→赤→金→ゼブラ→虹）
              Row(children: [
                for (var i = 1; i < chanceSteps.length; i++)
                  Expanded(
                    child: Container(
                      height: 8,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        color: widget.dark ? const Color(0xFF232A4D) : const Color(0xFFE0E3EC),
                      ),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: ((p - chanceSteps[i - 1]) / (chanceSteps[i] - chanceSteps[i - 1])).clamp(0.0, 1.0),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            color: i == 6 || i == 5 ? null : _segColors[i - 1],
                            gradient: i == 6
                                ? LinearGradient(colors: C.rainbow, begin: Alignment(-1 - t % 2, 0), end: Alignment(1 - t % 2, 0), tileMode: TileMode.repeated)
                                : i == 5
                                    ? const LinearGradient(
                                        colors: [Colors.white, Colors.white, Colors.black, Colors.black], stops: [0, .5, .5, 1], end: Alignment(-.8, -1), tileMode: TileMode.repeated)
                                    : null,
                            boxShadow: p >= chanceSteps[i] ? [BoxShadow(color: (i >= 5 ? Colors.white : _segColors[i - 1]).withValues(alpha: .6), blurRadius: 6)] : null,
                          ),
                        ),
                      ),
                    ),
                  ),
              ]),
            ]),
          ),
        ]);
      },
    );
  }
}
