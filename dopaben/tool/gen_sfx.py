"""ドパ勉のパチンコ風効果音を合成して assets/sfx/ に書き出す。

  python tool/gen_sfx.py

追加される音:
  pakiin   保留変化（ガラスが割れるような高音のパキーン）
  gakon    スタンプ演出の衝撃音（低音のドン＋金属ノイズ）
  yokoku   予告音（ピロピロッと上がる電子音）
  premium  プレミア演出（鐘のきらめき＋上昇アルペジオ）
  kakuhen  確変突入ジングル（高速アルペジオのファンファーレ）
  gekiatsu 激アツ告知（うなる低音＋キュイーン）
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sfx')
rng = np.random.default_rng(7)


def t_(dur):
    return np.arange(int(SR * dur)) / SR


def env(n, a=.005, r=.2):
    t = np.arange(n) / SR
    e = np.minimum(1, t / max(a, 1e-4))
    rel = np.clip((t[-1] - t) / max(r, 1e-4), 0, 1) if n else e
    return e * rel


def tone(f, dur, kind='sq', vol=.4, a=.004, r=.08, harm=None):
    t = t_(dur)
    ph = 2 * np.pi * np.cumsum(np.broadcast_to(f, t.shape)) / SR
    if kind == 'sq':
        s = np.sign(np.sin(ph)) * .6 + np.sin(ph) * .4
    elif kind == 'saw':
        s = 2 * ((ph / (2 * np.pi)) % 1) - 1
    elif kind == 'bell':
        s = sum(np.sin(ph * m) * w * np.exp(-t * d) for m, w, d in harm or [(1, 1, 3), (2.76, .5, 6), (5.4, .3, 9), (8.9, .15, 14)])
    else:
        s = np.sin(ph)
    return s * env(len(t), a, r) * vol


def mix(length, *parts):
    out = np.zeros(int(SR * length))
    for start, s in parts:
        i = int(start * SR)
        n = min(len(s), len(out) - i)
        if n > 0:
            out[i:i + n] += s[:n]
    return out


def save(name, s):
    s = s / max(1e-6, np.max(np.abs(s))) * .92
    data = (s * 32767).astype('<i2')
    with wave.open(os.path.join(OUT, f'{name}.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(name, round(len(s) / SR, 2), 's')


def pakiin():
    t = t_(.55)
    noise = rng.standard_normal(len(t)) * np.exp(-t * 30) * .5
    hi = tone(np.full(len(t), 2637.0), .55, 'bell', .9, harm=[(1, 1, 7), (1.5, .6, 9), (2.71, .5, 11), (4.2, .3, 15)])
    up = tone(np.linspace(1200, 3200, int(SR * .06)), .06, 'sq', .25, r=.02)
    return mix(.6, (0, up), (.05, hi), (.05, noise))


def gakon():
    t = t_(.7)
    boom = np.sin(2 * np.pi * np.cumsum(90 * np.exp(-t * 6) + 40) / SR) * np.exp(-t * 5)
    clang = tone(np.full(len(t), 420.0), .7, 'bell', .45, harm=[(1, 1, 8), (2.4, .7, 10), (3.9, .5, 14), (6.1, .3, 20)])
    noise = rng.standard_normal(len(t)) * np.exp(-t * 22) * .6
    return np.tanh((boom * 1.2 + clang + noise) * 1.6)


def yokoku():
    notes = [1568, 2093, 1568, 2093, 2637, 3136]
    return mix(.6, *[(i * .07, tone(f, .09, 'sq', .5, r=.03)) for i, f in enumerate(notes)])


def premium():
    arp = [523, 659, 784, 1047, 1319, 1568, 2093, 2637]
    parts = [(i * .06, tone(f, .5, 'bell', .5)) for i, f in enumerate(arp)]
    parts += [(.5 + i * .12, tone(f, 1.2, 'bell', .45)) for i, f in enumerate([2093, 2637, 3136, 4186])]
    t = t_(1.4)
    shimmer = np.sin(2 * np.pi * 3520 * t) * (0.5 + 0.5 * np.sin(2 * np.pi * 18 * t)) * np.exp(-t * 1.5) * .12
    return mix(2.1, *parts, (.4, shimmer))


def kakuhen():
    seq = []
    base = [523, 659, 784, 1047]
    k = 0
    for rep in range(3):
        for f in base:
            seq.append((k * .055, tone(f * (1 + rep * .5 if rep < 2 else 2), .07, 'sq', .35, r=.02)))
            k += 1
    end = k * .055
    chord = sum(tone(f, .9, 'saw', .18, r=.5) for f in [1047, 1319, 1568, 2093])
    bell = tone(2093, 1.0, 'bell', .4)
    return mix(end + 1.1, *seq, (end, chord), (end, bell))


def gekiatsu():
    t = t_(1.2)
    f = 60 + 900 * (t / 1.2) ** 2.2
    growl = tone(f, 1.2, 'saw', .45, a=.05, r=.05)
    wob = np.sin(2 * np.pi * 14 * t) * .3 + .7
    hit = tone(np.full(int(SR * .5), 1760.0), .5, 'bell', .6)
    return mix(1.7, (0, growl * wob), (1.15, hit), (1.15, gakon()[:int(SR * .5)] * .7))


if __name__ == '__main__':
    for name, fn in [('pakiin', pakiin), ('gakon', gakon), ('yokoku', yokoku), ('premium', premium), ('kakuhen', kakuhen), ('gekiatsu', gekiatsu)]:
        save(name, fn())
