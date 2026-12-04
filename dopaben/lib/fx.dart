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
  static bool sound = true, vib = true, timer = true, autoNext = true;
}

/* =================== 音 =================== */
class Sfx {
  static final List<AudioPlayer> _pool = [];
  static int _i = 0;

  static void init() {
    for (var k = 0; k < 10; k++) {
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

  /// 少しずつずらして重ねる（「キュインキュイン」など）
  static void seq(List<String> names, {int gapMs = 120, double vol = 1}) {
    for (var i = 0; i < names.length; i++) {
      Timer(Duration(milliseconds: i * gapMs), () => play(names[i], vol: vol));
    }
  }

  // ---- ループBGM（リーチ・ZONE中など） ----
  static final AudioPlayer _bgm = AudioPlayer();
  static String? _bgmName;
  static Future<void> bgm(String? name, {double vol = .45}) async {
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
/// intensities（強さ 0-255）は振幅制御できる端末だけ反映される。
class Hap {
  static bool? _has;
  static Future<void> _pattern(List<int> p, [List<int>? amp]) async {
    if (!Settings.vib) return;
    try {
      if (_has == null) {
        final r = await Vibration.hasVibrator();
        _has = r == true;
      }
      if (_has!) {
        Vibration.vibrate(pattern: p, intensities: amp ?? const []);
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
  static void heartbeat() => _pattern([0, 40, 120, 60], [0, 180, 0, 120]);

  /// パキーン（保留変化）：短く鋭い2連
  static void pakiin() => _pattern([0, 25, 30, 70], [0, 255, 0, 200]);

  /// ドンッ（スタンプ・激アツ告知）：強い一撃＋余韻
  static void stamp() => _pattern([0, 160, 60, 60, 40, 40], [0, 255, 0, 140, 0, 70]);

  /// キュイーン：だんだん強くなる
  static void kyuin() => _pattern([0, 40, 25, 50, 25, 60, 25, 80, 25, 380], [0, 70, 0, 110, 0, 160, 0, 210, 0, 255]);

  /// プレミア：長いリズム振動
  static void premium() => _pattern([0, 80, 40, 80, 40, 80, 40, 80, 120, 200, 60, 200, 60, 600], [0, 255, 0, 255, 0, 255, 0, 255, 0, 200, 0, 230, 0, 255]);

  /// リーチ中のうなり（弱く長い）
  static void rumble([int ms = 900]) => _pattern([0, ms], [0, 70]);
}

/* =================== 画面演出 =================== */
enum Cut {
  /// 横帯が右から（通常）
  band,

  /// 横帯＋上下に「CHANCE」テロップが流れる（チャンス系）
  double,

  /// 斜めに切り裂く帯（激アツ系）
  slash,
}

/// カットイン帯の柄（期待度）
enum Band { plain, gold, zebra, rainbow }

class _P {
  double x, y, vx, vy, g, life, max, size, rot, vr;
  Color c;
  int shape; // 0 confetti 1 spark 2 star 3 flare
  _P(this.x, this.y, this.vx, this.vy, this.g, this.life, this.c, this.size, this.rot, this.vr, this.shape) : max = life;
}

class _Txt {
  final String text;
  final String? sub;
  final double size;
  final int kind; // 0 pop, 1 float, 2 cutin, 3 stamp
  final Offset? pos;
  final Color band;
  final Band bandFx;
  final Cut cut;
  final double start, dur, jitter;
  final Pal pal;
  final PFont font;
  _Txt(this.text, this.kind, this.start, this.dur,
      {this.sub, this.size = 52, this.pos, this.band = Colors.transparent, this.bandFx = Band.plain, this.cut = Cut.band, this.jitter = 0, this.pal = Pal.silver, this.font = PFont.brush});
}

class FxController extends ChangeNotifier {
  final _parts = <_P>[];
  final _texts = <_Txt>[];
  double now = 0;
  double _flashT = -9, _flashDur = .25, _flashPeak = .8;
  Color _flashC = Colors.white;
  double _shakeUntil = 0, _shakeS = 0, _shakeDur = .45;
  double _punchT = -9, _punchAmt = 0, _punchDur = .3;
  double _pulseT = -9, _pulseDur = .6;
  Color _pulseC = Colors.red;
  double _sweepT = -9, _sweepDur = .7;
  List<Color>? _aura;
  final _rng = Random();

  bool get active =>
      _parts.isNotEmpty ||
      _texts.isNotEmpty ||
      _aura != null ||
      now - _flashT < _flashDur ||
      now < _shakeUntil ||
      now - _punchT < _punchDur ||
      now - _pulseT < _pulseDur ||
      now - _sweepT < _sweepDur;

  static const gold = [Color(0xFFFFD700), Color(0xFFFFEC80), Color(0xFFFFB300), Color(0xFFFFF6C8)];
  static const blue = [Color(0xFF4FC3FF), Color(0xFF9BE7FF), Colors.white];
  static const green = [Color(0xFF4CFF8A), Color(0xFFB8FFD0), Colors.white];
  static const red = [Color(0xFFFF2D55), Color(0xFFFF8A8A), Colors.white];
  static const pink = [Color(0xFFFF6AAE), Color(0xFFFFC2DC), Colors.white, Color(0xFFFFE0EE)];
  static const zebra = [Colors.white, Colors.black, Color(0xFFFFD700)];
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

  void confettiRain(Size screen, {int count = 120, List<Color> colors = rainbow, int shape = 0}) {
    for (var i = 0; i < count; i++) {
      _parts.add(_P(_rng.nextDouble() * screen.width, -20 - _rng.nextDouble() * screen.height * .6, (_rng.nextDouble() - .5) * 80, 120 + _rng.nextDouble() * 160, 60, 4,
          colors[_rng.nextInt(colors.length)], 7 + _rng.nextDouble() * 7, _rng.nextDouble() * 6, (_rng.nextDouble() - .5) * 8, shape));
    }
    notifyListeners();
  }

  /// 画面中にキラッ✦が散る
  void glitter(Size screen, {int count = 24}) {
    for (var i = 0; i < count; i++) {
      _parts.add(_P(_rng.nextDouble() * screen.width, _rng.nextDouble() * screen.height, 0, -20, 0, .5 + _rng.nextDouble() * .7, Colors.white, 10 + _rng.nextDouble() * 18, 0, 0, 3));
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

  static const _strobeRainbow = [Color(0xFFFF004C), Color(0xFFFFE600), Color(0xFF2BFF00), Color(0xFF00E5FF), Color(0xFFC300FF), Colors.white];
  static const _strobeGold = [Color(0xFFFFD700), Colors.white, Color(0xFFFFB300), Color(0xFFFFF6C8)];
  void strobe({int times = 6, int intervalMs = 70, List<Color> colors = _strobeRainbow, double peak = .5}) {
    for (var i = 0; i < times; i++) {
      Timer(Duration(milliseconds: i * intervalMs), () => flash(colors[i % colors.length], dur: intervalMs * 1.6 / 1000, peak: peak));
    }
  }

  void goldStrobe({int times = 6, int intervalMs = 70}) => strobe(times: times, intervalMs: intervalMs, colors: _strobeGold, peak: .45);

  /// 画面揺れ（平行移動＋わずかな回転）
  void shake({double strength = 8, double dur = .45}) {
    _shakeS = strength;
    _shakeDur = dur;
    _shakeUntil = now + dur;
    notifyListeners();
  }

  /// 画面がドンッと拡大して戻る
  void punch({double amount = .07, double dur = .3}) {
    _punchT = now;
    _punchAmt = amount;
    _punchDur = dur;
    notifyListeners();
  }

  /// 画面の縁がドクンと光る（残り時間・リーチ）
  void pulse(Color c, {double dur = .6}) {
    _pulseC = c;
    _pulseT = now;
    _pulseDur = dur;
    notifyListeners();
  }

  /// 虹の光が画面を斜めに走る
  void sweep({double dur = .7}) {
    _sweepT = now;
    _sweepDur = dur;
    notifyListeners();
  }

  /// 画面の縁を回り続ける光（ZONE・確変中）。null で消す。
  void aura(List<Color>? colors) {
    _aura = colors;
    notifyListeners();
  }

  List<Color>? get auraColors => _aura;

  void pop(String text, {String? sub, Pal pal = Pal.silver, PFont font = PFont.brush, double size = 52, double dur = 1.4, double jitter = 0}) {
    _texts.add(_Txt(text, 0, now, dur, sub: sub, pal: pal, font: font, size: size, jitter: jitter));
    notifyListeners();
  }

  /// 浮き上がる文字（偏差値上昇など）。フォントは Noto Sans JP Black 固定。
  void float(String text, Offset at, {Pal pal = Pal.gold, double size = 24}) {
    _texts.add(_Txt(text, 1, now, 1.0, pos: at, pal: pal, size: size, font: PFont.noto));
    notifyListeners();
  }

  void cutin(String text,
      {Color band = const Color(0xFFE60033), Band bandFx = Band.plain, Cut cut = Cut.band, double dur = 1.4, Pal? pal, double jitter = 0}) {
    _texts.add(_Txt(text, 2, now, dur, band: band, bandFx: bandFx, cut: cut, pal: pal ?? _palForBand(band, bandFx), font: PFont.noto, jitter: jitter));
    notifyListeners();
  }

  /// 集中線＋巨大文字がドンッと叩きつけられる一撃告知。
  void stamp(String text, {String? sub, Pal pal = Pal.red, PFont font = PFont.boku, double size = 96, double dur = 1.6, Color lines = Colors.white}) {
    _texts.add(_Txt(text, 3, now, dur, sub: sub, pal: pal, font: font, size: size, band: lines, jitter: .012));
    Timer(Duration(milliseconds: (dur * 1000 * .08).round()), () {
      shake(strength: 16, dur: .5);
      punch(amount: .1, dur: .35);
      flash(Colors.white, dur: .18, peak: .8);
    });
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
    final k = (_shakeUntil - now) / _shakeDur;
    return Offset((_rng.nextDouble() - .5) * 2 * _shakeS * k, (_rng.nextDouble() - .5) * 2 * _shakeS * k);
  }

  double get shakeAngle {
    if (now >= _shakeUntil) return 0;
    final k = (_shakeUntil - now) / _shakeDur;
    return (_rng.nextDouble() - .5) * _shakeS * .004 * k;
  }

  double get punchScale {
    final t = now - _punchT;
    if (t < 0 || t > _punchDur) return 1;
    final k = t / _punchDur;
    return 1 + _punchAmt * (k < .2 ? k / .2 : 1 - Curves.easeOutBack.transform((k - .2) / .8).clamp(0.0, 1.2));
  }

  double get flashOpacity {
    final t = now - _flashT;
    if (t < 0 || t > _flashDur) return 0;
    return _flashPeak * (1 - t / _flashDur);
  }
}

Pal _palForBand(Color b, Band fx) {
  if (fx == Band.rainbow || fx == Band.zebra) return Pal.gold;
  if (fx == Band.gold) return Pal.red;
  if (b.computeLuminance() < .02) return Pal.silver;
  final h = HSVColor.fromColor(b).hue;
  if (h >= 255 && h < 320) return Pal.rainbow; // 紫帯 → 虹文字
  if (h >= 30 && h < 70) return Pal.red; // 金帯 → 赤文字
  if (h >= 180 && h < 255) return Pal.silver; // 青帯 → 銀文字
  return Pal.gold; // 赤・緑帯 → 金文字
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
    final pulseK = ((fx.now - fx._pulseT) / fx._pulseDur);
    final sweepK = ((fx.now - fx._sweepT) / fx._sweepDur);
    return Stack(children: [
      Transform.scale(
        scale: fx.punchScale,
        child: Transform.rotate(angle: fx.shakeAngle, child: Transform.translate(offset: fx.shakeOffset, child: widget.child)),
      ),
      IgnorePointer(
        child: Stack(children: [
          if (pulseK >= 0 && pulseK <= 1) Positioned.fill(child: CustomPaint(painter: _Vignette(fx._pulseC, sin(pulseK * pi)))),
          if (fx._aura != null) Positioned.fill(child: CustomPaint(painter: _Aura(fx._aura!, fx.now))),
          if (fx.flashOpacity > 0) Positioned.fill(child: ColoredBox(color: fx._flashC.withValues(alpha: fx.flashOpacity))),
          if (sweepK >= 0 && sweepK <= 1) Positioned.fill(child: CustomPaint(painter: _Sweep(sweepK))),
          for (final t in fx._texts.where((t) => t.kind == 3)) _buildStamp(t, size),
          Positioned.fill(child: CustomPaint(painter: _PartPainter(fx._parts))),
          for (final t in fx._texts.where((t) => t.kind != 3)) _buildText(t, size),
        ]),
      ),
    ]);
  }

  Widget _buildStamp(_Txt t, Size screen) {
    final k = ((fx.now - t.start) / t.dur).clamp(0.0, 1.0);
    final bgOp = k < .06 ? k / .06 : (k > .85 ? (1 - k) / .15 : 1.0);
    double s;
    if (k < .08) {
      s = 4 - 3.2 * Curves.easeIn.transform(k / .08);
    } else if (k < .16) {
      s = .8 + .25 * sin((k - .08) / .08 * pi) + .2 * ((k - .08) / .08);
    } else {
      s = 1 + .04 * (k - .16);
    }
    final op = k < .04 ? k / .04 : (k > .85 ? (1 - k) / .15 : 1.0);
    return Positioned.fill(
      child: Stack(children: [
        Positioned.fill(
          child: Opacity(
            opacity: bgOp.clamp(0, 1),
            child: CustomPaint(painter: _Radial(fx.now, t.band, dark: true)),
          ),
        ),
        Center(
          child: Opacity(
            opacity: op.clamp(0, 1),
            child: Transform.scale(
              scale: s,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    PachiText(t.text, size: t.size, pal: t.pal, font: t.font, t: fx.now, sparkle: true, depth: .14, jitter: k > .08 ? t.jitter : 0, height: 1.05),
                    if (t.sub != null) PachiText(t.sub!, size: min(t.size * .3, 26), pal: Pal.silver, t: fx.now, depth: .08),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _buildText(_Txt t, Size screen) {
    final k = ((fx.now - t.start) / t.dur).clamp(0.0, 1.0);
    if (t.kind == 1) {
      final op = k < .15 ? k / .15 : 1 - (k - .15) / .85;
      final sc = k < .1 ? .6 + 4 * k : 1.0;
      return Positioned(
        left: t.pos!.dx - 170,
        width: 340,
        top: t.pos!.dy - 24 - k * 110,
        child: Opacity(
          opacity: op.clamp(0, 1),
          child: Center(child: Transform.scale(scale: sc, child: PachiText(t.text, size: t.size, pal: t.pal, font: t.font, t: fx.now, depth: .08))),
        ),
      );
    }
    if (t.kind == 2) return _buildCutin(t, k, screen);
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
    return Positioned(
      left: 0,
      right: 0,
      top: screen.height * .36 + dy,
      child: Opacity(
        opacity: op.clamp(0, 1),
        child: Transform.scale(
          scale: s,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                PachiText(t.text, size: t.size, pal: t.pal, font: t.font, t: fx.now, sparkle: true, depth: .12, jitter: t.jitter, height: 1.1),
                if (t.sub != null) PachiText(t.sub!, size: t.size * .42, pal: Pal.silver, t: fx.now, depth: .08),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCutin(_Txt t, double k, Size screen) {
    final bandScale = k < .1 ? k / .1 : (k > .88 ? (1 - k) / .12 : 1.0);
    final slash = t.cut == Cut.slash;
    double dx = k < .18 ? (1 - Curves.easeOutCubic.transform(k / .18)) * screen.width : (k > .82 ? -(k - .82) / .18 * screen.width : -(k - .18) * 20);
    double ts = 1;
    if (slash) {
      // 斜め帯：文字は中央で巨大→等倍に叩きつけ
      dx = k > .82 ? -(k - .82) / .18 * screen.width * 1.3 : 0;
      ts = k < .12 ? 2.6 - 1.6 * Curves.easeIn.transform(k / .12) : 1;
    }
    final band = _band(t);
    final main = Stack(alignment: Alignment.center, children: [
      Transform(
        alignment: Alignment.center,
        transform: Matrix4.skewY(slash ? 0 : -.07)..scaleByDouble(1, bandScale, 1, 1),
        child: band,
      ),
      Transform.translate(
        offset: Offset(dx, 0),
        child: Transform.scale(
          scale: ts,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: PachiText(t.text, size: 40, pal: t.pal, font: t.font, t: fx.now, sparkle: true, depth: .1, jitter: t.jitter),
            ),
          ),
        ),
      ),
    ]);
    if (slash) {
      // 帯が斜めに切り込む＋白い閃光ライン
      final cut = k < .1 ? k / .1 : 1.0;
      return Positioned(
        left: -screen.width * .3,
        right: -screen.width * .3,
        top: screen.height / 2 - 70,
        height: 140,
        child: Transform.rotate(
          angle: -.28,
          child: Stack(children: [
            ClipRect(child: Align(alignment: Alignment.centerLeft, widthFactor: cut, child: SizedBox(width: screen.width * 1.6, height: 140, child: main))),
            if (k < .18)
              Positioned(
                left: screen.width * 1.6 * cut - 40,
                top: 0,
                bottom: 0,
                width: 80,
                child: Container(
                  decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white, Colors.white.withValues(alpha: 0)])),
                ),
              ),
          ]),
        ),
      );
    }
    if (t.cut == Cut.double) {
      final tickerOp = bandScale.clamp(0.0, 1.0);
      return Positioned(
        left: 0,
        right: 0,
        top: screen.height / 2 - 100,
        height: 200,
        child: Column(children: [
          Opacity(opacity: tickerOp, child: _Ticker('CHANCE', fx.now, reverse: false)),
          const SizedBox(height: 8),
          Expanded(child: main),
          const SizedBox(height: 8),
          Opacity(opacity: tickerOp, child: _Ticker('CHANCE', fx.now, reverse: true)),
        ]),
      );
    }
    return Positioned(left: 0, right: 0, top: screen.height / 2 - 60, height: 120, child: main);
  }

  Widget _band(_Txt t) {
    final c = t.band;
    final Decoration deco = switch (t.bandFx) {
      Band.gold => const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFFE0), Color(0xFFFFE066), Color(0xFFFFB800), Color(0xFF8A5200), Color(0xFFFFC800), Color(0xFFFFF4B0)],
            stops: [0, .2, .45, .52, .8, 1],
          ),
          boxShadow: [BoxShadow(color: Color(0xFFFFC400), blurRadius: 40)],
        ),
      Band.zebra => BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: const Alignment(-.93, -.6),
            colors: const [Colors.white, Colors.white, Colors.black, Colors.black],
            stops: const [0, .5, .5, 1],
            tileMode: TileMode.repeated,
            transform: GradientRotation(fx.now * .05),
          ),
          border: const Border.symmetric(horizontal: BorderSide(color: Color(0xFFFFC400), width: 5)),
          boxShadow: const [BoxShadow(color: Color(0xFFFFE680), blurRadius: 40)],
        ),
      Band.rainbow => BoxDecoration(
          gradient: LinearGradient(
            colors: C.rainbow,
            begin: Alignment(-1 - fx.now % 2, 0),
            end: Alignment(1 - fx.now % 2, 0),
            tileMode: TileMode.repeated,
          ),
          border: const Border.symmetric(horizontal: BorderSide(color: Colors.white, width: 4)),
          boxShadow: const [BoxShadow(color: Colors.white, blurRadius: 40)],
        ),
      Band.plain => BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, _shade(c, .35), c, _shade(c, -.45), c, _shade(c, .2), Colors.white],
            stops: const [0, .06, .3, .5, .7, .94, 1],
          ),
          boxShadow: [BoxShadow(color: c, blurRadius: 40)],
        ),
    };
    return Container(decoration: deco, child: CustomPaint(painter: _SpeedLines(fx.now), child: const SizedBox.expand()));
  }
}

Color _shade(Color c, double k) => k >= 0 ? Color.lerp(c, Colors.white, k)! : Color.lerp(c, Colors.black, -k)!;

/// 「CHANCE CHANCE …」と流れるテロップ帯
class _Ticker extends StatelessWidget {
  final String word;
  final double t;
  final bool reverse;
  const _Ticker(this.word, this.t, {required this.reverse});
  @override
  Widget build(BuildContext context) {
    final off = (t * 160) % 220;
    return Container(
      height: 30,
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF4B0), Color(0xFFFFB800), Color(0xFF8A5200)]),
      ),
      child: ClipRect(
        child: OverflowBox(
          maxWidth: double.infinity,
          alignment: Alignment.centerLeft,
          child: Transform.translate(
            offset: Offset(reverse ? -220 + off : -off, 0),
            child: Row(children: [
              for (var i = 0; i < 12; i++)
                SizedBox(
                  width: 220,
                  child: Center(child: Text('$word!!', style: pachiFont(20, font: PFont.noto, height: 1).copyWith(color: const Color(0xFFB00020), letterSpacing: 2))),
                ),
            ]),
          ),
        ),
      ),
    );
  }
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

/// 画面中央へ向かう集中線（スタンプ演出の背景）
class _Radial extends CustomPainter {
  final double t;
  final Color color;
  final bool dark;
  _Radial(this.t, this.color, {this.dark = false});
  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero);
    final rr = s.longestSide;
    if (dark) {
      c.drawRect(
          Offset.zero & s,
          Paint()
            ..shader = RadialGradient(colors: [Colors.black.withValues(alpha: .35), Colors.black.withValues(alpha: .85)]).createShader(Rect.fromCircle(center: o, radius: rr * .6)));
    }
    final rnd = Random((t * 20).floor());
    final p = Paint()..color = color.withValues(alpha: .55);
    for (var i = 0; i < 70; i++) {
      final a = rnd.nextDouble() * pi * 2;
      final w = .004 + rnd.nextDouble() * .012;
      final inner = rr * (.18 + rnd.nextDouble() * .15);
      final path = Path()
        ..moveTo(o.dx + cos(a) * inner, o.dy + sin(a) * inner)
        ..lineTo(o.dx + cos(a - w) * rr, o.dy + sin(a - w) * rr)
        ..lineTo(o.dx + cos(a + w) * rr, o.dy + sin(a + w) * rr)
        ..close();
      c.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _Radial o) => true;
}

/// 画面の縁を回る光
class _Aura extends CustomPainter {
  final List<Color> colors;
  final double t;
  _Aura(this.colors, this.t);
  @override
  void paint(Canvas c, Size s) {
    final r = RRect.fromRectAndRadius((Offset.zero & s).deflate(3), const Radius.circular(18));
    final shader = SweepGradient(colors: [...colors, colors.first], transform: GradientRotation(t * 2.4)).createShader(Offset.zero & s);
    final breathe = .6 + .4 * sin(t * 5).abs();
    c.drawRRect(
        r,
        Paint()
          ..shader = shader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 22
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14)
          ..color = Colors.white.withValues(alpha: breathe));
    c.drawRRect(
        r,
        Paint()
          ..shader = shader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4);
  }

