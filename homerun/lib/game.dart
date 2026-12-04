import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'fx.dart';
import 'theme.dart';

const awayName = '聖凰学院', homeName = '青葉高校';
const lineup = [['佐藤', '中'], ['鈴木', '二'], ['高橋', '遊'], ['田中', '三'], ['伊藤', '一'], ['渡辺', '右'], ['山本', '左'], ['中村', '捕'], ['小林', '投']];
const maxInn = 12, tbFrom = 10;
const tenjouAt = 12; // 12打席ノーヒットで天井

enum Res { out, k, bb, single, double, triple, hr }

const resName = {Res.single: 'ヒット', Res.double: 'ツーベース', Res.triple: 'スリーベース', Res.hr: 'ホームラン'};
const resBases = {Res.single: 1, Res.double: 2, Res.triple: 3, Res.hr: 4};

// ---------------- 数字リール（パチンコ液晶風） ----------------
/// 図柄は数字 1〜9。左→右→中の順に止まり、左右がそろうとリーチ。
/// 7=ホームラン 3=スリーベース 2=ツーベース 1・5・9=ヒット 4・6・8=フォアボール
int digitAt(int k) => ((k % 9) + 9) % 9 + 1;
String digitRole(int d) => switch (d) { 7 => 'ホームラン', 3 => 'スリーベース', 2 => 'ツーベース', 1 || 5 || 9 => 'ヒット', _ => 'フォアボール' };
Color digitColor(int d) => switch (d) {
      7 => const Color(0xFFFF1E3C),
      3 => const Color(0xFFFF8A00),
      2 => const Color(0xFF00C2FF),
      1 || 5 || 9 => const Color(0xFF2EE06B),
      _ => const Color(0xFFB07CFF),
    };
Pal digitPal(int d) => switch (d) { 7 => Pal.rainbow, 3 => Pal.fire, 2 => Pal.blue, 1 || 5 || 9 => Pal.green, _ => Pal.purple };
int dWrap(int d) => ((d - 1) % 9 + 9) % 9 + 1;

class _Landing {
  final double from, to;
  final int t0, dur;
  final double ease;
  final Completer<void> done = Completer();
  _Landing(this.from, this.to, this.t0, this.dur, this.ease);
}

/// リール番号 0=左 1=中 2=右
class ReelCtl extends ChangeNotifier {
  final pos = [0.0, 3.0, 6.0];
  final speed = [15.0, 15.0, 15.0];
  final spinning = [false, false, false];
  final _land = <int, _Landing>{};
  bool lit = false; // 大当たり（ゾロ目）
  bool rainbow = false; // 確変（ラッシュ突入）
  int reach = 0; // 0なし 1リーチ 2スーパーリーチ
  Timer? _t;
  int _last = 0;
  final _sw = Stopwatch()..start();
  bool _disposed = false;

  void start() {
    lit = false;
    rainbow = false;
    reach = 0;
    for (var i = 0; i < 3; i++) {
      spinning[i] = true;
      speed[i] = 15;
    }
    _land.clear();
    _ensure();
    notifyListeners();
  }

