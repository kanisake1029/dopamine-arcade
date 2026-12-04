import 'dart:math';

import 'package:flutter/material.dart';

import '../chance_meter.dart';
import '../fx.dart';
import '../growth.dart';
import '../theme.dart';
import '../widgets.dart';
import 'slot.dart';

/// クイズから戻ったときに呼ぶ。月が進んでいれば月替わり＋模試スロットを見せる。
Future<void> runGrowthEvents(BuildContext context) async {
  final g = Growth.i;
  if (!g.started || g.pendingMonths <= 0) return;
  await Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const MonthEventScreen()));
}

const _disclaimer = '※模試名・実施時期はゲーム用のおおよその再現です。実在の模試の成績・判定とは関係ありません。';

// ======================================================================
// ホームのカード
// ======================================================================
class GrowthCard extends StatelessWidget {
  final VoidCallback onChanged;
  const GrowthCard({super.key, required this.onChanged});

  Future<void> _go(BuildContext context, Widget w) async {
    Sfx.select();
    Hap.tap();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final g = Growth.i;
    if (!g.started) {
      return _frame(
        onTap: () => _go(context, const GrowthSetupScreen()),
        child: Row(children: [
          const Text('🌱', style: TextStyle(fontSize: 36)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('36か月育成モード', style: T.dopa(20, color: C.gold)),
              Text('高1の4月から受験本番まで。10問解くごとに1か月進み、模試の月はスロットで結果発表！', style: T.body(12, color: Colors.white70, height: 1.5)),
            ]),
          ),
          const Icon(Icons.chevron_right, color: C.dim),
        ]),
      );
    }
    final dev = g.currentTotal;
    final next = g.nextExamMonth;
    return _frame(
      kakuhen: g.kakuhen > 0,
      onTap: () => _go(context, g.finished ? const EndingScreen() : const GrowthDetailScreen()),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${g.name}（${g.target}志望）', overflow: TextOverflow.ellipsis, style: T.body(13, color: Colors.white70, w: FontWeight.w700))),
          if (g.kakuhen > 0) PachiTextAnim(g.kakuhenMult >= 2 ? '超確変中' : '確変中', size: 18, pal: Pal.rainbow, font: PFont.boku, depth: .06, jitter: .004),
        ]),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(g.finished ? '受験終了' : monthLabel(g.month), style: T.dopa(28, color: Colors.white)),
          const Spacer(),
          if (!g.finished) ...[
            Text('実力 ', style: T.body(12, color: C.dim)),
            PachiText(dev.toStringAsFixed(1), size: 26, pal: devPal(dev), depth: .06, height: 1, shine: false),
            const SizedBox(width: 6),
            _judgeChip(g.judge(dev)),
          ] else
            Text(g.passed == true ? '🌸 合格 🌸' : '結果を見る', style: T.dopa(22, color: g.passed == true ? C.gold : C.dim)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: (g.month + 1) / totalMonths, minHeight: 6, color: C.gold, backgroundColor: C.line),
        ),
        const SizedBox(height: 6),
        if (!g.finished)
          Row(children: [
            Text('次の月まで あと${qPerMonth - g.answered}問', style: T.body(12, color: Colors.white, w: FontWeight.w700)),
            const SizedBox(width: 6),
            for (var k = 0; k < qPerMonth; k++)
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.only(right: 2),
                decoration: BoxDecoration(shape: BoxShape.circle, color: k < g.answered ? C.green : C.line),
              ),
            const Spacer(),
            if (next != null) Text('次の模試 ${monthLabel(next)}', style: T.body(11, color: C.dim)),
          ]),
        if (!g.finished) ...[
          const SizedBox(height: 8),
          ChanceMeter(points: g.chance),
        ],
      ]),
    );
  }

  Widget _frame({required Widget child, required VoidCallback onTap, bool kakuhen = false}) => Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(colors: [Color(0xFF1B2A6B), Color(0xFF3A1B6B)]),
              border: Border.all(color: kakuhen ? const Color(0xFFC300FF) : C.gold.withValues(alpha: .6), width: 2),
              boxShadow: [BoxShadow(color: (kakuhen ? const Color(0xFFC300FF) : C.gold).withValues(alpha: .25), blurRadius: 16)],
            ),
            child: child,
          ),
        ),
      );
}

Widget _judgeChip(int j, {double size = 22}) => Container(
      width: size * 1.3,
      height: size * 1.3,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: j == 4 ? C.gold : judgeColors[j], borderRadius: BorderRadius.circular(6)),
      child: Text(judgeLetters[j], style: T.dopa(size * .8, color: j == 4 ? Colors.black : Colors.white)),
    );

