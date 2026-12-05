import 'dart:math';

import 'package:flutter/material.dart';

import '../fx.dart';
import '../game.dart';
import '../main.dart';
import '../theme.dart';
import 'result.dart';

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
                _gauge(),
                _ticker(),
                Expanded(child: _machine()),
              ]),
              if (g.pinch)
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _anim,
                      builder: (_, _) => DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: 1.0,
                            colors: [Colors.transparent, const Color(0xFFFF0030).withValues(alpha: .28 + .22 * sin(_anim.value * 2 * pi * 2))],
                            stops: const [.55, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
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
        if (g.pinch) _badge('ピンチ', const Color(0xFFB0002A)),
        if (g.momentum > 0 && !g.rush) _badge('流れ ${g.momentum}', const Color(0xFF0FA3B1)),
        if (g.chanceMode > 0 && !g.rush) _badge('CHANCE ${g.chanceMode}', const Color(0xFFFF7A00)),
        if (g.koukaku > 0 && !g.rush) _badge('高確 ${g.koukaku}', const Color(0xFF10B85A)),
        if (!g.rush) Text('ハマり ${g.sinceHit}/$tenjouAt', style: T.body(11, color: g.sinceHit >= tenjouAt - 3 ? C.red : C.dim, w: FontWeight.w700)),
      ]),
    );
  }

  // ドパゲージ（凡退で溜まる → 満タンでチャンスモード）
  Widget _gauge() {
    if (g.rush) return const SizedBox(height: 4);
    final v = g.gauge / 100;
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, _) {
        final hot = v >= .7;
        final pulse = hot ? .5 + .5 * sin(_anim.value * 2 * pi * 4) : 0.0;
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
          child: Row(children: [
            Text('ドパゲージ', style: T.body(10, color: hot ? const Color(0xFFFFA040) : C.dim, w: FontWeight.w800, height: 1.2)),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                height: 10,
                decoration: BoxDecoration(color: const Color(0xFF1A1F3A), borderRadius: BorderRadius.circular(5), border: Border.all(color: Colors.white12)),
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: v.clamp(0.0, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5),
                      gradient: const LinearGradient(colors: [Color(0xFF1E7BFF), Color(0xFFFFD000), Color(0xFFFF3D00)]),
                      boxShadow: hot ? [BoxShadow(color: const Color(0xFFFF7A00).withValues(alpha: .5 + .5 * pulse), blurRadius: 8 + 8 * pulse)] : null,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text('${g.gauge}%', style: T.body(10, color: hot ? const Color(0xFFFFA040) : C.dim, w: FontWeight.w800, height: 1.2)),
          ]),
        );
      },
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
        final frameC = g.pinch
            ? const Color(0xFFFF1E3C)
            : g.chanceMode > 0
                ? const Color(0xFFFF7A00)
                : g.koukaku > 0
                    ? const Color(0xFF10B85A)
                    : g.sinceHit >= tenjouAt - 3 && !g.top
                        ? const Color(0xFFB04CFF)
                        : C.gold;
        final reach = g.reels.reach;
        final msg = g.waitLever
            ? (g.top ? '▼ STOPで抑えろ!' : '▼ START!')
            : g.waitRenda
                ? '連打!! ${g.rendaCount}/${g.rendaNeed}'
            : g.waitPush
                ? 'ボタンを押せ!!'
                : reach == 2
                    ? 'スーパーリーチ!!'
                    : reach == 1
                        ? 'リーチ!'
                        : '';
        return Container(
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: rush || reach == 2 ? SweepGradient(colors: C.rainbow, transform: GradientRotation(_anim.value * 2 * pi)) : LinearGradient(colors: [frameC, frameC.withValues(alpha: .35)]),
            boxShadow: [BoxShadow(color: (rush ? Colors.white : frameC).withValues(alpha: .3), blurRadius: 18)],
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
            decoration: BoxDecoration(color: const Color(0xFF0A0D1E), borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              SizedBox(
                height: 40,
                child: Center(
                  child: FittedBox(
                    child: rush && msg.isEmpty
                        ? PachiText('猛打ラッシュ 残り${g.rushLeft}打席 ${g.rushRuns}点', size: 20, pal: Pal.rainbow, brush: false, t: _anim.value * 2, depth: .08)
                        : reach == 2 || g.waitPush || g.waitRenda
                            ? PachiText(msg, size: 21, pal: Pal.rainbow, t: _anim.value * 2, sparkle: true, depth: .08)
                            : msg.isEmpty
                                ? const SizedBox()
                                : PachiText(msg, size: 19, pal: reach == 1 ? Pal.red : Pal.gold, t: _anim.value * 2, depth: .08, brush: false),
                  ),
                ),
              ),
              Expanded(child: _ReelWindow(reels: g.reels, t: _anim.value)),
              const SizedBox(height: 10),
              _button(),
            ]),
          ),
        );
      },
    );
  }

  Widget _button() {
    if (g.waitRenda) return _rendaButton();
    final push = g.waitPush, lever = g.waitLever, on = push || lever;
    final pulse = on ? .5 + .5 * sin(_anim.value * 2 * pi * (push ? 5 : 3)) : 0.0;
    return GestureDetector(
      onTapDown: (_) => push ? g.pressPush() : g.pullLever(),
      child: Transform.scale(
        scale: push ? 1 + .05 * pulse : 1,
        child: Container(
          height: 72,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(36),
            gradient: push
                ? SweepGradient(colors: C.rainbow, transform: GradientRotation(_anim.value * 4 * pi))
                : RadialGradient(radius: 3, colors: lever ? [const Color(0xFFFFF3A0), C.gold, const Color(0xFFB07800)] : [const Color(0xFF555B78), const Color(0xFF2A2F4A)]),
            border: Border.all(color: Colors.white38, width: 3),
            boxShadow: on ? [BoxShadow(color: (push ? Colors.white : C.gold).withValues(alpha: .4 + .5 * pulse), blurRadius: 10 + 18 * pulse)] : null,
          ),
          child: push
              ? FittedBox(child: PachiText('PUSH!!', size: 40, pal: Pal.red, t: _anim.value * 2, sparkle: true, depth: .1))
              : Text(lever ? (g.top ? 'STOP' : 'START') : '変動中…', style: T.dopa(lever ? 30 : 20, color: lever ? Colors.black : Colors.white38)),
        ),
      ),
    );
  }

  Widget _rendaButton() {
    final v = g.rendaCount / max(1, g.rendaNeed);
    final pulse = .5 + .5 * sin(_anim.value * 2 * pi * 8);
    return GestureDetector(
      onTapDown: (_) => g.tapRenda(),
      child: Transform.scale(
        scale: 1 + .06 * pulse,
        child: Container(
          height: 72,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(36),
            color: const Color(0xFF2A0010),
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [BoxShadow(color: const Color(0xFFFF1E3C).withValues(alpha: .5 + .4 * pulse), blurRadius: 12 + 16 * pulse)],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(33),
            child: Stack(alignment: Alignment.center, children: [
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: v.clamp(0.0, 1.0),
                  heightFactor: 1,
                  child: DecoratedBox(decoration: BoxDecoration(gradient: SweepGradient(colors: C.rainbow, transform: GradientRotation(_anim.value * 4 * pi)))),
                ),
              ),
              FittedBox(child: PachiText('連打!!', size: 38, pal: Pal.red, t: _anim.value * 2, sparkle: true, depth: .1)),
            ]),
          ),
        ),
      ),
    );
  }
}

