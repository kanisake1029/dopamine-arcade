import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// パチンコ演出風の文字。
/// 下から: 光彩 → 金の押し出し(立体) → 黒フチ → 金の面取りフチ → 色ライン → 暗線
///        → 本体グラデ（ダイヤ柄・内側の光・ツヤ・流れる光沢） → キラキラ
enum Pal { gold, red, rainbow, silver, blue, green, purple, fire }

class _PalDef {
  final List<Color> fill;
  final List<double>? stops;
  final bool diag; // 斜めグラデ
  final List<Color> rim; // 面取りフチ（金属）
  final Color ring, deep, glow;
  final Color exA, exB; // 押し出しの色（奥・手前）
  const _PalDef(this.fill, this.rim, this.ring, this.deep, this.glow, {this.stops, this.diag = false, this.exA = const Color(0xFF6A3A00), this.exB = const Color(0xFFC88A10)});
}

const _goldRim = [Color(0xFFFFF7C8), Color(0xFFFFD34A), Color(0xFFB87800), Color(0xFFFFE680), Color(0xFF9A6000), Color(0xFFFFD040), Color(0xFFFFF4B8)];
const _silverRim = [Color(0xFFFFFFFF), Color(0xFFD8DEE8), Color(0xFF7A8496), Color(0xFFF4F6FA), Color(0xFF5A6478), Color(0xFFCDD4E0), Color(0xFFFFFFFF)];
const _metal = [0.0, .28, .48, .52, .78, 1.0];

const _pals = {
  Pal.rainbow: _PalDef(
      [Color(0xFFFF4FD8), Color(0xFFB05CFF), Color(0xFF5A6CFF), Color(0xFF38D8FF), Color(0xFF4CFF9A), Color(0xFFFFF35A)],
      _goldRim, Color(0xFFE0102A), Color(0xFF2A0010), Color(0xFFFFC820),
      diag: true),
  Pal.gold: _PalDef(
      [Color(0xFFFFF4A0), Color(0xFFFFE040), Color(0xFFFFB800), Color(0xFFB06000), Color(0xFFFFA800), Color(0xFFFFE070)],
      _silverRim, Color(0xFFE0102A), Color(0xFF3A1A00), Color(0xFFFF9A00),
      stops: _metal),
  Pal.red: _PalDef(
      [Color(0xFFFF7A8A), Color(0xFFFF2040), Color(0xFFE0001E), Color(0xFF8A0010), Color(0xFFE8102E), Color(0xFFFF6070)],
      _goldRim, Color(0xFFFFE040), Color(0xFF2A0006), Color(0xFFFF3030),
      stops: _metal),
  Pal.fire: _PalDef(
      [Color(0xFFFFFFB0), Color(0xFFFFE000), Color(0xFFFF9A00), Color(0xFFFF4A00), Color(0xFFE01000)],
      _goldRim, Color(0xFFB0001A), Color(0xFF2A0800), Color(0xFFFF8A00)),
  Pal.silver: _PalDef(
      [Color(0xFFFFFFFF), Color(0xFFE8EEF6), Color(0xFFB4BED0), Color(0xFF5A6480), Color(0xFFB8C4D8), Color(0xFFFFFFFF)],
      _goldRim, Color(0xFF1E50FF), Color(0xFF0A0E24), Color(0xFF9FD0FF),
      stops: _metal),
  Pal.blue: _PalDef(
      [Color(0xFF9FF0FF), Color(0xFF38C8FF), Color(0xFF2A7BFF), Color(0xFF3A48E0), Color(0xFF7A5CFF)],
      _silverRim, Color(0xFFFFFFFF), Color(0xFF000A40), Color(0xFF3AA0FF),
      diag: true, exA: Color(0xFF2A3448), exB: Color(0xFF8A96AC)),
  Pal.green: _PalDef(
      [Color(0xFFE8FF9A), Color(0xFF6CFF7A), Color(0xFF10D860), Color(0xFF00A060), Color(0xFF20E0B0)],
      _goldRim, Color(0xFFE0102A), Color(0xFF00200C), Color(0xFF6CFF6A),
      diag: true),
  Pal.purple: _PalDef(
      [Color(0xFFFFA8F0), Color(0xFFE050FF), Color(0xFF9A3CFF), Color(0xFF5A2CE0), Color(0xFF8A7CFF)],
      _goldRim, Color(0xFFE0102A), Color(0xFF14002A), Color(0xFFD070FF),
      diag: true),
};

/// 色から近いパレットを選ぶ
Pal palFor(Color c) {
  final h = HSVColor.fromColor(c);
  if (h.saturation < .25) return Pal.silver;
  final d = h.hue;
  if (d < 18 || d >= 330) return Pal.red;
  if (d < 40) return Pal.fire;
  if (d < 70) return Pal.gold;
  if (d < 170) return Pal.green;
  if (d < 255) return Pal.blue;
  return Pal.purple;
}

