import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// パチンコ演出風の文字（GPUシェーダー描画）。
/// 文字ごとに「本体・色ライン・金フチ・黒フチ・暗線・光彩」のマスク画像を作ってキャッシュし、
/// シェーダー(shaders/pachi.frag)で 筆の荒れ・面取りの陰影・虹グラデ・ダイヤ柄・金の押し出し を描く。
enum Pal { gold, red, rainbow, silver, blue, green, purple, fire }

class _PalDef {
  final List<Color> fill; // 4色
  final Color ring, glow;
  final bool rainbow;
  const _PalDef(this.fill, this.ring, this.glow, {this.rainbow = false});
}

const _red = Color(0xFFE0102A);
const _pals = {
  Pal.rainbow: _PalDef([Colors.white, Colors.white, Colors.white, Colors.white], _red, Color(0xFFFFC820), rainbow: true),
  Pal.gold: _PalDef([Color(0xFFFFF6B0), Color(0xFFFFD030), Color(0xFFFFA000), Color(0xFFFFE070)], _red, Color(0xFFFF9A00)),
  Pal.red: _PalDef([Color(0xFFFF8090), Color(0xFFFF1838), Color(0xFFC0001A), Color(0xFFFF4060)], Color(0xFFFFE040), Color(0xFFFF3030)),
  Pal.fire: _PalDef([Color(0xFFFFFFA0), Color(0xFFFFD000), Color(0xFFFF7A00), Color(0xFFFF3000)], Color(0xFFB0001A), Color(0xFFFF8A00)),
  Pal.silver: _PalDef([Color(0xFFFFFFFF), Color(0xFFD8E0EC), Color(0xFF9AA6BA), Color(0xFFF0F4FA)], Color(0xFF1E50FF), Color(0xFF9FD0FF)),
  Pal.blue: _PalDef([Color(0xFFA0F4FF), Color(0xFF38C8FF), Color(0xFF2A6CFF), Color(0xFF7A5CFF)], _red, Color(0xFF3AA0FF)),
  Pal.green: _PalDef([Color(0xFFE8FFA0), Color(0xFF60FF80), Color(0xFF10C860), Color(0xFF30E8C0)], _red, Color(0xFF6CFF6A)),
  Pal.purple: _PalDef([Color(0xFFFFA8F0), Color(0xFFE050FF), Color(0xFF8A3CFF), Color(0xFF6A7CFF)], _red, Color(0xFFD070FF)),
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

/// 筆文字＝衡山毛筆フォント（青柳衡山 揮毫・商用利用可）、ゴシック＝Dela Gothic One
TextStyle pachiFont(double size, {bool brush = true, double height = 1.15}) => brush
    ? TextStyle(fontFamily: 'Kouzan', fontSize: size, height: height, fontFamilyFallback: [GoogleFonts.pottaOne().fontFamily!])
    : TextStyle(fontFamily: 'NotoJPBlack', fontSize: size, height: height, fontWeight: FontWeight.w900, letterSpacing: -size * .04);

ui.FragmentProgram? _program;

/// 起動時に1回呼ぶ（シェーダー読み込み）
Future<void> initPachi() async {
  try {
    // 毛筆フォントを先に読み込む（未読込のまま描くと代替フォントでキャッシュされるため）
    await (FontLoader('Kouzan')..addFont(rootBundle.load('assets/fonts/KouzanMouhitu.ttf'))).load();
    await (FontLoader('NotoJPBlack')..addFont(rootBundle.load('assets/fonts/NotoSansJP-Black.otf'))).load();
  } catch (e) {
    debugPrint('Kouzan font load failed: $e');
  }
  try {
    _program = await ui.FragmentProgram.fromAsset('shaders/pachi.frag');
  } catch (e) {
    debugPrint('pachi shader load failed: $e');
  }
}

// ---------------------------------------------------------------- マスク生成（キャッシュ）
class _Built {
  final Size size; // 描画サイズ（論理px）
  final Rect textRect;
  final ui.Image sharp, blur, aux;
  final TextPainter plain;
  _Built(this.size, this.textRect, this.sharp, this.blur, this.aux, this.plain);
}

final _cache = <String, _Built>{};

_Built _build(String text, double size, bool brush, double height, double depthK, double dpr) {
  final k = dpr.clamp(1.0, 2.0);
  final key = '$text|$size|$brush|$height|$depthK|$k';
  final hit = _cache[key];
  if (hit != null) return hit;
  if (_cache.length > 160) {
    for (final d in _cache.keys.take(80).toList()) {
      final b = _cache.remove(d)!;
      b.sharp.dispose();
      b.blur.dispose();
      b.aux.dispose();
    }
  }
  final base = pachiFont(size, brush: brush, height: height);
  TextPainter tp(TextStyle st) {
    final t = TextPainter(text: TextSpan(text: text, style: st), textAlign: TextAlign.center, textDirection: TextDirection.ltr)..layout();
    final w = t.maxIntrinsicWidth;
    t.layout(minWidth: w, maxWidth: w);
    return t;
  }

  final plain = tp(base.copyWith(color: Colors.white));
  final depth = size * depthK;
  final pad = size * .34;
  final slant = brush ? .16 : .12; // 右に傾けて勢いを出す（筆は強め）
  final w = plain.width + pad * 2 + depth * .5 + plain.height * slant, h = plain.height + pad * 2 + depth;
  final at = Offset(pad, pad);
  final iw = (w * k).ceil(), ih = (h * k).ceil();

  // ch: 色チャンネル。本体＋太さ sw の縁取り＝膨張マスク
  void layer(Canvas c, Color ch, double sw, {double blur = 0}) {
    c.saveLayer(Rect.fromLTWH(0, 0, w, h), Paint()..blendMode = BlendMode.plus);
    c.translate(0, at.dy + plain.height);
    c.skew(-slant, 0);
    c.translate(0, -(at.dy + plain.height));
    final mf = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null;
    tp(base.copyWith(
        foreground: Paint()
          ..color = ch
          ..maskFilter = mf)).paint(c, at);
    if (sw > 0) {
      tp(base.copyWith(
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = sw
            ..strokeJoin = StrokeJoin.round
            ..color = ch
            ..maskFilter = mf)).paint(c, at);
    }
    c.restore();
  }

  ui.Image render(void Function(Canvas) draw) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(k);
    c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.black);
    draw(c);
    final pic = rec.endRecording();
    final img = pic.toImageSync(iw, ih);
    pic.dispose();
    return img;
  }

  // 衡山は線が細めなので本体を太らせて極太に
  final fat = brush ? size * (RegExp(r'^[0-9A-Za-z]{1,2}$').hasMatch(text) ? .11 : .045) : 0.0;
  const r = Color(0xFFFF0000), g = Color(0xFF00FF00), b = Color(0xFF0000FF);
  final sharp = render((c) {
    layer(c, r, fat);
    layer(c, g, fat + size * .11);
    layer(c, b, fat + size * .27);
  });
  final aux = render((c) {
    layer(c, r, fat + size * .33);
    layer(c, g, fat + size * .045);
    layer(c, b, fat + size * .4, blur: size * .1);
  });
  final blur = render((c) {
    c.drawImageRect(sharp, Rect.fromLTWH(0, 0, iw.toDouble(), ih.toDouble()), Rect.fromLTWH(0, 0, w, h),
        Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: size * .035 * k, sigmaY: size * .035 * k, tileMode: TileMode.decal));
  });
  final built = _Built(Size(w, h), at & plain.size, sharp, blur, aux, plain);
  _cache[key] = built;
  return built;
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
  final double rough; // 筆の荒さ 0〜1
  const PachiText(this.text,
      {super.key,
      required this.size,
      this.pal = Pal.gold,
      this.brush = false,
      this.t = 0,
      this.depth = .2,
      this.sparkle = false,
      this.shine = true,
      this.light = false,
      this.height = 1.15,
      this.rough = 1,
      TextAlign? align});

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
    final b = _build(text, size, brush, height, depth, dpr);
    return CustomPaint(
      size: b.size,
      painter: _PachiPainter(b, _pals[pal]!, t, sparkle && !light, shine, light, size, brush ? rough * .45 : 0.0, depth, text.hashCode),
    );
  }
}

