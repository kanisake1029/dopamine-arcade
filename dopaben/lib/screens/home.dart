import 'package:flutter/material.dart';

import '../fx.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import 'growth_screens.dart';
import 'import_screen.dart';
import 'subject.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Future<void> _open(Widget w) async {
    Sfx.select();
    Hap.tap();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    if (mounted) await runGrowthEvents(context);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final r = Repo.i;
    final rate = r.totalAns == 0 ? 0 : (r.totalOk * 100 / r.totalAns).round();
    final cats = <String, List<Subject>>{};
    for (final s in r.subjects) {
      cats.putIfAbsent(s.category, () => []).add(s);
    }
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: Column(children: [
                Row(children: [
                  const Spacer(),
                  IconButton(onPressed: () => _open(const SettingsScreen()), icon: const Icon(Icons.settings, color: C.dim)),
                ]),
                const FittedBox(
                  child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                    PachiTextAnim('ドパ', size: 54, pal: Pal.gold, font: PFont.gothic),
                    PachiTextAnim('勉', size: 78, pal: Pal.red, font: PFont.boku, depth: .14, jitter: .006),
                  ]),
                ),
                const SizedBox(height: 4),
                Text('正解するほど脳汁が出る暗記アプリ', style: T.body(13, color: C.dim)),
                const SizedBox(height: 18),
                Row(children: [
                  _stat('連続学習', '${r.streak}', '日', C.gold),
                  _stat('今日', '${r.todayCount}', '問', C.blue),
                  _stat('累計正答率', '$rate', '%', C.green),
                ]),
                const SizedBox(height: 14),
                GrowthCard(onChanged: () => setState(() {})),
              ]),
            ),
          ),
          for (final e in cats.entries) ...[
            SliverToBoxAdapter(
              child: Padding(padding: const EdgeInsets.fromLTRB(20, 18, 16, 8), child: Text(e.key, style: T.body(13, color: C.dim, w: FontWeight.w700))),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.count(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.45,
                children: [for (final s in e.value) _card(s)],
              ),
            ),
          ],
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
              child: OutlinedButton.icon(
                onPressed: () => _open(const ImportScreen()),
                icon: const Icon(Icons.add),
                label: Text('問題を追加（過去問・自作問題のインポート）', style: T.body(14, color: Colors.white)),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), side: const BorderSide(color: C.line)),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _stat(String label, String v, String unit, Color c) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
          child: Column(children: [
            Text(label, style: T.body(11, color: C.dim, height: 1.2)),
            const SizedBox(height: 2),
            Text.rich(TextSpan(children: [TextSpan(text: v, style: T.dopa(24, color: c)), TextSpan(text: unit, style: T.body(11, color: C.dim))])),
          ]),
        ),
      );

  Widget _card(Subject s) {
    final col = hex(s.color);
    final r = Repo.i;
    final m = r.mastery(s.all);
    final best = r.best(s.id);
    return Material(
      color: C.panel,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _open(SubjectScreen(subject: s)),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: col.withValues(alpha: .6), width: 1.5),
            gradient: LinearGradient(colors: [col.withValues(alpha: .28), C.panel], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(s.name, style: T.body(16, color: Colors.white, w: FontWeight.w800, height: 1.2), maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (s.imported) const Icon(Icons.download_done, size: 14, color: C.dim),
            ]),
            Text('${s.all.length}問', style: T.body(11, color: C.dim, height: 1.4)),
            const Spacer(),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('最高偏差値 ', style: T.body(10, color: C.dim, height: 1)),
              Text(best == null ? '--' : best.toStringAsFixed(1), style: T.dopa(18, color: best == null ? C.dim : Colors.white)),
            ]),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: m, minHeight: 6, color: col, backgroundColor: Colors.white12),
            ),
            const SizedBox(height: 2),
            Text('習得 ${(m * 100).round()}%', style: T.body(10, color: C.dim, height: 1.3)),
          ]),
        ),
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Widget _sw(String t, String sub, bool v, void Function(bool) f) => SwitchListTile(
        title: Text(t, style: T.body(16, color: Colors.white, w: FontWeight.w700)),
        subtitle: Text(sub, style: T.body(12, color: C.dim)),
        value: v,
        onChanged: (x) {
          setState(() => f(x));
          Repo.i.saveSettings();
          Hap.great();
          Sfx.select();
        },
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('設定', style: T.body(18, color: Colors.white, w: FontWeight.w700))),
        body: ListView(children: [
          _sw('サウンド', '正解音・ファンファーレなど', Settings.sound, (x) => Settings.sound = x),
          _sw('振動', '正解・コンボ・判定アップで振動', Settings.vib, (x) => Settings.vib = x),
          _sw('制限時間', '1問20秒。残り5秒で心音', Settings.timer, (x) => Settings.timer = x),
          _sw('正解時は自動で次へ', '解説を読みたいときはオフ', Settings.autoNext, (x) => Settings.autoNext = x),
        ]),
      );
}