  void _ensure() {
    if (_t != null) return;
    _last = _sw.elapsedMilliseconds;
    _t = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  void _tick() {
    if (_disposed) return;
    final now = _sw.elapsedMilliseconds;
    final dt = min((now - _last) / 1000, .1);
    _last = now;
    var any = false;
    for (var i = 0; i < 3; i++) {
      final l = _land[i];
      if (l != null) {
        final k = ((now - l.t0) / l.dur).clamp(0.0, 1.0);
        final e = 1 - pow(1 - k, l.ease).toDouble();
        pos[i] = l.from + (l.to - l.from) * e;
        if (k >= 1) {
          _land.remove(i);
          if (!l.done.isCompleted) l.done.complete();
        }
        any = true;
      } else if (spinning[i]) {
        pos[i] += dt * speed[i];
        any = true;
      }
    }
    notifyListeners();
    if (!any) {
      _t?.cancel();
      _t = null;
    }
  }

  /// 回転中のリール i を数字 d で止める。cells=最低何コマ進んでから止まるか。
  Future<void> stop(int i, int d, {int cells = 1, int? ms, double ease = 3}) {
    spinning[i] = false;
    var k = pos[i].ceil() + cells;
    while (digitAt(k) != d) {
      k++;
    }
    final l = _Landing(pos[i], k.toDouble(), _sw.elapsedMilliseconds, ms ?? 180 + (k - pos[i]).round() * 22, ease);
    _land[i] = l;
    _ensure();
    return l.done.future;
  }

  /// 止まっているリールを1コマだけ送る（ズルッと復活）
  Future<void> nudge(int i) {
    final l = _Landing(pos[i], pos[i].round() + 1.0, _sw.elapsedMilliseconds, 420, 4);
    _land[i] = l;
    _ensure();
    return l.done.future;
  }

  /// 中リールをゆっくり回す（スーパーリーチ）
  void slow(int i, double v) {
    speed[i] = v;
    notifyListeners();
  }

  /// 大当たり後の全回転→再停止（確変昇格）
  Future<void> respin(int d) async {
    for (var i = 0; i < 3; i++) {
      spinning[i] = true;
      speed[i] = 22;
    }
    lit = false;
    _ensure();
    notifyListeners();
    await Future.delayed(const Duration(milliseconds: 700));
    await Future.wait([for (var i = 0; i < 3; i++) stop(i, d, cells: 6, ms: 900)]);
  }

  void ping() {
    _ensure();
    notifyListeners();
  }

  int center(int i) => digitAt(pos[i].round());

  @override
  void dispose() {
    _disposed = true;
    _t?.cancel();
    super.dispose();
  }
}

// ---------------- 抽選結果 ----------------
class Lot {
  Res res;
  bool rushIn = false, chanceMe = false, tenjou = false, freeze = false, reach = false;
  bool superReach = false, fake = false, push = false; // スーパーリーチ / 1コマ手前から復活 / PUSHボタン
  int uwa = 0; // ラッシュ上乗せ
  int yokoku = 0; // 0なし 1青 2緑 3赤 4金 5虹
  List<int> reel = [1, 1, 1]; // [左, 中, 右]
  Lot(this.res);
  bool get lined => reel[0] == reel[1] && reel[1] == reel[2];
}

const yokokuColor = [Colors.transparent, Color(0xFF1E7BFF), Color(0xFF10B85A), Color(0xFFE60033), Color(0xFFFFB300), Color(0xFF7A2CFF)];
const yokokuName = ['', '期待度 ★', '期待度 ★★', '期待度 ★★★', '期待度 ★★★★', '確定!!'];

class _Abort implements Exception {}

class Best {
  final String name;
  final double power;
  final int inning;
  Best(this.name, this.power, this.inning);
}

// ---------------- 試合 ----------------
class Game extends ChangeNotifier {
  final _rng = Random();
  final reels = ReelCtl();
  Size Function() screen = () => const Size(400, 800);

  int inning = 1;
  bool top = true;
  int outs = 0, balls = 0, strikes = 0;
  List<bool> bases = [false, false, false];
  final r = {'away': 0, 'home': 0};
  final h = {'away': 0, 'home': 0};
  final line = {'away': List<int?>.filled(maxInn, null), 'home': List<int?>.filled(maxInn, null)};
  int bi = 0, cbi = 0;
  String batter = '', pitch = '', ticker = '試合開始を待っています';
  Color tickerColor = Colors.white;
  bool walkoff = false, homeX = false, over = false;
  int? xInning;

  // スロット
  bool rush = false;
  int rushLeft = 0, rushRuns = 0, rushCount = 0, rushBest = 0, rushPA = 0;
  int koukaku = 0; // 高確（チャンス目後）
  int sinceHit = 0; // ハマり
  int hr = 0, bigs = 0;
  Best? best;

  // 画面効果
  bool blackout = false, boardRainbow = false;
  String blackoutText = '';
  bool _dead = false;

  @override
  void dispose() {
    _dead = true;
    reels.dispose();
    Sfx.bgm(null);
    super.dispose();
  }

  void _n() {
    if (!_dead) notifyListeners();
  }

  Future<void> wait(int ms) async {
    await Future.delayed(Duration(milliseconds: ms));
    if (_dead) throw _Abort();
  }

  X _pick<X>(List<X> l) => l[_rng.nextInt(l.length)];
  X _weighted<X>(Map<X, double> w) {
    final tot = w.values.fold(0.0, (a, b) => a + b);
    var x = _rng.nextDouble() * tot;
    for (final e in w.entries) {
      x -= e.value;
      if (x <= 0) return e.key;
    }
    return w.keys.last;
  }

  void say(String t, [Color c = Colors.white]) {
    ticker = t;
    tickerColor = c;
    _n();
  }

  // ---- 入力 ----
  bool waitLever = false, waitPush = false;
  Completer<void>? _lever, _push;

  void pullLever() {
    if (!waitLever) return;
    waitLever = false;
    Sfx.play('lever');
    Hap.tap();
    _lever?.complete();
    _n();
  }

  void pressPush() {
    if (!waitPush) return;
    waitPush = false;
    Sfx.play('kyuin');
    Hap.big();
    fx.flash(Colors.white, dur: .25, peak: .8);
    _push?.complete();
    _n();
  }

