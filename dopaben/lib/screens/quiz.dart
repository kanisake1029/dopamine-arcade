import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../chance_meter.dart';
import '../fx.dart';
import '../growth.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'result.dart';

class Wrong {
  final QuizItem item;
  final String? picked;
  Wrong(this.item, this.picked);
}

class QuizScreen extends StatefulWidget {
  final Subject subject;
  final List<QuizItem> items;
  final String title;
  const QuizScreen({super.key, required this.subject, required this.items, required this.title});
  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> with SingleTickerProviderStateMixin {
  static const timeLimit = 20;
  int idx = 0;
  double dev = 50;
  int combo = 0, maxCombo = 0, correct = 0, fast = 0;
  bool zone = false;
  late final int chanceStart = Growth.i.chance; // この回の開始時の期待度
  double orbChanging = 0;
  final orbKey = GlobalKey();
  final wrongs = <Wrong>[];
  final _rng = Random();

  bool answering = true, busy = false, showExp = false;
  int? picked;
  Offset? _tapPos;
  int lastBeat = -1;
  DateTime qStart = DateTime.now();
  late final AnimationController timer = AnimationController(
    vsync: this,
    duration: const Duration(seconds: timeLimit),
  );
  Timer? autoNext, beat;
  final scroll = ScrollController();
  final expKey = GlobalKey();
  final devKey = GlobalKey();

  QuizItem get item => widget.items[idx];
  bool get serif => widget.subject.font == 'serif';

  @override
  void initState() {
    super.initState();
    timer.addListener(_onTimer);
    timer.addStatusListener((s) {
      if (s == AnimationStatus.completed && answering) _answer(null, null);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      fx.cutin('${widget.title} 開始!!', band: const Color(0xFF1A3CFF), dur: 1.1);
      Sfx.play('whoosh');
      _startQ();
    });
  }

  @override
  void dispose() {
    timer.dispose();
    autoNext?.cancel();
    beat?.cancel();
    scroll.dispose();
    _endZoneFx();
    super.dispose();
  }

  void _endZoneFx() {
    fx.aura(null);
    Sfx.bgm(null);
  }

  /// コンボ数 → 文字の格（白→青→金→ゼブラ→虹）
  (Pal, PFont, double) _comboLook(int c) {
    if (c >= 15) return (Pal.rainbow, PFont.brush, .012);
    if (c >= 10) return (Pal.zebra, PFont.brush, .01);
    if (c >= 5) return (Pal.gold, PFont.action, .006);
    if (c >= 3) return (Pal.blue, PFont.action, 0);
    return (Pal.silver, PFont.action, 0);
  }

  void _startQ() {
    qStart = DateTime.now();
    lastBeat = -1;
    if (Settings.timer) timer.forward(from: 0);
  }

  void _onTimer() {
    final rem = timeLimit * (1 - timer.value);
    if (rem < 5 && rem.floor() != lastBeat && answering) {
      lastBeat = rem.floor();
      Sfx.play('heartbeat');
      Hap.heartbeat();
      fx.pulse(C.red, dur: .55);
    }
    setState(() {});
  }

  Size get screen => MediaQuery.of(context).size;
  Offset _center(GlobalKey k) {
    final b = k.currentContext?.findRenderObject() as RenderBox?;
    if (b == null) return Offset(screen.width / 2, screen.height / 2);
    return b.localToGlobal(b.size.center(Offset.zero));
  }

  Future<void> _answer(int? i, Offset? at) async {
    if (!answering) return;
    timer.stop();
    final secs = DateTime.now().difference(qStart).inMilliseconds / 1000;
    final ok = i == item.correct;
    setState(() {
      answering = false;
      busy = true;
      picked = i;
    });
    Repo.i.record(item.q.id, ok);
    final pos = at ?? Offset(screen.width / 2, screen.height * .6);

    double delta;
    if (ok) {
      combo++;
      correct++;
      if (combo > maxCombo) maxCombo = combo;
      final isFast = secs < 5;
      if (isFast) fast++;
      // プレミア（約1/40）：一撃告知＋上昇量2倍
      final premium = _rng.nextDouble() < 1 / 40;
      var gain = .6 + .12 * (combo > 10 ? 10 : combo) + (isFast ? .3 : 0);
      if (zone) gain *= 1.5;
      if (premium) gain *= 2;
      gain *= ((86 - dev) / 36).clamp(.22, 2.0);
      delta = (gain * 10).round() / 10;
      if (delta < .1) delta = .1;
      // ---- 正解演出（コンボで段階的に派手に） ----
      final (cPal, cFont, cJit) = _comboLook(combo);
      Sfx.ding(combo - 1);
      combo >= 10 ? Hap.big() : (combo >= 5 ? Hap.great() : Hap.good());
      fx.burst(
        pos,
        count: 18 + combo * 6,
        colors: zone || combo >= 15 ? FxController.rainbow : (combo >= 10 ? FxController.zebra : (combo >= 3 ? FxController.gold : FxController.blue)),
        speed: 360 + combo * 30.0,
        shape: combo >= 5 ? 2 : 0,
      );
      fx.float('偏差値 +${delta.toStringAsFixed(1)}', pos.translate(0, -30), pal: zone ? Pal.gold : Pal.green, size: 22 + (combo > 8 ? 8 : combo) * 1.5);
      if (isFast) Timer(const Duration(milliseconds: 150), () => fx.float('即答!!', pos.translate(0, -74), pal: Pal.blue, size: 20));
      if (premium) {
        Timer(const Duration(milliseconds: 120), () {
          fx.stamp('神', sub: 'PREMIUM 上昇量×2', pal: Pal.rainbow, font: PFont.boku, size: 130, dur: 1.8);
          fx.sweep();
          fx.glitter(screen, count: 30);
          Sfx.play('premium');
          Sfx.play('gakon');
          Hap.premium();
        });
      } else if (combo > 0 && combo % 10 == 0) {
        // 10連ごとに一撃スタンプ
        fx.stamp('$combo連', sub: combo >= 20 ? '止められない!!' : '神ってる!!', pal: combo >= 20 ? Pal.rainbow : Pal.zebra, font: PFont.boku, size: 104, dur: 1.4);
        Sfx.play('gakon');
        Hap.stamp();
      } else if (combo >= 2) {
        fx.pop(
          '$combo COMBO!',
          sub: combo >= 15
              ? '覚醒!!'
              : combo >= 10
              ? '神ってる!!'
              : combo >= 5
              ? '止まらない!'
              : null,
          pal: cPal,
          font: cFont,
          size: 34 + (combo > 10 ? 10 : combo) * 3.0,
          dur: .9,
          jitter: cJit,
        );
        if (combo >= 5) fx.punch(amount: .025 + (combo > 15 ? 15 : combo) * .002);
        if (combo >= 15) fx.sweep(dur: .5);
      }
      if (combo >= 5) fx.shake(strength: 3 + (combo > 10 ? 10 : combo) * .5, dur: .3);
    } else {
      if (zone) {
        zone = false;
        beat?.cancel();
        _endZoneFx();
        fx.float('ZONE 終了…', Offset(screen.width / 2, screen.height * .35), pal: Pal.silver);
      }
      final lost = combo;
      combo = 0;
      delta = -1.8;
      Sfx.play('buzzer');
      Hap.bad();
      fx.flash(const Color(0xFFFF0033), dur: .3, peak: .3);
      fx.pulse(const Color(0xFFFF0033), dur: .5);
      fx.shake(strength: 6, dur: .3);
      if (i == null) {
        fx.pop('TIME UP', pal: Pal.red, size: 44, dur: .9, jitter: .01);
      } else if (lost >= 5) {
        fx.pop('$lost COMBO 終了…', pal: Pal.silver, size: 30, dur: .9);
      }
      wrongs.add(Wrong(item, i == null ? null : item.options[i]));
    }

    // ---- 次の模試の期待度（育成モード） ----
    final g = Growth.i;
    final lvBefore = g.chanceLevel, ptsBefore = g.chance;
    g.onAnswer(widget.subject.category, ok, combo: combo);
    final gotPts = g.chance - ptsBefore;

    // ---- 偏差値・順位のロール ----
    final from = dev;
    final to = (dev + delta).clamp(25.0, 85.0);
    setState(() => dev = to);
    if (ok) {
      for (var k = 0; k < 12; k++) {
        Timer(Duration(milliseconds: k * 55), Sfx.tick);
      }
    } else {
      Sfx.play('down');
    }
    await Future.delayed(Duration(milliseconds: ok ? 750 : 450));
    if (!mounted) return;
    if (from < 60 && to >= 60) _milestone('偏差値60突破!!', false);
    if (from < 70 && to >= 70) _milestone('偏差値70突破!!!', true);

    // ---- 期待度アップ（保留変化） ----
    if (gotPts > 0) {
      final c = _center(orbKey);
      fx.float('期待度 +$gotPts', c.translate(40, -10), pal: gotPts >= 3 ? Pal.gold : (gotPts == 2 ? Pal.red : Pal.blue), size: 18);
      if (g.chanceLevel > lvBefore) await _chanceUp(g.chanceLevel);
      if (!mounted) return;
    }

    // ---- ZONE ----
    if (ok && combo >= 5 && !zone) {
      zone = true;
      // 暗転 → 斜め虹帯で「ZONE突入」→ 画面の縁が光り続ける＋専用BGM
      fx.flash(Colors.black, dur: .35, peak: .85);
      Sfx.play('yokoku');
      await Future.delayed(const Duration(milliseconds: 280));
      if (!mounted) return;
      fx.cutin('ZONE突入!! 上昇量×1.5', bandFx: Band.rainbow, cut: Cut.slash, dur: 1.6, jitter: .008);
      Sfx.seq(['kyuin', 'kyuin'], gapMs: 260);
      Hap.kyuin();
      fx.strobe(times: 8, intervalMs: 60);
      fx.shake(strength: 8, dur: .4);
      fx.aura(const [Color(0xFFC300FF), Color(0xFFFFD700), Color(0xFF00E5FF), Color(0xFFFF004C)]);
      beat?.cancel();
      Timer(const Duration(milliseconds: 900), () {
        if (zone && mounted) Sfx.bgm('bgm_rush', vol: .3);
      });
    }
    if (ok && combo > 0 && combo % 10 == 0) {
      fx.fireworks(screen, n: 5);
      Sfx.play('fanfare3');
      Hap.jackpot();
    }

    setState(() {
      busy = false;
      showExp = true;
    });
    await Future.delayed(const Duration(milliseconds: 60));
    final ec = expKey.currentContext;
    if (ec != null && mounted) {
      // ignore: use_build_context_synchronously
      Scrollable.ensureVisible(ec, duration: const Duration(milliseconds: 300), alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    }
  }

  void _milestone(String text, bool big) {
    if (big) {
      fx.cutin(text, bandFx: Band.gold, cut: Cut.slash, dur: 1.6, jitter: .006);
      Sfx.play('gekiatsu');
      Hap.kyuin();
      fx.goldStrobe(times: 8);
    } else {
      fx.cutin(text, band: const Color(0xFF0FA84A), cut: Cut.double, dur: 1.4);
      Sfx.play('levelup');
      Hap.big();
    }
    fx.confettiRain(screen, count: big ? 160 : 80, colors: big ? FxController.gold : FxController.green);
  }

  /// 期待度レベルが上がった：保留玉が震えて → パキーンと色が変わる
  Future<void> _chanceUp(int lv) async {
    Sfx.play('yokoku', vol: .8);
    Hap.rumble(300);
    for (var i = 0; i <= 8; i++) {
      if (!mounted) return;
      setState(() => orbChanging = i / 8);
      await Future.delayed(const Duration(milliseconds: 40));
    }
    if (!mounted) return;
    setState(() => orbChanging = 0);
    final c = _center(orbKey);
    const glow = [Colors.white, Color(0xFF2E8BFF), Color(0xFF18D860), Color(0xFFFF1A3A), Color(0xFFFFC400)];
    fx.burst(c, count: 24 + lv * 6, colors: lv >= 6 ? FxController.rainbow : (lv == 5 ? FxController.zebra : [glow[lv], Colors.white]), speed: 280, shape: 1, size: 3, gravity: 120);
    fx.punch(amount: .015 + lv * .006);
    if (lv >= 6) {
      fx.stamp('確変確定', sub: '次の模試で確変!!', pal: Pal.rainbow, font: PFont.boku, size: 84, dur: 1.8);
      Sfx.play('premium');
      Sfx.play('gakon');
      Hap.premium();
      fx.sweep();
      fx.strobe(times: 10, intervalMs: 55);
      await Future.delayed(const Duration(milliseconds: 1600));
    } else if (lv == 5) {
      fx.cutin('期待度ゼブラ!!', bandFx: Band.zebra, cut: Cut.slash, dur: 1.3, jitter: .01);
      Sfx.play('pakiin');
      Sfx.play('gakon');
      Hap.stamp();
      await Future.delayed(const Duration(milliseconds: 1100));
    } else if (lv == 4) {
      fx.cutin('期待度 激アツ!!!', bandFx: Band.gold, cut: Cut.double, dur: 1.3);
      Sfx.play('pakiin');
      Sfx.play('kyuin');
      Hap.kyuin();
      fx.goldStrobe(times: 4);
      await Future.delayed(const Duration(milliseconds: 1000));
    } else {
      Sfx.play('pakiin', vol: .8);
      Hap.pakiin();
      fx.float('期待度UP!! ${chanceNames[lv]}', c.translate(0, -40), pal: levelPals[lv], size: 22);
      if (lv == 3) fx.flash(C.red, dur: .2, peak: .25);
    }
  }

  void _next() {
    autoNext?.cancel();
    if (busy || answering) return;
    Sfx.select();
    if (idx + 1 >= widget.items.length) {
      beat?.cancel();
      _endZoneFx();
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ResultScreen(subject: widget.subject, dev: dev, correct: correct, total: widget.items.length, maxCombo: maxCombo, fast: fast, wrongs: wrongs, chanceFrom: chanceStart),
        ),
      );
      return;
    }
    setState(() {
      idx++;
      answering = true;
      showExp = false;
      picked = null;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
    _startQ();
  }

  Future<bool> _confirmExit() async {
    if (idx == 0 && answering) return true;
    final wasRunning = timer.isAnimating;
    timer.stop(); // ダイアログ中は時間を止める
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${widget.title}を中断しますか？'),
        content: const Text('ここまでの解答は学習記録に残ります。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('続ける')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('中断する')),
        ],
      ),
    );
    if (r != true && wasRunning && mounted && answering) timer.forward();
    return r == true;
  }