// ---------------- 液晶（数字リール） ----------------
class _ReelWindow extends StatelessWidget {
  final ReelCtl reels;
  final double t;
  const _ReelWindow({required this.reels, required this.t});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: reels,
      builder: (_, _) => LayoutBuilder(builder: (_, c) {
        final h = min(c.maxHeight, 230.0);
        final reach = reels.reach;
        return Center(
          child: Container(
            height: h,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: RadialGradient(
                radius: 1.1,
                colors: reach == 2
                    ? [Color.lerp(const Color(0xFF5A0010), const Color(0xFF2A0060), .5 + .5 * sin(t * 2 * pi * 2))!, const Color(0xFF050008)]
                    : reach == 1
                        ? [const Color(0xFF3A0818), const Color(0xFF07040C)]
                        : reels.lit
                            ? [const Color(0xFF3A2A00), const Color(0xFF0A0600)]
                            : [const Color(0xFF14204A), const Color(0xFF04060F)],
              ),
              border: Border.all(color: reach > 0 ? C.red.withValues(alpha: .8) : Colors.white12, width: 2),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(children: [
                // 走査線っぽい光
                Positioned.fill(
                  child: CustomPaint(painter: _Glow(t, reach, reels.lit)),
                ),
                Row(children: [
                  for (final i in const [0, 1, 2]) Expanded(child: _reel(i, h)),
                ]),
              ]),
            ),
          ),
        );
      }),
    );
  }

  Widget _reel(int i, double h) {
    final p = reels.pos[i];
    final base = p.floor();
    final cell = h * .62;
    final moving = (p - p.round()).abs() > .02;
    final lit = reels.lit;
    final reachSide = reels.reach > 0 && i != 1;
    final pulse = .5 + .5 * sin(t * 2 * pi * 3);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
        stops: [0, .28, .72, 1],
      ).createShader(r),
      child: Stack(clipBehavior: Clip.hardEdge, children: [
        for (var k = base - 1; k <= base + 2; k++)
          Positioned(
            left: 0,
            right: 0,
            top: h / 2 - cell / 2 + (p - k) * cell,
            height: cell,
            child: Center(
              child: Transform.scale(
                scale: (lit || reachSide) && !moving && k == p.round() ? 1 + .08 * pulse : 1,
                child: _Digit(digitAt(k), size: cell * .92, blur: moving && reels.spinning[i], rainbow: reels.rainbow, shift: t, glow: lit && !moving),
              ),
            ),
          ),
      ]),
    );
  }
}

