import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../fx.dart';
import '../growth.dart';
import '../theme.dart';
import '../widgets.dart';

const holdColors = [Colors.white, C.blue, C.green, C.red, C.gold];
const holdNames = ['', 'チャンス?', 'チャンス!', '熱い!!', '激アツ!!!', '確定!!!!'];

/// 模試1回分のスロット演出。結果は事前に決まっていて、STOPで止めるだけ（目押しなし）。
class ExamSlot extends StatefulWidget {
  final ExamOutcome o;
  final VoidCallback onDone;
  const ExamSlot({super.key, required this.o, required this.onDone});
  @override
  State<ExamSlot> createState() => _ExamSlotState();
}

class _ExamSlotState extends State<ExamSlot> with TickerProviderStateMixin {
  final _rng = Random();
  late final bool happyo = widget.o.def.type == ExamType.happyo;
  late final int reels = happyo ? 1 : 3;
  late final List<bool> stopped = List.filled(3, false);
  final List<int> orbs = [-1, -1, -1, -1];
  String r0 = '000', r1 = '00.0', r2 = 'E', rh = '合格';
  int? spinJudge;
  bool blackout = false, showDetail = false, kakuhenOn = false, reach = false, canStop = false;
  Completer<void>? _stop;
  Timer? _spin;
  late final AnimationController _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 500))..repeat(reverse: true);
  late final AnimationController _rb = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  ExamResult get r => widget.o.result;
  Size get screen => MediaQuery.of(context).size;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _spin?.cancel();
    _glow.dispose();
    _rb.dispose();
    super.dispose();
  }

  Future<void> _w(int ms) => Future.delayed(Duration(milliseconds: ms));

  Future<void> _waitStop() async {
    _stop = Completer();
    setState(() => canStop = true);
    final auto = Timer(const Duration(milliseconds: 2600), () {
      if (!(_stop?.isCompleted ?? true)) _stop!.complete();
    });
    await _stop!.future;
    auto.cancel();
    if (mounted) setState(() => canStop = false);
  }

  void _tapStop() {
    if (_stop != null && !_stop!.isCompleted && canStop) {
      Hap.tap();
      Sfx.play('select');
      _stop!.complete();
    }
  }

  void _setOrb(int k) {
    // k番目の保留を表示。最後の保留が本当の色、手前ほど控えめ。
    final c = max(0, widget.o.hold - (3 - k));
    setState(() => orbs[k] = c);
    if (c >= 4) {
      Sfx.play('kyuin');
      Hap.big();
      fx.flash(c == 5 ? Colors.white : C.gold, dur: .25, peak: .4);
    } else if (c == 3) {
      Sfx.play('levelup');
      Hap.great();
    } else {
      Sfx.select();
      Hap.tap();
    }
  }

  Future<void> _run() async {
    final o = widget.o;
    if (!mounted) return;
    fx.cutin('${o.def.org} ${o.def.name}', band: happyo ? const Color(0xFFC2185B) : const Color(0xFF1A3CFF), dur: 1.3);
    Sfx.play('fanfare1');
    await _w(1300);
    if (!mounted) return;

    if (o.freeze) {
      setState(() => blackout = true);
      Sfx.play('freeze');
      Hap.bad();
      await _w(1400);
      if (!mounted) return;
      setState(() => blackout = false);
      fx.strobe(times: 10, intervalMs: 55);
      Sfx.play('kyuin');
      Hap.jackpot();
      fx.shake(strength: 12, dur: .5);
    }

    // 回転開始
    _spin = Timer.periodic(const Duration(milliseconds: 55), (_) {
      if (!mounted) return;
      setState(() {
        if (!stopped[0]) {
          r0 = '${_rng.nextInt(r.max == 0 ? 100 : r.max)}'.padLeft(3, '0');
          rh = _rng.nextBool() ? '合格' : '不合格';
        }
        if (!stopped[1]) r1 = (30 + _rng.nextDouble() * 50).toStringAsFixed(1);
        if (!stopped[2] && !reach) r2 = judgeLetters[_rng.nextInt(5)];
      });
      Sfx.tick();
    });
    _setOrb(0);
    await _w(500);
    _setOrb(1);

    if (happyo) return _runHappyo();

    // ---- 1: 得点 ----
    await _waitStop();
    setState(() {
      stopped[0] = true;
      r0 = '${r.score}';
    });
    Sfx.play('coin');
    Hap.good();
    _setOrb(2);
    await _w(400);

    // ---- 2: 偏差値 ----
    await _waitStop();
    setState(() {
      stopped[1] = true;
      r1 = r.dev.toStringAsFixed(1);
    });
    final up = r.dev - o.prevDev;
    if (up >= 3) {
      Sfx.play('levelup');
      Hap.great();
      fx.float('偏差値 ${up >= 0 ? '+' : ''}${up.toStringAsFixed(1)}', Offset(screen.width / 2, screen.height * .42), color: C.green, size: 26);
    } else {
      Sfx.play(up >= 0 ? 'coin' : 'down');
    }
    _setOrb(3);
    await _w(500);

    // ---- 3: 判定（リーチ演出） ----
    await _waitStop();
    if (!mounted) return;
    final j = r.judge;
    if (j >= 3 || o.hold >= 4) {
      setState(() => reach = true);
      fx.cutin(o.hold >= 5 ? '★ 激熱リーチ ★' : 'リーチ!!', band: o.hold >= 5 ? const Color(0xFF7A2CFF) : C.red, dur: 1.2);
      Sfx.play('heartbeat');
      Hap.heartbeat();
      await _w(900);
      // ゆっくり E→A を回して止める
      final steps = 10 + j;
      for (var s = 0; s <= steps; s++) {
        if (!mounted) return;
        setState(() => r2 = judgeLetters[(s + (5 - (steps % 5)) + j) % 5]);
        Sfx.roulette(s);
        await _w(60 + s * 18);
      }
    }
    _spin?.cancel();
    setState(() {
      stopped[2] = true;
      r2 = judgeLetters[j];
      reach = false;
    });
    final uname = r.univ;
    if (j == 4) {
      fx.pop('$uname\nA判定!!', rainbow: true, size: 44, dur: 2.0);
      Sfx.play('fanfare3');
      Hap.jackpot();
      fx.strobe(times: 10, intervalMs: 60);
      fx.fireworks(screen, n: 7);
      fx.confettiRain(screen, count: 160);
      fx.shake(strength: 12, dur: .6);
    } else if (j == 3) {
      fx.pop('B判定!', color: const Color(0xFFFF8A9E), size: 50);
      Sfx.play('fanfare2');
      Hap.great();
      fx.burst(Offset(screen.width / 2, screen.height * .4), count: 70, colors: FxController.red, speed: 450);
    } else if (j == 2) {
      fx.pop('C判定', color: C.green, size: 46);
      Sfx.play('fanfare1');
      Hap.good();
    } else {
      fx.pop('${judgeLetters[j]}判定…', color: C.dim, size: 42);
      Sfx.play('down');
      Hap.tap();
    }
    if (j > o.prevJudge) {
      await _w(700);
      fx.float('判定 ${judgeLetters[o.prevJudge]} → ${judgeLetters[j]}', Offset(screen.width / 2, screen.height * .3), color: C.gold, size: 24);
    }
    await _w(j == 4 ? 1600 : 900);
    if (!mounted) return;

    if (o.kakuhen) {
      setState(() => kakuhenOn = true);
      fx.cutin('🌈 確変突入 🌈 2か月間 伸び×1.5', band: const Color(0xFFC300FF), dur: 1.8);
      Sfx.play('kyuin');
      Sfx.play('levelup');
      Hap.jackpot();
      fx.strobe(times: 8, intervalMs: 70);
      await _w(1800);
    }
    if (mounted) setState(() => showDetail = true);
  }

  Future<void> _runHappyo() async {
    await _waitStop();
    if (!mounted) return;
    _setOrb(2);
    await _w(500);
    _setOrb(3);
    setState(() => reach = true);
    fx.cutin('運命の合格発表…', band: Colors.black, dur: 1.4);
    Sfx.play('drumroll');
    Hap.heartbeat();
    await _w(1600);
    _spin?.cancel();
    if (!mounted) return;
    final ok = r.judge == 1;
    setState(() {
      stopped[0] = true;
      rh = ok ? '合格' : '不合格';
      reach = false;
    });
    if (ok) {
      fx.flash(Colors.white, dur: .6, peak: 1);
      fx.pop('🌸 合格 🌸', sub: r.univ, rainbow: true, size: 60, dur: 3.2);
      Sfx.play('fanfare3');
      Sfx.play('kyuin');
      Timer(const Duration(milliseconds: 1300), () => Sfx.play('fanfare3'));
      Hap.jackpot();
      fx.strobe(times: 14, intervalMs: 55);
      fx.fireworks(screen, n: 12);
      fx.confettiRain(screen, count: 260);
      fx.shake(strength: 16, dur: .9);
    } else {
      fx.pop('不合格', color: C.dim, size: 50, dur: 2.0);
      Sfx.play('down');
      Hap.bad();
    }
    await _w(ok ? 3000 : 1600);
    if (mounted) setState(() => showDetail = true);
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o;
    final rainbowFrame = kakuhenOn || o.hold >= 5 && orbs[3] >= 5;
    return Stack(children: [
      ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        // ---- 筐体 ----
        AnimatedBuilder(
          animation: Listenable.merge([_glow, _rb]),
          builder: (_, _) {
            final hc = orbs[3] >= 0 ? (orbs[3] >= 5 ? Colors.white : holdColors[orbs[3]]) : C.line;
            return Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: rainbowFrame
                    ? SweepGradient(colors: C.rainbow, transform: GradientRotation(_rb.value * 2 * pi))
                    : LinearGradient(colors: [hc, hc.withValues(alpha: .4)]),
                boxShadow: [BoxShadow(color: (rainbowFrame ? Colors.white : hc).withValues(alpha: .25 + _glow.value * .35), blurRadius: 24)],
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                decoration: BoxDecoration(color: const Color(0xFF0A0D1E), borderRadius: BorderRadius.circular(18)),
                child: Column(children: [
                  Text(o.def.org, style: T.body(12, color: C.dim, height: 1.2)),
                  Text(o.def.name, textAlign: TextAlign.center, style: T.dopa(20)),
                  const SizedBox(height: 2),
                  Text('${monthLabel(r.month)}・${o.def.typeLabel}', style: T.body(12, color: C.dim, height: 1.3)),
                  const SizedBox(height: 14),
                  if (happyo)
                    _reel('合否', rh, stopped[0], color: rh == '合格' && stopped[0] ? C.gold : Colors.white, big: true)
                  else
                    Row(children: [
                      Expanded(child: _reel('得点', r0, stopped[0], sub: '/${r.max}')),
                      const SizedBox(width: 8),
                      Expanded(child: _reel('偏差値', r1, stopped[1], color: stopped[1] ? devColor(r.dev) : Colors.white)),
                      const SizedBox(width: 8),
                      Expanded(child: _reel('判定', r2, stopped[2], color: stopped[2] ? (r.judge == 4 ? C.gold : judgeColors[r.judge] == Colors.white ? Colors.white : judgeColors[r.judge]) : Colors.white, rainbow: stopped[2] && r.judge == 4, reach: reach)),
                    ]),
                  const SizedBox(height: 14),
                  // 保留
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('保留 ', style: T.body(11, color: C.dim)),
                    for (var k = 0; k < 4; k++) _orb(orbs[k]),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 92,
                      child: Text(orbs[3] > 0 ? holdNames[orbs[3]] : '', style: T.dopa(14, color: orbs[3] >= 5 ? C.gold : (orbs[3] > 0 ? holdColors[orbs[3]] : C.dim))),
                    ),
                  ]),
                  if (kakuhenOn) ...[
                    const SizedBox(height: 10),
                    OutlineText('確変中', style: T.dopa(22), rainbow: true, shift: _rb.value * 2, stroke: 4),
                  ],
                ]),
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        if (!showDetail)
          Center(
            child: GestureDetector(
              onTapDown: (_) => _tapStop(),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: canStop ? 1 : .35,
                child: Container(
                  width: 120,
                  height: 120,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(colors: [Color(0xFFFF5A6E), Color(0xFFB0001F)]),
                    border: Border.all(color: Colors.white24, width: 4),
                    boxShadow: [BoxShadow(color: C.red.withValues(alpha: canStop ? .7 : .2), blurRadius: 24)],
                  ),
                  child: Text('STOP', style: T.dopa(26)),
                ),
              ),
            ),
          ),
        if (showDetail) _detail(),
      ]),
      if (blackout)
        Positioned.fill(
          child: Container(color: Colors.black, alignment: Alignment.center, child: Text('・・・', style: T.dopa(30))),
        ),
    ]);
  }

  Widget _reel(String label, String v, bool stop, {String? sub, Color color = Colors.white, bool rainbow = false, bool reach = false, bool big = false}) {
    return Column(children: [
      Text(label, style: T.body(11, color: C.dim, height: 1.2)),
      const SizedBox(height: 4),
      Container(
        height: big ? 100 : 78,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2A2F4A), Color(0xFFF2F2F2), Color(0xFFF2F2F2), Color(0xFF2A2F4A)], stops: [0, .2, .8, 1]),
          border: Border.all(color: reach ? C.red : (stop ? color.withValues(alpha: .9) : Colors.white24), width: reach || stop ? 3 : 1.5),
          boxShadow: stop || reach ? [BoxShadow(color: (reach ? C.red : color).withValues(alpha: .6), blurRadius: 16)] : null,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Opacity(
                opacity: stop || reach ? 1 : .75,
                child: rainbow
                    ? OutlineText(v, style: T.dopa(big ? 52 : 40), rainbow: true, shift: _rb.value * 2, stroke: 4)
                    : Text(v, style: T.dopa(big ? 52 : 38, color: stop ? _ink(color) : const Color(0xFF1C1F2A))),
              ),
              if (sub != null && stop) Text(sub, style: T.body(11, color: C.inkSub, height: 2)),
            ]),
          ),
        ),
      ),
    ]);
  }

  // 白いリール上で読める色に
  Color _ink(Color c) => c == Colors.white ? C.ink : (c == C.gold ? const Color(0xFFB07800) : HSLColor.fromColor(c).withLightness(.38).toColor());

  Widget _orb(int c) {
    final rainbow = c >= 5;
    return Container(
      width: 18,
      height: 18,
      margin: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c < 0 ? const Color(0xFF232A4D) : (rainbow ? null : holdColors[c]),
        gradient: rainbow ? SweepGradient(colors: C.rainbow, transform: GradientRotation(_rb.value * 2 * pi)) : null,
        boxShadow: c >= 1 ? [BoxShadow(color: (rainbow ? Colors.white : holdColors[c]).withValues(alpha: .8), blurRadius: 10)] : null,
      ),
    );
  }

  // ---- 結果詳細（見やすく） ----
  Widget _detail() {
    final o = widget.o;
    if (happyo) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(14)),
          child: Text(r.judge == 1 ? '${r.univ}に合格しました。36か月の積み重ねの成果です！' : '${r.univ}は不合格でした。最終的な実力（共テ4割・二次6割で換算した偏差値）は ${r.dev.toStringAsFixed(1)}、ボーダーは ${univByName(r.univ).border.round()} でした。',
              style: T.body(15, height: 1.8)),
        ),
        const SizedBox(height: 14),
        _btn('結果をまとめて見る'),
      ]);
    }
    final up = r.dev - o.prevDev;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('個人成績', style: T.body(15, w: FontWeight.w800)),
            const Spacer(),
            Text('前回比 ${up >= 0 ? '+' : ''}${up.toStringAsFixed(1)}', style: T.body(13, color: up >= 0 ? C.ok : C.ng, w: FontWeight.w700)),
          ]),
          const Divider(),
          for (final c in categories)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                SizedBox(width: 48, child: Text(c, style: T.body(14, w: FontWeight.w700))),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: ((r.subDev[c] ?? 50) - 25) / 60, minHeight: 10, color: _barColor(r.subDev[c] ?? 50), backgroundColor: const Color(0xFFE3E3E3)),
                  ),
                ),
                SizedBox(width: 48, child: Text((r.subDev[c] ?? 0).toStringAsFixed(1), textAlign: TextAlign.right, style: T.body(14, w: FontWeight.w700))),
              ]),
            ),
          const Divider(),
          Text('志望校：${r.univ}（ボーダー偏差値 ${univByName(r.univ).border.round()}）', style: T.body(13, color: C.inkSub)),
          Text('判定：${judgeLetters[r.judge]}（前回 ${judgeLetters[o.prevJudge]}）', style: T.body(14, w: FontWeight.w800)),
        ]),
      ),
      const SizedBox(height: 14),
      _btn('OK'),
    ]);
  }

  Color _barColor(double d) => d >= 65 ? const Color(0xFFE0A800) : d >= 55 ? C.ok : d >= 45 ? const Color(0xFF2F6BD6) : C.ng;

  Widget _btn(String t) => FilledButton(
        onPressed: widget.onDone,
        style: FilledButton.styleFrom(backgroundColor: C.gold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        child: Text(t, style: T.body(17, color: Colors.black, w: FontWeight.w800, height: 1.2)),
      );
}
