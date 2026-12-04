import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// 育成モード：高1の4月から高3の3月（合格発表）までの36か月。
/// どの科目でも10問解くと1か月進む。模試がある月はスロット演出で結果が出る。
/// ※模試の名称・時期はゲーム用のおおよその再現で、実際の日程・成績とは関係ありません。

const categories = ['英語', '国語', '社会', '理科'];
const totalMonths = 36; // 0 = 高1 4月 … 35 = 高3 3月
const qPerMonth = 10;

String gradeLabel(int m) => '高${m ~/ 12 + 1}';
int monthNum(int m) => (m + 3) % 12 + 1;
String monthLabel(int m) => '${gradeLabel(m)} ${monthNum(m)}月';

class Univ {
  final String name;
  final double border; // ゲーム内のボーダー偏差値
  final String? kawai; // 河合塾の冠模試名
  final String? sundai; // 駿台の冠模試名
  const Univ(this.name, this.border, {this.kawai, this.sundai});
}

const univs = [
  Univ('東京大学', 72, kawai: '東大入試オープン', sundai: '東大入試実戦模試'),
  Univ('京都大学', 70, kawai: '京大入試オープン', sundai: '京大入試実戦模試'),
  Univ('一橋大学', 68, kawai: '一橋大入試オープン'),
  Univ('東京科学大学', 67, kawai: '東京科学大入試オープン'),
  Univ('大阪大学', 66, kawai: '阪大入試オープン'),
  Univ('名古屋大学', 64, kawai: '名大入試オープン'),
  Univ('東北大学', 63, kawai: '東北大入試オープン'),
  Univ('九州大学', 63, kawai: '九大入試オープン'),
  Univ('北海道大学', 62, kawai: '北大入試オープン'),
  Univ('早稲田大学', 67),
  Univ('慶應義塾大学', 67),
  Univ('地方国公立大学', 55),
  Univ('MARCH・関関同立', 60),
];

Univ univByName(String n) => univs.firstWhere((u) => u.name == n, orElse: () => univs.first);

enum ExamType { kyote, kijutsu, kanmuri, honbanKyote, honbanNiji, happyo }

class ExamDef {
  final String org; // 河合塾 / 駿台 / 大学入試センター / 大学
  final String name;
  final ExamType type;
  const ExamDef(this.org, this.name, this.type);
  int get maxScore => switch (type) {
        ExamType.kyote || ExamType.honbanKyote => 900,
        ExamType.kijutsu => 800,
        ExamType.kanmuri || ExamType.honbanNiji => 500,
        ExamType.happyo => 0,
      };
  String get typeLabel => switch (type) {
        ExamType.kyote => '共テ模試',
        ExamType.kijutsu => '記述模試',
        ExamType.kanmuri => '冠模試',
        ExamType.honbanKyote => '本番',
        ExamType.honbanNiji => '本番',
        ExamType.happyo => '合格発表',
      };
}

/// 月ごとの模試（おおよその時期）
List<ExamDef> examsFor(int m, Univ u) {
  final g = m ~/ 12 + 1, mo = monthNum(m);
  final l = <ExamDef>[];
  if (g <= 2) {
    if ([5, 8, 10].contains(mo)) l.add(ExamDef('河合塾', '全統高$g模試', ExamType.kijutsu));
    if (mo == 1) l.add(ExamDef('河合塾', '全統高$g共通テスト模試', ExamType.kyote));
    if (g == 2 && mo == 11) l.add(const ExamDef('駿台', '高2駿台全国模試', ExamType.kijutsu));
    return l;
  }
  switch (mo) {
    case 5:
      l.add(const ExamDef('河合塾', '第1回全統共通テスト模試', ExamType.kyote));
      l.add(const ExamDef('河合塾', '第1回全統記述模試', ExamType.kijutsu));
    case 6:
      l.add(const ExamDef('駿台', '第1回駿台全国模試', ExamType.kijutsu));
      l.add(const ExamDef('駿台', '第1回駿台共通テスト模試', ExamType.kyote));
    case 8:
      l.add(const ExamDef('河合塾', '第2回全統共通テスト模試', ExamType.kyote));
      l.add(const ExamDef('河合塾', '第2回全統記述模試', ExamType.kijutsu));
      if (u.kawai != null) l.add(ExamDef('河合塾', '第1回${u.kawai}', ExamType.kanmuri));
      if (u.sundai != null) l.add(ExamDef('駿台', '第1回${u.sundai}', ExamType.kanmuri));
    case 9:
      l.add(const ExamDef('駿台', '第2回駿台共通テスト模試', ExamType.kyote));
    case 10:
      l.add(const ExamDef('河合塾', '第3回全統共通テスト模試', ExamType.kyote));
      l.add(const ExamDef('河合塾', '第3回全統記述模試', ExamType.kijutsu));
      l.add(const ExamDef('駿台', '第2回駿台全国模試', ExamType.kijutsu));
    case 11:
      if (u.kawai != null) l.add(ExamDef('河合塾', '第2回${u.kawai}', ExamType.kanmuri));
      if (u.sundai != null) l.add(ExamDef('駿台', '第2回${u.sundai}', ExamType.kanmuri));
    case 12:
      l.add(const ExamDef('河合塾', '全統プレ共通テスト', ExamType.kyote));
      l.add(const ExamDef('駿台', '共通テストプレテスト', ExamType.kyote));
    case 1:
      l.add(const ExamDef('大学入試センター', '大学入学共通テスト', ExamType.honbanKyote));
    case 2:
      l.add(ExamDef(u.name, '個別学力試験（二次）', ExamType.honbanNiji));
    case 3:
      l.add(ExamDef(u.name, '合格発表', ExamType.happyo));
  }
  return l;
}

