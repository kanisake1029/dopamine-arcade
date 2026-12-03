import 'dart:math';

import 'package:flutter/material.dart';

import '../fx.dart';
import '../game.dart';
import '../main.dart';
import '../theme.dart';
import 'result.dart';
import 'title.dart';

class PlayScreen extends StatefulWidget {
  const PlayScreen({super.key});
  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends State<PlayScreen> with SingleTickerProviderStateMixin {
  final g = Game();
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  @override
  void initState() {
    super.initState();
    g.screen = () => MediaQuery.of(context).size;
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final kind = await g.play();
    if (!mounted || kind == 'abort') return;
    Store.add(kind == 'lose' ? 'l' : kind == 'draw' ? 'd' : 'w', 1);
    Store.add('rushes', g.rushCount);
    Store.maxOf('rushBest', g.rushBest);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ResultScreen(game: g, kind: kind)));
  }

  @override
  void dispose() {
    _anim.dispose();
    g.dispose();
    super.dispose();
  }

  Future<void> _quit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('試合をやめますか？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('続ける')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('やめる')),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _quit();
      },
      child: Scaffold(
        body: SafeArea(
          child: AnimatedBuilder(
            animation: g,
            builder: (_, _) => Stack(children: [
              Column(children: [
                _head(),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: AnimatedBuilder(animation: _anim, builder: (_, _) => Scoreboard(g: g, rainbow: g.boardRainbow, shift: _anim.value))),
                _mid(),
                _ticker(),
                Expanded(child: _machine()),
              ]),
              if (g.blackout)
                Positioned.fill(child: Container(color: Colors.black, alignment: Alignment.center, child: Text(g.blackoutText, style: T.dopa(34)))),
            ]),
          ),
        ),
      ),
    );
  }

  // ---------------- ヘッダー ----------------
  Widget _head() {
    final extra = g.inning >= 10;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
      child: Row(children: [
        IconButton(onPressed: _quit, icon: const Icon(Icons.close, color: C.dim, size: 22), visualDensity: VisualDensity.compact),
        Text('${g.inning}回${g.top ? '表' : '裏'}', style: T.dopa(22)),
        const SizedBox(width: 6),
        if (extra) _badge('延長', const Color(0xFF1A3CFF)),
        if (extra) _badge('TB', const Color(0xFF7A2CFF)),
        const Spacer(),
        if (g.koukaku > 0 && !g.rush) _badge('高確 ${g.koukaku}', const Color(0xFF10B85A)),
        if (!g.rush) Text('ハマり ${g.sinceHit}/$tenjouAt', style: T.body(11, color: g.sinceHit >= tenjouAt - 3 ? C.red : C.dim, w: FontWeight.w700)),
      ]),
    );
  }

  Widget _badge(String t, Color c) => Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: T.body(11, color: Colors.white, w: FontWeight.w800, height: 1.3)),
      );

  // ---------------- カウント・塁 ----------------
  Widget _mid() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _bso('B', g.balls, 3, const Color(0xFF35E07A)),
          _bso('S', g.strikes, 2, const Color(0xFFFFD000)),
          _bso('O', g.outs, 2, const Color(0xFFFF3355)),
        ]),
        const Spacer(),
        SizedBox(width: 118, height: 96, child: CustomPaint(painter: _Diamond(g.bases))),
      ]),
    );
  }

  Widget _bso(String l, int n, int max, Color c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          SizedBox(width: 20, child: Text(l, style: T.dopa(18, color: c))),
          for (var i = 0; i < max; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 18,
              height: 18,
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < n ? c : const Color(0xFF232A4D),
                boxShadow: i < n ? [BoxShadow(color: c.withValues(alpha: .8), blurRadius: 10)] : null,
              ),
            ),
        ]),
      );

  Widget _ticker() => Container(
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(10), border: Border.all(color: C.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(g.batter, overflow: TextOverflow.ellipsis, style: T.body(13, color: Colors.white, w: FontWeight.w800, height: 1.3))),
            Text(g.pitch, style: T.body(11, color: C.dim, height: 1.3)),
          ]),
          SizedBox(
            height: 22,
            child: Text(g.ticker, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(14, color: g.tickerColor, w: FontWeight.w700, height: 1.5)),
          ),
        ]),
      );

  // ---------------- 筐体 ----------------
  Widget _machine() {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, _) {
        final rush = g.rush;
        final frameC = g.koukaku > 0 ? const Color(0xFF10B85A) : C.gold;
        return Container(
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: rush ? SweepGradient(colors: C.rainbow, transform: GradientRotation(_anim.value * 2 * pi)) : LinearGradient(colors: [frameC, frameC.withValues(alpha: .35)]),
            boxShadow: [BoxShadow(color: (rush ? Colors.white : frameC).withValues(alpha: .3), blurRadius: 18)],
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
            decoration: BoxDecoration(color: const Color(0xFF0A0D1E), borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              SizedBox(
                height: 30,
                child: Center(
                  child: rush
                      ? OutlineText('猛打ラッシュ  残り${g.rushLeft}打席  ${g.rushRuns}点', style: T.dopa(18), rainbow: true, shift: _anim.value, stroke: 3)
                      : Text(g.waitLever ? '▼ レバーを叩け！' : g.waitStop.any((b) => b) ? 'STOPを押せ！' : '', style: T.dopa(17, color: C.gold)),
                ),
              ),
              Expanded(child: _ReelWindow(reels: g.reels)),
              const SizedBox(height: 10),
              Row(children: [
                _lever(),
                const SizedBox(width: 10),
                for (var i = 0; i < 3; i++) Expanded(child: _stopBtn(i)),
              ]),
            ]),
          ),
        );
      },
    );
  }

  Widget _lever() {
    final on = g.waitLever;
    final pulse = on ? .5 + .5 * sin(_anim.value * 2 * pi * 3) : 0.0;
    return GestureDetector(
      onTapDown: (_) => g.pullLever(),
      child: Container(
        width: 74,
        height: 74,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: on ? [const Color(0xFFFFF3A0), C.gold, const Color(0xFFB07800)] : [const Color(0xFF555B78), const Color(0xFF2A2F4A)]),
          border: Border.all(color: Colors.white24, width: 3),
          boxShadow: on ? [BoxShadow(color: C.gold.withValues(alpha: .4 + .5 * pulse), blurRadius: 10 + 16 * pulse)] : null,
        ),
        child: Text('LEVER', style: T.dopa(15, color: on ? Colors.black : Colors.white38)),
      ),
    );
  }

  Widget _stopBtn(int i) {
    final on = g.waitStop[i];
    return GestureDetector(
      onTapDown: (_) => g.pressStop(i),
      child: Container(
        height: 56,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: on ? [const Color(0xFFFF6A7E), const Color(0xFFC0001F)] : [const Color(0xFF3A3F5A), const Color(0xFF22263A)]),
          border: Border.all(color: Colors.white24, width: 2),
          boxShadow: on ? [BoxShadow(color: C.red.withValues(alpha: .7), blurRadius: 14)] : null,
        ),
        child: Text('STOP', style: T.dopa(15, color: on ? Colors.white : Colors.white30)),
      ),
    );
  }
}