// ======================================================================
// はじめる（名前・志望校）
// ======================================================================
class GrowthSetupScreen extends StatefulWidget {
  const GrowthSetupScreen({super.key});
  @override
  State<GrowthSetupScreen> createState() => _GrowthSetupScreenState();
}

class _GrowthSetupScreenState extends State<GrowthSetupScreen> {
  final _name = TextEditingController();
  String _target = univs.first.name;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _start() {
    Growth.i.start(_name.text, _target);
    Sfx.play('fanfare2');
    Hap.great();
    fx.cutin('${monthLabel(0)} 入学!!', band: const Color(0xFF1A3CFF), cut: Cut.double, dur: 1.4);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('育成をはじめる', style: T.body(17, color: Colors.white, w: FontWeight.w700))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(12)),
          child: Text(
            '高1の4月に入学した受験生を、高3の3月（合格発表）まで36か月かけて育てます。\n'
            '・どの科目でも10問解くと1か月進みます（正解ほどよく伸びる）。\n'
            '・英語／国語／社会／理科の科目ごとに実力が伸びます。\n'
            '・模試のある月は、得点・偏差値・判定がスロットで発表されます。正解するほど「期待度」がたまり（連続正解で多め）、次の模試でいい保留・確変が出やすくなります。確変は2か月間 伸び×1.5、超確変は3か月間 伸び×2.0。\n'
            '・高3の夏・秋には志望校の冠模試（あれば）も。1月に共通テスト、2月に二次、3月に合格発表！',
            style: T.body(14, height: 1.75),
          ),
        ),
        const SizedBox(height: 16),
        Text('名前', style: T.body(13, color: C.dim, w: FontWeight.w700)),
        const SizedBox(height: 6),
        TextField(
          controller: _name,
          maxLength: 12,
          style: T.body(16, color: Colors.white),
          decoration: InputDecoration(hintText: 'あなた', filled: true, fillColor: C.panel, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
        ),
        const SizedBox(height: 8),
        Text('志望校', style: T.body(13, color: C.dim, w: FontWeight.w700)),
        const SizedBox(height: 6),
        for (final u in univs)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: _target == u.name ? C.panel2 : C.panel,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  Sfx.select();
                  setState(() => _target = u.name);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: _target == u.name ? C.gold : C.line, width: _target == u.name ? 2 : 1)),
                  child: Row(children: [
                    Icon(_target == u.name ? Icons.radio_button_checked : Icons.radio_button_off, color: _target == u.name ? C.gold : C.dim, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(u.name, style: T.body(15, color: Colors.white, w: FontWeight.w700, height: 1.3)),
                        Text([if (u.kawai != null) u.kawai!, if (u.sundai != null) u.sundai!].isEmpty ? '冠模試なし' : '冠模試：${[if (u.kawai != null) u.kawai!, if (u.sundai != null) u.sundai!].join('・')}',
                            style: T.body(11, color: C.dim, height: 1.4)),
                      ]),
                    ),
                    Text('目安 ${u.border.round()}', style: T.body(12, color: C.dim)),
                  ]),
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _start,
          style: FilledButton.styleFrom(backgroundColor: C.gold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          child: Text(Growth.i.started ? '最初から育て直す' : '入学する！', style: T.body(17, color: Colors.black, w: FontWeight.w800, height: 1.2)),
        ),
        const SizedBox(height: 10),
        Text(_disclaimer, style: T.body(11, color: C.dim, height: 1.5)),
      ]),
    );
  }
}

// ======================================================================
// 月替わり＋模試スロット
// ======================================================================
class MonthEventScreen extends StatefulWidget {
  const MonthEventScreen({super.key});
  @override
  State<MonthEventScreen> createState() => _MonthEventScreenState();
}

class _MonthEventScreenState extends State<MonthEventScreen> {
  Map<String, double> gains = {};
  Map<String, double> before = {};
  List<ExamOutcome> outs = [];
  int slot = -1; // -1 = 月カード
  int month = 0;
  int kakuhenThisMonth = 0; // 先月の確変（結果発表前にネタバレしないよう、月カードでは先月の状態を出す）
  double kakuhenMultThisMonth = 1.5;
  int chanceThisMonth = 0; // 模試に持ち込む期待度ポイント

  @override
  void initState() {
    super.initState();
    _advance();
  }

