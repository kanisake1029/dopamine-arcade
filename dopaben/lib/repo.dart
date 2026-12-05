import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fx.dart';
import 'growth.dart';
import 'models.dart';

class QStat {
  int seen, correct, wrong;
  bool lastOk;
  QStat({this.seen = 0, this.correct = 0, this.wrong = 0, this.lastOk = true});
  factory QStat.fromJson(Map j) => QStat(seen: j['s'] ?? 0, correct: j['c'] ?? 0, wrong: j['w'] ?? 0, lastOk: j['l'] ?? true);
  Map toJson() => {'s': seen, 'c': correct, 'w': wrong, 'l': lastOk};
  bool get weak => seen > 0 && (!lastOk || wrong > correct);
  bool get mastered => correct >= 2 && lastOk;
}

/// データ読み込み・学習記録・インポート
class Repo {
  static final Repo i = Repo._();
  Repo._();

  static const builtin = ['eitango', 'eijukugo', 'eibunpo', 'rinri', 'kagaku', 'kobuntango', 'kotenbunpo', 'kanbun'];

  late SharedPreferences _p;
  final List<Subject> subjects = [];
  Map<String, QStat> stats = {};
  List<Map> _imports = [];

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    Settings.sound = _p.getBool('sound') ?? true;
    Settings.vib = _p.getBool('vib') ?? true;
    Settings.timer = _p.getBool('timer') ?? true;
    Settings.autoNext = _p.getBool('autoNext') ?? true;
    try {
      final raw = jsonDecode(_p.getString('stats') ?? '{}') as Map;
      stats = raw.map((k, v) => MapEntry(k.toString(), QStat.fromJson(v as Map)));
    } catch (_) {}
    try {
      _imports = (jsonDecode(_p.getString('imports') ?? '[]') as List).cast<Map>();
    } catch (_) {}
    await Growth.i.init(_p);
    await reload();
  }

  Future<void> reload() async {
    subjects.clear();
    for (final id in builtin) {
      final s = await rootBundle.loadString('assets/data/$id.json');
      subjects.add(Subject.fromJson(jsonDecode(s) as Map));
    }
    for (final imp in _imports) {
      _applyImport(imp);
    }
  }

  void saveSettings() {
    _p.setBool('sound', Settings.sound);
    _p.setBool('vib', Settings.vib);
    _p.setBool('timer', Settings.timer);
    _p.setBool('autoNext', Settings.autoNext);
  }

  // ---------------- 学習記録 ----------------
  QStat stat(String qid) => stats[qid] ?? QStat();

  void record(String qid, bool ok) {
    final s = stats.putIfAbsent(qid, () => QStat());
    s.seen++;
    ok ? s.correct++ : s.wrong++;
    s.lastOk = ok;
    _p.setString('stats', jsonEncode(stats.map((k, v) => MapEntry(k, v.toJson()))));
    // 日別カウント・連続日数
    final today = _day(DateTime.now());
    final last = _p.getString('lastDay');
    if (last != today) {
      final y = _day(DateTime.now().subtract(const Duration(days: 1)));
      _p.setInt('streak', last == y ? (_p.getInt('streak') ?? 0) + 1 : 1);
      _p.setString('lastDay', today);
      _p.setInt('todayCount', 0);
    }
    _p.setInt('todayCount', (_p.getInt('todayCount') ?? 0) + 1);
    _p.setInt('totalAns', (_p.getInt('totalAns') ?? 0) + 1);
    if (ok) _p.setInt('totalOk', (_p.getInt('totalOk') ?? 0) + 1);
  }

  String _day(DateTime d) => '${d.year}-${d.month}-${d.day}';
  int get streak {
    final last = _p.getString('lastDay');
    final ok = last == _day(DateTime.now()) || last == _day(DateTime.now().subtract(const Duration(days: 1)));
    return ok ? (_p.getInt('streak') ?? 0) : 0;
  }

  int get todayCount => _p.getString('lastDay') == _day(DateTime.now()) ? (_p.getInt('todayCount') ?? 0) : 0;
  int get totalAns => _p.getInt('totalAns') ?? 0;
  int get totalOk => _p.getInt('totalOk') ?? 0;

  /// 科目ごとに選んだ出題範囲（デッキID）を覚えておく
  List<String>? deckSel(String sid) => _p.getStringList('sel_$sid');
  void setDeckSel(String sid, Iterable<String> ids) => _p.setStringList('sel_$sid', ids.toList());

  double? best(String sid) => _p.getDouble('best_$sid');
  bool updateBest(String sid, double dev) {
    final b = best(sid);
    if (b == null || dev > b) {
      _p.setDouble('best_$sid', dev);
      return true;
    }
    return false;
  }

  double mastery(Iterable<Question> qs) {
    final l = qs.toList();
    if (l.isEmpty) return 0;
    return l.where((q) => stat(q.id).mastered).length / l.length;
  }

  // ---------------- インポート ----------------
  /// 受け付ける形式：
  ///  A) 新しい科目まるごと {"id","name","color","decks":[{"name","questions":[...]}]}
  ///  B) 既存科目に追加 {"subject":"rinri","deck":"2021共テ本試","questions":[...]}
  String importJson(String text) {
    final dynamic j;
    try {
      j = jsonDecode(text);
    } catch (e) {
      throw 'JSONの形式が正しくありません（$e）';
    }
    final list = j is List ? j : [j];
    var n = 0;
    for (final item in list) {
      if (item is! Map) throw '科目またはデッキのオブジェクトが必要です';
      final before = subjects.fold<int>(0, (a, s) => a + s.all.length);
      final copy = Map.from(item);
      _applyImport(copy);
      final after = subjects.fold<int>(0, (a, s) => a + s.all.length);
      if (after == before) throw '有効な問題が見つかりませんでした（q / choices / answer、または term / meaning が必要）';
      n += after - before;
      _imports.add(copy);
    }
    _p.setString('imports', jsonEncode(_imports));
    return '$n問を追加しました';
  }

  void _applyImport(Map j) {
    if (j.containsKey('subject') && j.containsKey('questions')) {
      final sid = j['subject'].toString();
      final idx = subjects.indexWhere((s) => s.id == sid);
      final deckName = (j['deck'] ?? '追加問題').toString();
      final did = '${sid}_imp_${deckName.hashCode.abs()}';
      final qs = <Question>[];
      final ql = j['questions'] as List;
      for (var qi = 0; qi < ql.length; qi++) {
        final m = Map.from(ql[qi] as Map);
        m['src'] ??= {'kind': 'user'};
        final q = Question.fromJson(m, '${did}_$qi');
        if (q.isValid) qs.add(q);
      }
      final deck = Deck(id: did, name: deckName, termMode: (j['termMode'] ?? 'forward').toString(), questions: qs);
      if (idx >= 0) {
        subjects[idx].decks.add(deck);
      } else {
        subjects.add(Subject(id: sid, name: (j['name'] ?? sid).toString(), short: sid, color: (j['color'] ?? '#607D8B').toString(), category: 'その他', font: 'sans', decks: [deck], imported: true));
      }
    } else {
      final s = Subject.fromJson(j, imported: true);
      final idx = subjects.indexWhere((x) => x.id == s.id);
      if (idx >= 0) {
        subjects[idx].decks.addAll(s.decks);
      } else {
        subjects.add(s);
      }
    }
  }

  List<String> get importLabels => _imports.map((m) {
    final n = m.containsKey('questions') ? (m['questions'] as List).length : ((m['decks'] as List?) ?? []).fold<int>(0, (a, d) => a + (((d as Map)['questions'] as List?)?.length ?? 0));
    final name = m['deck'] ?? m['name'] ?? m['id'] ?? '?';
    return '${m['subject'] ?? m['id'] ?? ''} / $name（$n問）';
  }).toList();

  Future<void> removeImport(int i) async {
    _imports.removeAt(i);
    _p.setString('imports', jsonEncode(_imports));
    await reload();
  }
}