  Future<void> _waitLever() async {
    _lever = Completer();
    waitLever = true;
    _n();
    if (Settings.autoStop) {
      Future.delayed(const Duration(milliseconds: 650), pullLever);
    }
    await _lever!.future;
    if (_dead) throw _Abort();
  }

  Future<void> _waitPush() async {
    _push = Completer();
    waitPush = true;
    _n();
    Sfx.play('tenpai');
    if (Settings.autoStop) {
      Future.delayed(const Duration(milliseconds: 1100), pressPush);
    }
    await _push!.future;
    if (_dead) throw _Abort();
  }

  // ======================================================
  Future<String> play() async {
    try {
      fx.cutin('PLAY BALL!!', band: const Color(0xFFE60033), dur: 1.3);
      Sfx.play('fanfare1');
      await wait(1300);
      for (inning = 1; inning <= maxInn; inning++) {
        await _half(true);
        if (inning >= 9 && r['home']! > r['away']!) {
          homeX = true;
          xInning = inning;
          return await _end('win');
        }
        await _half(false);
        if (walkoff) return await _end('sayonara');
        if (inning >= 9 && r['away']! > r['home']!) return await _end('lose');
      }
      inning = maxInn;
      return await _end('draw');
    } on _Abort {
      return 'abort';
    }
  }

  Future<String> _end(String kind) async {
    over = true;
    if (rush) rushBest = max(rushBest, rushRuns);
    Sfx.bgm(null);
    _n();
    await wait(kind == 'sayonara' ? 1600 : 900);
    return kind;
  }

  Future<void> _half(bool isTop) async {
    top = isTop;
    outs = 0;
    balls = 0;
    strikes = 0;
    bases = [false, false, false];
    final team = isTop ? 'away' : 'home';
    line[team]![inning - 1] = 0;
    _n();
    if (inning == tbFrom && isTop) {
      fx.cutin('延長戦突入！ タイブレーク', band: const Color(0xFF1A3CFF), dur: 1.5);
      Sfx.play('levelup');
      Hap.great();
      await wait(1500);
    }
    if (inning >= tbFrom) {
      bases = [true, true, false];
      say('タイブレーク：無死一、二塁から${isTop ? '相手' : '攻撃'}開始');
      await wait(900);
    }
    if (isTop) {
      await _cpuHalf();
    } else {
      say('$inning回裏、$homeNameの攻撃');
      await wait(700);
      while (outs < 3 && !walkoff) {
        await _plate();
      }
    }
    if (!walkoff) {
      say('$inning回${isTop ? '表' : '裏'} 終了 ── ${line[team]![inning - 1]}点');
      await wait(800);
    }
  }

  // ---------------- 相手の攻撃 ----------------
  Future<void> _cpuHalf() async {
    final diff = r['home']! - r['away']!;
    var agg = 1.0;
    if (diff >= 5) {
      agg = 2.0;
    } else if (diff > 0) {
      agg = 1.45;
    } else if (diff <= -3) {
      agg = .55;
    } else if (diff < 0) {
      agg = .85;
    }
    if (inning >= 9 && diff < 0) agg *= .8;
    var guard = 0;
    while (outs < 3 && guard++ < 14) {
      batter = '$awayName ${cbi + 1}番';
      pitch = '';
      balls = 0;
      strikes = 0;
      _n();
      for (var p = 0; p < 2; p++) {
        if (_rng.nextBool()) {
          balls = min(3, balls + 1);
        } else {
          strikes = min(2, strikes + 1);
        }
        _n();
        Sfx.tick();
        await wait(90);
      }
      final res = _weighted({'out': 66.0, 'k': 14.0, 'bb': 8 * agg, 'single': 15 * agg, 'double': 5 * agg, 'triple': 1 * agg, 'hr': 2.2 * agg});
      cbi = (cbi + 1) % 9;
      balls = 0;
      strikes = 0;
      if (res == 'out' || res == 'k') {
        outs++;
        say('相手打者、${res == 'k' ? '三振' : _pick(['セカンドゴロ', 'ライトフライ', 'ショートゴロ', 'センターフライ'])}。$outsアウト');
        Sfx.play('mitt', vol: .6);
      } else if (res == 'bb') {
        say('相手打者、フォアボール');
        await _force('away', fast: true);
      } else {
        final n = {'single': 1, 'double': 2, 'triple': 3, 'hr': 4}[res]!;
        h['away'] = h['away']! + 1;
        final runs = await _advance(n, 'away', fast: true);
        say('相手打者、${{'single': 'ヒット', 'double': 'ツーベース', 'triple': 'スリーベース', 'hr': 'ホームラン'}[res]}${runs > 0 ? '… $runs点' : ''}', runs > 0 ? const Color(0xFFFF6A85) : Colors.white);
        if (runs > 0) {
          Sfx.play('down');
          Hap.bad();
          fx.shake(strength: 4, dur: .25);
        }
      }
      await wait(420);
    }
  }