  void _advance() {
    final g = Growth.i;
    gains = Map.of(g.gainThisMonth);
    // 先月はじめの推定偏差値（今月の勉強分を引く）
    before = g.currentDevs.map((c, v) => MapEntry(c, v - (gains[c] ?? 0) * .6));
    kakuhenThisMonth = g.kakuhen;
    kakuhenMultThisMonth = g.kakuhenMult;
    chanceThisMonth = g.chance;
    outs = g.advanceMonth();
    month = g.month;
    slot = -1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final mo = monthNum(month);
      if (outs.isNotEmpty) {
        // 模試の月は「CHANCE」テロップ付きで期待感を煽る
        fx.cutin('${monthLabel(month)} 模試!!', band: const Color(0xFFE60033), cut: Cut.double, dur: 1.3);
        Sfx.play('yokoku');
        Hap.great();
      } else {
        fx.cutin(mo == 4 ? '${gradeLabel(month)}に進級!!' : monthLabel(month), band: mo == 4 ? const Color(0xFF0FA84A) : const Color(0xFF1A3CFF), dur: 1.1);
        Sfx.play('whoosh');
        Hap.good();
      }
    });
  }

  void _next() {
    Sfx.select();
    Hap.tap();
    if (slot + 1 < outs.length) {
      setState(() => slot++);
      return;
    }
    final g = Growth.i;
    if (g.pendingMonths > 0) {
      setState(_advance);
    } else if (g.finished) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const EndingScreen()));
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: slot < 0 ? KeyedSubtree(key: ValueKey('m$month'), child: _monthCard()) : ExamSlot(key: ValueKey('s$month-$slot'), o: outs[slot], onDone: _next),
          ),
        ),
      ),
    );
  }

  Widget _monthCard() {
    final g = Growth.i;
    final now = g.currentDevs;
    final next = g.nextExamMonth;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 24, 16, 32), children: [
      Center(child: Text(g.name, style: T.body(14, color: C.dim))),
      Center(child: FittedBox(child: PachiTextAnim(monthLabel(month), size: 44, pal: Pal.blue, sparkle: false, depth: .1))),
      const SizedBox(height: 4),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(value: (month + 1) / totalMonths, minHeight: 6, color: C.gold, backgroundColor: C.line),
      ),
      Align(alignment: Alignment.centerRight, child: Text('受験まで ${max(0, totalMonths - 1 - month)}か月', style: T.body(12, color: C.dim))),
      if (kakuhenThisMonth > 0)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Center(
              child: FittedBox(
                  child: PachiTextAnim(kakuhenMultThisMonth >= 2 ? '超確変で伸び×2.0だった!!' : '確変で伸び×1.5だった!!', size: 22, pal: Pal.rainbow, font: PFont.brush, depth: .06))),
        ),
      if (outs.isNotEmpty && outs.first.def.type != ExamType.happyo)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('今月は模試！ ためた期待度で抽選します', style: T.body(12, color: Colors.white, w: FontWeight.w700)),
            const SizedBox(height: 6),
            ChanceMeter(points: chanceThisMonth),
          ]),
        ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('先月の勉強の成果（推定偏差値）', style: T.body(14, w: FontWeight.w800)),
          const Divider(),
          for (final c in categories)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                SizedBox(width: 44, child: Text(c, style: T.body(14, w: FontWeight.w700))),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: ((now[c]! - 25) / 60).clamp(0, 1), minHeight: 10, color: (gains[c] ?? 0) > 0 ? C.ok : const Color(0xFF9AA0B0), backgroundColor: const Color(0xFFE3E3E3)),
                  ),
                ),
                SizedBox(width: 44, child: Text(now[c]!.toStringAsFixed(1), textAlign: TextAlign.right, style: T.body(14, w: FontWeight.w700))),
                SizedBox(
                  width: 52,
                  child: Text(_delta(now[c]! - (before[c] ?? now[c]!)), textAlign: TextAlign.right, style: T.body(12, color: now[c]! >= (before[c] ?? 0) ? C.ok : C.ng, w: FontWeight.w700)),
                ),
              ]),
            ),
          const SizedBox(height: 4),
          Text('周りも伸びるので、勉強しないと偏差値は下がっていきます。', style: T.body(11, color: C.inkSub, height: 1.5)),
        ]),
      ),
      const SizedBox(height: 14),
      if (outs.isNotEmpty) ...[
        Text('今月の模試', style: T.body(13, color: C.dim, w: FontWeight.w700)),
        const SizedBox(height: 6),
        for (final o in outs)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(10), border: Border.all(color: o.def.type == ExamType.kanmuri ? C.gold : C.line)),
            child: Row(children: [
              Expanded(child: Text('${o.def.org}　${o.def.name}', style: T.body(14, color: Colors.white, w: FontWeight.w700, height: 1.4))),
              Text(o.def.typeLabel, style: T.body(11, color: o.def.type == ExamType.kanmuri ? C.gold : C.dim)),
            ]),
          ),
      ] else if (next != null)
        Center(child: Text('次の模試は ${monthLabel(next)}', style: T.body(13, color: C.dim))),
      const SizedBox(height: 14),
      FilledButton(
        onPressed: _next,
        style: FilledButton.styleFrom(
          backgroundColor: outs.isNotEmpty ? C.red : C.gold,
          foregroundColor: outs.isNotEmpty ? Colors.white : Colors.black,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(
          outs.isNotEmpty ? (outs.first.def.type == ExamType.happyo ? '合格発表を見る' : '模試の結果を見る！') : (g.pendingMonths > 0 ? '次の月へ' : 'OK'),
          style: T.body(17, color: outs.isNotEmpty ? Colors.white : Colors.black, w: FontWeight.w800, height: 1.2),
        ),
      ),
    ]);
  }
}

