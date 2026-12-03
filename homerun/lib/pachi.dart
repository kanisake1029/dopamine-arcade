import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// パチンコ演出風の文字（立体・メタリック・ギラギラ）。
/// 層: 押し出し影 → 黒フチ → 金属フチ → 暗い細線 → 金属グラデ本体 → 流れる光沢 → キラキラ
enum Pal { gold, red, rainbow, silver, blue, green, purple, fire }

class _PalDef {
  final List<Color> fill, rim;
  final List<double>? fillStops;
  final Color deep, glow;
  final bool horizontal;
  const _PalDef(this.fill, this.rim, this.deep, this.glow, {this.fillStops, this.horizontal = false});
}

// 縦グラデの .48〜.52 で色を急に落として「鏡面の地平線」を作るのがパチ文字っぽさの肝
const _metal = [0.0, .25, .47, .53, .78, 1.0];
const _goldRim = [Color(0xFFFFFFFF), Color(0xFFFFF4B0), Color(0xFFFFC400), Color(0xFF8A5200), Color(0xFFFFD84A), Color(0xFFFFFFE0)];
const _silverRim = [Color(0xFFFFFFFF), Color(0xFFF2F5FA), Color(0xFFB8C0CC), Color(0xFF4A5262), Color(0xFFD0D6E0), Color(0xFFFFFFFF)];

const _pals = {
  Pal.gold: _PalDef(
    [Color(0xFFFFFFF0), Color(0xFFFFF09A), Color(0xFFFFC800), Color(0xFF9A5800), Color(0xFFFFB000), Color(0xFFFFF0A0)],
    _silverRim, Color(0xFF3A1A00), Color(0xFFFFC400), fillStops: _metal),
  Pal.red: _PalDef(
    [Color(0xFFFFE0E0), Color(0xFFFF5A5A), Color(0xFFFF0A1E), Color(0xFF7A0010), Color(0xFFE0001A), Color(0xFFFF8A8A)],
    _goldRim, Color(0xFF2A0006), Color(0xFFFF2040), fillStops: _metal),
  Pal.fire: _PalDef(
    [Color(0xFFFFFFC0), Color(0xFFFFE000), Color(0xFFFF8A00), Color(0xFFD01000), Color(0xFFFF4000), Color(0xFFFFB000)],
    _goldRim, Color(0xFF2A0800), Color(0xFFFF6A00), fillStops: _metal),
  Pal.silver: _PalDef(
    [Color(0xFFFFFFFF), Color(0xFFEFF3F8), Color(0xFFC0C8D4), Color(0xFF59627A), Color(0xFFAAB4C4), Color(0xFFFFFFFF)],
    _goldRim, Color(0xFF0A0E24), Color(0xFFBFD8FF), fillStops: _metal),
  Pal.blue: _PalDef(
    [Color(0xFFEAF8FF), Color(0xFF7ED2FF), Color(0xFF1E88FF), Color(0xFF002A80), Color(0xFF1A6CFF), Color(0xFF9FE0FF)],
    _silverRim, Color(0xFF000A30), Color(0xFF3AA0FF), fillStops: _metal),
  Pal.green: _PalDef(
    [Color(0xFFEFFFF2), Color(0xFF8BFFAE), Color(0xFF14D85A), Color(0xFF00602A), Color(0xFF10C050), Color(0xFFAFFFC8)],
    _silverRim, Color(0xFF00200C), Color(0xFF30FF80), fillStops: _metal),
  Pal.purple: _PalDef(
    [Color(0xFFF8EAFF), Color(0xFFD8A0FF), Color(0xFFA040FF), Color(0xFF3A0080), Color(0xFF8A2CFF), Color(0xFFE0B8FF)],
    _goldRim, Color(0xFF14002A), Color(0xFFB060FF), fillStops: _metal),
  Pal.rainbow: _PalDef(
    [Color(0xFFFF004C), Color(0xFFFF8A00), Color(0xFFFFE600), Color(0xFF2BFF00), Color(0xFF00E5FF), Color(0xFF3D5CFF), Color(0xFFC300FF), Color(0xFFFF004C)],
    _goldRim, Color(0xFF1A0030), Color(0xFFFFFFFF), horizontal: true),
};

/// 色から近いパレットを選ぶ（既存の color 指定を活かす用）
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

TextStyle pachiFont(double size, {bool brush = false, double height = 1.15}) =>
    brush ? GoogleFonts.pottaOne(fontSize: size, height: height) : GoogleFonts.delaGothicOne(fontSize: size, height: height);

class PachiText extends StatelessWidget {
  final String text;
  final double size;
  final Pal pal;
  final bool brush;
  final double t; // アニメ用の時間（秒でも0〜1ループでもOK）
  final double depth; // 立体の厚み（文字サイズ比）
  final bool sparkle, shine;
  final double height;
  final TextAlign align;
  const PachiText(this.text,
      {super.key,
      required this.size,
      this.pal = Pal.gold,
      this.brush = false,
      this.t = 0,
      this.depth = .1,
      this.sparkle = false,
      this.shine = true,
      this.height = 1.15,
      this.align = TextAlign.center});