class ExamResult {
  final int month;
  final String org, name;
  final ExamType type;
  final int score, max;
  final double dev;
  final Map<String, double> subDev;
  final int judge; // 0=E … 4=A（合格発表は 1=合格 0=不合格）
  final String univ;
  ExamResult({required this.month, required this.org, required this.name, required this.type, required this.score, required this.max, required this.dev, required this.subDev, required this.judge, required this.univ});

  Map toJson() => {'m': month, 'o': org, 'n': name, 't': type.index, 's': score, 'x': max, 'd': dev, 'sd': subDev, 'j': judge, 'u': univ};
  factory ExamResult.fromJson(Map j) => ExamResult(
        month: j['m'],
        org: j['o'],
        name: j['n'],
        type: ExamType.values[j['t']],
        score: j['s'],
        max: j['x'],
        dev: (j['d'] as num).toDouble(),
        subDev: (j['sd'] as Map).map((k, v) => MapEntry(k.toString(), (v as num).toDouble())),
        judge: j['j'],
        univ: j['u'] ?? '',
      );
}

/// 結果＋演出用の情報
class ExamOutcome {
  final ExamDef def;
  final ExamResult result;
  final int hold; // 保留の色 0白 1青 2緑 3赤 4金 5虹
  final bool kakuhen; // 確変突入
  final bool superKakuhen; // 超確変（3か月・伸び×2.0）
  final bool freeze;
  final double prevDev;
  final int prevJudge;
  final int chanceLevel; // この模試に持ち込んだ期待度レベル（0〜6）
  ExamOutcome(this.def, this.result, this.hold, this.kakuhen, this.freeze, this.prevDev, this.prevJudge, {this.superKakuhen = false, this.chanceLevel = 0});
}

/// 期待度：正解するとたまり、次の模試の保留・確変の抽選に効く。
/// レベルは保留の色と同じ並び（0白 1青 2緑 3赤 4金 5ゼブラ 6虹＝確変確定）。
const chanceSteps = [0, 5, 12, 20, 30, 42, 56];
const chanceMax = 60;
const chanceNames = ['通常', 'チャンス?', 'チャンス!', '熱い!!', '激アツ!!!', 'ゼブラ!?', '確変確定!!'];
int chanceLevelOf(int pts) {
  var l = 0;
  for (var i = 0; i < chanceSteps.length; i++) {
    if (pts >= chanceSteps[i]) l = i;
  }
  return l;
}

/// 正解1問で入る期待度（コンボ中は多め）
int chanceGainFor(int combo) => combo >= 10 ? 3 : (combo >= 5 ? 2 : 1);

class Growth {
  static final Growth i = Growth._();
  Growth._();
  late SharedPreferences _p;
  final _rng = Random();

  bool started = false;
  String name = 'あなた';
  String target = univs.first.name;
  int month = 0;
  int answered = 0; // 現在の月に解いた数（10で次の月）
  int pendingMonths = 0;
  int kakuhen = 0; // 確変の残り月数
  double kakuhenMult = 1.5; // 確変中の伸び倍率（超確変は2.0）
  int chance = 0; // 次の模試までにためた期待度ポイント
  int get chanceLevel => chanceLevelOf(chance);
  Map<String, double> ability = {for (final c in categories) c: 30};
  Map<String, double> gainThisMonth = {for (final c in categories) c: 0};
  final List<ExamResult> history = [];
  bool finished = false;
  bool? passed;

  Univ get univ => univByName(target);