  // ---------------- 走者 ----------------
  Future<int> _advance(int n, String team, {bool fast = false}) async {
    var runs = 0;
    for (var step = 1; step <= n; step++) {
      if (bases[2]) {
        runs++;
        _score(team);
      }
      bases = [step == 1, bases[0], bases[1]];
      _n();
      Sfx.tick();
      await wait(fast ? 70 : 200);
    }
    return runs;
  }

  Future<int> _force(String team, {bool fast = false}) async {
    var runs = 0;
    if (bases[0] && bases[1] && bases[2]) {
      runs++;
      _score(team);
    } else if (bases[0] && bases[1]) {
      bases[2] = true;
    } else if (bases[0]) {
      bases[1] = true;
    }
    bases[0] = true;
    _n();
    await wait(fast ? 80 : 250);
    return runs;
  }

  void _score(String team) {
    r[team] = r[team]! + 1;
    line[team]![inning - 1] = (line[team]![inning - 1] ?? 0) + 1;
    if (team == 'home') {
      if (rush) rushRuns++;
      Sfx.play('coin');
      if (inning >= 9 && !top && r['home']! > r['away']!) walkoff = true;
    }
    _n();
  }

  // ---------------- 自チームの打席 ----------------
  ({int diff, bool risp, bool loaded, bool late, bool behind, bool close}) _sit() {
    final diff = r['home']! - r['away']!;
    return (
      diff: diff,
      risp: bases[1] || bases[2],
      loaded: bases.every((b) => b),
      late: inning >= 7,
      behind: diff < 0,
      close: diff <= 0 && diff >= -4,
    );
  }

  Lot _draw() {
    final s = _sit();
    final clean = bi >= 2 && bi <= 4 ? 1.3 : 1.0;
    Lot l;
    if (rush) {
      l = Lot(_weighted({Res.out: 36.0, Res.k: 8.0, Res.bb: 8.0, Res.single: 26.0, Res.double: 12.0, Res.triple: 3.0, Res.hr: 7.0 * clean}));
      if (_rng.nextDouble() < .18) l.uwa = _weighted({1: 60.0, 2: 25.0, 3: 12.0, 5: 3.0});
    } else {
      final boost = 1.0 + (s.risp ? .15 : 0.0) + (s.late && s.close ? .2 : 0.0) + (inning >= 9 && s.diff <= 0 ? .2 : 0.0);
      final p = 1 / 22 * (s.risp ? 1.6 : 1) * (s.late && s.close ? 1.5 : 1) * (koukaku > 0 ? 3 : 1);
      final tenjou = sinceHit >= tenjouAt;
      if (tenjou || _rng.nextDouble() < p) {
        l = Lot(_weighted({Res.single: 25.0, Res.double: 25.0, Res.triple: 10.0, Res.hr: 40.0}))
          ..rushIn = true
          ..tenjou = tenjou;
      } else {
        l = Lot(_weighted({Res.out: 52.0, Res.k: 14.0, Res.bb: 9.0, Res.single: 18 * boost, Res.double: 5 * boost * clean, Res.triple: 1 * boost, Res.hr: 2.4 * boost * clean}));
        if ((l.res == Res.out || l.res == Res.k) && _rng.nextDouble() < .07) l.chanceMe = true;
      }
    }
    // 予告
    final x = _rng.nextDouble();
    if (l.rushIn) {
      l.yokoku = x < .4 ? 5 : 4;
    } else {
      l.yokoku = switch (l.res) {
        Res.hr => _weighted({2: 15.0, 3: 40.0, 4: 35.0, 5: 10.0}),
        Res.triple || Res.double => _weighted({0: 20.0, 1: 25.0, 2: 30.0, 3: 20.0, 4: 5.0}),
        Res.single => _weighted({0: 50.0, 1: 30.0, 2: 15.0, 3: 5.0}),
        Res.bb => _weighted({0: 75.0, 1: 20.0, 2: 5.0}),
        _ => l.chanceMe ? _weighted({1: 30.0, 2: 40.0, 3: 30.0}) : _weighted({0: 84.0, 1: 11.0, 2: 4.0, 3: 1.0}),
      };
      if (l.uwa >= 5) l.yokoku = max(l.yokoku, 4);
    }
    l.freeze = l.rushIn && _rng.nextDouble() < .45 || l.res == Res.hr && l.yokoku >= 4 && _rng.nextDouble() < .25;
    // 出目 [左, 中, 右]
    final d = switch (l.res) {
      Res.hr => 7,
      Res.triple => 3,
      Res.double => 2,
      Res.single => _pick([1, 5, 9]),
      Res.bb => _pick([4, 6, 8]),
      _ => 0,
    };
    if (l.chanceMe) {
      final a = 1 + _rng.nextInt(9);
      l.reel = [a, dWrap(a + 1), dWrap(a + 2)]; // 順目
    } else if (d > 0) {
      l.reel = [d, d, d];
      l.reach = true;
      l.superReach = l.rushIn || d == 7 || l.yokoku >= 3 || (d <= 3 && _rng.nextDouble() < .5);
      l.fake = _rng.nextDouble() < (l.superReach ? .3 : .12);
    } else {
      // ハズレ。期待度がある時はリーチ（ガセ）
      final gase = l.yokoku >= 2 && _rng.nextDouble() < .55 || _rng.nextDouble() < .14;
      final a = 1 + _rng.nextInt(9);
      if (gase) {
        // 前後ハズレ（1コマずれ）が多め
        final c = _rng.nextDouble() < .7 ? dWrap(a + (_rng.nextBool() ? 1 : -1)) : dWrap(a + 2 + _rng.nextInt(6));
        l.reel = [a, c, a];
        l.reach = true;
        l.superReach = a == 7 || l.yokoku >= 3 || _rng.nextDouble() < .25;
      } else {
        var r = 1 + _rng.nextInt(9);
        while (r == a) {
          r = 1 + _rng.nextInt(9);
        }
        var c = 1 + _rng.nextInt(9);
        while (c == dWrap(a + 1) && r == dWrap(a + 2)) {
          c = 1 + _rng.nextInt(9);
        }
        l.reel = [a, c, r];
      }
    }
    l.push = l.superReach && (l.yokoku >= 3 || l.rushIn || _rng.nextDouble() < .35);
    return l;
  }