TextStyle pachiFont(double size, {bool brush = true, double height = 1.15}) =>
    brush ? GoogleFonts.pottaOne(fontSize: size, height: height) : GoogleFonts.delaGothicOne(fontSize: size, height: height);

// ---------------------------------------------------------------- 組み立て（キャッシュ）
class _Built {
  late final Size box; // 文字本体の大きさ
  late final double pad, outW, depth;
  late final TextPainter glow, exBack, exA, exB, black, rim, rimHi, ring, deep, fill, inner;
  late final Path dLight, dDark;
}

final _cache = <String, _Built>{};

_Built _build(String text, double size, bool brush, Pal pal, double height, double depthK) {
  final key = '$text|$size|$brush|${pal.index}|$height|$depthK';
  final hit = _cache[key];
  if (hit != null) return hit;
  if (_cache.length > 300) _cache.clear();
  final p = _pals[pal]!;
  final base = pachiFont(size, brush: brush, height: height);
  final b = _Built();

  TextPainter tp(TextStyle st) {
    final t = TextPainter(text: TextSpan(text: text, style: st), textAlign: TextAlign.center, textDirection: TextDirection.ltr)..layout();
    final w = t.maxIntrinsicWidth;
    t.layout(minWidth: w, maxWidth: w);
    return t;
  }

  final measure = tp(base.copyWith(color: Colors.white));
  b.box = measure.size;
  final r = Offset.zero & b.box;
  b.outW = size * .30;
  b.depth = size * depthK;
  b.pad = b.outW * .55 + size * .1;

  Paint stroke(double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeJoin = StrokeJoin.round;
  TextPainter withFg(Paint fg) => tp(base.copyWith(foreground: fg));

  b.glow = withFg(stroke(b.outW * 1.25)
    ..color = p.glow.withValues(alpha: .9)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * .14));
  b.exBack = withFg(stroke(b.outW + size * .06)..color = Colors.black);
  b.exA = withFg(stroke(b.outW)..color = p.exA);
  b.exB = withFg(stroke(b.outW)..color = p.exB);
  b.black = withFg(stroke(b.outW + size * .06)..color = Colors.black);
  // 面取りフチ：斜めの金属グラデ（外側）＋明るめ（内側）
  b.rim = withFg(stroke(b.outW)
    ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: p.rim, tileMode: TileMode.mirror)
        .createShader(Rect.fromLTWH(r.left, r.top, r.width * .55 + size * .4, r.height * .55 + size * .4)));
  b.rimHi = withFg(stroke(b.outW * .5)
    ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, p.rim[1], p.rim[3], p.rim[2]])
        .createShader(r));
  b.ring = withFg(stroke(size * .11)
    ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(p.ring, Colors.white, .45)!, p.ring, Color.lerp(p.ring, Colors.black, .35)!])
        .createShader(r));
  b.deep = withFg(stroke(size * .045)..color = p.deep);
  b.fill = withFg(Paint()
    ..shader = LinearGradient(
      begin: p.diag ? Alignment.topLeft : Alignment.topCenter,
      end: p.diag ? Alignment.bottomRight : Alignment.bottomCenter,
      colors: p.fill,
      stops: p.stops,
    ).createShader(r));
  // 内側の光（本体の縁が白く光る）
  b.inner = withFg(stroke(size * .035)
    ..color = Colors.white.withValues(alpha: .4)
    ..blendMode = BlendMode.srcATop
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * .02));

  // ダイヤ柄
  final cell = max(6.0, size * .22);
  b.dLight = Path();
  b.dDark = Path();
  var row = 0;
  for (var y = -cell; y < b.box.height + cell; y += cell / 2, row++) {
    var col = 0;
    for (var x = (row.isOdd ? cell / 2 : 0) - cell; x < b.box.width + cell; x += cell, col++) {
      final path = (row + col).isEven ? b.dLight : b.dDark;
      path
        ..moveTo(x, y - cell / 2)
        ..lineTo(x + cell / 2, y)
        ..lineTo(x, y + cell / 2)
        ..lineTo(x - cell / 2, y)
        ..close();
    }
  }
  _cache[key] = b;
  return b;
}

class PachiText extends StatelessWidget {
  final String text;
  final double size;
  final Pal pal;
  final bool brush;
  final double t; // アニメ時間
  final double depth; // 立体の厚み（文字サイズ比）
  final bool sparkle, shine;
  final bool light; // 軽量版（回転中の数字など）
  final double height;
  const PachiText(this.text,
      {super.key,
      required this.size,
      this.pal = Pal.gold,
      this.brush = true,
      this.t = 0,
      this.depth = .12,
      this.sparkle = false,
      this.shine = true,
      this.light = false,
      this.height = 1.15,
      TextAlign? align});