  Future<void> init(SharedPreferences p) async {
    _p = p;
    final raw = p.getString('growth');
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map;
      started = j['started'] ?? false;
      name = j['name'] ?? 'あなた';
      target = j['target'] ?? univs.first.name;
      month = j['month'] ?? 0;
      answered = j['answered'] ?? 0;
      pendingMonths = j['pending'] ?? 0;
      kakuhen = j['kakuhen'] ?? 0;
      kakuhenMult = (j['kmult'] as num?)?.toDouble() ?? 1.5;
      chance = j['chance'] ?? 0;
      ability = (j['ability'] as Map).map((k, v) => MapEntry(k.toString(), (v as num).toDouble()));
      gainThisMonth = ((j['gain'] as Map?) ?? {}).map((k, v) => MapEntry(k.toString(), (v as num).toDouble()));
      for (final c in categories) {
        ability.putIfAbsent(c, () => 30);
        gainThisMonth.putIfAbsent(c, () => 0);
      }
      history
        ..clear()
        ..addAll(((j['history'] as List?) ?? []).map((e) => ExamResult.fromJson(e as Map)));
      finished = j['finished'] ?? false;
      passed = j['passed'];
    } catch (_) {}
  }

  void save() => _p.setString(
      'growth',
      jsonEncode({
        'started': started,
        'name': name,
        'target': target,
        'month': month,
        'answered': answered,
        'pending': pendingMonths,
        'kakuhen': kakuhen,
        'kmult': kakuhenMult,
        'chance': chance,
        'ability': ability,
        'gain': gainThisMonth,
        'history': history.map((e) => e.toJson()).toList(),
        'finished': finished,
        'passed': passed,
      }));

  void start(String n, String t) {
    started = true;
    name = n.trim().isEmpty ? 'あなた' : n.trim();
    target = t;
    month = 0;
    answered = 0;
    pendingMonths = 0;
    kakuhen = 0;
    kakuhenMult = 1.5;
    chance = 0;
    ability = {for (final c in categories) c: 30};
    gainThisMonth = {for (final c in categories) c: 0};
    history.clear();
    finished = false;
    passed = null;
    save();
  }

  /// 1問解くたびに呼ぶ。combo は今の正解を含めた連続正解数。
  void onAnswer(String category, bool ok, {int combo = 0}) {
    if (!started || finished) return;
    if (ok) chance = min(chanceMax, chance + chanceGainFor(combo));
    final mult = kakuhen > 0 ? kakuhenMult : 1.0;
    final g = (ok ? .6 : .15) * mult;
    if (categories.contains(category)) {
      _gain(category, g);
    } else {
      for (final c in categories) {
        _gain(c, g / categories.length);
      }
    }
    answered++;
    if (answered >= qPerMonth && month + pendingMonths < totalMonths - 1) {
      answered = 0;
      pendingMonths++;
    }
    save();
  }

  void _gain(String c, double g) {
    ability[c] = min(160, ability[c]! + g);
    gainThisMonth[c] = (gainThisMonth[c] ?? 0) + g;
  }

  /// 同学年の平均的な学力（時間とともに伸びる）
  double cohort(int m) => 30 + 1.5 * m;

  double subjectDev(String c, int m, {double noise = 0}) => (50 + (ability[c]! - cohort(m)) * .6 + noise).clamp(25, 85).toDouble();

  /// 今の実力（模試ではない推定値）
  Map<String, double> get currentDevs => {for (final c in categories) c: subjectDev(c, month)};
  double get currentTotal => currentDevs.values.reduce((a, b) => a + b) / categories.length;

  double get lastDev => history.where((h) => h.type != ExamType.happyo).isEmpty ? 50 : history.lastWhere((h) => h.type != ExamType.happyo).dev;
  int get lastJudge => history.where((h) => h.type != ExamType.happyo).isEmpty ? judge(50) : history.lastWhere((h) => h.type != ExamType.happyo).judge;

  int judge(double dev) {
    final d = dev - univ.border;
    return d >= 0 ? 4 : d >= -3 ? 3 : d >= -6 ? 2 : d >= -9 ? 1 : 0;
  }

  double _gauss() {
    final u = 1 - _rng.nextDouble(), v = _rng.nextDouble();
    return sqrt(-2 * log(u)) * cos(2 * pi * v);
  }

  /// 1か月進める。その月の模試の結果リストを返す。
  List<ExamOutcome> advanceMonth() {
    pendingMonths--;
    month++;
    // 授業・自習による自然な伸び
    for (final c in categories) {
      ability[c] = ability[c]! + 1.1;
    }
    final outs = <ExamOutcome>[];
    final lv = chanceLevel; // 同じ月の模試には同じ期待度で抽選する
    for (final def in examsFor(month, univ)) {
      outs.add(_takeExam(def, lv));
    }
    if (outs.isNotEmpty) chance = 0; // 模試で使い切る
    if (kakuhen > 0) kakuhen--;
    if (kakuhen == 0) kakuhenMult = 1.5;
    for (final o in outs) {
      if (o.superKakuhen) {
        kakuhen = max(kakuhen, 3);
        kakuhenMult = 2.0;
      } else if (o.kakuhen) {
        kakuhen = max(kakuhen, 2);
      }
    }
    gainThisMonth = {for (final c in categories) c: 0};
    if (month >= totalMonths - 1) finished = true;
    save();
    return outs;
  }

  ExamOutcome _takeExam(ExamDef def, int lv) {
    final prevDev = lastDev, prevJudge = lastJudge;
    final luck = kakuhen > 0 ? 1.5 : 0.0;
    if (def.type == ExamType.happyo) {
      // 共テ本番と二次本番の偏差値から合否
      final k = history.where((h) => h.type == ExamType.honbanKyote).map((h) => h.dev);
      final n = history.where((h) => h.type == ExamType.honbanNiji).map((h) => h.dev);
      final d = ((k.isEmpty ? currentTotal : k.last) * .4 + (n.isEmpty ? currentTotal : n.last) * .6);
      final p = 1 / (1 + exp(-(d - univ.border + 1) / 2));
      final ok = _rng.nextDouble() < p;
      passed = ok;
      final r = ExamResult(month: month, org: def.org, name: def.name, type: def.type, score: (p * 100).round(), max: 100, dev: d, subDev: {}, judge: ok ? 1 : 0, univ: univ.name);
      history.add(r);
      // 合否は実力だけで決まる。期待度は保留の色（見た目）にだけ効く
      final hold = ok ? (p < .5 ? 5 : 4) : min(3, max(_rng.nextDouble() < .4 ? 3 : 1, lv ~/ 2));
      return ExamOutcome(def, r, hold, false, ok && _rng.nextDouble() < .5, prevDev, prevJudge, chanceLevel: lv);
    }
    final sub = <String, double>{};
    for (final c in categories) {
      sub[c] = subjectDev(c, month, noise: _gauss() * 2.5 + luck);
    }
    double dev;
    if (def.type == ExamType.kyote || def.type == ExamType.honbanKyote) {
      dev = sub.values.reduce((a, b) => a + b) / sub.length;
    } else {
      dev = (sub['英語']! * 1.2 + sub['国語']! + (sub['社会']! + sub['理科']!) / 2) / 3.2;
      if (def.type == ExamType.kanmuri || def.type == ExamType.honbanNiji) dev -= 1.0; // 受験者層が厚い
    }
    dev = (dev + _gauss() * 1.0).clamp(25, 85).toDouble();
    final rateShift = switch (def.type) { ExamType.kijutsu => -.08, ExamType.kanmuri || ExamType.honbanNiji => -.15, _ => 0.0 };
    final rate = (.5 + (dev - 50) * .016 + rateShift + _gauss() * .015).clamp(.12, .97);
    final score = (def.maxScore * rate).round();
    final j = judge(dev);
    final r = ExamResult(month: month, org: def.org, name: def.name, type: def.type, score: score, max: def.maxScore, dev: double.parse(dev.toStringAsFixed(1)), subDev: sub, judge: j, univ: univ.name);
    history.add(r);
    // ---- 確変抽選：ためた期待度で当たりやすくなる（虹＝確定） ----
    final up = j - prevJudge;
    const base = [.03, .08, .15, .25, .40, .60, 1.0];
    final pK = lv >= 6 ? 1.0 : min(.9, base[lv] + (j == 4 ? .15 : 0) + (up >= 2 ? .10 : 0));
    final kakuhenIn = _rng.nextDouble() < pK;
    // 超確変：期待度が高いほど出やすい
    final superIn = kakuhenIn && _rng.nextDouble() < (lv >= 6 ? .6 : lv == 5 ? .45 : lv == 4 ? .25 : .1);
    // ---- 保留の色：期待度が土台、確変ならほぼ金以上。たまにガセ ----
    int hold;
    if (kakuhenIn) {
      hold = lv >= 5 || superIn || _rng.nextDouble() < .5 ? 5 : 4;
    } else {
      hold = min(4, max(lv, j >= 3 ? 2 : 0));
      if (_rng.nextDouble() < .3) hold = max(0, hold - 1);
      if (hold == 4 && _rng.nextDouble() < .5) hold = 3; // 金のガセは控えめに
    }
    final freeze = kakuhenIn && _rng.nextDouble() < (superIn ? .6 : .25);
    return ExamOutcome(def, r, hold, kakuhenIn, freeze, prevDev, prevJudge, superKakuhen: superIn, chanceLevel: lv);
  }

  /// 次に模試がある月（なければ null）
  int? get nextExamMonth {
    for (var m = month + 1; m < totalMonths; m++) {
      if (examsFor(m, univ).isNotEmpty) return m;
    }
    return null;
  }
}
