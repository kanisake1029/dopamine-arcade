import 'dart:async';

import 'package:flutter/material.dart';

import '../fx.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'quiz.dart';

class ResultScreen extends StatefulWidget {
  final Subject subject;
  final double dev;
  final int correct, total, maxCombo, fast;
  final List<Wrong> wrongs;
  const ResultScreen({super.key, required this.subject, required this.dev, required this.correct, required this.total, required this.maxCombo, required this.fast, required this.wrongs});
  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  double shownDev = 30;
  double shownRank = nPeople.toDouble();
  final List<int?> shownJudge = List.filled(targets.length, null);
  final List<int?> spin = List.filled(targets.length, null);
  bool newBest = false, done = false;
  final keys = List.generate(targets.length, (_) => GlobalKey());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  Future<void> _wait(int ms) => Future.delayed(Duration(milliseconds: ms));

  Future<void> _reveal() async {
    final size = MediaQuery.of(context).size;
    newBest = Repo.i.updateBest(widget.subject.id, widget.dev);
    await _wait(400);
    Sfx.play('drumroll');
    setState(() => shownDev = widget.dev);
    for (var k = 0; k < 20; k++) {
      Timer(Duration(milliseconds: k * 60), Sfx.tick);
    }
    await _wait(1300);
    Sfx.play('coin');
    Hap.good();
    setState(() => shownRank = rankOf(widget.dev).toDouble());
    await _wait(900);
    for (var t = 0; t < targets.length; t++) {
      final j = judgeOf(widget.dev, targets[t].th);
      Sfx.play('drumroll');
      for (var s = 0; s < 16; s++) {
        if (!mounted) return;
        setState(() => spin[t] = s % 5);
        Sfx.roulette(s);
        await _wait(35 + s * 5);
      }
      if (!mounted) return;
      setState(() {
        spin[t] = null;
        shownJudge[t] = j;
      });
      final b = keys[t].currentContext?.findRenderObject() as RenderBox?;
      final c = b == null ? Offset(size.width / 2, size.height / 2) : b.localToGlobal(b.size.center(Offset.zero));
      if (j == 4) {
        Sfx.play('fanfare3');
        Sfx.play('pakiin');
        Hap.jackpot();
        fx.strobe(times: 6, intervalMs: 60);
        fx.punch(amount: .06);
        fx.burst(c, count: 80, colors: FxController.rainbow, speed: 500, shape: 2);
        fx.float('A判定!!', c.translate(0, -20), pal: Pal.rainbow, size: 26, font: PFont.brush);
      } else if (j >= 2) {
        Sfx.play(j == 3 ? 'uwanose' : 'coin');
        Hap.great();
        fx.burst(c, count: 30, colors: j == 3 ? FxController.red : FxController.green, speed: 300, shape: 1, size: 3.5, gravity: 200);
      } else {
        Sfx.play('down');
        Hap.tap();
      }
      await _wait(j == 4 ? 900 : 450);
    }
    if (judgeOf(widget.dev, targets.last.th) == 4) {
      fx.confettiRain(size, count: 220);
      fx.fireworks(size, n: 8);
      fx.stamp('全A', sub: '全志望校 A判定!!', pal: Pal.rainbow, font: PFont.brush, dur: 2.4);
      fx.sweep();
      Sfx.play('premium');
      Hap.premium();
      await _wait(2400);
    }
    if (newBest) {
      Sfx.play('levelup');
      Hap.kyuin();
      fx.cutin('自己ベスト更新!!', bandFx: Band.gold, cut: Cut.double, dur: 1.6);
    }
    if (mounted) setState(() => done = true);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.subject;
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          const Center(child: PachiTextAnim('模試 成績表', size: 28, pal: Pal.silver, sparkle: false, depth: .08)),
          const SizedBox(height: 12),
          // ---- 成績表（紙っぽく見やすく） ----
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(s.name, style: T.body(15, w: FontWeight.w800)),
                const Spacer(),
                Text('${DateTime.now().year}/${DateTime.now().month}/${DateTime.now().day}', style: T.body(12, color: C.inkSub)),
              ]),
              const Divider(color: C.ink, thickness: 2),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('偏差値', style: T.body(11, color: C.inkSub, height: 1)),
                  RollingNumber(value: shownDev, format: (v) => v.toStringAsFixed(1), style: T.dopa(48, color: const Color(0xFF1A2147)), duration: const Duration(milliseconds: 1300)),
                ]),
                const SizedBox(width: 20),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('全国順位', style: T.body(11, color: C.inkSub, height: 1)),
                  RollingNumber(value: shownRank, format: fmtRank, style: T.dopa(24, color: const Color(0xFF1A2147))),
                ]),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                _cell('正答', '${widget.correct}/${widget.total}'),
                _cell('最大コンボ', '${widget.maxCombo}'),
                _cell('即答', '${widget.fast}'),
              ]),
              const SizedBox(height: 8),
              for (var t = 0; t < targets.length; t++)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFD5D5D5)))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(targets[t].name, style: T.body(15, w: FontWeight.w800, height: 1.3)),
                        Text('ボーダー偏差値 ${targets[t].th.round()}', style: T.body(11, color: C.inkSub, height: 1.3)),
                      ]),
                    ),
                    _judgeBox(t),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), side: const BorderSide(color: C.line)),
                child: Text('科目にもどる', style: T.body(15, color: Colors.white, w: FontWeight.w700, height: 1.2)),
              ),
            ),
          ]),
          const SizedBox(height: 20),
          // ---- 復習（見やすさ重視） ----
          Text(widget.wrongs.isEmpty ? '全問正解！ 復習する問題はありません 👑' : '間違えた問題（${widget.wrongs.length}）',
              style: T.body(15, color: widget.wrongs.isEmpty ? C.gold : Colors.white, w: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final w in widget.wrongs) _review(w),
        ]),
      ),
    );
  }

  Widget _cell(String l, String v) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: const Color(0xFFECE9DE), borderRadius: BorderRadius.circular(8)),
          child: Column(children: [
            Text(l, style: T.body(11, color: C.inkSub, height: 1.2)),
            Text(v, style: T.dopa(18, color: C.ink)),
          ]),
        ),
      );

  Widget _judgeBox(int t) {
    final j = spin[t] ?? shownJudge[t];
    final isA = shownJudge[t] == 4 && spin[t] == null;
    return Container(
      key: keys[t],
      width: 64,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: j == null ? const Color(0xFFBBBBBB) : (isA ? null : (spin[t] != null ? Colors.black87 : judgeColors[j])),
        gradient: isA ? const LinearGradient(colors: C.rainbow) : null,
      ),
      child: FittedBox(
        child: PachiText(j == null ? '?' : judgeLetters[j], size: 36, pal: j == null || spin[t] != null ? Pal.silver : judgePals[j], depth: .08, height: 1, shine: false),
      ),
    );
  }

  Widget _review(Wrong w) {
    final it = w.item;
    final serif = widget.subject.font == 'serif';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(it.promptTerm != null ? '${it.prompt}　${it.promptTerm}' : it.prompt, style: serif ? T.serif(15) : T.body(15, w: FontWeight.w600)),
        const SizedBox(height: 6),
        Text('正解：${it.options[it.correct]}', style: T.body(14, color: C.ok, w: FontWeight.w800)),
        Text(w.picked == null ? 'あなた：時間切れ' : 'あなた：${w.picked}', style: T.body(13, color: C.ng)),
        if (it.exp.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(it.exp, style: T.body(13.5, color: C.inkSub, w: FontWeight.w400)),
        ],
      ]),
    );
  }
}
