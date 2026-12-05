import 'dart:async';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';

import 'pachi.dart';
export 'pachi.dart';
import 'theme.dart';

class Settings {
  static bool sound = true, vib = true, autoStop = false, fast = false;
}

/* =================== 音 =================== */
class Sfx {
  static final List<AudioPlayer> _pool = [];
  static int _i = 0;

  static void init() {
    for (var k = 0; k < 8; k++) {
      final p = AudioPlayer();
      p.setReleaseMode(ReleaseMode.stop);
      _pool.add(p);
    }
  }

  static Future<void> play(String name, {double vol = 1}) async {
    if (!Settings.sound || _pool.isEmpty) return;
    try {
      final p = _pool[_i++ % _pool.length];
      await p.stop();
      await p.play(AssetSource('sfx/$name.wav'), volume: vol, mode: PlayerMode.lowLatency);
    } catch (_) {}
  }

  // ---- ループBGM ----
  static final AudioPlayer _bgm = AudioPlayer();
  static String? _bgmName;
  static Future<void> bgm(String? name, {double vol = .55}) async {
    if (name == _bgmName) return;
    _bgmName = name;
    try {
      await _bgm.stop();
      if (name == null || !Settings.sound) return;
      await _bgm.setReleaseMode(ReleaseMode.loop);
      await _bgm.play(AssetSource('sfx/$name.wav'), volume: vol);
    } catch (_) {}
  }

  static void ding(int step) => play('ding${step.clamp(0, 14)}');
  static void tick() => play('tick', vol: .5);
  static void roulette(int i) => play('roulette${i % 4}', vol: .6);
  static void select() => play('select', vol: .7);
}

/* =================== 振動 =================== */
class Hap {
  static bool? _has;
  static Future<void> _pattern(List<int> p) async {
    if (!Settings.vib) return;
    try {
      if (_has == null) {
        final r = await Vibration.hasVibrator();
        _has = r == true;
      }
      if (_has!) {
        Vibration.vibrate(pattern: p);
      } else {
        HapticFeedback.heavyImpact();
      }
    } catch (_) {}
  }

  static void tap() {
    if (Settings.vib) HapticFeedback.selectionClick();
  }

  static void good() => _pattern([0, 30]);
  static void great() => _pattern([0, 30, 40, 30]);
  static void big() => _pattern([0, 60, 40, 60, 40, 120]);
  static void jackpot() => _pattern([0, 100, 50, 100, 50, 100, 50, 300]);
  static void bad() => _pattern([0, 220]);
  static void heartbeat() => _pattern([0, 40, 120, 60]);
  // キュインに合わせて n 回ブルッ
  static void kyuin(int n, int intervalMs) {
    final on = min(100, intervalMs - 40);
    _pattern([0, for (var i = 0; i < n; i++) ...[if (i > 0) intervalMs - on, i == n - 1 ? on + 120 : on]]);
  }
}

/* =================== 画面演出 =================== */
class _P {
  double x, y, vx, vy, g, life, max, size, rot, vr;
  Color c;
  int shape; // 0 confetti 1 spark 2 star
  _P(this.x, this.y, this.vx, this.vy, this.g, this.life, this.c, this.size, this.rot, this.vr, this.shape) : max = life;
}

/// カットインの形
enum CutStyle { band, slash, shutter, glass, zoom, drop }

class _Txt {
  final String text;
  final String? sub;
  final Color color;
  final double size;
  final bool rainbow;
  final int kind; // 0 pop, 1 float, 2 cutin
  final Offset? pos;
  final Color band;
  final double start, dur;
  final Pal? pal;
  final bool brush;
  final CutStyle style;
  _Txt(this.text, this.sub, this.color, this.size, this.rainbow, this.kind, this.pos, this.band, this.start, this.dur, {this.pal, this.brush = false, this.style = CutStyle.band});
}

class FxController extends ChangeNotifier {
  final _parts = <_P>[];
  final _texts = <_Txt>[];
  double now = 0;
  double _flashT = -9, _flashDur = .25, _flashPeak = .8;
  Color _flashC = Colors.white;
  double _shakeUntil = 0, _shakeS = 0;
  double _tShakeT = -9, _tShakeS = 0; // 文字の振動
  final _rng = Random();

