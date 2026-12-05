import re,json,collections
NOUN_I=r'(違い|争い|扱い|願い|疑い|災い|狙い|誓い|勢い|幸い|思い|間違い|合い|行い|使い|振る舞い|ふるまい|住まい|装い|付き合い|手伝い|戦い|におい|味わい|祝い|迷い|笑い|払い|はらい|しかめっ面|お辞儀|出会い|お見舞い|見合い|商い|類い|せい|ため|あくび|くしゃみ|つまずき|ひっかき傷|いたずら|はけ口|ごみ|わな|うわさ|ことわざ|ちらっと見ること|たる|ぜいたく|まね|ため息|うなずき|あいさつ|ふり|しみ|かすみ|ぶらんこ|呪い)$'
def pos(s):
    if s in ('〜によって','〜に関係なく'): return '前' if s=='〜によって' else '副'
    if s in ('かんしゃく','こぶ','ごちそう','干ばつ','標的','目的'): return '名'
    if s in ('単なる','時間を守る','目立つ','次第である','死ぬ運命にある','融通の利く'): return '形'
    if re.search(r'(のある|がある|できる)$',s) and s not in ('〜する余裕がある','〜のおかげである','〜の根底にある'): return '形'
    if s.startswith('〜') and re.search(r'(で|に|して|対して|経由で|対)$',s): return '前'
    if re.search(r'(ず|ずに)$',s): return '副'
    if s in ('やや','いくぶん','結局は','前へ','外へ','海外へ','同様に','同時に','ついに','徐々に','全体的に','暗に'): return '副'
    if re.search(r'[ァ-ヶー]$',s): return '名'
    if re.search(NOUN_I,s): return '名'
    if re.search(r'(な|の|て|で|た|ている|的|ない|しい|い)$',s): return '形'
    if re.search(r'に$',s): return '副'
    if re.search(r'(する|させる|れる|る|う|く|ぐ|す|つ|ぬ|ぶ|む)$',s): return '動'
    return '名'
if __name__=='__main__':
    j=json.load(open('assets/data/eitango.json',encoding='utf8'))
    out=collections.defaultdict(list)
    for d in j['decks']:
        for q in d['questions']:
            for s in q['meaning'].split('・'):
                out[pos(s)].append(s)
    for k,v in out.items(): print(k,len(v))
    print('副',out['副']); print('前',out['前'])
    print('形 kana-i',[s for s in out['形'] if s.endswith('い')][:400])
