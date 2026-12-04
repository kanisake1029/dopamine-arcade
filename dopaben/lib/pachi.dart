import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// パチンコ演出風の文字（立体・メタリック・ギラギラ）。ホームラン劇場の pachi.dart を拡張したもの。
/// 層: 後光 → 押し出し影 → 黒フチ → 金属フチ → 暗い細線 → 金属グラデ本体 → ツヤ → 流れる光沢 → キラキラ
///
/// 期待度の色の序列（実機の保留・カットインに合わせる）:
///   silver(白) < blue(青) < green(緑) < red(赤) < gold(金) < zebra(ゼブラ) < rainbow(虹)
enum Pal { gold, red, rainbow, silver, blue, green, purple, fire, pink, zebra }

/// 演出フォント。パチ文字メーカーや実機でよく見る系統から選定。
///   brush  … 太い丸筆（Potta One）: 標準。数字・通常の告知・キメ文字
///            （極太ゴシックは太フチで字がつぶれて読みにくいので使わない）
///   boku   … 墨の毛筆（Yuji Boku）: 和風の一撃告知・スタンプ
///   action … 斜めに切れたアクション体（Reggae One）: ZONE・COMBO
///   noto   … Noto Sans JP Black（同梱）: 偏差値上昇などの浮き文字・カットイン
enum PFont { brush, boku, action, noto }

class _PalDef {
  final List<Color> fill, rim;
  final List<double>? fillStops;
  final Color deep, glow;
  final bool horizontal;
  const _PalDef(this.fill, this.rim, this.deep, this.glow, {this.fillStops, this.horizontal = false});
}

// 縦グラデの .47〜.53 で色を急に落として「鏡面の地平線」を作るのがパチ文字っぽさの肝
const _metal = [0.0, .25, .47, .53, .78, 1.0];
const _goldRim = [Color(0xFFFFFFFF), Color(0xFFFFF4B0), Color(0xFFFFC400), Color(0xFF8A5200), Color(0xFFFFD84A), Color(0xFFFFFFE0)];
const _silverRim = [Color(0xFFFFFFFF), Color(0xFFF2F5FA), Color(0xFFB8C0CC), Color(0xFF4A5262), Color(0xFFD0D6E0), Color(0xFFFFFFFF)];

const _pals = {
  Pal.gold: _PalDef(
      [Color(0xFFFFFFF0), Color(0xFFFFF09A), Color(0xFFFFC800), Color(0xFF9A5800), Color(0xFFFFB000), Color(0xFFFFF0A0)], _silverRim, Color(0xFF3A1A00), Color(0xFFFFC400),
      fillStops: _metal),
  Pal.red: _PalDef(
      [Color(0xFFFFE0E0), Color(0xFFFF5A5A), Color(0xFFFF0A1E), Color(0xFF7A0010), Color(0xFFE0001A), Color(0xFFFF8A8A)], _goldRim, Color(0xFF2A0006), Color(0xFFFF2040),
      fillStops: _metal),
  Pal.fire: _PalDef(
      [Color(0xFFFFFFC0), Color(0xFFFFE000), Color(0xFFFF8A00), Color(0xFFD01000), Color(0xFFFF4000), Color(0xFFFFB000)], _goldRim, Color(0xFF2A0800), Color(0xFFFF6A00),
      fillStops: _metal),
  Pal.silver: _PalDef(
      [Color(0xFFFFFFFF), Color(0xFFEFF3F8), Color(0xFFC0C8D4), Color(0xFF59627A), Color(0xFFAAB4C4), Color(0xFFFFFFFF)], _goldRim, Color(0xFF0A0E24), Color(0xFFBFD8FF),
      fillStops: _metal),
  Pal.blue: _PalDef(
      [Color(0xFFEAF8FF), Color(0xFF7ED2FF), Color(0xFF1E88FF), Color(0xFF002A80), Color(0xFF1A6CFF), Color(0xFF9FE0FF)], _silverRim, Color(0xFF000A30), Color(0xFF3AA0FF),
      fillStops: _metal),
  Pal.green: _PalDef(
      [Color(0xFFEFFFF2), Color(0xFF8BFFAE), Color(0xFF14D85A), Color(0xFF00602A), Color(0xFF10C050), Color(0xFFAFFFC8)], _silverRim, Color(0xFF00200C), Color(0xFF30FF80),
      fillStops: _metal),
  Pal.purple: _PalDef(
      [Color(0xFFF8EAFF), Color(0xFFD8A0FF), Color(0xFFA040FF), Color(0xFF3A0080), Color(0xFF8A2CFF), Color(0xFFE0B8FF)], _goldRim, Color(0xFF14002A), Color(0xFFB060FF),
      fillStops: _metal),
  Pal.pink: _PalDef(
      [Color(0xFFFFF0F6), Color(0xFFFFA8CC), Color(0xFFFF4D94), Color(0xFF8A0040), Color(0xFFFF2E84), Color(0xFFFFC2DC)], _goldRim, Color(0xFF2A0014), Color(0xFFFF6AAE),
      fillStops: _metal),
  // ゼブラ：白黒の斜めストライプ（実機で金と虹の間に入る激アツ柄）
  Pal.zebra: _PalDef([Colors.white, Colors.white, Colors.black, Colors.black], _goldRim, Color(0xFF000000), Color(0xFFFFE680),
      fillStops: [0, .5, .5, 1], horizontal: true),
  Pal.rainbow: _PalDef(
      [Color(0xFFFF004C), Color(0xFFFF8A00), Color(0xFFFFE600), Color(0xFF2BFF00), Color(0xFF00E5FF), Color(0xFF3D5CFF), Color(0xFFC300FF), Color(0xFFFF004C)],
      _goldRim, Color(0xFF1A0030), Color(0xFFFFFFFF),
      horizontal: true),
};