// ---------------- リール窓 ----------------
class _ReelWindow extends StatelessWidget {
  final ReelCtl reels;
  const _ReelWindow({required this.reels});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: reels,
      builder: (_, _) => LayoutBuilder(builder: (_, c) {
        final symH = min(c.maxHeight / 3, 80.0);
        return Center(
          child: SizedBox(
            height: symH * 3,
            child: Row(children: [
              for (var i = 0; i < 3; i++) Expanded(child: _reel(i, symH)),
            ]),
          ),
        );
      }),
    );
  }

  Widget _reel(int i, double symH) {
    final p = reels.pos[i];
    final base = p.floor();
    final lit = reels.lit;
    final reachHere = reels.reach && i == 2;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: reachHere ? C.red : Colors.white24, width: reachHere ? 3 : 1.5),
        boxShadow: reachHere ? [BoxShadow(color: C.red.withValues(alpha: .6), blurRadius: 14)] : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Stack(children: [
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF8A8FA8), Color(0xFFF7F7F7), Color(0xFFF7F7F7), Color(0xFF8A8FA8)], stops: [0, .3, .7, 1]),
              ),
            ),
          ),
          // 中段ライン
          Positioned(
            left: 0,
            right: 0,
            top: symH,
            height: symH,
            child: Container(
              decoration: BoxDecoration(
                color: lit ? (reels.litSym == 0 ? const Color(0x55FF3355) : const Color(0x55FFD000)) : Colors.transparent,
                border: Border.symmetric(horizontal: BorderSide(color: lit ? C.gold : const Color(0x33E60033), width: lit ? 3 : 1)),
              ),
            ),
          ),
          for (var k = base - 2; k <= base + 2; k++)
            Positioned(
              left: 0,
              right: 0,
              top: symH + (p - k) * symH,
              height: symH,
              child: Center(child: SymText(symAt(i, k), size: symH * .52)),
            ),
        ]),
      ),
    );
  }
}