  Future<void> _plate() async {
    batter = '${bi + 1}番 ${lineup[bi][0]}（${lineup[bi][1]}）';
    pitch = '';
    balls = 0;
    strikes = 0;
    _n();
    final s = _sit();
    if (!rush) {
      if (s.loaded && s.close) {
        await _drama(s.behind ? '一打逆転の大チャンス!!' : '満塁のチャンス!');
      } else if (s.risp && s.late && s.close) {
        await _drama(s.behind && s.diff == -1 ? '一打同点のチャンス!' : 'チャンス到来!');
      }
    }
    final lot = _draw();
    if (lot.tenjou) {
      fx.cutin('天井到達!! 次は確定!', band: const Color(0xFF7A2CFF), dur: 1.3);
      Sfx.play('levelup');
      Hap.big();
      await wait(1300);
    }
    say('${bi + 1}番 ${lineup[bi][0]}、打席へ ── START!');
    await _waitLever();

    // ---- レバーオン予告 ----
    if (lot.freeze) {
      Sfx.bgm(null);
      blackout = true;
      blackoutText = '';
      _n();
      Sfx.play('freeze');
      Hap.bad();
      await wait(700);
      blackoutText = '・・・';
      _n();
      await wait(900);
      blackout = false;
      _n();
      fx.strobe(times: 10, intervalMs: 55);
      Sfx.play('kyuin');
      Hap.jackpot();
      fx.shake(strength: 12, dur: .5);
    }
    reels.start();
    final sp = 128 + _rng.nextInt(28);
    pitch = '$sp km/h ${_pick(['ストレート', 'スライダー', 'カーブ', 'フォーク', 'ツーシーム'])}';
    if (lot.yokoku > 0) {
      _chanceCut(lot.yokoku, rush ? '狙い球が来た!' : 'この球は打てる！');
    } else {
      Sfx.play('whoosh', vol: .4);
    }
    say('ピッチャー、投げた！');

    // ---- 変動 → 停止（左→右→中） ----
    final lr = lot.reel;
    await wait(650 + _rng.nextInt(250));
    await reels.stop(0, lr[0]);
    Sfx.play('reelstop');
    await wait(220);
    await reels.stop(2, lr[2]);
    Sfx.play('reelstop');
    if (lot.reach) {
      final d = lr[0];
      reels.reach = 1;
      reels.slow(1, 9);
      Sfx.play('tenpai');
      Hap.heartbeat();
      fx.cutin(d == 7 ? '7 ホームランリーチ!!' : '${digitRole(d)}リーチ!', band: d == 7 ? const Color(0xFFE60033) : const Color(0xFF1A3CFF), dur: 1.0);
      await wait(1000);
      if (lot.superReach) {
        reels.reach = 2;
        reels.slow(1, 4.5);
        Sfx.bgm('bgm_chance');
        fx.cutin(d == 7 ? '激熱!! スーパーリーチ' : 'スーパーリーチ発展!!', band: d == 7 ? const Color(0xFFFFB300) : const Color(0xFFB0002A), dur: 1.3, brush: d == 7);
        fx.shake(strength: 6, dur: .3);
        Sfx.play('levelup');
        Hap.great();
        await wait(1300);
        Sfx.play('heartbeat');
        Sfx.play('drumroll', vol: .7);
        await wait(900);
        if (lot.push) {
          reels.slow(1, 2.5);
          await _waitPush();
        }
      }
      // 中リール決着
      final c = lr[1];
      if (lot.lined && lot.fake) {
        await reels.stop(1, dWrap(c - 1), cells: lot.superReach ? 3 : 2, ms: lot.superReach ? 1800 : 1100, ease: 4);
        Sfx.play('reelstop');
        say('…あぁっ、1コマ足りない…', const Color(0xFFFF6A85));
        await wait(900);
        fx.flash(Colors.white, dur: .2, peak: .9);
        Sfx.play('kyuin');
        Hap.big();
        await reels.nudge(1);
      } else {
        await reels.stop(1, c, cells: lot.superReach ? 3 : 2, ms: lot.superReach ? 1800 : 1100, ease: 4);
      }
    } else {
      await wait(200);
      await reels.stop(1, lr[1]);
    }
    Sfx.play('reelstop');
    reels.reach = 0;
    if (lot.lined) {
      reels.lit = true;
      reels.ping();
      final d = lr[0];
      Sfx.play(d <= 3 || d == 7 ? 'kyuin' : 'coin');
      fx.flash(d == 7 ? Colors.white : digitColor(d), dur: .3, peak: d == 7 ? .9 : .45);
      fx.pop('$d$d$d', color: digitColor(d), size: 56, dur: 1.0, brush: true);
      Hap.great();
      if (lot.rushIn) {
        await wait(900);
        say('再抽選…！', C.gold);
        Sfx.play('drumroll', vol: .8);
        await reels.respin(d);
        reels.lit = true;
        reels.rainbow = true;
        reels.ping();
        fx.cutin('確変昇格!!', band: const Color(0xFF7A2CFF), dur: 1.2, brush: true);
        fx.strobe(times: 8, intervalMs: 55);
        Sfx.play('kyuin');
        Hap.jackpot();
        await wait(1100);
      }
    } else if (lot.reach) {
      Sfx.play('down', vol: .5);
    }
    _n();
    await wait(lot.lined ? 450 : 250);

    // ---- カウント → 結果 ----
    await _pitches(lot.res);
    final before = {...r};
    switch (lot.res) {
      case Res.k:
        outs++;
        say('${_pick(['空振り三振', '見逃し三振'])}… $outsアウト', const Color(0xFFFF6A85));
        Sfx.play('swing');
        Hap.bad();
      case Res.out:
        await _out(lot);
      case Res.bb:
        say('フォアボール！ 一塁へ');
        Sfx.play('select');
        final runs = await _force('home');
        if (runs > 0) await _fanfare('押し出し', runs, before);
      default:
        await _hit(lot, before);
    }
    if (lot.chanceMe) {
      koukaku = 3;
      fx.cutin('順目チャンス目!  高確率へ!', band: const Color(0xFF10B85A), dur: 1.2);
      Sfx.play('levelup');
      Hap.great();
      await wait(1200);
    } else if (koukaku > 0) {
      koukaku--;
    }
    final isHit = resBases.containsKey(lot.res);
    sinceHit = isHit || lot.rushIn ? 0 : sinceHit + 1;

    // ---- ラッシュ ----
    if (rush) {
      rushPA++;
      if (lot.uwa > 0) {
        rushLeft += lot.uwa;
        fx.pop('上乗せ +${lot.uwa}!!', sub: '残り$rushLeft打席', color: C.gold, size: lot.uwa >= 5 ? 54 : 44, rainbow: lot.uwa >= 5, dur: 1.5);
        Sfx.play('uwanose');
        if (lot.uwa >= 5) Sfx.play('kyuin');
        Hap.big();
        await wait(1400);
      }
      rushLeft--;
      _n();
      if (rushLeft <= 0) await _rushEnd();
    }
    if (lot.rushIn) await _rushStart(lot.tenjou);

    bi = (bi + 1) % 9;
    pitch = '';
    if (!rush) Sfx.bgm(null);
    _n();
    await wait(450);
  }

