import 'package:flutter/material.dart';

import '../fx.dart';
import '../game.dart';
import '../main.dart';
import '../theme.dart';
import 'play.dart';

class ResultScreen extends StatefulWidget {
  final Game game;
  final String kind;
  const ResultScreen({super.key, required this.game, required this.kind});
  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = MediaQuery.of(context).size;
      if (widget.kind == 'sayonara' || widget.kind == 'win') {
        Sfx.play('fanfare3');
        Hap.jackpot();
        fx.confettiRain(s, count: widget.kind == 'sayonara' ? 200 : 100);
        fx.fireworks(s, n: widget.kind == 'sayonara' ? 8 : 4);
      } else {
        Sfx.play('down');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    final (title, rb) = switch (widget.kind) {
      'sayonara' => ('サヨナラ勝ち!!', true),
      'win' => ('勝利!!', false),
      'lose' => ('敗戦…', false),
      _ => ('引き分け', false),
    };
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 24, 12, 32), children: [
          Center(child: FittedBox(child: PachiTextAnim(title, size: 54, pal: rb ? Pal.rainbow : widget.kind == 'win' ? Pal.gold : Pal.silver, brush: rb || widget.kind == 'win', sparkle: widget.kind != 'lose'))),
          const SizedBox(height: 16),
          Scoreboard(g: g),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('この試合のベストプレー', style: T.body(12, color: C.inkSub)),
              Text(g.best == null ? 'なし' : '${g.best!.inning}回 ${g.best!.name}', style: T.body(18, w: FontWeight.w800, height: 1.5)),
              const Divider(),
              Row(children: [
                _stat('安打', '${g.h['home']}'),
                _stat('本塁打', '${g.hr}'),
                _stat('ラッシュ', '${g.rushCount}回'),
                _stat('ラッシュ最高', '${g.rushBest}点'),
              ]),
            ]),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () {
              Sfx.play('fanfare1');
              Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const PlayScreen()));
            },
            style: FilledButton.styleFrom(backgroundColor: C.red, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: Text('もう1試合', style: T.dopa(22)),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), side: const BorderSide(color: C.line)),
            child: Text('タイトルへ', style: T.body(15, color: Colors.white)),
          ),
          const SizedBox(height: 12),
          Center(child: Text('通算 ${Store.w}勝 ${Store.l}敗 ${Store.d}分', style: T.body(12, color: C.dim))),
        ]),
      ),
    );
  }

  Widget _stat(String l, String v) => Expanded(
        child: Column(children: [
          Text(l, style: T.body(11, color: C.inkSub)),
          Text(v, style: T.body(18, w: FontWeight.w800, height: 1.3)),
        ]),
      );
}