/// 期待度レベル(0白〜6虹)→パレット
const levelPals = [Pal.silver, Pal.blue, Pal.green, Pal.red, Pal.gold, Pal.zebra, Pal.rainbow];

/// 色から近いパレットを選ぶ（既存の color 指定を活かす用）
Pal palFor(Color c) {
  final h = HSVColor.fromColor(c);
  if (h.saturation < .25) return Pal.silver;
  final d = h.hue;
  if (d < 18 || d >= 345) return Pal.red;
  if (d < 40) return Pal.fire;
  if (d < 70) return Pal.gold;
  if (d < 170) return Pal.green;
  if (d < 255) return Pal.blue;
  if (d < 300) return Pal.purple;
  return Pal.pink;
}

// decoration: none … 演出レイヤーは Material の外にあるので、指定しないと黄色い二重下線が出る
TextStyle pachiFont(double size, {PFont font = PFont.brush, double height = 1.15}) => switch (font) {
      PFont.brush => GoogleFonts.pottaOne(fontSize: size, height: height, decoration: TextDecoration.none),
      PFont.boku => GoogleFonts.yujiBoku(fontSize: size, height: height, fontWeight: FontWeight.w700, decoration: TextDecoration.none),
      PFont.action => GoogleFonts.reggaeOne(fontSize: size, height: height, decoration: TextDecoration.none),
      PFont.noto => TextStyle(
          fontFamily: 'NotoJPBlack', fontSize: size, height: height, fontWeight: FontWeight.w900, letterSpacing: -size * .04, decoration: TextDecoration.none),
    };

/// 起動時に先読みしておくフォント
List<TextStyle> get pachiFontsToPreload => [for (final f in PFont.values) if (f != PFont.noto) pachiFont(10, font: f)];

class PachiText extends StatelessWidget {
  final String text;
  final double size;
  final Pal pal;
  final PFont font;
  final double t; // アニメ用の時間（秒）
  final double depth; // 立体の厚み（文字サイズ比）
  final double jitter; // 文字のブルブル（文字サイズ比。0で静止）
  final bool sparkle, shine;
  final double height;
  final TextAlign align;
  const PachiText(this.text,
      {super.key,
      required this.size,
      this.pal = Pal.gold,
      this.font = PFont.brush,
      this.t = 0,
      this.depth = .1,
      this.jitter = 0,
      this.sparkle = false,
      this.shine = true,
      this.height = 1.15,
      this.align = TextAlign.center});