  Future<void> _pitches(Res res) async {
    final n = res == Res.k ? 3 + _rng.nextInt(3) : res == Res.bb ? 4 + _rng.nextInt(2) : _rng.nextInt(4);
    for (var i = 0; i < n; i++) {
      final needB = res == Res.bb ? 4 - balls : 0, needS = res == Res.k ? 3 - strikes : 0;
      final left = n - i;
      bool ball;
      if (needB >= left) {
        ball = true;
      } else if (needS >= left) {
        ball = false;
      } else {
        ball = _rng.nextBool();
      }
      if (ball && res != Res.bb && balls >= 3) ball = false;
      if (!ball && res != Res.k && strikes >= 2) {
        Sfx.play('bat', vol: .3); // ファウル
      } else if (ball) {
        balls = min(4, balls + 1);
        Sfx.tick();
      } else {
        strikes = min(3, strikes + 1);
        Sfx.play('mitt', vol: .5);
      }
      _n();
      await wait(170);
    }
  }

  Future<void> _out(Lot lot) async {
    if (bases[0] && outs < 2 && _rng.nextDouble() < .18) {
      outs += 2;
      bases[0] = false;
      say('痛恨のゲッツー… $outsアウト', const Color(0xFFFF6A85));
      Sfx.play('down');
      Hap.bad();
      return;
    }
    if (bases[2] && outs < 2 && _rng.nextDouble() < .3) {
      outs++;
      say('犠牲フライ！ 三塁ランナー生還');
      bases[2] = false;
      final before = {...r};
      _score('home');
      await _fanfare('犠牲フライ', 1, before);
      return;
    }
    outs++;
    say('${lot.reach ? '捉えたが… 好捕に阻まれた！' : _pick(['ショートゴロ', 'レフトフライ', 'セカンドライナー', 'サードゴロ', 'センターフライ'])}… $outsアウト');
    Sfx.play('mitt');
    Hap.good();
  }

