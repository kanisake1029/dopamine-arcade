import 'dart:math';

class Source {
  final String kind; // original / exam / user
  final String? exam; // 例: 2021年度 共通テスト 本試験
  final String? ref; // 例: 第1問 問3
  const Source({this.kind = 'original', this.exam, this.ref});

  factory Source.fromJson(dynamic j) {
    if (j is! Map) return const Source();
    return Source(kind: (j['kind'] ?? 'original').toString(), exam: j['exam']?.toString(), ref: j['ref']?.toString());
  }
  Map<String, dynamic> toJson() => {'kind': kind, if (exam != null) 'exam': exam, if (ref != null) 'ref': ref};

  bool get isExam => kind == 'exam';
  String get label {
    if (isExam) return [exam, ref].whereType<String>().join(' ');
    if (kind == 'user') return 'マイ問題';
    return 'オリジナル';
  }
}

class Question {
  final String id;
  final String type; // choice / term
  final String q;
  final List<String> choices;
  final int answer;
  final String exp;
  final List<String> tags;
  final Source src;
  final String term;
  final String meaning;
  final String note;
  final String pos; // 単語系：各意味の品詞（名,動,形…）

  Question({
    required this.id,
    this.type = 'choice',
    this.q = '',
    this.choices = const [],
    this.answer = 0,
    this.exp = '',
    this.tags = const [],
    this.src = const Source(),
    this.term = '',
    this.meaning = '',
    this.note = '',
    this.pos = '',
  });

  factory Question.fromJson(Map j, String fallbackId) {
    final type = (j['type'] ?? (j.containsKey('term') ? 'term' : 'choice')).toString();
    return Question(
      id: (j['id'] ?? fallbackId).toString(),
      type: type,
      q: (j['q'] ?? '').toString(),
      choices: (j['choices'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      answer: (j['answer'] is int) ? j['answer'] as int : int.tryParse('${j['answer'] ?? 0}') ?? 0,
      exp: (j['exp'] ?? '').toString(),
      tags: (j['tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      src: Source.fromJson(j['src']),
      term: (j['term'] ?? '').toString(),
      meaning: (j['meaning'] ?? '').toString(),
      note: (j['note'] ?? '').toString(),
      pos: (j['pos'] ?? '').toString(),
    );
  }

  bool get isValid => type == 'term' ? term.isNotEmpty && meaning.isNotEmpty : q.isNotEmpty && choices.length >= 2 && answer >= 0 && answer < choices.length;
}

class Deck {
  final String id;
  final String name;
  final String termMode; // forward / both
  final List<Question> questions;
  Deck({required this.id, required this.name, this.termMode = 'forward', required this.questions});
}

class Subject {
  final String id;
  final String name;
  final String short;
  final String color;
  final String category;
  final String font; // sans / serif
  final List<Deck> decks;
  final bool imported;
  Subject({required this.id, required this.name, required this.short, required this.color, required this.category, required this.font, required this.decks, this.imported = false});

  factory Subject.fromJson(Map j, {bool imported = false}) {
    final id = (j['id'] ?? 'sub${DateTime.now().millisecondsSinceEpoch}').toString();
    final decks = <Deck>[];
    final dl = (j['decks'] as List?) ?? const [];
    for (var di = 0; di < dl.length; di++) {
      final d = dl[di] as Map;
      final did = (d['id'] ?? '${id}_$di').toString();
      final qs = <Question>[];
      final ql = (d['questions'] as List?) ?? const [];
      for (var qi = 0; qi < ql.length; qi++) {
        final q = Question.fromJson(ql[qi] as Map, '${did}_$qi');
        if (q.isValid) qs.add(q);
      }
      decks.add(Deck(id: did, name: (d['name'] ?? 'デッキ${di + 1}').toString(), termMode: (d['termMode'] ?? 'forward').toString(), questions: qs));
    }
    final name = (j['name'] ?? id).toString();
    return Subject(
      id: id,
      name: name,
      short: (j['short'] ?? (name.length > 3 ? name.substring(0, 3) : name)).toString(),
      color: (j['color'] ?? '#607D8B').toString(),
      category: (j['category'] ?? 'その他').toString(),
      font: (j['font'] ?? 'sans').toString(),
      decks: decks,
      imported: imported,
    );
  }

  List<Question> get all => [for (final d in decks) ...d.questions];
}

/// 出題用に整形した1問
class QuizItem {
  final Question q;
  final String deckName;
  final String prompt;
  final String? promptTerm; // 単語系：大きく表示する語
  final List<String> options;
  final int correct;
  final String exp;
  final List<Question>? optQs; // 単語系：各選択肢がどの語のものか（解答後に全選択肢の意味を見せる）
  QuizItem({required this.q, required this.deckName, required this.prompt, this.promptTerm, required this.options, required this.correct, required this.exp, this.optQs});
}

/// 訳語を「品詞つきの意味」に分ける。pos は meaning を「・」で区切った各意味の品詞（名,動,…）
List<(String, String)> senses(Question q) {
  final parts = q.meaning.split('・');
  final ps = q.pos.isEmpty ? const <String>[] : q.pos.split(',');
  return [for (var i = 0; i < parts.length; i++) (i < ps.length ? ps[i] : '', parts[i])];
}

final _rng = Random();

List<T> shuffled<T>(Iterable<T> it) {
  final l = it.toList();
  l.shuffle(_rng);
  return l;
}

QuizItem buildItem(Question q, Deck deck, String subjectName) {
  if (q.type == 'term') {
    final reverse = deck.termMode == 'both' && _rng.nextBool();
    final pool = deck.questions.where((x) => x.type == 'term' && x.id != q.id);
    String key(Question x) => reverse ? x.term : x.meaning;
    final seen = <String>{key(q)};
    final wrongQs = shuffled(pool).where((x) => seen.add(key(x))).take(3).toList();
    final right = key(q);
    final optQs = shuffled([q, ...wrongQs]);
    final opts = [for (final x in optQs) key(x)];
    final exp = '${q.term}：${q.meaning}${q.note.isNotEmpty ? '\n${q.note}' : ''}';
    return QuizItem(
      q: q,
      deckName: deck.name,
      prompt: reverse ? 'この意味を表すのは？' : 'この語の意味は？',
      promptTerm: reverse ? q.meaning : q.term,
      options: opts,
      correct: opts.indexOf(right),
      exp: exp,
      optQs: optQs,
    );
  }
  final right = q.choices[q.answer];
  final opts = shuffled(q.choices);
  return QuizItem(q: q, deckName: deck.name, prompt: q.q, options: opts, correct: opts.indexOf(right), exp: q.exp);
}