  bool get active => _parts.isNotEmpty || _texts.isNotEmpty || now - _flashT < _flashDur || now < _shakeUntil || now - _tShakeT < .14;

  static const gold = [Color(0xFFFFD700), Color(0xFFFFEC80), Color(0xFFFFB300), Color(0xFFFFF6C8)];
  static const blue = [Color(0xFF4FC3FF), Color(0xFF9BE7FF), Colors.white];
  static const green = [Color(0xFF4CFF8A), Color(0xFFB8FFD0), Colors.white];
  static const red = [Color(0xFFFF2D55), Color(0xFFFF8A8A), Colors.white];
  static const rainbow = C.rainbow;

  void burst(Offset at, {int count = 40, List<Color> colors = gold, double speed = 420, double gravity = 650, double life = 1.2, int shape = 0, double size = 7}) {
    for (var i = 0; i < count; i++) {
      final a = _rng.nextDouble() * pi * 2;
      final sp = speed * (.35 + _rng.nextDouble() * .9);
      _parts.add(_P(at.dx, at.dy, cos(a) * sp, sin(a) * sp - speed * .3, gravity, life * (.6 + _rng.nextDouble() * .6), colors[_rng.nextInt(colors.length)],
          size * (.5 + _rng.nextDouble()), _rng.nextDouble() * 6, (_rng.nextDouble() - .5) * 12, shape));
    }
    notifyListeners();
  }

  void confettiRain(Size screen, {int count = 120, List<Color> colors = rainbow}) {
    for (var i = 0; i < count; i++) {
      _parts.add(_P(_rng.nextDouble() * screen.width, -20 - _rng.nextDouble() * screen.height * .6, (_rng.nextDouble() - .5) * 80, 120 + _rng.nextDouble() * 160, 60, 4,
          colors[_rng.nextInt(colors.length)], 7 + _rng.nextDouble() * 7, _rng.nextDouble() * 6, (_rng.nextDouble() - .5) * 8, 0));
    }
    notifyListeners();
  }

  void fireworks(Size screen, {int n = 5, List<Color> colors = rainbow}) {
    for (var i = 0; i < n; i++) {
      Timer(Duration(milliseconds: i * 220), () {
        burst(Offset(screen.width * (.15 + _rng.nextDouble() * .7), screen.height * (.12 + _rng.nextDouble() * .35)),
            count: 50, colors: colors, speed: 360, gravity: 160, life: 1.1, shape: 1, size: 3.5);
      });
    }
  }

  void flash(Color c, {double dur = .25, double peak = .8}) {
    _flashC = c;
    _flashT = now;
    _flashDur = dur;
    _flashPeak = peak;
    notifyListeners();
  }

  void strobe({int times = 6, int intervalMs = 70}) {
    const cols = [Color(0xFFFF004C), Color(0xFFFFE600), Color(0xFF2BFF00), Color(0xFF00E5FF), Color(0xFFC300FF), Colors.white];
    for (var i = 0; i < times; i++) {
      Timer(Duration(milliseconds: i * intervalMs), () => flash(cols[i % cols.length], dur: intervalMs * 1.6 / 1000, peak: .5));
    }
  }

  /// ポップ文字をブルッと震わせる
  void textShake({double strength = 10}) {
    _tShakeT = now;
    _tShakeS = strength;
    notifyListeners();
  }

  /// キュインキュイン！ 音・振動・画面揺れ・文字振動を n 回くり返す
  void kyuin(int n, {int intervalMs = 150, Color? color, double strength = 1}) {
    Hap.kyuin(n, intervalMs);
    for (var i = 0; i < n; i++) {
      Timer(Duration(milliseconds: i * intervalMs), () {
        final last = i == n - 1;
        Sfx.play(last ? 'kyu_end' : 'kyu');
        textShake(strength: (8 + i * 2) * strength);
        shake(strength: (4 + i * 1.2) * strength, dur: .16);
        if (color != null) flash(color, dur: .12, peak: last ? .45 : .25);
      });
    }
  }

  double get _textJolt {
    final t = now - _tShakeT;
    if (t < 0 || t > .14) return 0;
    return _tShakeS * (1 - t / .14);
  }

  void shake({double strength = 8, double dur = .45}) {
    _shakeS = strength;
    _shakeUntil = now + dur;
    notifyListeners();
  }

