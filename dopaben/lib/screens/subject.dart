import 'package:flutter/material.dart';

import '../fx.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import 'growth_screens.dart';
import 'quiz.dart';

class SubjectScreen extends StatefulWidget {
  final Subject subject;
  const SubjectScreen({super.key, required this.subject});
  @override
  State<SubjectScreen> createState() => _SubjectScreenState();
}

class _SubjectScreenState extends State<SubjectScreen> {
  late final Set<String> _sel = widget.subject.decks.map((d) => d.id).toSet();

  List<(Question, Deck)> get _pool => [
        for (final d in widget.subject.decks)
          if (_sel.contains(d.id))
            for (final q in d.questions) (q, d)
      ];

  Future<void> _start(String mode) async {
    final r = Repo.i;
    var pool = _pool;
    int n = 20;
    String title = '模試 20問';
    if (mode == 'quick') {
      n = 10;
      title = 'サクッと10問';
    } else if (mode == 'weak') {
      pool = pool.where((e) => r.stat(e.$1.id).weak).toList();
      title = '苦手復習';
    } else if (mode == 'exam') {
      pool = pool.where((e) => e.$1.src.isExam).toList();
      title = '過去問';
    } else if (mode == 'new') {
      pool = pool.where((e) => r.stat(e.$1.id).seen == 0).toList();
      title = '未出題';
    }
    if (pool.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('該当する問題がありません')));
      return;
    }
    // 苦手・未習得を少し優先しつつシャッフル
    final picked = shuffled(pool)..sort((a, b) => (r.stat(a.$1.id).mastered ? 1 : 0) - (r.stat(b.$1.id).mastered ? 1 : 0));
    final items = shuffled(picked.take(n)).map((e) => buildItem(e.$1, e.$2, widget.subject.name)).toList();
    Sfx.play('fanfare1');
    Hap.great();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuizScreen(subject: widget.subject, items: items, title: title)));
    if (mounted) await runGrowthEvents(context);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.subject;
    final col = hex(s.color);
    final r = Repo.i;
    final pool = _pool;
    final weak = pool.where((e) => r.stat(e.$1.id).weak).length;
    final exam = pool.where((e) => e.$1.src.isExam).length;
    final fresh = pool.where((e) => r.stat(e.$1.id).seen == 0).length;
    final best = r.best(s.id);
    return Scaffold(
      appBar: AppBar(title: Text(s.name, style: T.body(18, color: Colors.white, w: FontWeight.w800))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(colors: [col.withValues(alpha: .45), C.panel]),
            border: Border.all(color: col.withValues(alpha: .7)),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('最高偏差値', style: T.body(12, color: Colors.white70, height: 1.2)),
                Text(best == null ? '--.-' : best.toStringAsFixed(1), style: T.dopa(40)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('習得 ${(r.mastery(s.all) * 100).round()}%', style: T.body(13, color: Colors.white, w: FontWeight.w700)),
              Text('全${s.all.length}問', style: T.body(12, color: Colors.white70)),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        _modeBtn('模試 20問', '偏差値が動く本番モード。正解で期待度アップ', Icons.local_fire_department, C.gold, () => _start('mock'), primary: true),
        _modeBtn('サクッと10問', 'スキマ時間に', Icons.bolt, C.blue, () => _start('quick')),
        _modeBtn('苦手復習（$weak問）', '間違えた問題だけ', Icons.replay, C.red, weak == 0 ? null : () => _start('weak')),
        _modeBtn('未出題（$fresh問）', 'まだ解いていない問題', Icons.fiber_new, C.green, fresh == 0 ? null : () => _start('new')),
        if (exam > 0) _modeBtn('過去問のみ（$exam問）', 'インポートした過去問', Icons.history_edu, const Color(0xFFB46BFF), () => _start('exam')),
        const SizedBox(height: 18),
        Text('出題範囲', style: T.body(13, color: C.dim, w: FontWeight.w700)),
        const SizedBox(height: 6),
        for (final d in s.decks)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
            child: CheckboxListTile(
              value: _sel.contains(d.id),
              activeColor: col,
              onChanged: (v) => setState(() {
                Hap.tap();
                v == true ? _sel.add(d.id) : (_sel.length > 1 ? _sel.remove(d.id) : null);
              }),
              title: Text(d.name, style: T.body(15, color: Colors.white, w: FontWeight.w700, height: 1.3)),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: r.mastery(d.questions), minHeight: 5, color: col, backgroundColor: Colors.white12))),
                  const SizedBox(width: 8),
                  Text('${d.questions.length}問', style: T.body(11, color: C.dim, height: 1)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  Widget _modeBtn(String t, String sub, IconData ic, Color c, VoidCallback? f, {bool primary = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Opacity(
          opacity: f == null ? .4 : 1,
          child: Material(
            color: primary ? c : C.panel,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: f,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: primary ? 18 : 14),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: primary ? Colors.transparent : C.line)),
                child: Row(children: [
                  Icon(ic, color: primary ? Colors.black : c, size: primary ? 30 : 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t, style: primary ? T.dopa(20, color: Colors.black) : T.body(16, color: Colors.white, w: FontWeight.w800, height: 1.3)),
                      Text(sub, style: T.body(12, color: primary ? Colors.black87 : C.dim, height: 1.4)),
                    ]),
                  ),
                  Icon(Icons.chevron_right, color: primary ? Colors.black : C.dim),
                ]),
              ),
            ),
          ),
        ),
      );
}
