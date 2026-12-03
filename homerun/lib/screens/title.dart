import 'package:flutter/material.dart';

import '../fx.dart';
import '../game.dart';
import '../main.dart';
import '../theme.dart';
import 'play.dart';

class TitleScreen extends StatefulWidget {
  const TitleScreen({super.key});
  @override
  State<TitleScreen> createState() => _TitleScreenState();
}

class _TitleScreenState extends State<TitleScreen> {
  Future<void> _start() async {
    Sfx.play('fanfare1');
    Hap.great();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlayScreen()));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 28, 20, 32), children: [
          const Center(child: RainbowTitle('ホームラン\n劇場', size: 52)),
          const SizedBox(height: 10),
          Center(
            child: Text('レバーを叩いて、STOPを押すだけ。\n9回・延長12回（10回からタイブレーク）の1試合。', textAlign: TextAlign.center, style: T.body(13, color: Colors.white70)),
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: _start,
            style: FilledButton.styleFrom(backgroundColor: C.red, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 18), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            child: Text('プレイボール！', style: T.dopa(24)),
          ),
          const SizedBox(height: 14),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            _toggle('🔊 サウンド', Settings.sound, (v) => Settings.sound = v),
            _toggle('📳 振動', Settings.vib, (v) => Settings.vib = v),
            _toggle('⏩ オート', Settings.autoStop, (v) => Settings.autoStop = v),
          ]),
          const SizedBox(height: 8),
          Center(child: Text('通算 ${Store.w}勝 ${Store.l}敗 ${Store.d}分　ラッシュ ${Store.rushes}回（最高 ${Store.rushBest}点）', style: T.body(12, color: C.dim))),
          const SizedBox(height: 20),
          _card('役一覧', Column(children: [
            for (var s = 0; s < 6; s++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  for (var k = 0; k < 3; k++) _sym(s),
                  const SizedBox(width: 12),
                  Expanded(child: Text(symRole[s], style: T.body(14, w: FontWeight.w700))),
                  Text(s == 5 ? 'アウト＋高確率' : '', style: T.body(11, color: C.inkSub)),
                ]),
              ),
            const Divider(),
            Text('バラケ目はアウト（三振・凡打）。2つそろうとリーチ！', style: T.body(12, color: C.inkSub, height: 1.5)),
          ])),
          const SizedBox(height: 12),
          _card('演出', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('予告の色＝期待度：', style: T.body(13, w: FontWeight.w700)),
              for (var lv = 1; lv <= 5; lv++)
                Container(
                  width: 22,
                  height: 14,
                  margin: const EdgeInsets.only(left: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: lv == 5 ? null : yokokuColor[lv],
                    gradient: lv == 5 ? const LinearGradient(colors: C.rainbow) : null,
                  ),
                ),
            ]),
            const SizedBox(height: 6),
            Text(
              '・フリーズ（暗転）は大当たりのチャンス。\n'
              '・猛打ラッシュ：打席ごとにヒット率大幅アップ。3打席〜、毎打席「上乗せ」抽選あり。\n'
              '・$tenjouAt打席ノーヒットで天井、ラッシュ確定。\n'
              '・🧤🧤🧤 チャンス目のあとは3打席 ラッシュ当選率3倍。\n'
              '・結果は内部抽選で決まります（目押し不要）。',
              style: T.body(13, height: 1.7),
            ),
          ])),
        ]),
      ),
    );
  }

  Widget _toggle(String label, bool on, void Function(bool) set) => FilterChip(
        label: Text(label, style: T.body(13, color: on ? Colors.black : Colors.white70, w: FontWeight.w700, height: 1.2)),
        selected: on,
        showCheckmark: false,
        selectedColor: C.gold,
        backgroundColor: C.panel,
        side: const BorderSide(color: C.line),
        onSelected: (v) {
          setState(() => set(v));
          Store.saveSettings();
          Sfx.select();
          Hap.great();
        },
      );

  Widget _card(String title, Widget child) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: T.body(15, w: FontWeight.w800)),
          const SizedBox(height: 6),
          child,
        ]),
      );

  Widget _sym(int s) => Container(
        width: 38,
        height: 32,
        margin: const EdgeInsets.only(right: 3),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: const Color(0xFFDDDDDD))),
        child: SymText(s, size: 17),
      );
}

class SymText extends StatelessWidget {
  final int s;
  final double size;
  const SymText(this.s, {super.key, this.size = 30});
  @override
  Widget build(BuildContext context) {
    if (s == 1) {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: size * .15, vertical: size * .02),
        decoration: BoxDecoration(color: const Color(0xFF1C1F2A), borderRadius: BorderRadius.circular(3)),
        child: Text('BAR', style: T.dopa(size * .55, color: Colors.white, height: 1.1)),
      );
    }
    if (s == 0) {
      return Text('7', style: T.dopa(size * 1.15, color: symColor[0], height: 1).copyWith(shadows: const [Shadow(color: Colors.black54, offset: Offset(1, 2))]));
    }
    if (s == 2) return Text('★', style: TextStyle(fontSize: size, color: symColor[2], height: 1.1));
    return Text(symText[s], style: TextStyle(fontSize: size * .85, height: 1.15));
  }
}