  void pop(String text, {String? sub, Color color = Colors.white, double size = 52, bool rainbow = false, double dur = 1.4, Pal? pal, bool brush = false}) {
    _texts.add(_Txt(text, sub, color, size, rainbow, 0, null, Colors.transparent, now, dur, pal: pal, brush: brush));
    notifyListeners();
  }

  void float(String text, Offset at, {Color color = C.gold, double size = 24}) {
    _texts.add(_Txt(text, null, color, size, false, 1, at, Colors.transparent, now, 1.0));
    notifyListeners();
  }

  void cutin(String text, {Color band = const Color(0xFFE60033), double dur = 1.4, Pal? pal, bool brush = false, CutStyle style = CutStyle.band, Size? screen}) {
    _texts.add(_Txt(text, null, Colors.white, 34, false, 2, null, band, now, dur, pal: pal, brush: brush, style: style));
    if (style == CutStyle.glass) {
      final s = screen ?? const Size(400, 800);
      flash(Colors.white, dur: .3, peak: .9);
      shake(strength: 10, dur: .35);
      final cols = [Colors.white, Color.lerp(band, Colors.white, .6)!, band];
      for (var i = 0; i < 46; i++) {
        final a = _rng.nextDouble() * pi * 2;
        final sp = 300 + _rng.nextDouble() * 700;
        _parts.add(_P(s.width / 2 + (_rng.nextDouble() - .5) * 120, s.height / 2 + (_rng.nextDouble() - .5) * 60, cos(a) * sp, sin(a) * sp - 200, 1100, .9 + _rng.nextDouble() * .5,
            cols[_rng.nextInt(cols.length)], 10 + _rng.nextDouble() * 18, _rng.nextDouble() * 6, (_rng.nextDouble() - .5) * 16, 3));
      }
    } else if (style == CutStyle.zoom) {
      flash(band, dur: .3, peak: .5);
    } else if (style == CutStyle.drop) {
      Timer(Duration(milliseconds: (dur * 180).round()), () => shake(strength: 9, dur: .3));
    }
    notifyListeners();
  }

  void _update(double dt) {
    now += dt;
    for (final p in _parts) {
      p.vx *= pow(.4, dt).toDouble();
      p.vy = p.vy * pow(.4, dt).toDouble() + p.g * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.rot += p.vr * dt;
      p.life -= dt;
    }
    _parts.removeWhere((p) => p.life <= 0);
    _texts.removeWhere((t) => now - t.start > t.dur);
  }

  Offset get shakeOffset {
    if (now >= _shakeUntil) return Offset.zero;
    final k = (_shakeUntil - now) / .45;
    return Offset((_rng.nextDouble() - .5) * 2 * _shakeS * k, (_rng.nextDouble() - .5) * 2 * _shakeS * k);
  }

  double get flashOpacity {
    final t = now - _flashT;
    if (t < 0 || t > _flashDur) return 0;
    return _flashPeak * (1 - t / _flashDur);
  }
}

final fx = FxController();

/// アプリ全体を包む演出レイヤー
class FxLayer extends StatefulWidget {
  final Widget child;
  const FxLayer({super.key, required this.child});
  @override
  State<FxLayer> createState() => _FxLayerState();
}