  Future<void> _hit(Lot lot, Map<String, int> before) async {
    final t = lot.res;
    final wasLoaded = bases.every((b) => b);
    h['home'] = h['home']! + 1;
    if (t == Res.hr) hr++;
    if (t.index >= Res.double.index) {
      // 会心演出
      Sfx.bgm(rush ? 'bgm_rush' : null);
      fx.flash(Colors.white, dur: .25, peak: 1);
      Sfx.play('bat');
      Hap.big();
      fx.pop('会心の当たり!!!', pal: Pal.fire, size: 48, dur: 1.2, brush: true);
      fx.shake(strength: 10, dur: .4);
      await wait(900);
      say(t == Res.hr ? '打球は高々と舞い上がった…！ 伸びる…伸びる…！' : '鋭い打球が外野の間を破る…！', C.gold);
      Sfx.play('drumroll');
      Sfx.play('crowd', vol: .6);
      await wait(t == Res.hr ? 1500 : 800);
      if (t == Res.hr) {
        fx.flash(Colors.white, dur: .4, peak: 1);
        Sfx.play('bat');
      }
    } else {
      Sfx.play('bat', vol: .8);
    }
    final runs = await _advance(resBases[t]!, 'home');
    await _fanfare(t, runs, before, wasLoaded: wasLoaded);
  }

  // ---------------- 演出 ----------------
  Future<void> _drama(String text) async {
    fx.cutin(text, band: const Color(0xFFB0002A), dur: 1.3);
    Sfx.play('heartbeat');
    Hap.heartbeat();
    Sfx.bgm('bgm_chance');
    await wait(1300);
  }

  void _chanceCut(int lv, String main) {
    fx.cutin('$main  ${yokokuName[lv]}', band: yokokuColor[lv], dur: 1.4);
    if (lv >= 4) {
      Sfx.play('kyuin');
      Hap.big();
      fx.flash(lv == 5 ? Colors.white : C.gold, dur: .3, peak: .5);
      if (lv == 5) fx.strobe(times: 6, intervalMs: 60);
    } else if (lv == 3) {
      Sfx.play('levelup');
      Hap.great();
      fx.shake(strength: 5, dur: .25);
    } else {
      Sfx.select();
      Hap.good();
    }
  }

  Future<void> _rushStart(bool tenjou) async {
    rush = true;
    rushCount++;
    rushRuns = 0;
    rushPA = 0;
    final add = _weighted({0: 55.0, 1: 25.0, 3: 15.0, 5: 5.0});
    rushLeft = 3 + add;
    _n();
    await wait(300);
    blackout = true;
    blackoutText = '';
    _n();
    Sfx.play('freeze');
    await wait(600);
    blackout = false;
    _n();
    fx.flash(Colors.white, dur: .5, peak: 1);
    fx.strobe(times: 14, intervalMs: 55);
    fx.pop('猛打ラッシュ\n突入!!', sub: '${tenjou ? '天井' : 'ボーナス'}  $rushLeft打席', rainbow: true, size: 50, dur: 2.6, brush: true);
    Sfx.play('fanfare3');
    Sfx.play('kyuin');
    Hap.jackpot();
    fx.fireworks(screen(), n: 8);
    fx.confettiRain(screen(), count: 160);
    fx.shake(strength: 14, dur: .7);
    await wait(2600);
    if (add > 0) {
      fx.pop('初期上乗せ +$add', color: C.gold, size: 40, dur: 1.2);
      Sfx.play('uwanose');
      await wait(1100);
    }
    Sfx.bgm('bgm_rush');
  }

