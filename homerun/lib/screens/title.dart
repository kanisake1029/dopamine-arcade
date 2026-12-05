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
          const Center(child: PachiTextAnim('ホームラン', size: 50, pal: Pal.gold, brush: false, sparkle: true)),
          Transform.translate(
            offset: const Offset(0, -10),
            child: const Center(child: PachiTextAnim('劇場', size: 84, pal: Pal.red, depth: .14)),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text('STARTを押すと数字が回る。そろえばヒット！\n9回・延長12回（10回からタイブレーク）の1試合。', textAlign: TextAlign.center, style: T.body(13, color: Colors.white70)),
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
          _card('出目一覧（ゾロ目で大当たり）', Column(children: [
            for (final (ds, role, note) in const [
              ([7], 'ホームラン', '最強図柄'),
              ([3], 'スリーベース', ''),
              ([2], 'ツーベース', ''),
              ([1, 5, 9], 'ヒット', ''),
              ([4, 6, 8], 'フォアボール', ''),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  for (final d in ds) _digit(d),
                  SizedBox(width: (3 - ds.length) * 34.0 + 10),
                  Expanded(child: Text(role, style: T.body(14, w: FontWeight.w700))),
                  Text(note, style: T.body(11, color: C.inkSub)),
                ]),
              ),
            const Divider(),
            Text('左→右→中の順に止まり、左右がそろうとリーチ！\n順目（例 3・4・5）はチャンス目＝アウト＋高確率。', style: T.body(12, color: C.inkSub, height: 1.5)),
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
              '・スーパーリーチでPUSHボタンが出たらアツい！ 1コマずれからの復活も…\n'
              '・7がそろうと確変昇格のチャンス。再抽選で虹色になれば猛打ラッシュ！\n'
              '・順目チャンス目のあとは3打席 ラッシュ当選率3倍。\n'
              '・ステップアップ予告・擬似連は段階が進むほどアツい！ 連打が出たら連打!!\n'
              '・守備もSTOPで勝負。ゾロ目で三振、777はスーパーキャッチ！\n'
              '・三者凡退・ピンチ脱出で「流れ」が来て次の攻撃チャンスUP。\n'
              '・凡退するとドパゲージが溜まり、満タンでチャンスモード突入！',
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

  Widget _digit(int d) => Container(
        width: 30,
        height: 36,
        margin: const EdgeInsets.only(right: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: const Color(0xFF0A0D1E), borderRadius: BorderRadius.circular(5)),
        child: OverflowBox(maxWidth: 80, maxHeight: 80, child: PachiText('$d', size: 22, pal: digitPal(d), shine: false, depth: .08, height: 1)),
      );
}