class _FxLayerState extends State<FxLayer> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((el) {
      final dt = ((el - _last).inMicroseconds / 1e6).clamp(0.0, .25);
      _last = el;
      fx._update(dt);
      setState(() {});
      if (!fx.active) {
        _ticker.stop();
        _last = Duration.zero;
      }
    });
    fx.addListener(_wake);
  }

  void _wake() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    fx.removeListener(_wake);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Stack(children: [
      Transform.translate(offset: fx.shakeOffset, child: widget.child),
      IgnorePointer(
        child: Stack(children: [
          if (fx.flashOpacity > 0) Positioned.fill(child: ColoredBox(color: fx._flashC.withValues(alpha: fx.flashOpacity))),
          Positioned.fill(child: CustomPaint(painter: _PartPainter(fx._parts))),
          for (final t in fx._texts) _buildText(t, size),
        ]),
      ),
    ]);
  }

  Widget _buildText(_Txt t, Size screen) {
    final k = ((fx.now - t.start) / t.dur).clamp(0.0, 1.0);
    if (t.kind == 1) {
      final op = k < .15 ? k / .15 : 1 - (k - .15) / .85;
      return Positioned(
        left: t.pos!.dx - 150,
        width: 300,
        top: t.pos!.dy - 20 - k * 110,
        child: Opacity(opacity: op.clamp(0, 1), child: Center(child: PachiText(t.text, size: t.size, pal: t.pal ?? palFor(t.color), t: fx.now, depth: .08))),
      );
    }
    if (t.kind == 2 && t.style != CutStyle.band) return _cut(t, k, screen);
    if (t.kind == 2) {
      final bandScale = k < .1 ? k / .1 : (k > .88 ? (1 - k) / .12 : 1.0);
      final dx = k < .18 ? (1 - k / .18) * screen.width : (k > .82 ? -(k - .82) / .18 * screen.width : -(k - .18) * 20);
      return Positioned(
        left: 0,
        right: 0,
        top: screen.height / 2 - 60,
        height: 120,
        child: Stack(alignment: Alignment.center, children: [
          Transform(
            alignment: Alignment.center,
            transform: Matrix4.skewY(-.07)..scaleByDouble(1, bandScale, 1, 1),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, _shade(t.band, .35), t.band, _shade(t.band, -.45), t.band, _shade(t.band, .2), Colors.white],
                  stops: const [0, .06, .3, .5, .7, .94, 1],
                ),
                boxShadow: [BoxShadow(color: t.band, blurRadius: 40)],
              ),
              child: CustomPaint(painter: _SpeedLines(fx.now), child: const SizedBox.expand()),
            ),
          ),
          Transform.translate(
            offset: Offset(dx, 0),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: PachiText(t.text, size: 40, pal: t.pal ?? _palForBand(t.band), brush: t.brush, t: fx.now, sparkle: true, depth: .1),
              ),
            ),
          ),
        ]),
      );
    }
    // pop
    double s, op = 1, dy = 0;
    if (k < .12) {
      s = 3.2 - (3.2 - .92) * (k / .12);
      op = k / .12;
    } else if (k < .18) {
      s = .92 + (1.06 - .92) * ((k - .12) / .06);
    } else if (k < .24) {
      s = 1.06 - .06 * ((k - .18) / .06);
    } else if (k < .8) {
      s = 1 + .04 * ((k - .24) / .56);
    } else {
      s = 1.04 + .06 * ((k - .8) / .2);
      op = 1 - (k - .8) / .2;
      dy = -40 * (k - .8) / .2;
    }
    final j = fx._textJolt;
    final jr = Random((fx.now * 1000).round());
    final jo = Offset((jr.nextDouble() - .5) * 2 * j, (jr.nextDouble() - .5) * 2 * j);
    return Positioned(
      left: 0,
      right: 0,
      top: screen.height * .38 + dy,
      child: Opacity(
        opacity: op.clamp(0, 1),
        child: Transform.translate(
          offset: jo,
          child: Transform.scale(
          scale: s * (1 + j * .012),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                PachiText(t.text, size: t.size, pal: t.pal ?? (t.rainbow ? Pal.rainbow : palFor(t.color)), brush: t.brush, t: fx.now, sparkle: true, depth: .12, height: 1.1),
                if (t.sub != null) PachiText(t.sub!, size: t.size * .42, pal: Pal.silver, t: fx.now, depth: .08),
              ]),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

extension on _FxLayerState {
  Widget _bandBox(Color band) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, _shade(band, .35), band, _shade(band, -.45), band, _shade(band, .2), Colors.white],
            stops: const [0, .06, .3, .5, .7, .94, 1],
          ),
          boxShadow: [BoxShadow(color: band, blurRadius: 40)],
        ),
        child: CustomPaint(painter: _SpeedLines(fx.now), child: const SizedBox.expand()),
      );

  Widget _cut(_Txt t, double k, Size screen) {
    final pal = t.pal ?? _palForBand(t.band);
    Widget text(double sz) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: PachiText(t.text, size: sz, pal: pal, brush: t.brush, t: fx.now, sparkle: true, depth: .1)),
        );
    final out = k > .86 ? (k - .86) / .14 : 0.0; // 退場
    final w = screen.width, h = screen.height;
    switch (t.style) {
      case CutStyle.slash:
        // 斜めに切り裂いて帯が飛び込む
        final e = 1 - pow(1 - (k / .16).clamp(0.0, 1.0), 3).toDouble();
        final d = (1 - e) * w * 1.3 - out * w * 1.3;
        return Positioned.fill(
          child: Stack(alignment: Alignment.center, children: [
            if (k < .22)
              Transform.rotate(
                angle: -.38,
                child: Container(
                  width: w * 2.2,
                  height: 2 + 10 * (1 - k / .22),
                  decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: t.band, blurRadius: 30, spreadRadius: 8)]),
                ),
              ),
            Transform.rotate(angle: -.38, child: Transform.translate(offset: Offset(-d, 0), child: SizedBox(width: w * 2.2, height: 120, child: _bandBox(t.band)))),
            Transform.rotate(angle: -.22, child: Transform.translate(offset: Offset(d * .8, -d * .3), child: SizedBox(width: w * .86, child: text(44)))),
          ]),
        );
      case CutStyle.shutter:
        // 上下からシャッターが閉じる
        final cover = ((k / .12).clamp(0.0, 1.0) - out).clamp(0.0, 1.0);
        final ce = 1 - pow(1 - cover, 2).toDouble();
        Widget panel(bool top) => Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: top ? Alignment.topCenter : Alignment.bottomCenter,
                  end: top ? Alignment.bottomCenter : Alignment.topCenter,
                  colors: [const Color(0xFF05030A), _shade(t.band, -.55), t.band],
                  stops: const [0, .8, 1],
                ),
                border: Border(top: top ? BorderSide.none : const BorderSide(color: C.gold, width: 5), bottom: top ? const BorderSide(color: C.gold, width: 5) : BorderSide.none),
              ),
              child: CustomPaint(painter: _SpeedLines(fx.now * .5), child: const SizedBox.expand()),
            );
        final ts = cover < .95 ? 0.0 : (k < .22 ? 1.5 - .5 * ((k - .12) / .1).clamp(0.0, 1.0) : 1.0);
        return Positioned.fill(
          child: Stack(children: [
            Positioned(left: 0, right: 0, top: 0, height: h / 2 * ce, child: panel(true)),
            Positioned(left: 0, right: 0, bottom: 0, height: h / 2 * ce, child: panel(false)),
            if (ts > 0) Center(child: Transform.scale(scale: ts, child: SizedBox(width: w, child: text(46)))),
          ]),
        );
      case CutStyle.glass:
        // 画面が割れて文字が飛び出す
        final s = k < .1 ? 1.8 - .8 * (k / .1) : 1 + .04 * k + out * .6;
        return Positioned.fill(
          child: Opacity(
            opacity: (1 - out).clamp(0.0, 1.0),
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(child: CustomPaint(painter: _Cracks(t.start, t.band, (k / .08).clamp(0.0, 1.0)))),
              Transform(alignment: Alignment.center, transform: Matrix4.skewY(-.07), child: SizedBox(width: w, height: 110, child: _bandBox(t.band))),
              Transform.scale(scale: s, child: SizedBox(width: w, child: text(46))),
            ]),
          ),
        );
      case CutStyle.zoom:
        // 奥から文字が迫ってくる＋集中線
        double s;
        if (k < .14) {
          s = .05 + 1.2 * (k / .14);
        } else if (k < .22) {
          s = 1.25 - .25 * ((k - .14) / .08);
        } else {
          s = 1 + .05 * (k - .22) + out * 1.4;
        }
        return Positioned.fill(
          child: Opacity(
            opacity: (1 - out).clamp(0.0, 1.0),
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(child: CustomPaint(painter: _ZoomLines(fx.now, t.band))),
              Transform.rotate(angle: k < .14 ? (1 - k / .14) * -.5 : 0, child: Transform.scale(scale: s, child: SizedBox(width: w, child: text(48)))),
            ]),
          ),
        );
      case CutStyle.drop:
        // 上から落ちてきてバウンド
        final fall = Curves.bounceOut.transform((k / .24).clamp(0.0, 1.0));
        final dy = -(1 - fall) * h * .55 + out * h * .7;
        final bs = ((k - .18) / .08).clamp(0.0, 1.0) * (1 - out);
        return Positioned(
          left: 0,
          right: 0,
          top: h / 2 - 70,
          height: 140,
          child: Stack(alignment: Alignment.center, children: [
            Transform(alignment: Alignment.center, transform: Matrix4.skewY(.06)..scaleByDouble(1, bs, 1, 1), child: SizedBox(width: w, height: 104, child: _bandBox(t.band))),
            Transform.translate(offset: Offset(0, dy), child: SizedBox(width: w, child: text(46))),
          ]),
        );
      case CutStyle.band:
        return const SizedBox();
    }
  }
}