  @override
  bool shouldRepaint(covariant _Aura o) => true;
}

/// 縁が色づくビネット
class _Vignette extends CustomPainter {
  final Color color;
  final double k;
  _Vignette(this.color, this.k);
  @override
  void paint(Canvas c, Size s) {
    final rect = Offset.zero & s;
    c.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(radius: .85, colors: [Colors.transparent, color.withValues(alpha: .55 * k)], stops: const [.55, 1])
              .createShader(Rect.fromCenter(center: s.center(Offset.zero), width: s.width * 1.2, height: s.height)));
  }

  @override
  bool shouldRepaint(covariant _Vignette o) => true;
}

/// 斜めに走る虹の光
class _Sweep extends CustomPainter {
  final double k;
  _Sweep(this.k);
  @override
  void paint(Canvas c, Size s) {
    final x = -1.8 + k * 3.6;
    final rect = Offset.zero & s;
    c.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(
            begin: Alignment(x - .5, -1),
            end: Alignment(x + .5, 1),
            colors: [
              Colors.transparent,
              ...C.rainbow.take(7).map((c) => c.withValues(alpha: .45)),
              Colors.transparent,
            ],
          ).createShader(rect));
  }

  @override
  bool shouldRepaint(covariant _Sweep o) => true;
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
      if (p.shape == 3) {
        final k = sin((1 - p.life / p.max) * pi);
        drawFlare(canvas, Offset(p.x, p.y), p.size * k, k);
      } else if (p.shape == 1) {
        glow.color = p.c.withValues(alpha: a * .8);
        canvas.drawCircle(Offset(p.x, p.y), p.size * 1.8, glow);
        canvas.drawCircle(Offset(p.x, p.y), p.size, paint);
      } else {
        canvas.save();
        canvas.translate(p.x, p.y);
        canvas.rotate(p.rot);
        if (p.shape == 2) {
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
  const OutlineText(this.text, {super.key, required this.style, this.stroke = 4, this.rainbow = false, this.glow, this.shift = 0, this.align = TextAlign.center});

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
        ..color = Colors.black,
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