  @override
  Widget build(BuildContext context) {
    final b = _build(text, size, brush, pal, height, depth);
    final w = b.box.width + b.pad * 2 + b.depth * .6, h = b.box.height + b.pad * 2 + b.depth;
    return CustomPaint(size: Size(w, h), painter: _PachiPainter(b, t, sparkle && !light, shine && !light, light, size, text.hashCode));
  }
}

class _PachiPainter extends CustomPainter {
  final _Built b;
  final double t, size;
  final bool sparkle, shine, light;
  final int seed;
  _PachiPainter(this.b, this.t, this.sparkle, this.shine, this.light, this.size, this.seed);

  @override
  void paint(Canvas c, Size s) {
    c.save();
    c.translate(b.pad, b.pad);
    final o = Offset.zero;
    if (!light) b.glow.paint(c, o);
    // 押し出し（奥→手前）
    final n = light ? 3 : max(3, (b.depth / 1.4).round());
    final dx = b.depth * .6 / n, dy = b.depth / n;
    b.exBack.paint(c, Offset(dx * n, dy * n));
    for (var i = n; i >= 1; i--) {
      (i > n / 2 ? b.exA : b.exB).paint(c, Offset(dx * i, dy * i));
    }
    b.black.paint(c, o);
    b.rim.paint(c, o);
    b.rimHi.paint(c, const Offset(-.6, -.8));
    b.ring.paint(c, o);
    b.deep.paint(c, o);

    // 本体（レイヤー内で柄・光を本体の形に合わせる）
    final r = (Offset.zero & b.box).inflate(size * .1);
    c.saveLayer(r, Paint());
    b.fill.paint(c, o);
    if (!light) {
      c.drawPath(b.dLight, Paint()
        ..color = Colors.white.withValues(alpha: .14)
        ..blendMode = BlendMode.srcATop);
      c.drawPath(b.dDark, Paint()
        ..color = Colors.black.withValues(alpha: .08)
        ..blendMode = BlendMode.srcATop);
      b.inner.paint(c, o);
    }
    // 上半分のツヤ
    c.drawRect(
        r,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white.withValues(alpha: .3), Colors.white.withValues(alpha: .04), Colors.transparent],
            stops: const [0, .45, .5],
          ).createShader(r));
    if (shine) {
      final k = (t * .6) % 1.0;
      final x = r.left - r.width * .6 + k * r.width * 2.2;
      final band = Rect.fromLTWH(x, r.top, r.width * .35, r.height);
      c.drawRect(
          r,
          Paint()
            ..blendMode = BlendMode.srcATop
            ..shader = LinearGradient(
              begin: const Alignment(-1, -.4),
              end: const Alignment(1, .4),
              colors: [Colors.transparent, Colors.white.withValues(alpha: .9), Colors.transparent],
            ).createShader(band));
    }
    c.restore();
    if (sparkle) _sparkles(c);
    c.restore();
  }

  void _sparkles(Canvas c) {
    final rnd = Random(seed);
    final n = (b.box.width / size * 2.2).clamp(2, 14).round();
    for (var i = 0; i < n; i++) {
      final x = rnd.nextDouble() * b.box.width, y = b.box.height * (.1 + rnd.nextDouble() * .8);
      final ph = rnd.nextDouble(), sp = .8 + rnd.nextDouble() * 1.2;
      final k = sin(((t * sp + ph) % 1.0) * pi);
      if (k < .15) continue;
      final r = size * (.1 + rnd.nextDouble() * .12) * k;
      c.drawCircle(
          Offset(x, y),
          r * .45,
          Paint()
            ..color = Colors.white.withValues(alpha: .6 * k)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .35));
      c.drawPath(
          Path()
            ..moveTo(x, y - r)
            ..quadraticBezierTo(x, y, x + r, y)
            ..quadraticBezierTo(x, y, x, y + r)
            ..quadraticBezierTo(x, y, x - r, y)
            ..quadraticBezierTo(x, y, x, y - r)
            ..close(),
          Paint()..color = Colors.white.withValues(alpha: k));
    }
  }

  @override
  bool shouldRepaint(covariant _PachiPainter o) => o.b != b || o.t != t || o.light != light;
}

/// 自前でループアニメする版（タイトル・結果画面など）
class PachiTextAnim extends StatefulWidget {
  final String text;
  final double size;
  final Pal pal;
  final bool brush, sparkle;
  final double depth;
  const PachiTextAnim(this.text, {super.key, required this.size, this.pal = Pal.gold, this.brush = true, this.sparkle = true, this.depth = .14});
  @override
  State<PachiTextAnim> createState() => _PachiTextAnimState();
}

class _PachiTextAnimState extends State<PachiTextAnim> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 10))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => PachiText(widget.text, size: widget.size, pal: widget.pal, brush: widget.brush, sparkle: widget.sparkle, depth: widget.depth, t: _c.value * 10),
      );
}