/// ガラスのひび
class _Cracks extends CustomPainter {
  final double seed, grow;
  final Color c;
  _Cracks(this.seed, this.c, this.grow);
  @override
  void paint(Canvas canvas, Size s) {
    final rnd = Random((seed * 1000).round());
    final ctr = Offset(s.width / 2, s.height / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: .85);
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
      ..color = c.withValues(alpha: .7);
    for (var i = 0; i < 16; i++) {
      final a = i / 16 * pi * 2 + rnd.nextDouble() * .3;
      final path = Path()..moveTo(ctr.dx, ctr.dy);
      var r = 0.0;
      final maxR = (s.longestSide * (.4 + rnd.nextDouble() * .5)) * grow;
      while (r < maxR) {
        r += 20 + rnd.nextDouble() * 40;
        final aa = a + (rnd.nextDouble() - .5) * .25;
        path.lineTo(ctr.dx + cos(aa) * r, ctr.dy + sin(aa) * r);
      }
      canvas.drawPath(path, glow);
      canvas.drawPath(path, p);
    }
    for (var ring = 1; ring <= 3; ring++) {
      final rr = ring * 70.0 * grow;
      final path = Path();
      for (var i = 0; i <= 16; i++) {
        final a = i / 16 * pi * 2;
        final q = ctr + Offset(cos(a), sin(a)) * (rr + (rnd.nextDouble() - .5) * 18);
        i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
      }
      canvas.drawPath(path, p..color = Colors.white.withValues(alpha: .5));
    }
  }