  @override
  Widget build(BuildContext context) {
    final p = _pals[pal]!;
    final base = pachiFont(size, font: font, height: height);
    Text stroke(double w, Color c) => Text(text,
        textAlign: align,
        style: base.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = w
              ..strokeJoin = StrokeJoin.round
              ..color = c));
    Widget grad(Widget child, List<Color> cols, {List<double>? stops, bool horiz = false, double shift = 0, bool stripes = false}) => ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => stripes
              // ゼブラは文字サイズ基準の細かい斜めストライプにする
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment(-1 + size * .22 / r.width * 2, -1 + size * .16 / r.height * 2),
                  colors: cols,
                  stops: stops,
                  tileMode: TileMode.repeated,
                  transform: _Slide(shift * size * .5),
                ).createShader(r)
              : LinearGradient(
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
    final zebra = pal == Pal.zebra;

    Widget body = Padding(
      padding: EdgeInsets.all(size * .14),
      child: Stack(clipBehavior: Clip.none, children: [
        // 後光
        Text(text, textAlign: align, style: base.copyWith(color: Colors.transparent, shadows: [Shadow(color: p.glow.withValues(alpha: .75), blurRadius: size * .45)])),
        // 押し出し（立体）
        for (var i = n; i >= 1; i--) Transform.translate(offset: Offset(step * i * .55, step * i), child: stroke(outW, Color.lerp(p.deep, Colors.black, i / n * .6)!)),
        // 黒フチ
        stroke(outW, Colors.black),
        // 金属フチ
        grad(stroke(rimW, Colors.white), p.rim, stops: _metal),
        // 暗い細線
        stroke(size * .045, zebra ? const Color(0xFF8A5200) : p.deep),
        // 本体
        grad(white, p.fill, stops: p.fillStops, horiz: p.horizontal, shift: p.horizontal ? t * 1.2 : 0, stripes: zebra),
        // 上半分のツヤ
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white.withValues(alpha: zebra ? .25 : .55), Colors.white.withValues(alpha: .08), Colors.transparent],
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
    if (jitter > 0) {
      // 実機の「激アツ」文字のように細かく震える
      final k = (t * 60).floor();
      final r = Random(k);
      body = Transform.translate(
        offset: Offset((r.nextDouble() - .5) * 2 * jitter * size, (r.nextDouble() - .5) * 2 * jitter * size),
        child: Transform.rotate(angle: (r.nextDouble() - .5) * jitter * .6, child: body),
      );
    }
    return body;
  }
}

class _Slide extends GradientTransform {
  final double dx;
  const _Slide(this.dx);
  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) => Matrix4.translationValues(dx, 0, 0);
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
      drawFlare(c, Offset(x, y), size * (.18 + rnd.nextDouble() * .2) * k, k);
    }
  }

  @override
  bool shouldRepaint(covariant _Sparkle o) => true;
}

/// 十字のキラッ（他の演出からも使う）
void drawFlare(Canvas c, Offset o, double r, double alpha, {Color color = Colors.white}) {
  final glow = Paint()
    ..color = color.withValues(alpha: .55 * alpha)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .35);
  c.drawCircle(o, r * .45, glow);
  final p = Paint()..color = color.withValues(alpha: alpha);
  final x = o.dx, y = o.dy;
  final path = Path()
    ..moveTo(x, y - r)
    ..quadraticBezierTo(x, y, x + r, y)
    ..quadraticBezierTo(x, y, x, y + r)
    ..quadraticBezierTo(x, y, x - r, y)
    ..quadraticBezierTo(x, y, x, y - r)
    ..close();
  c.drawPath(path, p);
}

/// 自前でループアニメする版（タイトル・結果画面など静的な画面用）
class PachiTextAnim extends StatefulWidget {
  final String text;
  final double size;
  final Pal pal;
  final PFont font;
  final bool sparkle;
  final double depth, jitter;
  const PachiTextAnim(this.text, {super.key, required this.size, this.pal = Pal.gold, this.font = PFont.brush, this.sparkle = true, this.depth = .12, this.jitter = 0});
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
            size: widget.size, pal: widget.pal, font: widget.font, sparkle: widget.sparkle, depth: widget.depth, jitter: widget.jitter, t: _c.value * 10),
      );
}