String _delta(double d) => '${d >= 0 ? '+' : ''}${d.toStringAsFixed(1)}';

// ======================================================================
// 育成の詳細（推移グラフ・模試履歴）
// ======================================================================
class GrowthDetailScreen extends StatelessWidget {
  const GrowthDetailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final g = Growth.i;
    final now = g.currentDevs;
    return Scaffold(
      appBar: AppBar(title: Text('${g.name}の成績', style: T.body(17, color: Colors.white, w: FontWeight.w700))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        Text('${monthLabel(g.month)}・${g.target}志望（目安 ${g.univ.border.round()}）', style: T.body(13, color: C.dim)),
        const SizedBox(height: 10),
        _paper(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('いまの実力（推定偏差値）', style: T.body(14, w: FontWeight.w800)),
          const SizedBox(height: 6),
          Row(children: [
            for (final c in categories)
              Expanded(
                child: Column(children: [
                  Text(c, style: T.body(12, color: C.inkSub)),
                  Text(now[c]!.toStringAsFixed(1), style: T.body(18, w: FontWeight.w800, height: 1.3)),
                ]),
              ),
          ]),
        ])),
        const SizedBox(height: 12),
        _paper(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('模試の偏差値の推移', style: T.body(14, w: FontWeight.w800)),
          const SizedBox(height: 8),
          SizedBox(height: 180, child: DevChart(history: g.history, border: g.univ.border)),
        ])),
        const SizedBox(height: 12),
        _history(g.history),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('最初から育て直しますか？'),
                content: const Text('今の育成データは消えます。'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('やめる')),
                  TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('育て直す')),
                ],
              ),
            );
            if (ok == true && context.mounted) {
              Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const GrowthSetupScreen()));
            }
          },
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12), side: const BorderSide(color: C.line)),
          child: Text('最初から育て直す（志望校の変更）', style: T.body(14, color: C.dim)),
        ),
        const SizedBox(height: 10),
        Text(_disclaimer, style: T.body(11, color: C.dim, height: 1.5)),
      ]),
    );
  }
}

Widget _paper(Widget child) => Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(14)),
      child: child,
    );

Widget _history(List<ExamResult> h) {
  final list = h.where((e) => e.type != ExamType.happyo).toList().reversed.toList();
  return _paper(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('模試の結果', style: T.body(14, w: FontWeight.w800)),
    if (list.isEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('まだ模試を受けていません。', style: T.body(13, color: C.inkSub))),
    for (final e in list) ...[
      const Divider(height: 14),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${monthLabel(e.month)}　${e.org}', style: T.body(11, color: C.inkSub, height: 1.3)),
            Text(e.name, style: T.body(14, w: FontWeight.w700, height: 1.4)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${e.score}/${e.max}', style: T.body(11, color: C.inkSub, height: 1.3)),
          Text(e.dev.toStringAsFixed(1), style: T.body(17, w: FontWeight.w800, height: 1.3)),
        ]),
        const SizedBox(width: 10),
        _judgeChip(e.judge, size: 18),
      ]),
    ],
  ]));
}

class DevChart extends StatelessWidget {
  final List<ExamResult> history;
  final double border;
  const DevChart({super.key, required this.history, required this.border});
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _ChartPainter(history.where((e) => e.type != ExamType.happyo).toList(), border), size: Size.infinite);
}

class _ChartPainter extends CustomPainter {
  final List<ExamResult> h;
  final double border;
  _ChartPainter(this.h, this.border);