class _PachiPainter extends CustomPainter {
  final _Built b;
  final _PalDef p;
  final double t, size, rough, depthK;
  final bool sparkle, shine, light;
  final int seed;
  _PachiPainter(this.b, this.p, this.t, this.sparkle, this.shine, this.light, this.size, this.rough, this.depthK, this.seed);

  @override
  void paint(Canvas c, Size s) {
    final prog = _program;
    if (prog == null) {
      b.plain.paint(c, b.textRect.topLeft);
      return;
    }
    final sh = prog.fragmentShader();
    var i = 0;
    void f(double v) => sh.setFloat(i++, v);
    void col(Color c) {
      f(c.r);
      f(c.g);
      f(c.b);
      f(c.a);
    }

    f(b.size.width);
    f(b.size.height);
    f(shine ? t : 0.0);
    f(size);
    for (final c in p.fill) {
      col(c);
    }
    col(p.ring);
    col(p.glow);
    f(p.rainbow ? 1 : 0);
    f(light ? 1 : 0);
    f(depthK);
    f(rough);
    sh.setImageSampler(0, b.sharp);
    sh.setImageSampler(1, b.blur);
    sh.setImageSampler(2, b.aux);
    c.drawRect(Offset.zero & b.size, Paint()..shader = sh);
    if (sparkle) _sparkles(c);
  }

  void _sparkles(Canvas c) {
    final rnd = Random(seed);
    final box = b.textRect;
    final n = (box.width / size * 2.2).clamp(2, 14).round();
    for (var i = 0; i < n; i++) {
      final x = box.left + rnd.nextDouble() * box.width, y = box.top + box.height * (.1 + rnd.nextDouble() * .8);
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
  bool shouldRepaint(covariant _PachiPainter o) => o.b != b || o.t != t || o.light != light || o.p != p;
}

/// 自前でループアニメする版（タイトル・結果画面など）
class PachiTextAnim extends StatefulWidget {
  final String text;
  final double size;
  final Pal pal;
  final bool brush, sparkle;
  final double depth;
  const PachiTextAnim(this.text, {super.key, required this.size, this.pal = Pal.gold, this.brush = false, this.sparkle = true, this.depth = .2});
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