  @override
  bool shouldRepaint(covariant _Cracks o) => o.grow != grow;
}

/// 集中線
class _ZoomLines extends CustomPainter {
  final double t;
  final Color c;
  _ZoomLines(this.t, this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final ctr = Offset(s.width / 2, s.height / 2);
    canvas.drawRect(Offset.zero & s, Paint()..shader = RadialGradient(colors: [c.withValues(alpha: .55), Colors.black.withValues(alpha: .75)]).createShader(Offset.zero & s));
    final rnd = Random(11);
    final p = Paint()..strokeCap = StrokeCap.round;
    final R = s.longestSide;
    for (var i = 0; i < 90; i++) {
      final a = rnd.nextDouble() * pi * 2;
      final ph = (rnd.nextDouble() + t * (1.5 + rnd.nextDouble() * 2)) % 1;
      final r0 = R * (.18 + .5 * (1 - ph)), r1 = r0 + R * (.15 + rnd.nextDouble() * .3);
      p
        ..strokeWidth = 1 + rnd.nextDouble() * 3
        ..color = Colors.white.withValues(alpha: .25 + rnd.nextDouble() * .5);
      canvas.drawLine(ctr + Offset(cos(a), sin(a)) * r0, ctr + Offset(cos(a), sin(a)) * r1, p);
    }
  }

  @override
  bool shouldRepaint(covariant _ZoomLines o) => true;
}

Color _shade(Color c, double k) => k >= 0 ? Color.lerp(c, Colors.white, k)! : Color.lerp(c, Colors.black, -k)!;

Pal _palForBand(Color b) {
  final h = HSVColor.fromColor(b).hue;
  if (h >= 255 && h < 320) return Pal.rainbow; // 紫帯 → 虹文字
  if (h >= 30 && h < 70) return Pal.red; // 金帯 → 赤文字
  if (h >= 180 && h < 255) return Pal.silver; // 青帯 → 銀文字
  return Pal.gold; // 赤・緑帯 → 金文字
}