  Future<void> _rushEnd() async {
    rush = false;
    Sfx.bgm(null);
    rushBest = max(rushBest, rushRuns);
    _n();
    fx.cutin('ラッシュ終了  $rushPA打席で$rushRuns点', band: const Color(0xFF7A2CFF), dur: 1.6);
    Sfx.play(rushRuns >= 3 ? 'fanfare2' : 'down');
    await wait(1600);
  }

  Future<void> _fanfare(Object t, int runs, Map<String, int> before, {bool wasLoaded = false}) async {
    final bDiff = before['home']! - before['away']!, aDiff = r['home']! - r['away']!;
    var pre = '';
    if (runs > 0) {
      if (bDiff < 0 && aDiff > 0) {
        pre = '逆転';
      } else if (bDiff < 0 && aDiff == 0) {
        pre = '同点';
      } else if (bDiff == 0 && aDiff > 0 && !walkoff) {
        pre = '勝ち越し';
      }
    }
    if (walkoff) pre += 'サヨナラ';
    String name;
    if (t == Res.hr) {
      name = wasLoaded ? '満塁ホームラン' : runs == 3 ? 'スリーランホームラン' : runs == 2 ? 'ツーランホームラン' : 'ソロホームラン';
    } else if (t is String) {
      name = t;
    } else {
      final base = resName[t]!;
      name = runs > 0 ? (t == Res.single ? 'タイムリー' : 'タイムリー$base') : base;
      if (runs >= 2) name = t == Res.single ? '$runs点タイムリー' : '$runs点$name';
    }
    final full = pre + name;
    var power = (t == Res.hr ? 3.0 : t == Res.triple ? 2.0 : t == Res.double ? 1.5 : 1.0) +
        (wasLoaded && t == Res.hr ? 2 : 0) +
        (pre.contains('逆転') ? 2 : pre.contains('同点') || pre.contains('勝ち越し') ? 1 : 0) +
        (walkoff ? 3 : 0) +
        (runs >= 2 ? .5 : 0);
    if (runs == 0 && t != Res.hr) power = min(power, 1);
    if (best == null || power > best!.power) best = Best(full, power, inning);
    if (power >= 4) bigs++;
    say('${power >= 5 ? '💥 ' : ''}$full${runs > 0 ? '！ $runs点！' : '！'}', C.gold);
    final sz = screen();
    final split = full.length > 7 ? full.replaceFirstMapped(RegExp(r'(ホームラン|タイムリー.*)$'), (m) => '\n${m[1]}') : full;
    if (power >= 7) {
      boardRainbow = true;
      _n();
      fx.flash(Colors.white, dur: .6, peak: 1);
      fx.strobe(times: 14, intervalMs: 55);
      fx.shake(strength: 18, dur: .9);
      fx.pop('$split!!', rainbow: true, size: 52, dur: 3.0, brush: true);
      Sfx.play('fanfare3');
      Sfx.play('kyuin');
      Timer(const Duration(milliseconds: 1200), () => Sfx.play('fanfare3'));
      Hap.jackpot();
      fx.fireworks(sz, n: 12);
      fx.confettiRain(sz, count: 240);
      Sfx.play('crowd');
      await wait(3200);
      boardRainbow = false;
      _n();
    } else if (power >= 4) {
      fx.flash(Colors.white, dur: .4, peak: .9);
      fx.strobe(times: 8, intervalMs: 60);
      fx.shake(strength: 12, dur: .6);
      fx.pop('$split!!', color: C.gold, size: 50, dur: 2.4, brush: true);
      Sfx.play('fanfare3');
      Hap.jackpot();
      fx.fireworks(sz, n: 6, colors: FxController.gold);
      fx.confettiRain(sz, count: 130, colors: FxController.gold);
      Sfx.play('crowd', vol: .8);
      await wait(2400);
    } else if (power >= 2) {
      fx.pop('$full!', color: const Color(0xFFFF3355), size: 42, dur: 1.5);
      Sfx.play('fanfare2');
      Hap.great();
      fx.shake(strength: 6);
      fx.burst(Offset(sz.width / 2, sz.height * .4), count: 70, colors: FxController.red);
      await wait(1300);
    } else {
      fx.pop('$full!', color: const Color(0xFF3DA5FF), size: 38, dur: 1.1);
      Sfx.play('fanfare1');
      Hap.good();
      fx.burst(Offset(sz.width / 2, sz.height * .4), count: 35, colors: FxController.blue);
      await wait(800);
    }
    if (runs > 0) fx.float('+$runs点', Offset(sz.width / 2, sz.height * .22), color: C.gold, size: 38);
  }
}