  @override
  void paint(Canvas canvas, Size size) {
    const lo = 30.0, hi = 80.0, left = 26.0, bottom = 18.0;
    final w = size.width - left, ht = size.height - bottom;
    double x(int m) => left + w * m / (totalMonths - 1);
    double y(double d) => ht * (1 - (d.clamp(lo, hi) - lo) / (hi - lo));
    final grid = Paint()..color = const Color(0xFFE0E0E0);
    for (var d = 30; d <= 80; d += 10) {
      canvas.drawLine(Offset(left, y(d.toDouble())), Offset(size.width, y(d.toDouble())), grid);
      _text(canvas, '$d', Offset(0, y(d.toDouble()) - 7), 10);
    }
    for (var gr = 0; gr < 3; gr++) {
      _text(canvas, '高${gr + 1}', Offset(x(gr * 12) + 2, ht + 3), 10);
      canvas.drawLine(Offset(x(gr * 12), 0), Offset(x(gr * 12), ht), grid);
    }
    // ボーダー
    final bp = Paint()
      ..color = C.ng.withValues(alpha: .7)
      ..strokeWidth = 1.5;
    for (var sx = left; sx < size.width; sx += 8) {
      canvas.drawLine(Offset(sx, y(border)), Offset(min(sx + 4, size.width), y(border)), bp);
    }
    _text(canvas, '志望校', Offset(size.width - 38, y(border) - 15), 10, color: C.ng);
    if (h.isEmpty) return;
    final path = Path();
    for (var k = 0; k < h.length; k++) {
      final p = Offset(x(h[k].month), y(h[k].dev));
      k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF2F6BD6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
    for (final e in h) {
      canvas.drawCircle(Offset(x(e.month), y(e.dev)), 3.5, Paint()..color = e.judge == 4 ? const Color(0xFFE0A800) : judgeColors[e.judge]);
    }
  }

  void _text(Canvas c, String s, Offset at, double size, {Color color = const Color(0xFF888888)}) {
    final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(fontSize: size, color: color)), textDirection: TextDirection.ltr)..layout();
    tp.paint(c, at);
  }

  @override
  bool shouldRepaint(covariant _ChartPainter o) => true;
}

// ======================================================================
// エンディング
// ======================================================================
class EndingScreen extends StatefulWidget {
  const EndingScreen({super.key});
  @override
  State<EndingScreen> createState() => _EndingScreenState();
}

class _EndingScreenState extends State<EndingScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Growth.i.passed == true) {
        final s = MediaQuery.of(context).size;
        fx.confettiRain(s, count: 140);
        Sfx.play('fanfare2');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = Growth.i;
    final ok = g.passed == true;
    final exams = g.history.where((e) => e.type != ExamType.happyo).toList();
    final best = exams.isEmpty ? null : exams.reduce((a, b) => a.dev >= b.dev ? a : b);
    final aCount = exams.where((e) => e.judge == 4).length;
    return Scaffold(
      appBar: AppBar(title: Text('36か月の記録', style: T.body(17, color: Colors.white, w: FontWeight.w700))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        Center(child: Text('${g.name}　${g.target}', style: T.body(14, color: C.dim))),
        Center(child: ok ? const PachiTextAnim('合格', size: 88, pal: Pal.rainbow, font: PFont.boku, depth: .14, jitter: .004) : const PachiTextAnim('不合格', size: 56, pal: Pal.silver, sparkle: false)),
        if (!ok) Center(child: Text('でも、36か月の積み重ねは本物です。', style: T.body(13, color: Colors.white70))),
        const SizedBox(height: 14),
        _paper(Row(children: [
          _sum('模試', '${exams.length}回'),
          _sum('A判定', '$aCount回'),
          _sum('最高偏差値', best == null ? '-' : best.dev.toStringAsFixed(1)),
        ])),
        const SizedBox(height: 12),
        _paper(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('偏差値の推移', style: T.body(14, w: FontWeight.w800)),
          const SizedBox(height: 8),
          SizedBox(height: 180, child: DevChart(history: g.history, border: g.univ.border)),
        ])),
        const SizedBox(height: 12),
        _history(g.history),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const GrowthSetupScreen())),
          style: FilledButton.styleFrom(backgroundColor: C.gold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          child: Text('もう一度育てる', style: T.body(17, color: Colors.black, w: FontWeight.w800, height: 1.2)),
        ),
      ]),
    );
  }

  Widget _sum(String l, String v) => Expanded(
        child: Column(children: [
          Text(l, style: T.body(12, color: C.inkSub)),
          Text(v, style: T.body(18, w: FontWeight.w800, height: 1.3)),
        ]),
      );
}