/// カットイン帯の集中線
class _SpeedLines extends CustomPainter {
  final double t;
  _SpeedLines(this.t);
  @override
  void paint(Canvas c, Size s) {
    final rnd = Random(3);
    final p = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 26; i++) {
      final y = rnd.nextDouble() * s.height;
      final len = 60 + rnd.nextDouble() * 160;
      final sp = 900 + rnd.nextDouble() * 900;
      final x = s.width - ((t * sp + rnd.nextDouble() * 2000) % (s.width + len * 2)) + len;
      p
        ..strokeWidth = 1 + rnd.nextDouble() * 2.5
        ..color = Colors.white.withValues(alpha: .15 + rnd.nextDouble() * .35);
      c.drawLine(Offset(x, y), Offset(x + len, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _SpeedLines o) => true;
}

class _PartPainter extends CustomPainter {
  final List<_P> parts;
  _PartPainter(this.parts);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final glow = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    for (final p in parts) {
      final a = (p.life / (p.max * .4)).clamp(0.0, 1.0);
      paint.color = p.c.withValues(alpha: a);
      if (p.shape == 1) {
        glow.color = p.c.withValues(alpha: a * .8);
        canvas.drawCircle(Offset(p.x, p.y), p.size * 1.8, glow);
        canvas.drawCircle(Offset(p.x, p.y), p.size, paint);
      } else {
        canvas.save();
        canvas.translate(p.x, p.y);
        canvas.rotate(p.rot);
        if (p.shape == 3) {
          // ガラス片
          final path = Path()
            ..moveTo(0, -p.size)
            ..lineTo(p.size * .7, p.size * .4)
            ..lineTo(-p.size * .5, p.size * .6)
            ..close();
          canvas.drawPath(path, paint..color = p.c.withValues(alpha: a * .75));
          canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = Colors.white.withValues(alpha: a));
        } else if (p.shape == 2) {
          final path = Path();
          for (var i = 0; i < 10; i++) {
            final r = i.isOdd ? p.size * .7 : p.size * 1.6;
            final an = i * pi / 5 - pi / 2;
            i == 0 ? path.moveTo(cos(an) * r, sin(an) * r) : path.lineTo(cos(an) * r, sin(an) * r);
          }
          path.close();
          canvas.drawPath(path, paint);
        } else {
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * .5 * (.4 + sin(p.rot * 2).abs())), paint);
        }
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

/// 縁取り文字（縁を下に敷くので文字が潰れない）。rainbow=true で虹色グラデ。
class OutlineText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final double stroke;
  final bool rainbow;
  final Color? glow;
  final double shift;
  final TextAlign align;
  final Color strokeColor;
  const OutlineText(this.text, {super.key, required this.style, this.stroke = 4, this.rainbow = false, this.glow, this.shift = 0, this.align = TextAlign.center, this.strokeColor = Colors.black});

  @override
  Widget build(BuildContext context) {
    final strokeStyle = TextStyle(
      fontFamily: style.fontFamily,
      fontFamilyFallback: style.fontFamilyFallback,
      fontSize: style.fontSize,
      fontWeight: style.fontWeight,
      height: style.height,
      letterSpacing: style.letterSpacing,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeJoin = StrokeJoin.round
        ..color = strokeColor,
      shadows: glow == null ? null : [Shadow(color: glow!.withValues(alpha: .8), blurRadius: 18)],
    );
    Widget fill = Text(text, textAlign: align, style: style);
    if (rainbow) {
      fill = ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
          colors: C.rainbow,
          begin: Alignment(-1 - (shift * 1.5 % 2), 0),
          end: Alignment(3 - (shift * 1.5 % 2), 0),
          tileMode: TileMode.repeated,
        ).createShader(r),
        child: Text(text, textAlign: align, style: style.copyWith(color: Colors.white)),
      );
    }
    return Stack(children: [Text(text, textAlign: align, style: strokeStyle), fill]);
  }
}

/// 常に流れる虹色の見出し
class RainbowTitle extends StatefulWidget {
  final String text;
  final double size;
  const RainbowTitle(this.text, {super.key, this.size = 44});
  @override
  State<RainbowTitle> createState() => _RainbowTitleState();
}

class _RainbowTitleState extends State<RainbowTitle> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => OutlineText(widget.text, style: T.dopa(widget.size), stroke: 6, rainbow: true, shift: _c.value * 2 / 1.5, glow: Colors.white),
      );
}
