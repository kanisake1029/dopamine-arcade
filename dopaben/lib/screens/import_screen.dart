import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../fx.dart';
import '../repo.dart';
import '../theme.dart';

const _sample = '''{
  "subject": "rinri",
  "deck": "2021年度 共通テスト 本試験",
  "questions": [
    {
      "q": "問題文",
      "choices": ["選択肢1", "選択肢2", "選択肢3", "選択肢4"],
      "answer": 0,
      "exp": "解説",
      "src": {"kind": "exam", "exam": "2021年度 共通テスト 本試験 倫理", "ref": "第1問 問3"}
    }
  ]
}''';

class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});
  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final ctl = TextEditingController();
  String? msg;
  bool err = false;

  void _import() {
    try {
      final m = Repo.i.importJson(ctl.text);
      setState(() {
        msg = m;
        err = false;
      });
      ctl.clear();
      Sfx.play('levelup');
      Hap.great();
    } catch (e) {
      setState(() {
        msg = '$e';
        err = true;
      });
      Sfx.play('buzzer');
      Hap.bad();
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = Repo.i.importLabels;
    return Scaffold(
      appBar: AppBar(title: Text('問題を追加', style: T.body(18, color: Colors.white, w: FontWeight.w700))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('過去問や自作問題をJSON形式で貼り付けて追加できます。既存の科目（rinri, eitango, eibunpo, kagaku, kobuntango, kotenbunpo, kanbun, eijukugo）に追加するか、新しい科目を作れます。',
            style: T.body(13, color: Colors.white70)),
        const SizedBox(height: 12),
        TextField(
          controller: ctl,
          maxLines: 10,
          minLines: 6,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Colors.white),
          decoration: InputDecoration(
            hintText: 'ここにJSONを貼り付け',
            filled: true,
            fillColor: C.panel,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)),
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () async {
                final d = await Clipboard.getData('text/plain');
                if (d?.text != null) setState(() => ctl.text = d!.text!);
              },
              child: const Text('クリップボードから貼り付け'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: FilledButton(onPressed: _import, child: const Text('追加する'))),
        ]),
        if (msg != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(msg!, style: T.body(14, color: err ? C.red : C.green, w: FontWeight.w700)),
          ),
        const SizedBox(height: 20),
        Text('形式（例）', style: T.body(14, color: Colors.white, w: FontWeight.w700)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(10), border: Border.all(color: C.line)),
          child: SelectableText(_sample, style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: Colors.white70, height: 1.5)),
        ),
        const SizedBox(height: 6),
        Text('・answer は正解の選択肢の番号（0始まり）\n・src.kind を "exam" にすると「過去問のみ」モードで出題され、出典が表示されます\n・単語形式は {"type":"term","term":"abandon","meaning":"捨てる"} で、選択肢は自動生成',
            style: T.body(12, color: C.dim)),
        if (labels.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('追加済み', style: T.body(14, color: Colors.white, w: FontWeight.w700)),
          for (var i = 0; i < labels.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(labels[i], style: T.body(13, color: Colors.white70)),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, color: C.dim),
                onPressed: () async {
                  await Repo.i.removeImport(i);
                  setState(() {});
                },
              ),
            ),
        ],
      ]),
    );
  }
}