/// 保留玉。level: -1空 0白 1青 2緑 3赤 4金 5ゼブラ 6虹。
/// changing>0 の間は保留変化中（膨らんで震える）。
class HoldOrb extends StatelessWidget {
  final int level;
  final double t, size, changing;
  const HoldOrb({super.key, required this.level, required this.t, this.size = 20, this.changing = 0});

  @override
  Widget build(BuildContext context) {
    final s = size * (1 + changing * .5 + (level >= 5 ? .12 * sin(t * 9).abs() : 0));
    final r = Random((t * 60).floor());
    final off = changing > 0 ? Offset((r.nextDouble() - .5) * 4 * changing, (r.nextDouble() - .5) * 4 * changing) : Offset.zero;
    return SizedBox(
      width: size * 1.7,
      height: size * 1.7,
      child: Center(
        child: Transform.translate(
          offset: off,
          child: CustomPaint(size: Size(s, s), painter: _OrbPainter(level, t)),
        ),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  final int level;
  final double t;
  _OrbPainter(this.level, this.t);
  static const _cols = [Color(0xFFF4F6FF), Color(0xFF2E8BFF), Color(0xFF18D860), Color(0xFFFF1A3A), Color(0xFFFFC400)];

  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero), r = s.width / 2;
    if (level < 0) {
      c.drawCircle(o, r * .8, Paint()..color = const Color(0xFF232A4D));
      return;
    }
    final rect = Rect.fromCircle(center: o, radius: r);
    final glowC = level >= 6 ? Colors.white : (level == 5 ? const Color(0xFFFFE680) : _cols[level]);
    if (level >= 1) {
      c.drawCircle(o, r * 1.15, Paint()
        ..color = glowC.withValues(alpha: .55 + .3 * sin(t * 8).abs())
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .6));
    }
    final body = Paint();
    if (level >= 6) {
      body.shader = SweepGradient(colors: const [
        Color(0xFFFF004C), Color(0xFFFF8A00), Color(0xFFFFE600), Color(0xFF2BFF00), Color(0xFF00E5FF), Color(0xFF3D5CFF), Color(0xFFC300FF), Color(0xFFFF004C),
      ], transform: GradientRotation(t * 4)).createShader(rect);
    } else if (level == 5) {
      body.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: const Alignment(-.55, -.7),
        colors: const [Colors.white, Colors.white, Colors.black, Colors.black],
        stops: const [0, .5, .5, 1],
        tileMode: TileMode.repeated,
        transform: GradientRotation(.2 + sin(t * 2) * .1),
      ).createShader(rect);
    } else {
      final b = _cols[level];
      body.shader = RadialGradient(center: const Alignment(-.35, -.4), colors: [Color.lerp(b, Colors.white, .6)!, b, Color.lerp(b, Colors.black, .45)!], stops: const [0, .55, 1])
          .createShader(rect);
    }
    // 星型（金以上）
    if (level >= 4) {
      final path = Path();
      for (var i = 0; i < 10; i++) {
        final rr = i.isOdd ? r * .55 : r * 1.05;
        final a = i * pi / 5 - pi / 2 + (level >= 6 ? t * 1.5 : 0);
        final p = o + Offset(cos(a) * rr, sin(a) * rr);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      path.close();
      c.drawPath(path, Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .28
        ..strokeJoin = StrokeJoin.round);
      c.drawPath(path, body);
      c.drawPath(path, Paint()
        ..color = level == 5 ? const Color(0xFFFFC400) : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .1
        ..strokeJoin = StrokeJoin.round);
    } else {
      c.drawCircle(o, r * .9, Paint()..color = Colors.black);
      c.drawCircle(o, r * .8, body);
      c.drawCircle(o.translate(-r * .25, -r * .3), r * .22, Paint()..color = Colors.white.withValues(alpha: .8));
    }
    if (level >= 5) drawFlare(c, o.translate(r * .5, -r * .5), r * (.4 + .3 * sin(t * 6).abs()), 1);
  }

  @override
  bool shouldRepaint(covariant _OrbPainter o) => true;
}