  @override
  Widget build(BuildContext context) {
    final p = _pals[pal]!;
    final base = pachiFont(size, brush: brush, height: height);
    Text stroke(double w, Color c) => Text(text,
        textAlign: align,
        style: base.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = w
              ..strokeJoin = StrokeJoin.round
              ..color = c));
    Widget grad(Widget child, List<Color> cols, {List<double>? stops, bool horiz = false, double shift = 0}) => ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => LinearGradient(
            begin: horiz ? Alignment(-1 - shift, -.2) : Alignment.topCenter,
            end: horiz ? Alignment(1 - shift, .2) : Alignment.bottomCenter,
            colors: cols,
            stops: stops,
            tileMode: TileMode.mirror,
          ).createShader(r),
          child: child,
        );
    final rimW = size * .16, outW = size * .26;
    final n = max(2, (size * depth / 1.6).round());
    final step = size * depth / n;
    final white = Text(text, textAlign: align, style: base.copyWith(color: Colors.white));
    final sh = (t * .6) % 1.0;

    return Padding(
      padding: EdgeInsets.all(size * .14),
      child: Stack(clipBehavior: Clip.none, children: [
        // 後光
        Text(text,
            textAlign: align,
            style: base.copyWith(color: Colors.transparent, shadows: [Shadow(color: p.glow.withValues(alpha: .75), blurRadius: size * .45)])),
        // 押し出し（立体）
        for (var i = n; i >= 1; i--)
          Transform.translate(
            offset: Offset(step * i * .55, step * i),
            child: stroke(outW, Color.lerp(p.deep, Colors.black, i / n * .6)!),
          ),
        // 黒フチ
        stroke(outW, Colors.black),
        // 金属フチ
        grad(stroke(rimW, Colors.white), p.rim, stops: _metal),
        // 暗い細線
        stroke(size * .045, p.deep),
        // 本体
        grad(white, p.fill, stops: p.fillStops, horiz: p.horizontal, shift: p.horizontal ? t * 1.2 : 0),
        // 上半分のツヤ
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white.withValues(alpha: .55), Colors.white.withValues(alpha: .08), Colors.transparent],
            stops: const [0, .42, .48],
          ).createShader(r),
          child: white,
        ),
        // 流れる光沢
        if (shine)
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (r) {
              final x = -1.6 + sh * 4.2;
              return LinearGradient(
                begin: Alignment(x - .35, -1),
                end: Alignment(x + .35, 1),
                colors: [Colors.transparent, Colors.white.withValues(alpha: .95), Colors.transparent],
              ).createShader(r);
            },
            child: white,
          ),
        if (sparkle) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Sparkle(t, text.hashCode, size)))),
      ]),
    );
  }
}

/// ギラギラの十字フレア
class _Sparkle extends CustomPainter {
  final double t;
  final int seed;
  final double size;
  _Sparkle(this.t, this.seed, this.size);
  @override
  void paint(Canvas c, Size s) {
    final rnd = Random(seed);
    final n = (s.width / size * 2.2).clamp(3, 14).round();
    for (var i = 0; i < n; i++) {
      final x = rnd.nextDouble() * s.width, y = s.height * (.15 + rnd.nextDouble() * .7);
      final ph = rnd.nextDouble(), sp = .8 + rnd.nextDouble() * 1.2;
      final k = sin(((t * sp + ph) % 1.0) * pi);
      if (k < .15) continue;
      final r = size * (.18 + rnd.nextDouble() * .2) * k;
      final glow = Paint()
        ..color = Colors.white.withValues(alpha: .55 * k)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .35);
      c.drawCircle(Offset(x, y), r * .45, glow);
      final p = Paint()..color = Colors.white.withValues(alpha: k);
      final path = Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x, y, x + r, y)
        ..quadraticBezierTo(x, y, x, y + r)
        ..quadraticBezierTo(x, y, x - r, y)
        ..quadraticBezierTo(x, y, x, y - r)
        ..close();
      c.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _Sparkle o) => true;
}

/// 自前でループアニメする版（タイトル・結果画面など静的な画面用）
class PachiTextAnim extends StatefulWidget {
  final String text;
  final double size;
  final Pal pal;
  final bool brush, sparkle;
  final double depth;
  const PachiTextAnim(this.text, {super.key, required this.size, this.pal = Pal.gold, this.brush = false, this.sparkle = true, this.depth = .12});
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
        builder: (_, _) => PachiText(widget.text,
            size: widget.size, pal: widget.pal, brush: widget.brush, sparkle: widget.sparkle, depth: widget.depth, t: _c.value * 10),
      );
}
