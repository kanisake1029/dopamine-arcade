import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../fx.dart';
import '../growth.dart';
import '../theme.dart';
import '../widgets.dart';

/// 保留の見た目レベル: 0白 1青 2緑 3赤 4金 5ゼブラ 6虹
const holdNames = ['', 'チャンス?', 'チャンス!', '熱い!!', '激アツ!!!', 'ゼブラ!?', '確定!!!!'];
const _holdGlow = [Colors.white, Color(0xFF2E8BFF), Color(0xFF18D860), Color(0xFFFF1A3A), Color(0xFFFFC400), Color(0xFFFFE680), Colors.white];

/// 模試1回分のスロット演出。結果は事前に決まっていて、STOPで止めるだけ（目押しなし）。
///
/// 流れ: カットイン → (フリーズ) → 回転・保留出現 → 保留変化 → 得点STOP → 偏差値STOP
///       → (ステップアップ予告) → 判定リーチ → (PUSH) → (復活) → 判定 → (確変 / 確変昇格)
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
  late final List<bool> stopped = List.filled(3, false);
  final List<int> orbs = [-1, -1, -1, -1];
  double orbChanging = 0;
  String r0 = '000', r1 = '00.0', r2 = 'E', rh = '合格';
  bool blackout = false, showDetail = false, kakuhenOn = false, reach = false, canStop = false, push = false;
  String blackText = '';
  Completer<void>? _stop;
  Timer? _spin;
  final _sw = Stopwatch()..start();
  late final AnimationController _frame = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  /// 保留の本当の見た目レベル（0〜6）
  late final int level = () {
    final h = widget.o.hold;
    if (h >= 5) return 6;
    if (h == 4 && (happyo ? r.judge == 1 : r.judge == 4) && _rng.nextDouble() < .4) return 5;
    return h;
  }();

  ExamResult get r => widget.o.result;
  Size get screen => MediaQuery.of(context).size;
  double get _t => _sw.elapsedMilliseconds / 1000;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _spin?.cancel();
    _frame.dispose();
    fx.aura(null);
    Sfx.bgm(null);
    super.dispose();
  }

  Future<void> _w(int ms) => Future.delayed(Duration(milliseconds: ms));

  Future<void> _waitStop({bool asPush = false, int autoMs = 2600}) async {
    _stop = Completer();
    setState(() {
      canStop = true;
      push = asPush;
    });
    final auto = Timer(Duration(milliseconds: autoMs), () {
      if (!(_stop?.isCompleted ?? true)) _stop!.complete();
    });
    await _stop!.future;
    auto.cancel();
    if (mounted) {
      setState(() {
        canStop = false;
        push = false;
      });
    }
  }

  void _tapStop() {
    if (_stop != null && !_stop!.isCompleted && canStop) {
      Hap.tap();
      Sfx.play(push ? 'gakon' : 'reelstop');
      _stop!.complete();
    }
  }

  /* ---------------- 保留 ---------------- */
  void _showOrb(int k, int lv) {
    setState(() => orbs[k] = lv);
    Sfx.play('select', vol: .6);
    Hap.tap();
  }

  /// 保留変化：ブルブル震えて → パキーンと色が上がる。一発変化と段階変化がある。
  Future<void> _holdChange() async {
    final from = orbs[3];
    if (from >= level) return;
    final oneShot = level >= 4 && _rng.nextDouble() < .35; // 一発で一気に上がる（熱い）
    final steps = oneShot ? [level] : [for (var l = from + 1; l <= level; l++) l];
    for (final lv in steps) {
      if (!mounted) return;
      // 予兆：震える
      Sfx.play('yokoku', vol: .8);
      Hap.rumble(320);
      for (var i = 0; i <= 8; i++) {
        if (!mounted) return;
        setState(() => orbChanging = i / 8);
        await _w(40);
      }
      if (!mounted) return;
      setState(() {
        orbs[3] = lv;
        orbChanging = 0;
      });
      final at = _orbCenter();
      fx.burst(at, count: 22 + lv * 6, colors: lv >= 6 ? FxController.rainbow : (lv == 5 ? FxController.zebra : [_holdGlow[lv], Colors.white]), speed: 260, shape: 1, size: 3, gravity: 120);
      if (lv >= 6) {
        Sfx.play('premium');
        Sfx.play('pakiin');
        Hap.premium();
        fx.sweep();
        fx.strobe(times: 8, intervalMs: 55);
        fx.float('虹保留!!', at.translate(0, -30), pal: Pal.rainbow, size: 30);
      } else if (lv == 5) {
        Sfx.play('gakon');
        Sfx.play('pakiin');
        Hap.stamp();
        fx.flash(Colors.white, dur: .3, peak: .7);
        fx.float('ゼブラ!!', at.translate(0, -30), pal: Pal.zebra, size: 28);
      } else if (lv == 4) {
        Sfx.play('kyuin');
        Sfx.play('pakiin');
        Hap.kyuin();
        fx.goldStrobe(times: 4);
        fx.float('金保留!!', at.translate(0, -30), pal: Pal.gold, size: 26);
      } else {
        Sfx.play('pakiin', vol: .8);
        Hap.pakiin();
        fx.flash(_holdGlow[lv], dur: .2, peak: .3);
      }
      fx.punch(amount: .015 + lv * .006);
      await _w(lv >= 4 ? 700 : 380);
    }
  }

  final _orbKey = GlobalKey();
  Offset _orbCenter() {
    final b = _orbKey.currentContext?.findRenderObject() as RenderBox?;
    if (b == null) return Offset(screen.width / 2, screen.height * .4);
    return b.localToGlobal(b.size.center(Offset.zero));
  }

  /* ---------------- 予告 ---------------- */
  /// ステップアップ予告：段数が多いほど熱い
  Future<void> _stepUp() async {
    final n = level >= 6 ? 4 : (level >= 4 ? 3 : 2);
    const looks = [
      ('チャンス', Color(0xFF1A3CFF), Band.plain, Cut.band),
      ('チャンス!!', Color(0xFF0FA84A), Band.plain, Cut.band),
      ('激アツ!!', Color(0xFFE60033), Band.gold, Cut.slash),
      ('超激アツ!!!', Color(0xFFE60033), Band.zebra, Cut.slash),
    ];
    for (var i = 0; i < n; i++) {
      if (!mounted) return;
      final (txt, band, bfx, cut) = looks[i];
      fx.cutin(txt, band: band, bandFx: i == 3 && level >= 6 ? Band.rainbow : bfx, cut: cut, dur: .75, jitter: i >= 2 ? .01 : 0);
      Sfx.play(i >= 2 ? 'uwanose' : 'yokoku');
      i >= 2 ? Hap.big() : Hap.great();
      if (i >= 2) fx.shake(strength: 5 + i * 2.0, dur: .3);
      await _w(620);
    }
  }

  /* ---------------- 本編 ---------------- */
  Future<void> _run() async {
    final o = widget.o;
    if (!mounted) return;
    fx.cutin('${o.def.org} ${o.def.name}', band: happyo ? const Color(0xFFC2185B) : const Color(0xFF1A3CFF), dur: 1.3);
    Sfx.play('fanfare1');
    await _w(1300);
    if (!mounted) return;

    if (o.freeze) await _freeze();
    if (!mounted) return;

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

    // 保留出現（手前3つは控えめ、最後の1つが本命。最初は低い色で出て、あとで変化する）
    for (var k = 0; k < 3; k++) {
      _showOrb(k, min(level, max(0, min(2, level - (3 - k)))));
      await _w(220);
    }
    // 保留は「ためてきた期待度」の色で出て、そこから保留変化する
    final start = min(level, widget.o.chanceLevel >= 6 ? 4 : widget.o.chanceLevel);
    _showOrb(3, start);
    await _w(500);
    if (!mounted) return;
    await _holdChange();
    if (!mounted) return;

    if (happyo) return _runHappyo();

    // ---- 1: 得点 ----
    await _waitStop();
    if (!mounted) return;
    setState(() {
      stopped[0] = true;
      r0 = '${r.score}';
    });
    Sfx.play('coin');
    Hap.good();
    fx.punch(amount: .015);
    await _w(400);

    // ---- 2: 偏差値 ----
    await _waitStop();
    if (!mounted) return;
    setState(() {
      stopped[1] = true;
      r1 = r.dev.toStringAsFixed(1);
    });
    final up = r.dev - o.prevDev;
    if (up >= 3) {
      Sfx.play('levelup');
      Hap.great();
      fx.float('偏差値 ${up >= 0 ? '+' : ''}${up.toStringAsFixed(1)}', Offset(screen.width / 2, screen.height * .42), pal: up >= 5 ? Pal.gold : Pal.green, size: 28);
    } else {
      Sfx.play(up >= 0 ? 'coin' : 'down');
    }
    fx.punch(amount: .015);
    await _w(500);
    if (!mounted) return;

    // ---- 予告 ----
    if (level >= 3) await _stepUp();
    if (!mounted) return;

    // ---- 3: 判定（リーチ演出） ----
    await _waitStop();
    if (!mounted) return;
    final j = r.judge;
    if (j >= 3 || level >= 4) {
      await _reach(j);
      if (!mounted) return;
    }
    _spin?.cancel();
    Sfx.bgm(null);
    setState(() {
      stopped[2] = true;
      r2 = judgeLetters[j];
      reach = false;
    });
    await _announce(j);
    if (!mounted) return;
    if (j > o.prevJudge) {
      await _w(700);
      fx.float('判定 ${judgeLetters[o.prevJudge]} → ${judgeLetters[j]}', Offset(screen.width / 2, screen.height * .3), pal: Pal.gold, size: 26);
    }
    await _w(j == 4 ? 1600 : 900);
    if (!mounted) return;

    if (o.kakuhen) await _kakuhen();
    if (mounted) setState(() => showDetail = true);
  }

  /// フリーズ（確変濃厚のプレミア）：暗転 → 無音 → ガコン → 一撃スタンプ
  Future<void> _freeze() async {
    setState(() {
      blackout = true;
      blackText = '';
    });
    Sfx.play('freeze');
    Hap.bad();
    await _w(900);
    if (!mounted) return;
    setState(() => blackText = '・・・');
    await _w(800);
    if (!mounted) return;
    setState(() => blackout = false);
    fx.stamp(happyo ? '桜' : '確変濃厚', sub: 'PREMIUM', pal: happyo ? Pal.pink : Pal.rainbow, font: PFont.boku, size: happyo ? 150 : 84, dur: 1.8);
    fx.strobe(times: 12, intervalMs: 55);
    Sfx.play('gekiatsu');
    Sfx.play('premium');
    Hap.premium();
    fx.sweep();
    await _w(1900);
  }

  /// リーチ：うなる低音・振動・画面の縁の鼓動、リールが震える。熱いときはPUSHボタン。
  Future<void> _reach(int j) async {
    setState(() => reach = true);
    Sfx.play('tenpai');
    Sfx.bgm('bgm_chance', vol: .45);
    Hap.rumble(1200);
    if (level >= 6) {
      fx.cutin('リーチ!!', bandFx: Band.rainbow, cut: Cut.slash, dur: 1.3, jitter: .012);
    } else if (level == 5) {
      fx.cutin('ゼブラリーチ!!', bandFx: Band.zebra, cut: Cut.slash, dur: 1.3, jitter: .01);
    } else if (level == 4) {
      fx.cutin('激アツリーチ!!', bandFx: Band.gold, cut: Cut.double, dur: 1.3, jitter: .008);
    } else {
      fx.cutin('リーチ!!', band: C.red, cut: Cut.double, dur: 1.2);
    }
    fx.shake(strength: 6, dur: .3);
    await _w(1000);
    // 心臓の鼓動に合わせて縁が光る
    final beat = Timer.periodic(const Duration(milliseconds: 600), (_) {
      fx.pulse(level >= 4 ? const Color(0xFFFFC400) : C.red, dur: .5);
      Sfx.play('heartbeat', vol: .7);
      Hap.heartbeat();
    });
    // ゆっくり E→A を回す（最後は目標の1つ手前で止める）
    final revival = j == 4 && _rng.nextDouble() < .3; // 復活演出
    final land = revival ? 3 : j;
    final steps = 10 + land;
    for (var s = 0; s <= steps; s++) {
      if (!mounted) {
        beat.cancel();
        return;
      }
      setState(() => r2 = judgeLetters[(s + (5 - (steps % 5)) + land) % 5]);
      Sfx.roulette(s);
      await _w(60 + s * 22);
    }
    beat.cancel();
    if (!mounted) return;
    if (level >= 4 || revival) {
      // PUSH!! で止める
      fx.pulse(Colors.white, dur: .4);
      Sfx.play('yokoku');
      Hap.kyuin();
      await _waitStop(asPush: true, autoMs: 3500);
      if (!mounted) return;
      fx.flash(Colors.white, dur: .3, peak: 1);
      fx.shake(strength: 12, dur: .4);
      Hap.stamp();
    }
    if (revival) {
      // いったんB判定で止まって… 復活！
      setState(() => r2 = 'B');
      Sfx.bgm(null);
      Sfx.play('down');
      await _w(1100);
      if (!mounted) return;
      fx.stamp('復活!!', pal: Pal.gold, font: PFont.boku, size: 110, dur: 1.4);
      Sfx.play('gekiatsu');
      Hap.stamp();
      await _w(1300);
    }
  }

  Future<void> _announce(int j) async {
    final uname = r.univ;
    if (j == 4) {
      fx.stamp('A判定', sub: uname, pal: Pal.rainbow, font: PFont.brush, size: 100, dur: 2.0);
      Sfx.play('fanfare3');
      Sfx.play('kakuhen');
      Hap.jackpot();
      fx.strobe(times: 10, intervalMs: 60);
      fx.fireworks(screen, n: 7);
      fx.confettiRain(screen, count: 160);
      fx.sweep();
      fx.glitter(screen);
    } else if (j == 3) {
      fx.pop('B判定!', pal: Pal.red, font: PFont.brush, size: 56, jitter: .006);
      Sfx.play('fanfare2');
      Sfx.play('uwanose');
      Hap.great();
      fx.punch(amount: .04);
      fx.burst(Offset(screen.width / 2, screen.height * .4), count: 70, colors: FxController.red, speed: 450);
    } else if (j == 2) {
      fx.pop('C判定', pal: Pal.green, size: 48);
      Sfx.play('fanfare1');
      Hap.good();
    } else {
      fx.pop('${judgeLetters[j]}判定…', pal: Pal.silver, size: 42);
      Sfx.play('down');
      Hap.tap();
    }
  }

  /// 確変突入。35%で「通常…？→ 確変昇格!!」の昇格演出を挟む。超確変は「確変→超確変」に上乗せ。
  Future<void> _kakuhen() async {
    final sup = widget.o.superKakuhen;
    final promote = _rng.nextDouble() < .35;
    if (promote) {
      fx.cutin('通常終了…?', band: const Color(0xFF30344A), dur: 1.1, pal: Pal.silver);
      Sfx.play('down');
      await _w(1300);
      if (!mounted) return;
      Sfx.play('yokoku');
      Hap.rumble(500);
      fx.pulse(const Color(0xFFC300FF), dur: .6);
      await _w(600);
      if (!mounted) return;
      fx.stamp('昇格', sub: '確変昇格!!', pal: Pal.rainbow, font: PFont.boku, size: 130, dur: 1.6);
    } else {
      fx.flash(Colors.black, dur: .3, peak: .9);
      await _w(250);
      if (!mounted) return;
      fx.stamp('確変', sub: '2か月間 伸び×1.5', pal: Pal.rainbow, font: PFont.boku, size: 140, dur: 1.6);
    }
    Sfx.play('gakon');
    Sfx.play('kakuhen');
    Sfx.seq(['kyuin', 'kyuin', 'kyuin'], gapMs: 300);
    Hap.premium();
    fx.strobe(times: 10, intervalMs: 60);
    await _w(1500);
    if (!mounted) return;
    if (sup) {
      // 上乗せ：確変 → 超確変
      fx.pulse(Colors.white, dur: .5);
      Sfx.play('yokoku');
      Hap.rumble(400);
      await _w(500);
      if (!mounted) return;
      fx.stamp('超確変', sub: '3か月間 伸び×2.0', pal: Pal.zebra, font: PFont.boku, size: 110, dur: 1.8);
      Sfx.play('uwanose');
      Sfx.play('gekiatsu');
      Hap.premium();
      fx.sweep();
      fx.glitter(screen, count: 30);
      await _w(1800);
      if (!mounted) return;
    }
    setState(() => kakuhenOn = true);
    fx.aura(C.rainbow.take(7).toList());
    fx.cutin(sup ? '超確変突入!! 伸び×2.0' : '確変突入!! 伸び×1.5', bandFx: sup ? Band.zebra : Band.rainbow, cut: Cut.double, dur: 1.8);
    fx.confettiRain(screen, count: 140);
    fx.sweep();
    Sfx.bgm('bgm_rush', vol: .35);
    await _w(1800);
  }

  Future<void> _runHappyo() async {
    await _waitStop();
    if (!mounted) return;
    setState(() => reach = true);
    fx.cutin('運命の合格発表…', band: Colors.black, dur: 1.4, pal: Pal.silver);
    Sfx.play('drumroll');
    Sfx.bgm('bgm_chance', vol: .4);
    Hap.heartbeat();
    await _w(1600);
    if (!mounted) return;
    final ok = r.judge == 1;
    if (level >= 4) {
      fx.pulse(const Color(0xFFFF6AAE), dur: .6);
      Sfx.play('yokoku');
      Hap.kyuin();
      await _waitStop(asPush: true, autoMs: 4000);
      if (!mounted) return;
      fx.flash(Colors.white, dur: .3, peak: 1);
      Hap.stamp();
    }
    _spin?.cancel();
    Sfx.bgm(null);
    setState(() {
      stopped[0] = true;
      rh = ok ? '合格' : '不合格';
      reach = false;
    });
    if (ok) {
      fx.stamp('合格', sub: r.univ, pal: level >= 6 ? Pal.rainbow : Pal.pink, font: PFont.boku, size: 150, dur: 3.0);
      Sfx.play('fanfare3');
      Sfx.play('premium');
      Timer(const Duration(milliseconds: 1300), () => Sfx.play('fanfare3'));
      Hap.premium();
      fx.strobe(times: 14, intervalMs: 55);
      fx.fireworks(screen, n: 12);
      fx.confettiRain(screen, count: 200, colors: FxController.pink);
      fx.confettiRain(screen, count: 80);
      fx.sweep(dur: 1.0);
      fx.glitter(screen, count: 40);
      fx.aura(const [Color(0xFFFF6AAE), Colors.white, Color(0xFFFFD700), Color(0xFFFFC2DC)]);
    } else {
      fx.pop('不合格', pal: Pal.silver, size: 50, dur: 2.0);
      Sfx.play('down');
      Hap.bad();
    }
    await _w(ok ? 3000 : 1600);
    if (mounted) setState(() => showDetail = true);
  }

  /* ---------------- 画面 ---------------- */
  @override
  Widget build(BuildContext context) {
    final o = widget.o;
    final lv = orbs[3];
    return Stack(children: [
      ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        // ---- 筐体 ----
        AnimatedBuilder(
          animation: _frame,
          builder: (_, _) {
            final t = _t;
            final rainbowFrame = kakuhenOn || lv >= 6;
            final hc = lv >= 0 ? _holdGlow[lv] : C.line;
            final pulse = .5 + .5 * sin(t * (reach ? 14 : 6));
            final Gradient frameGrad = rainbowFrame
                ? SweepGradient(colors: C.rainbow, transform: GradientRotation(t * 3))
                : lv == 5
                    ? const LinearGradient(colors: [Colors.white, Colors.white, Colors.black, Colors.black], stops: [0, .5, .5, 1], end: Alignment(-.85, -.85), tileMode: TileMode.repeated)
                    : LinearGradient(colors: [hc, hc.withValues(alpha: .4)]);
            return Container(
              padding: EdgeInsets.all(reach ? 5 : 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: frameGrad,
                boxShadow: [BoxShadow(color: (rainbowFrame ? Colors.white : hc).withValues(alpha: .25 + pulse * .4), blurRadius: reach ? 34 : 24)],
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                decoration: BoxDecoration(color: const Color(0xFF0A0D1E), borderRadius: BorderRadius.circular(18)),
                child: Column(children: [
                  Text(o.def.org, style: T.body(12, color: C.dim, height: 1.2)),
                  FittedBox(child: PachiText(o.def.name, size: 22, pal: Pal.silver, t: t, depth: .06, shine: false)),
                  Text('${monthLabel(r.month)}・${o.def.typeLabel}', style: T.body(12, color: C.dim, height: 1.3)),
                  const SizedBox(height: 12),
                  if (happyo)
                    _reel('合否', rh, stopped[0], t, pal: stopped[0] ? (rh == '合格' ? Pal.pink : Pal.silver) : Pal.silver, big: true, font: PFont.boku)
                  else
                    Row(children: [
                      Expanded(child: _reel('得点', r0, stopped[0], t, sub: '/${r.max}', pal: Pal.gold)),
                      const SizedBox(width: 8),
                      Expanded(child: _reel('偏差値', r1, stopped[1], t, pal: devPal(r.dev))),
                      const SizedBox(width: 8),
                      Expanded(child: _reel('判定', r2, stopped[2], t, pal: stopped[2] ? judgePals[r.judge] : (reach ? Pal.red : Pal.silver), reach: reach, font: PFont.brush)),
                    ]),
                  const SizedBox(height: 12),
                  // 保留
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('保留 ', style: T.body(11, color: C.dim)),
                    for (var k = 0; k < 3; k++) HoldOrb(level: orbs[k], t: t, size: 16),
                    HoldOrb(key: _orbKey, level: orbs[3], t: t, size: 22, changing: orbChanging),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 104,
                      height: 30,
                      child: lv > 0
                          ? FittedBox(
                              alignment: Alignment.centerLeft,
                              child: PachiText(holdNames[lv], size: 18, pal: levelPals[lv], font: lv >= 4 ? PFont.brush : PFont.action, t: t, depth: .06, jitter: lv >= 4 ? .01 : 0),
                            )
                          : null,
                    ),
                  ]),
                  if (kakuhenOn) ...[
                    const SizedBox(height: 8),
                    PachiText(widget.o.superKakuhen ? '超確変中' : '確変中', size: 26, pal: Pal.rainbow, font: PFont.boku, t: t, sparkle: true, depth: .08, jitter: .004),
                  ],
                ]),
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        if (!showDetail) Center(child: _stopButton()),
        if (showDetail) _detail(),
      ]),
      if (blackout)
        Positioned.fill(
          child: Container(color: Colors.black, alignment: Alignment.center, child: Text(blackText, style: pachiFont(30).copyWith(color: Colors.white54))),
        ),
    ]);
  }

  Widget _stopButton() => GestureDetector(
        onTapDown: (_) => _tapStop(),
        child: AnimatedBuilder(
          animation: _frame,
          builder: (_, _) {
            final t = _t;
            final k = .5 + .5 * sin(t * (push ? 16 : 8));
            final shake = push ? Offset(sin(t * 70) * 3, cos(t * 53) * 2) : Offset.zero;
            return Transform.translate(
              offset: shake,
              child: Transform.scale(
                scale: push ? 1.08 + .06 * k : 1,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: canStop ? 1 : .35,
                  child: Container(
                    width: 130,
                    height: 130,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: push
                          ? SweepGradient(colors: C.rainbow, transform: GradientRotation(t * 6))
                          : const RadialGradient(colors: [Color(0xFFFF5A6E), Color(0xFFB0001F)]),
                      border: Border.all(color: push ? Colors.white : Colors.white24, width: push ? 5 : 4),
                      boxShadow: [BoxShadow(color: (push ? Colors.white : C.red).withValues(alpha: canStop ? .5 + .4 * k : .2), blurRadius: push ? 40 : 24)],
                    ),
                    child: FittedBox(
                      child: push
                          ? PachiText('PUSH!!', size: 34, pal: Pal.red, font: PFont.brush, t: t, sparkle: true, jitter: .015)
                          : PachiText('STOP', size: 30, pal: Pal.silver, font: PFont.action, t: t, depth: .08, shine: canStop),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );

  Widget _reel(String label, String v, bool stop, double t, {String? sub, Pal pal = Pal.silver, bool reach = false, bool big = false, PFont font = PFont.brush}) {
    final shown = stop || reach;
    return Column(children: [
      Text(label, style: T.body(11, color: C.dim, height: 1.2)),
      const SizedBox(height: 4),
      Container(
        height: big ? 104 : 82,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: const LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2A2F4A), Color(0xFFF2F2F2), Color(0xFFF2F2F2), Color(0xFF2A2F4A)], stops: [0, .2, .8, 1]),
          border: Border.all(color: reach ? C.red : (stop ? Colors.white : Colors.white24), width: reach || stop ? 3 : 1.5),
          boxShadow: shown ? [BoxShadow(color: (reach ? C.red : Colors.white).withValues(alpha: reach ? .5 + .4 * sin(t * 14).abs() : .4), blurRadius: reach ? 22 : 12)] : null,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Opacity(
                opacity: shown ? 1 : .6,
                child: PachiText(v,
                    size: big ? 58 : 44,
                    pal: pal,
                    font: font,
                    t: t,
                    depth: shown ? .1 : .05,
                    height: 1.05,
                    shine: stop,
                    sparkle: stop && (pal == Pal.rainbow || pal == Pal.gold && label == '判定'),
                    jitter: reach ? .025 : 0),
              ),
              if (sub != null && stop) Text(sub, style: T.body(11, color: C.inkSub, height: 2)),
            ]),
          ),
        ),
      ),
    ]);
  }

  // ---- 結果詳細（見やすく） ----
  Widget _detail() {
    final o = widget.o;
    if (happyo) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(14)),
          child: Text(
              r.judge == 1
                  ? '${r.univ}に合格しました。36か月の積み重ねの成果です！'
                  : '${r.univ}は不合格でした。最終的な実力（共テ4割・二次6割で換算した偏差値）は ${r.dev.toStringAsFixed(1)}、ボーダーは ${univByName(r.univ).border.round()} でした。',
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
        style: FilledButton.styleFrom(
            backgroundColor: C.gold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        child: Text(t, style: T.body(17, color: Colors.black, w: FontWeight.w800, height: 1.2)),
      );
}