class _Glow extends CustomPainter {
  final double t;
  final int reach;
  final bool lit;
  _Glow(this.t, this.reach, this.lit);
  @override
  void paint(Canvas c, Size s) {
    // 横に流れる光の帯
    final x = (t * 1.5 % 1) * (s.width + 200) - 100;
    c.drawRect(
      Rect.fromLTWH(x - 60, 0, 120, s.height),
      Paint()
        ..shader = LinearGradient(colors: [Colors.transparent, Colors.white.withValues(alpha: reach == 2 ? .12 : .05), Colors.transparent]).createShader(Rect.fromLTWH(x - 60, 0, 120, s.height)),
    );
    if (reach == 2 || lit) {
      final rnd = Random(7);
      for (var i = 0; i < 24; i++) {
        final px = rnd.nextDouble() * s.width;
        final py = (rnd.nextDouble() + t * (1 + rnd.nextDouble())) % 1 * s.height;
        c.drawCircle(Offset(px, s.height - py), 1.5 + rnd.nextDouble() * 2, Paint()..color = (lit ? C.gold : Colors.white).withValues(alpha: .5));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Glow o) => true;
}

/// パチンコ風の数字図柄
class _Digit extends StatelessWidget {
  final int d;
  final double size;
  final bool blur, rainbow, glow;
  final double shift;
  const _Digit(this.d, {required this.size, this.blur = false, this.rainbow = false, this.glow = false, this.shift = 0});
  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: blur ? .7 : 1,
      // 余白（フチ・光彩）ははみ出させて、数字本体をセルいっぱいに
      child: OverflowBox(
        maxWidth: double.infinity,
        maxHeight: double.infinity,
        child: PachiText('$d', size: size * .8, pal: rainbow ? Pal.rainbow : digitPal(d), t: shift * 2, sparkle: glow, light: blur, depth: .2, height: 1),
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
