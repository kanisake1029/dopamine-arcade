import json,sys,collections
sys.path.insert(0,'tool/t1900')
from pos import pos
base='tool/t1900/'
words=[l.rstrip('\n').split('\t')[1] for l in open(base+'words.tsv',encoding='utf8')]
means=[]
for f in ['m1','m2','m3','m4','m5']:
    means+=open(base+f+'.txt',encoding='utf8').read().splitlines()
assert len(words)==1900==len(means),(len(words),len(means))
decks=[]
for s in range(19):
    qs=[]
    for i in range(s*100,(s+1)*100):
        qs.append({'type':'term','term':words[i],'meaning':means[i],'note':f'No.{i+1}','pos':','.join(pos(x) for x in means[i].split('・')),
                   'id':f't1900_{i+1:04d}','src':{'kind':'original'}})
    c=collections.Counter(q['meaning'] for q in qs)
    d=[k for k,v in c.items() if v>1]
    if d: print('dup in stage',s+1,d)
    decks.append({'id':f't1900_s{s+1:02d}','name':f'STAGE {s+1}（{s*100+1}〜{s*100+100}）','questions':qs})
j={'id':'eitango','name':'英単語','short':'英単','color':'#2f7bff','category':'英語','font':'sans','decks':decks}
for dk in decks: dk['termMode']='both'
json.dump(j,open('assets/data/eitango.json','w',encoding='utf8'),ensure_ascii=False,indent=1)
print('ok')
