/* ============================================================
   FX — ドパガキ演出エンジン（音・振動・画面効果・パーティクル）
   依存なし。両ゲームで共有。
   ============================================================ */
const FX = (() => {
  let ctx = null, master = null, comp = null;
  let muted = false, vibOn = true;
  try { muted = localStorage.getItem('fx_muted') === '1'; vibOn = localStorage.getItem('fx_vib') !== '0'; } catch (e) {}

  /* ---------- Audio core ---------- */
  function ac() {
    if (!ctx) {
      ctx = new (window.AudioContext || window.webkitAudioContext)();
      comp = ctx.createDynamicsCompressor();
      comp.threshold.value = -14; comp.ratio.value = 6;
      master = ctx.createGain();
      master.gain.value = muted ? 0 : 0.55;
      master.connect(comp).connect(ctx.destination);
    }
    if (ctx.state === 'suspended') ctx.resume();
    return ctx;
  }
  function now() { return ac().currentTime; }

  function tone(f, d = 0.15, o = {}) {
    const c = ac();
    const { type = 'square', vol = 0.18, at = 0, slide = 0, attack = 0.004, vibrato = 0, vibRate = 12, detune = 0 } = o;
    const t = c.currentTime + at;
    const osc = c.createOscillator(), g = c.createGain();
    osc.type = type; osc.detune.value = detune;
    osc.frequency.setValueAtTime(f, t);
    if (slide) osc.frequency.exponentialRampToValueAtTime(Math.max(20, f * slide), t + d);
    if (vibrato) {
      const l = c.createOscillator(), lg = c.createGain();
      l.frequency.value = vibRate; lg.gain.value = vibrato;
      l.connect(lg).connect(osc.frequency); l.start(t); l.stop(t + d + 0.05);
    }
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime(vol, t + attack);
    g.gain.exponentialRampToValueAtTime(0.0001, t + d);
    osc.connect(g).connect(master);
    osc.start(t); osc.stop(t + d + 0.05);
  }

  let noiseBuf = null;
  function noise(d = 0.3, o = {}) {
    const c = ac();
    const { vol = 0.25, at = 0, freq = 1200, q = 0.8, type = 'bandpass', sweepTo = 0, attack = 0.005 } = o;
    if (!noiseBuf) {
      noiseBuf = c.createBuffer(1, c.sampleRate * 2, c.sampleRate);
      const ch = noiseBuf.getChannelData(0);
      for (let i = 0; i < ch.length; i++) ch[i] = Math.random() * 2 - 1;
    }
    const t = c.currentTime + at;
    const src = c.createBufferSource(); src.buffer = noiseBuf; src.loop = true;
    const f = c.createBiquadFilter(); f.type = type; f.frequency.setValueAtTime(freq, t); f.Q.value = q;
    if (sweepTo) f.frequency.exponentialRampToValueAtTime(sweepTo, t + d);
    const g = c.createGain();
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime(vol, t + attack);
    g.gain.exponentialRampToValueAtTime(0.0001, t + d);
    src.connect(f).connect(g).connect(master);
    src.start(t, Math.random()); src.stop(t + d + 0.05);
  }

  const PENTA = [0, 2, 4, 7, 9];
  const note = (n) => 440 * Math.pow(2, (n - 9) / 12); // n=0 → C4付近
  const pentaFreq = (step) => note(12 + PENTA[step % 5] + 12 * Math.floor(step / 5));

  /* ---------- Sound library ---------- */
  const S = {
    click() { tone(1400, 0.04, { type: 'square', vol: 0.08 }); },
    tick() { tone(2200, 0.025, { type: 'square', vol: 0.05 }); },
    select() { tone(880, 0.06, { vol: 0.1 }); tone(1320, 0.08, { vol: 0.1, at: 0.05 }); },
    // コンボで音階が上がる正解音
    ding(step = 0) {
      const f = pentaFreq(Math.min(step, 14));
      tone(f, 0.25, { type: 'triangle', vol: 0.28 });
      tone(f * 2, 0.18, { type: 'sine', vol: 0.12, at: 0.03 });
      tone(f * 1.5, 0.3, { type: 'triangle', vol: 0.15, at: 0.08 });
    },
    coin() { tone(988, 0.07, { type: 'square', vol: 0.12 }); tone(1319, 0.25, { type: 'square', vol: 0.12, at: 0.07 }); },
    buzzer() { tone(110, 0.45, { type: 'sawtooth', vol: 0.22 }); tone(116, 0.45, { type: 'sawtooth', vol: 0.18 }); },
    // パチンコ的「キュイン」
    kyuin() {
      tone(600, 0.6, { type: 'sawtooth', vol: 0.16, slide: 4, vibrato: 40, vibRate: 30 });
      tone(900, 0.6, { type: 'square', vol: 0.1, slide: 3.2, vibrato: 30, vibRate: 25, at: 0.02 });
      noise(0.5, { vol: 0.12, freq: 3000, sweepTo: 9000, type: 'highpass' });
    },
    // 激アツ用：無音→ドン
    freeze() { tone(55, 0.9, { type: 'sine', vol: 0.5, slide: 0.5 }); noise(0.4, { vol: 0.35, freq: 200, type: 'lowpass' }); },
    whoosh(d = 0.35) { noise(d, { vol: 0.25, freq: 400, sweepTo: 5000, q: 2 }); },
    swingMiss() { noise(0.25, { vol: 0.2, freq: 2500, sweepTo: 600, q: 1.5 }); },
    bat(power = 1) {
      noise(0.08, { vol: 0.5 * power, freq: 3500, q: 0.6, type: 'highpass' });
      tone(1800, 0.06, { type: 'triangle', vol: 0.3 * power });
      tone(180, 0.15, { type: 'sine', vol: 0.4 * power, slide: 0.5 });
    },
    mitt() { noise(0.09, { vol: 0.4, freq: 600, q: 0.7, type: 'lowpass' }); tone(90, 0.1, { type: 'sine', vol: 0.4 }); },
    crowd(d = 2, vol = 0.22) {
      noise(d, { vol, freq: 900, q: 0.4, attack: 0.25 });
      noise(d * 0.8, { vol: vol * 0.6, freq: 2200, q: 0.6, attack: 0.3 });
    },
    drumroll(d = 1.2) {
      const n = Math.floor(d / 0.05);
      for (let i = 0; i < n; i++) noise(0.05, { vol: 0.12 + 0.2 * (i / n), freq: 250, q: 0.6, at: i * 0.05, type: 'lowpass' });
    },
    heartbeat() { tone(60, 0.12, { type: 'sine', vol: 0.5 }); tone(55, 0.14, { type: 'sine', vol: 0.4, at: 0.16 }); },
    fanfare(level = 1) {
      const base = [0, 4, 7, 12];
      const seq = level >= 3 ? [0, 4, 7, 12, 7, 12, 16, 19, 24] : level === 2 ? [0, 4, 7, 12, 16] : [0, 4, 7, 12];
      seq.forEach((s, i) => {
        tone(note(12 + s), 0.18, { type: 'square', vol: 0.14, at: i * 0.08 });
        tone(note(s), 0.18, { type: 'triangle', vol: 0.12, at: i * 0.08 });
      });
      const end = seq.length * 0.08;
      base.forEach(s => tone(note(24 + s), 0.9, { type: 'sawtooth', vol: 0.06, at: end, vibrato: 6, vibRate: 6 }));
      base.forEach(s => tone(note(12 + s), 0.9, { type: 'square', vol: 0.06, at: end }));
    },
    // 判定ランプがピコピコ回る音
    roulette(i) { tone(1200 + (i % 4) * 200, 0.03, { type: 'square', vol: 0.07 }); },
    levelUp() { [0, 4, 7, 12, 16, 19, 24].forEach((s, i) => tone(note(12 + s), 0.12, { type: 'square', vol: 0.1, at: i * 0.045 })); },
    down() { [7, 4, 0, -5].forEach((s, i) => tone(note(12 + s), 0.12, { type: 'triangle', vol: 0.14, at: i * 0.07 })); },
    countTick(i) { tone(1500 + (i % 3) * 120, 0.02, { type: 'square', vol: 0.04 }); },
  };

  /* ---------- Vibration ---------- */
  const V = {
    tap: [12],
    good: [25],
    great: [30, 40, 30],
    big: [60, 40, 60, 40, 120],
    jackpot: [100, 50, 100, 50, 100, 50, 300],
    bad: [200],
    heartbeat: [40, 120, 60],
  };
  function vib(p) {
    if (!vibOn || !navigator.vibrate) return;
    try { navigator.vibrate(typeof p === 'string' ? V[p] : p); } catch (e) {}
  }

  /* ---------- Screen effects ---------- */
  const style = document.createElement('style');
  style.textContent = `
  .fx-flash{position:fixed;inset:0;pointer-events:none;z-index:9998;opacity:0}
  .fx-pop{position:fixed;left:50%;top:42%;transform:translate(-50%,-50%);z-index:9999;pointer-events:none;
    font-weight:900;white-space:nowrap;text-align:center;line-height:1.05;letter-spacing:.02em;
    font-family:inherit}
  .fx-pop small{display:block;font-size:.38em;margin-top:.2em}
  @keyframes fxPop{0%{transform:translate(-50%,-50%) scale(3.2) rotate(-6deg);opacity:0;filter:blur(8px)}
    12%{transform:translate(-50%,-50%) scale(.92) rotate(2deg);opacity:1;filter:blur(0)}
    18%{transform:translate(-50%,-50%) scale(1.06)}
    24%{transform:translate(-50%,-50%) scale(1)}
    80%{transform:translate(-50%,-50%) scale(1.04);opacity:1}
    100%{transform:translate(-50%,-62%) scale(1.1);opacity:0}}
  @keyframes fxSlide{0%{transform:translate(120%,-50%) skewX(-15deg);opacity:0}
    15%{transform:translate(-50%,-50%) skewX(-15deg);opacity:1}
    80%{transform:translate(-50%,-50%) skewX(-15deg);opacity:1}
    100%{transform:translate(-250%,-50%) skewX(-15deg);opacity:0}}
  .fx-float{position:fixed;z-index:9999;pointer-events:none;font-weight:900;transform:translate(-50%,-50%);
    animation:fxFloat 1s ease-out forwards}
  @keyframes fxFloat{0%{opacity:0;transform:translate(-50%,-30%) scale(.6)}15%{opacity:1;transform:translate(-50%,-60%) scale(1.25)}
    100%{opacity:0;transform:translate(-50%,-220%) scale(1)}}
  .fx-rainbow{background:linear-gradient(90deg,#ff004c,#ff8a00,#ffe600,#2bff00,#00e5ff,#3d5cff,#c300ff,#ff004c);
    background-size:300% 100%;-webkit-background-clip:text;background-clip:text;color:transparent!important;
    animation:fxRb 1s linear infinite;text-shadow:none!important;-webkit-text-stroke:0!important}
  @keyframes fxRb{to{background-position:300% 0}}
  @keyframes fxShake{0%,100%{transform:translate(0,0)}10%{transform:translate(var(--s),calc(var(--s)*-1))}
    20%{transform:translate(calc(var(--s)*-1),var(--s))}30%{transform:translate(var(--s),var(--s))}
    40%{transform:translate(calc(var(--s)*-1),calc(var(--s)*-1))}50%{transform:translate(calc(var(--s)*.6),0)}
    60%{transform:translate(0,calc(var(--s)*.6))}70%{transform:translate(calc(var(--s)*-.4),0)}80%{transform:translate(0,calc(var(--s)*-.3))}}
  .fx-shake{animation:fxShake .45s linear}
  @keyframes fxZoom{0%{transform:scale(1)}30%{transform:scale(1.06)}100%{transform:scale(1)}}
  .fx-zoom{animation:fxZoom .35s ease-out}
  .fx-cutin{position:fixed;left:0;right:0;top:50%;height:120px;transform:translateY(-50%);z-index:9997;pointer-events:none;
    display:flex;align-items:center;justify-content:center;overflow:hidden}
  .fx-cutin::before{content:"";position:absolute;inset:0;background:var(--c);transform:skewY(-4deg);
    box-shadow:0 0 40px var(--c);animation:fxBand 1.4s ease forwards}
  .fx-cutin span{position:relative;font-weight:900;font-size:44px;color:#fff;text-shadow:2px 0 0 #000,-2px 0 0 #000,0 2px 0 #000,0 -2px 0 #000,2px 2px 0 #000,-2px -2px 0 #000,2px -2px 0 #000,-2px 2px 0 #000;
    animation:fxSlideTxt 1.4s ease forwards;white-space:nowrap}
  @keyframes fxBand{0%{transform:skewY(-4deg) scaleY(0)}12%{transform:skewY(-4deg) scaleY(1)}85%{transform:skewY(-4deg) scaleY(1);opacity:1}100%{transform:skewY(-4deg) scaleY(0);opacity:0}}
  @keyframes fxSlideTxt{0%{transform:translateX(100vw)}18%{transform:translateX(0)}82%{transform:translateX(-10px)}100%{transform:translateX(-100vw)}}
  `;
  document.head.appendChild(style);

  function flash(color = '#fff', dur = 250, peak = 0.85) {
    const d = document.createElement('div');
    d.className = 'fx-flash'; d.style.background = color;
    document.body.appendChild(d);
    d.animate([{ opacity: peak }, { opacity: 0 }], { duration: dur, easing: 'ease-out' }).onfinish = () => d.remove();
  }
  // 虹色ストロボ
  function strobe(times = 6, interval = 70) {
    const cols = ['#ff004c', '#ffe600', '#2bff00', '#00e5ff', '#c300ff', '#fff'];
    for (let i = 0; i < times; i++) setTimeout(() => flash(cols[i % cols.length], interval * 1.6, 0.55), i * interval);
  }
  function shake(el = document.body, strength = 8, dur = 450) {
    el.style.setProperty('--s', strength + 'px');
    el.classList.remove('fx-shake'); void el.offsetWidth; el.classList.add('fx-shake');
    el.style.animationDuration = dur + 'ms';
    setTimeout(() => el.classList.remove('fx-shake'), dur);
  }
  function zoom(el) { el.classList.remove('fx-zoom'); void el.offsetWidth; el.classList.add('fx-zoom'); }

  function pop(html, o = {}) {
    const { color = '#fff', size = 56, dur = 1400, rainbow = false, glow = color, slide = false } = o;
    const d = document.createElement('div');
    d.className = 'fx-pop' + (rainbow ? ' fx-rainbow' : '');
    d.innerHTML = html;
    d.style.fontSize = Math.min(size, window.innerWidth / 6.5 * (size / 56)) + 'px';
    d.style.color = color;
    d.style.textShadow = rainbow ? 'none' : `2px 0 0 #000,-2px 0 0 #000,0 2px 0 #000,0 -2px 0 #000,2px 2px 0 #000,-2px -2px 0 #000,2px -2px 0 #000,-2px 2px 0 #000, 0 0 18px ${glow}, 0 0 40px ${glow}`;
    if (rainbow) d.style.filter = 'drop-shadow(0 3px 0 #000) drop-shadow(0 0 12px rgba(255,255,255,.7))';
    d.style.animation = `${slide ? 'fxSlide' : 'fxPop'} ${dur}ms cubic-bezier(.2,.8,.2,1) forwards`;
    document.body.appendChild(d);
    setTimeout(() => d.remove(), dur + 50);
  }
  function cutin(text, color = '#e60033', dur = 1400) {
    const d = document.createElement('div');
    d.className = 'fx-cutin'; d.style.setProperty('--c', color);
    d.innerHTML = `<span>${text}</span>`;
    document.body.appendChild(d);
    setTimeout(() => d.remove(), dur);
  }
  function floatText(text, x, y, color = '#ffe600', size = 26) {
    const d = document.createElement('div');
    d.className = 'fx-float'; d.textContent = text;
    d.style.left = x + 'px'; d.style.top = y + 'px'; d.style.color = color; d.style.fontSize = size + 'px';
    d.style.textShadow = `1px 0 0 #000,-1px 0 0 #000,0 1px 0 #000,0 -1px 0 #000, 0 0 10px ${color}`;
    document.body.appendChild(d);
    setTimeout(() => d.remove(), 1050);
  }

  /* ---------- Particles ---------- */
  const cv = document.createElement('canvas');
  cv.style.cssText = 'position:fixed;inset:0;width:100%;height:100%;pointer-events:none;z-index:9996';
  const g2 = cv.getContext('2d');
  let parts = [], running = false, dpr = 1;
  function resize() { dpr = Math.min(2, window.devicePixelRatio || 1); cv.width = innerWidth * dpr; cv.height = innerHeight * dpr; }
  addEventListener('resize', resize);
  function ensureCanvas() { if (!cv.isConnected) { document.body.appendChild(cv); resize(); } }

  const PALETTES = {
    gold: ['#ffd700', '#ffec80', '#ffb300', '#fff6c8'],
    rainbow: ['#ff004c', '#ff8a00', '#ffe600', '#2bff00', '#00e5ff', '#3d5cff', '#c300ff'],
    blue: ['#4fc3ff', '#9be7ff', '#ffffff'],
    red: ['#ff2d55', '#ff8a8a', '#ffffff'],
    green: ['#4cff8a', '#b8ffd0', '#ffffff'],
  };
  function burst(x, y, o = {}) {
    ensureCanvas();
    const { count = 40, colors = PALETTES.gold, speed = 7, gravity = 0.18, life = 70, shape = 'confetti', size = 6, spread = Math.PI * 2, angle = -Math.PI / 2 } = o;
    const pal = typeof colors === 'string' ? PALETTES[colors] : colors;
    for (let i = 0; i < count; i++) {
      const a = angle + (Math.random() - 0.5) * spread;
      const sp = speed * (0.35 + Math.random() * 0.9);
      parts.push({
        x, y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp, g: gravity,
        life: life * (0.6 + Math.random() * 0.6), max: life, c: pal[(Math.random() * pal.length) | 0],
        s: size * (0.5 + Math.random()), rot: Math.random() * 6, vr: (Math.random() - 0.5) * 0.4, shape,
      });
    }
    if (!running) { running = true; requestAnimationFrame(loop); }
  }
  function fireworks(n = 5, colors = 'rainbow', area = null) {
    for (let i = 0; i < n; i++) setTimeout(() => {
      const x = area ? area.x + Math.random() * area.w : innerWidth * (0.15 + Math.random() * 0.7);
      const y = area ? area.y + Math.random() * area.h : innerHeight * (0.12 + Math.random() * 0.4);
      burst(x, y, { count: 60, colors, speed: 6, gravity: 0.06, shape: 'spark', size: 3, life: 60 });
      tone(200 + Math.random() * 100, 0.3, { type: 'sine', vol: 0.15, slide: 0.4 });
      noise(0.3, { vol: 0.2, freq: 800, type: 'lowpass' });
    }, i * 220);
  }
  function confettiRain(n = 120, colors = 'rainbow') {
    ensureCanvas();
    const pal = typeof colors === 'string' ? PALETTES[colors] : colors;
    for (let i = 0; i < n; i++) parts.push({
      x: Math.random() * innerWidth, y: -20 - Math.random() * innerHeight * 0.6, vx: (Math.random() - 0.5) * 2, vy: 2 + Math.random() * 3,
      g: 0.03, life: 200, max: 200, c: pal[(Math.random() * pal.length) | 0], s: 6 + Math.random() * 6,
      rot: Math.random() * 6, vr: (Math.random() - 0.5) * 0.3, shape: 'confetti',
    });
    if (!running) { running = true; requestAnimationFrame(loop); }
  }
  function loop() {
    g2.setTransform(dpr, 0, 0, dpr, 0, 0);
    g2.clearRect(0, 0, innerWidth, innerHeight);
    parts = parts.filter(p => p.life > 0);
    for (const p of parts) {
      p.vx *= 0.985; p.vy = p.vy * 0.985 + p.g; p.x += p.vx; p.y += p.vy; p.rot += p.vr; p.life--;
      const a = Math.min(1, p.life / (p.max * 0.4));
      g2.globalAlpha = a; g2.fillStyle = p.c;
      if (p.shape === 'spark') {
        g2.shadowBlur = 8; g2.shadowColor = p.c;
        g2.beginPath(); g2.arc(p.x, p.y, p.s, 0, 7); g2.fill();
        g2.shadowBlur = 0;
      } else if (p.shape === 'star') {
        g2.save(); g2.translate(p.x, p.y); g2.rotate(p.rot); star(p.s * 1.6); g2.restore();
      } else {
        g2.save(); g2.translate(p.x, p.y); g2.rotate(p.rot);
        g2.fillRect(-p.s / 2, -p.s / 4, p.s, p.s / 2 * (0.4 + Math.abs(Math.sin(p.rot * 2))));
        g2.restore();
      }
    }
    g2.globalAlpha = 1;
    if (parts.length) requestAnimationFrame(loop); else { running = false; g2.clearRect(0, 0, innerWidth, innerHeight); }
  }
  function star(r) {
    g2.beginPath();
    for (let i = 0; i < 10; i++) { const rr = i % 2 ? r * 0.45 : r; const a = i * Math.PI / 5 - Math.PI / 2; g2.lineTo(Math.cos(a) * rr, Math.sin(a) * rr); }
    g2.closePath(); g2.fill();
  }

  /* ---------- Number roll ---------- */
  function countUp(el, from, to, dur = 600, fmt = (v) => Math.round(v), sound = true) {
    const t0 = performance.now(); let lastTick = 0, i = 0;
    return new Promise(res => {
      function step(t) {
        const k = Math.min(1, (t - t0) / dur);
        const e = 1 - Math.pow(1 - k, 3);
        el.textContent = fmt(from + (to - from) * e);
        if (sound && t - lastTick > 45 && k < 1) { lastTick = t; S.countTick(i++); }
        if (k < 1) requestAnimationFrame(step); else res();
      }
      requestAnimationFrame(step);
    });
  }

  const wait = (ms) => new Promise(r => setTimeout(r, ms));

  function setMuted(m) { muted = m; try { localStorage.setItem('fx_muted', m ? '1' : '0'); } catch (e) {} if (master) master.gain.value = m ? 0 : 0.55; }
  function setVib(v) { vibOn = v; try { localStorage.setItem('fx_vib', v ? '1' : '0'); } catch (e) {} }

  return {
    unlock: ac, tone, noise, S, vib, flash, strobe, shake, zoom, pop, cutin, floatText,
    burst, fireworks, confettiRain, countUp, wait, PALETTES,
    get muted() { return muted; }, setMuted, get vibOn() { return vibOn; }, setVib,
    canVibrate: !!navigator.vibrate,
  };
})();
