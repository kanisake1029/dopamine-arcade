import 'dart:async';

import 'package:flutter/material.dart';

import '../chance_meter.dart';
import '../fx.dart';
import '../growth.dart';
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
  final int chanceFrom; // この回を始めたときの期待度ポイント
  const ResultScreen(
      {super.key, required this.subject, required this.dev, required this.correct, required this.total, required this.maxCombo, required this.fast, required this.wrongs, this.chanceFrom = 0});
  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  double shownDev = 30;
  double shownRank = nPeople.toDouble();
  late int shownChance = widget.chanceFrom;
  double orbChanging = 0;
  bool newBest = false, done = false;
  final orbKey = GlobalKey();
  bool get growthOn => Growth.i.started && !Growth.i.finished;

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
    // ---- 次の模試の期待度：この回でたまった分をカウントアップ ----
    if (growthOn && Growth.i.chance > widget.chanceFrom) {
      final to = Growth.i.chance;
      final lvFrom = chanceLevelOf(widget.chanceFrom);
      Sfx.play('drumroll');
      for (var v = widget.chanceFrom + 1; v <= to; v++) {
        if (!mounted) return;
        final before = chanceLevelOf(shownChance);
        setState(() => shownChance = v);
        Sfx.tick();
        if (chanceLevelOf(v) > before) {
          // 段が上がった瞬間：保留変化
          final lv = chanceLevelOf(v);
          for (var i = 0; i <= 6; i++) {
            if (!mounted) return;
            setState(() => orbChanging = i / 6);
            await _wait(35);
          }
          setState(() => orbChanging = 0);
          final c = _orbCenter(size);
          Sfx.play(lv >= 4 ? 'kyuin' : 'pakiin');
          lv >= 4 ? Hap.kyuin() : Hap.pakiin();
          fx.burst(c, count: 30 + lv * 6, colors: lv >= 6 ? FxController.rainbow : (lv == 5 ? FxController.zebra : FxController.gold), speed: 300, shape: 1, size: 3, gravity: 150);
          fx.float(chanceNames[lv], c.translate(0, -30), pal: levelPals[lv], size: 24);
          fx.punch(amount: .02 + lv * .006);
          await _wait(lv >= 4 ? 700 : 400);
        }
        await _wait(70);
      }
      if (!mounted) return;
      final lv = chanceLevelOf(to);
      if (lv >= 6 && lvFrom < 6) {
        fx.stamp('確変確定', sub: '次の模試で確変!!', pal: Pal.rainbow, font: PFont.boku, size: 84, dur: 2.0);
        Sfx.play('premium');
        Hap.premium();
        fx.sweep();
        fx.confettiRain(size, count: 160);
        await _wait(2000);
      } else if (lv >= 4 && lvFrom < 4) {
        fx.cutin('次の模試 ${chanceNames[lv]}', bandFx: lv >= 5 ? Band.zebra : Band.gold, cut: Cut.double, dur: 1.5);
        await _wait(1400);
      }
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
          const Center(child: PachiTextAnim('成績表', size: 28, pal: Pal.silver, sparkle: false, depth: .08)),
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
              Container(
                padding: const EdgeInsets.only(top: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFD5D5D5)))),
                child: growthOn ? _chanceBlock() : Text('36か月育成モードを始めると、正解するほど次の模試で確変・いい保留が出やすくなります', style: T.body(12, color: C.inkSub, height: 1.6)),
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

  Offset _orbCenter(Size screen) {
    final b = orbKey.currentContext?.findRenderObject() as RenderBox?;
    return b == null ? Offset(screen.width / 2, screen.height / 2) : b.localToGlobal(b.size.center(Offset.zero));
  }

  Widget _chanceBlock() {
    final g = Growth.i;
    final got = g.chance - widget.chanceFrom;
    final next = g.nextExamMonth;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ChanceMeter(points: shownChance, changing: orbChanging, orbKey: orbKey, dark: false),
      const SizedBox(height: 6),
      Text(
        '${got > 0 ? 'この回で期待度 +$got。' : ''}${next == null ? '' : '次の模試は${monthLabel(next)}。'}ためるほど保留の色が良くなり、確変（虹で確定）・超確変が出やすくなります。',
        style: T.body(12, color: C.inkSub, height: 1.6),
      ),
    ]);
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