  /* ================= UI ================= */
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmExit() && context.mounted) {
          beat?.cancel();
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _hud(),
              Expanded(
                child: SingleChildScrollView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [_questionCard(), const SizedBox(height: 12), for (var i = 0; i < item.options.length; i++) _choice(i), if (showExp) _explanation()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  double get _now => DateTime.now().millisecondsSinceEpoch % 100000 / 1000;

  // ---- 上部HUD（ここだけドパい） ----
  Widget _hud() {
    final rem = 1 - timer.value;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(colors: zone ? [const Color(0xFF3A1A6B), const Color(0xFF1B1240)] : [C.panel2, C.panel], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: zone ? C.gold : C.line, width: zone ? 2 : 1),
        boxShadow: zone ? [BoxShadow(color: C.gold.withValues(alpha: .35), blurRadius: 20)] : null,
      ),
      child: Column(
        children: [
          Row(
            children: [
              InkWell(
                onTap: () async {
                  if (await _confirmExit() && mounted) {
                    beat?.cancel();
                    // ignore: use_build_context_synchronously
                    Navigator.of(context).pop();
                  }
                },
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close, color: C.dim, size: 20),
                ),
              ),
              const SizedBox(width: 4),
              Text('${widget.subject.name}・${widget.title}', style: T.body(12, color: C.dim, height: 1.2)),
              const Spacer(),
              Text('${idx + 1}/${widget.items.length}', style: T.body(12, color: C.dim, height: 1.2)),
              const SizedBox(width: 10),
              SizedBox(
                height: 26,
                child: FittedBox(
                  child: PachiText(
                    zone ? 'ZONE $combo' : 'COMBO $combo',
                    size: combo >= 3 ? 20 : 16,
                    pal: zone ? Pal.rainbow : _comboLook(combo).$1,
                    font: PFont.action,
                    t: _now,
                    depth: .06,
                    shine: combo >= 5,
                    jitter: zone ? .01 : 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('偏差値', style: T.body(11, color: C.dim, height: 1.1)),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RollingNumber(
                        key: devKey,
                        value: dev,
                        format: (v) => v.toStringAsFixed(1),
                        builder: (s) => PachiText(s, size: 40, pal: devPal(dev), t: _now, depth: .08, height: 1, sparkle: dev >= 70, shine: dev >= 56),
                      ),
                    ],
                  ),
                ],
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('全国順位', style: T.body(10, color: C.dim, height: 1.1)),
                  RollingNumber(value: rankOf(dev).toDouble(), format: fmtRank, style: T.dopa(20)),
                  Text('/ 100,000人', style: T.body(10, color: C.dim, height: 1.1)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          // 小テストごとの判定の代わりに「次の模試の期待度」
          if (Growth.i.started && !Growth.i.finished)
            ChanceMeter(points: Growth.i.chance, changing: orbChanging, orbKey: orbKey)
          else
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('36か月育成モードを始めると、正解するほど次の模試で確変・いい保留が出やすくなります', style: T.body(10.5, color: C.dim, height: 1.4)),
            ),
          if (Settings.timer) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: rem, minHeight: 6, backgroundColor: Colors.white10, color: zone ? C.gold : (rem < .25 ? C.red : C.green)),
            ),
          ],
        ],
      ),
    );
  }

  // ---- 問題（見やすさ重視） ----
  Widget _questionCard() {
    final q = item.q;
    final tags = <Widget>[
      _badge(item.deckName, const Color(0xFFE8ECF8), C.inkSub),
      if (q.src.isExam) _badge(q.src.label, const Color(0xFFFFF1D6), const Color(0xFF9A5B00)),
      for (final t in q.tags.take(2)) _badge(t, const Color(0xFFEFF6EE), const Color(0xFF2F6B3A)),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 6, runSpacing: 6, children: tags),
          const SizedBox(height: 10),
          Text(
            item.prompt,
            style: item.promptTerm != null ? T.body(14, color: C.inkSub, w: FontWeight.w600) : (serif ? T.serif(18) : T.body(17, w: FontWeight.w600)),
          ),
          if (item.promptTerm != null) ...[
            const SizedBox(height: 6),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  item.promptTerm!,
                  textAlign: TextAlign.center,
                  style: serif ? T.serif(30, w: FontWeight.w700, height: 1.4) : T.body(28, w: FontWeight.w800, height: 1.4),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _badge(String t, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
    child: Text(
      t,
      style: T.body(11, color: fg, w: FontWeight.w700, height: 1.5),
    ),
  );

  Widget _choice(int i) {
    final isCorrect = i == item.correct;
    final done = !answering;
    Color bg = Colors.white, border = const Color(0xFFDADFEA), numBg = const Color(0xFFEEF1F7), numFg = C.inkSub;
    if (done) {
      // 解答後：全選択肢の頭に 〇(緑) / ×(赤)
      numBg = isCorrect ? C.ok : C.ng;
      numFg = Colors.white;
      if (isCorrect) {
        bg = const Color(0xFFE9F9EF);
        border = C.ok;
      } else if (picked == i) {
        bg = const Color(0xFFFDECEC);
        border = C.ng;
      }
    }
    final textStyle = serif ? T.serif(16, w: FontWeight.w600, height: 1.6) : T.body(16, w: FontWeight.w600, height: 1.55);
    final oq = item.optQs?[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTapDown: (d) => _tapPos = d.globalPosition,
          onTap: answering ? () => _answer(i, _tapPos) : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border, width: done && (isCorrect || picked == i) ? 2 : 1.2),
            ),
            child: Row(
              crossAxisAlignment: done && oq != null ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: numBg, shape: BoxShape.circle),
                  child: done
                      ? Text(
                          isCorrect ? '〇' : '×',
                          style: T.body(isCorrect ? 13 : 16, color: Colors.white, w: FontWeight.w900, height: 1),
                        )
                      : Text(
                          '${i + 1}',
                          style: T.body(14, color: numFg, w: FontWeight.w800, height: 1),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(child: done && oq != null ? _optDetail(oq, isCorrect) : Text(item.options[i], style: textStyle)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 解答後の選択肢：見出し語（番号）＋品詞つきの全意味
  Widget _optDetail(Question q, bool isCorrect) {
    final col = isCorrect ? C.ok : C.ink;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Flexible(
              child: Text(
                q.term,
                style: T.body(17, color: col, w: FontWeight.w800, height: 1.3),
              ),
            ),
            if (q.note.isNotEmpty) ...[const SizedBox(width: 8), Text(q.note, style: T.body(11, color: C.inkSub, height: 1.6))],
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (p, m) in senses(q))
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (p.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(right: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        border: Border.all(color: _posColor(p)),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        p,
                        style: T.body(11, color: _posColor(p), w: FontWeight.w800, height: 1.2),
                      ),
                    ),
                  Text(
                    m,
                    style: T.body(14.5, color: C.ink, w: FontWeight.w600, height: 1.4),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  Color _posColor(String p) => switch (p) {
    '動' => const Color(0xFFD9363E),
    '形' => const Color(0xFF2F7BFF),
    '副' => const Color(0xFF8A4FFF),
    '前' => const Color(0xFFB8860B),
    _ => const Color(0xFF1E9E55),
  };

  Widget _explanation() {
    final ok = picked == item.correct;
    return Column(
      key: expKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        if (item.optQs == null)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F5FA),
              borderRadius: BorderRadius.circular(12),
              border: Border(left: BorderSide(color: ok ? C.ok : C.ng, width: 4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ok ? '正解' : (picked == null ? '時間切れ ── 正解は「${item.options[item.correct]}」' : '不正解 ── 正解は「${item.options[item.correct]}」'),
                  style: T.body(15, color: ok ? C.ok : C.ng, w: FontWeight.w800, height: 1.5),
                ),
                const SizedBox(height: 6),
                Text(
                  item.exp.isEmpty ? '（解説なし）' : item.exp,
                  style: T.body(15, color: C.ink, w: FontWeight.w400, height: 1.8),
                ),
                if (item.q.src.isExam) ...[const SizedBox(height: 8), Text('出典：${item.q.src.label}', style: T.body(12, color: C.inkSub))],
              ],
            ),
          ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _next,
          style: FilledButton.styleFrom(
            backgroundColor: C.gold,
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text(
            idx + 1 >= widget.items.length ? '成績表を見る' : '次の問題へ',
            style: T.body(17, color: Colors.black, w: FontWeight.w800, height: 1.2),
          ),
        ),
      ],
    );
  }
}