class _Diamond extends CustomPainter {
  final List<bool> b;
  _Diamond(this.b);
  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2;
    final pts = [Offset(cx, s.height - 10), Offset(s.width - 14, s.height / 2), Offset(cx, 12), Offset(14, s.height / 2)];
    final line = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    c.drawPath(Path()..addPolygon(pts, true), line);
    for (var i = 0; i < 3; i++) {
      final on = b[i];
      final p = pts[i + 1];
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(pi / 4);
      final r = Rect.fromCenter(center: Offset.zero, width: 20, height: 20);
      if (on) c.drawRect(r.inflate(4), Paint()..color = const Color(0x88FFD000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      c.drawRect(r, Paint()..color = on ? const Color(0xFFFFD000) : const Color(0xFF232A4D));
      c.drawRect(r, line);
      c.restore();
    }
    // ホーム
    final h = pts[0];
    c.drawPath(
        Path()
          ..moveTo(h.dx - 8, h.dy - 6)
          ..lineTo(h.dx + 8, h.dy - 6)
          ..lineTo(h.dx + 8, h.dy + 2)
          ..lineTo(h.dx, h.dy + 8)
          ..lineTo(h.dx - 8, h.dy + 2)
          ..close(),
        Paint()..color = Colors.white70);
  }

  @override
  bool shouldRepaint(covariant _Diamond o) => true;
}

// ---------------- スコアボード ----------------
class Scoreboard extends StatelessWidget {
  final Game g;
  final bool rainbow;
  final double shift;
  const Scoreboard({super.key, required this.g, this.rainbow = false, this.shift = 0});

  @override
  Widget build(BuildContext context) {
    final n = g.inning > 9 ? maxInn : 9;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: rainbow ? SweepGradient(colors: C.rainbow, transform: GradientRotation(shift * 2 * pi)) : const LinearGradient(colors: [Color(0xFF3A4A2A), Color(0xFF2A3A1A)]),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        decoration: BoxDecoration(color: const Color(0xFF0E1A10), borderRadius: BorderRadius.circular(8)),
        child: Column(children: [
          _row('', [for (var i = 1; i <= n; i++) '$i'], 'R', 'H', header: true),
          _row(awayName, [for (var i = 0; i < n; i++) _cell('away', i)], '${g.r['away']}', '${g.h['away']}', active: g.top),
          _row(homeName, [for (var i = 0; i < n; i++) _cell('home', i)], '${g.r['home']}', '${g.h['home']}', active: !g.top),
        ]),
      ),
    );
  }

  String _cell(String team, int i) {
    if (team == 'home' && g.homeX && g.xInning == i + 1) return 'X';
    final v = g.line[team]![i];
    return v == null ? '' : '$v';
  }

  Widget _row(String name, List<String> cells, String r, String h, {bool header = false, bool active = false}) {
    final st = header ? T.body(10, color: C.dim, height: 1.4) : T.dopa(17, color: Colors.white, height: 1.3);
    final cur = g.inning - 1;
    return Row(children: [
      SizedBox(
        width: 64,
        child: Text(name, maxLines: 1, overflow: TextOverflow.clip, style: T.body(11, color: active && !g.over ? C.gold : Colors.white70, w: FontWeight.w800, height: 1.6)),
      ),
      for (var i = 0; i < cells.length; i++)
        Expanded(
          child: Container(
            alignment: Alignment.center,
            color: !header && active && i == cur && !g.over ? const Color(0x33FFD000) : null,
            child: Text(cells[i], style: !header && cells[i] != '' && cells[i] != '0' && cells[i] != 'X' ? st.copyWith(color: C.gold) : st),
          ),
        ),
      SizedBox(width: 28, child: Center(child: Text(r, style: header ? st : T.dopa(18, color: const Color(0xFFFF6A85), height: 1.3)))),
      SizedBox(width: 24, child: Center(child: Text(h, style: header ? st : T.dopa(14, color: Colors.white70, height: 1.3)))),
    ]);
  }
}
