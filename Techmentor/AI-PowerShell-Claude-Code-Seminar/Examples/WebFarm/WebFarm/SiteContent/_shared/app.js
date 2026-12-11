/* Dave.AI shared effects. No dependencies. Everything degrades to static content without JS or with reduced motion. */
(() => {
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const css = n => getComputedStyle(document.documentElement).getPropertyValue(n).trim();

  // ---------- backdrop layers ----------
  document.body.insertAdjacentHTML('afterbegin', '<div class="aurora" aria-hidden="true"><i></i><i></i><i></i></div><div class="gridbg" aria-hidden="true"></div><canvas id="fx" aria-hidden="true"></canvas><div class="cursor-glow" aria-hidden="true"></div>');
  const glow = document.querySelector('.cursor-glow');
  let mx = -9999, my = -9999;
  addEventListener('pointermove', e => { mx = e.clientX; my = e.clientY; glow.style.left = mx + 'px'; glow.style.top = my + 'px'; }, { passive: true });

  // ---------- particle network ----------
  const cv = document.getElementById('fx'), ctx = cv.getContext('2d');
  let W, H, pts = [];
  function size() {
    const d = devicePixelRatio || 1; W = innerWidth; H = innerHeight; cv.width = W * d; cv.height = H * d; ctx.setTransform(d, 0, 0, d, 0, 0);
    const n = Math.min(110, Math.round(W * H / 16000));
    pts = Array.from({ length: n }, () => ({ x: Math.random() * W, y: Math.random() * H, vx: (Math.random() - .5) * .35, vy: (Math.random() - .5) * .35, r: Math.random() * 1.6 + .6 }));
  }
  size(); addEventListener('resize', size);
  const c1 = css('--a2') || '#22d3ee', c2 = css('--a1') || '#8b5cf6';
  function frame() {
    ctx.clearRect(0, 0, W, H);
    for (const p of pts) {
      p.x += p.vx; p.y += p.vy;
      if (p.x < 0 || p.x > W) p.vx *= -1; if (p.y < 0 || p.y > H) p.vy *= -1;
      const dx = p.x - mx, dy = p.y - my, d = Math.hypot(dx, dy);
      if (d < 140) { p.x += dx / d * 1.2; p.y += dy / d * 1.2; }
    }
    for (let i = 0; i < pts.length; i++) for (let j = i + 1; j < pts.length; j++) {
      const a = pts[i], b = pts[j], d = Math.hypot(a.x - b.x, a.y - b.y);
      if (d < 130) { ctx.strokeStyle = c2; ctx.globalAlpha = (1 - d / 130) * .35; ctx.lineWidth = .8; ctx.beginPath(); ctx.moveTo(a.x, a.y); ctx.lineTo(b.x, b.y); ctx.stroke(); }
    }
    ctx.globalAlpha = .9; ctx.fillStyle = c1;
    for (const p of pts) { ctx.beginPath(); ctx.arc(p.x, p.y, p.r, 0, 7); ctx.fill(); }
    ctx.globalAlpha = 1;
    if (!reduce) requestAnimationFrame(frame);
  }
  frame();

  // ---------- active nav link ----------
  const here = location.pathname.replace(/index\.html$/, '');
  $$('.nav nav a').forEach(a => { if (a.getAttribute('href').includes('#')) return; const p = new URL(a.href, location.href).pathname.replace(/index\.html$/, ''); if (p === here) a.classList.add('on'); });

  // ---------- reveal on scroll ----------
  const io = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting) { e.target.classList.add('in'); io.unobserve(e.target); } }), { threshold: .12 });
  $$('.reveal').forEach(el => io.observe(el));

  // ---------- counters ----------
  const fmt = (v, dec) => v.toLocaleString(undefined, { minimumFractionDigits: dec, maximumFractionDigits: dec });
  const cio = new IntersectionObserver(es => es.forEach(e => {
    if (!e.isIntersecting) return; cio.unobserve(e.target);
    const el = e.target, to = parseFloat(el.dataset.count), dec = +(el.dataset.dec || 0), pre = el.dataset.pre || '', suf = el.dataset.suf || '';
    if (reduce) { el.textContent = pre + fmt(to, dec) + suf; return; }
    const t0 = performance.now(), dur = 1800;
    const step = t => { const k = Math.min(1, (t - t0) / dur), e2 = 1 - Math.pow(1 - k, 4); el.textContent = pre + fmt(to * e2, dec) + suf; if (k < 1) requestAnimationFrame(step); };
    requestAnimationFrame(step);
  }), { threshold: .4 });
  $$('[data-count]').forEach(el => cio.observe(el));

  // ---------- typed words ----------
  $$('[data-words]').forEach(el => {
    const words = el.dataset.words.split('|'); let w = 0, i = 0, del = false;
    if (reduce) { el.textContent = words[0]; return; }
    const tick = () => {
      const word = words[w];
      el.textContent = word.slice(0, i);
      if (!del && i === word.length) { del = true; return setTimeout(tick, 1700); }
      if (del && i === 0) { del = false; w = (w + 1) % words.length; }
      i += del ? -1 : 1; setTimeout(tick, del ? 38 : 75);
    };
    tick();
  });

  // ---------- 3D tilt ----------
  if (!reduce) $$('[data-tilt]').forEach(el => {
    el.addEventListener('pointermove', e => { const r = el.getBoundingClientRect(), x = (e.clientX - r.left) / r.width - .5, y = (e.clientY - r.top) / r.height - .5; el.style.transform = `perspective(900px) rotateY(${x * 10}deg) rotateX(${-y * 10}deg) translateZ(0)`; });
    el.addEventListener('pointerleave', () => el.style.transform = '');
  });

  // ---------- marquee: duplicate content for a seamless loop ----------
  $$('.marquee .track').forEach(t => t.innerHTML += t.innerHTML);

  // ---------- pricing toggle ----------
  $$('[data-billing]').forEach(btn => btn.addEventListener('click', () => {
    $$('[data-billing]').forEach(b => b.classList.toggle('on', b === btn));
    const yr = btn.dataset.billing === 'year';
    $$('[data-m]').forEach(p => p.textContent = yr ? p.dataset.y : p.dataset.m);
    $$('[data-per]').forEach(p => p.textContent = yr ? '/user/mo, billed yearly' : '/user/mo');
  }));

  // ---------- copy buttons ----------
  $$('pre.code').forEach(pre => {
    const b = document.createElement('button'); b.className = 'copy'; b.textContent = 'Copy';
    b.onclick = async () => { try { await navigator.clipboard.writeText(pre.innerText.replace(/^Copy\n?/, '')); b.textContent = 'Copied ✓'; } catch { b.textContent = 'Select + Ctrl+C'; } setTimeout(() => b.textContent = 'Copy', 1500); };
    pre.prepend(b);
  });

  // ---------- typing terminal ----------
  $$('[data-terminal]').forEach(pre => {
    const script = JSON.parse(pre.dataset.terminal); let li = 0;
    const out = [];
    const render = (partial) => { pre.innerHTML = out.join('\n') + (partial != null ? (out.length ? '\n' : '') + partial + '<span class="typed"></span>' : ''); };
    const next = () => {
      if (li >= script.length) { setTimeout(() => { out.length = 0; li = 0; next(); }, 6000); return; }
      const [kind, text] = script[li++];
      if (kind === 'cmd' && !reduce) {
        let i = 0; const t = setInterval(() => { render('<span class="k">PS&gt;</span> ' + esc(text.slice(0, ++i))); if (i >= text.length) { clearInterval(t); out.push('<span class="k">PS&gt;</span> ' + esc(text)); setTimeout(next, 420); } }, 34);
      } else {
        out.push(kind === 'cmd' ? '<span class="k">PS&gt;</span> ' + esc(text) : kind === 'json' ? hl(text) : `<span class="c">${esc(text)}</span>`);
        render(null); setTimeout(next, kind === 'json' ? 900 : 260);
      }
    };
    next();
  });
  function esc(s) { return s.replace(/[&<>]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' }[c])); }
  function hl(s) { return esc(s).replace(/("[^"]+")(\s*:)/g, '<span class="k">$1</span>$2').replace(/:\s*("[^"]*")/g, ': <span class="s">$1</span>').replace(/:\s*([\d.]+)/g, ': <span class="n">$1</span>'); }

  // ---------- live line chart (simulated metric) ----------
  $$('canvas[data-spark]').forEach(c => {
    const g = c.getContext('2d'), base = +c.dataset.spark || 40, jitter = +(c.dataset.jitter || 12), col = css('--a2') || '#22d3ee', col2 = css('--a1');
    const pts = Array.from({ length: 80 }, () => base + (Math.random() - .5) * jitter);
    const label = c.dataset.label ? document.getElementById(c.dataset.label) : null;
    function draw() {
      const d = devicePixelRatio || 1, w = c.clientWidth, h = c.clientHeight; c.width = w * d; c.height = h * d; g.setTransform(d, 0, 0, d, 0, 0);
      const max = Math.max(...pts) * 1.25, min = 0, x = i => i / (pts.length - 1) * w, y = v => h - (v - min) / (max - min) * (h - 10) - 5;
      const grad = g.createLinearGradient(0, 0, 0, h); grad.addColorStop(0, col + '66'); grad.addColorStop(1, col + '00');
      g.beginPath(); pts.forEach((v, i) => i ? g.lineTo(x(i), y(v)) : g.moveTo(0, y(v))); g.lineTo(w, h); g.lineTo(0, h); g.fillStyle = grad; g.fill();
      g.beginPath(); pts.forEach((v, i) => i ? g.lineTo(x(i), y(v)) : g.moveTo(0, y(v))); g.strokeStyle = col; g.lineWidth = 2.4; g.shadowColor = col2; g.shadowBlur = 12; g.stroke(); g.shadowBlur = 0;
      const lx = w, ly = y(pts[pts.length - 1]); g.beginPath(); g.arc(lx - 3, ly, 5, 0, 7); g.fillStyle = '#fff'; g.fill();
      if (label) label.textContent = Math.round(pts[pts.length - 1]) + ' ms';
    }
    draw(); addEventListener('resize', draw);
    if (!reduce) setInterval(() => { pts.shift(); const last = pts[pts.length - 1]; pts.push(Math.max(base * .4, last + (base - last) * .2 + (Math.random() - .5) * jitter + (Math.random() < .03 ? jitter * 3 : 0))); draw(); }, 900);
  });

  // ---------- 90-day uptime bars (deterministic per component) ----------
  $$('[data-uptime]').forEach(el => {
    let seed = [...el.dataset.uptime].reduce((a, c) => a * 31 + c.charCodeAt(0) >>> 0, 7);
    const rnd = () => (seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296;
    const days = Array.from({ length: 90 }, (_, i) => { const r = rnd(); return r > .985 ? 'd' : r > .955 ? 'w' : ''; });
    el.innerHTML = days.map((k, i) => { const d = new Date(Date.now() - (89 - i) * 864e5).toLocaleDateString(undefined, { month: 'short', day: 'numeric' }); return `<i class="${k}" title="${d}: ${k === 'd' ? 'Outage' : k === 'w' ? 'Degraded performance' : 'No incidents'}"></i>`; }).join('');
  });

  // ---------- countdown to next production push (Monday 20:00 local) ----------
  $$('[data-countdown]').forEach(el => {
    const target = () => { const t = new Date(); t.setHours(20, 0, 0, 0); const add = (8 - t.getDay()) % 7; t.setDate(t.getDate() + add); if (t < new Date()) t.setDate(t.getDate() + 7); return t; };
    const T = target(), parts = ['d', 'h', 'm', 's'].map(k => el.querySelector(`[data-u="${k}"]`));
    const tick = () => { let s = Math.max(0, Math.floor((T - new Date()) / 1000)); const v = [Math.floor(s / 86400), Math.floor(s % 86400 / 3600), Math.floor(s % 3600 / 60), s % 60]; parts.forEach((p, i) => p && (p.textContent = String(v[i]).padStart(2, '0'))); };
    tick(); setInterval(tick, 1000);
    const lbl = el.querySelector('[data-when]'); if (lbl) lbl.textContent = T.toLocaleString(undefined, { weekday: 'long', month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' });
  });

  // ---------- greeting + clock ----------
  $$('[data-greet]').forEach(el => { const h = new Date().getHours(); el.textContent = h < 12 ? 'Good morning' : h < 18 ? 'Good afternoon' : 'Good evening'; });
  $$('[data-clock]').forEach(el => { const t = () => el.textContent = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' }); t(); setInterval(t, 1000); });

  // ---------- docs search ----------
  const q = document.getElementById('docSearch');
  if (q) q.addEventListener('input', () => { const v = q.value.toLowerCase(); $$('.doc section').forEach(s => s.style.display = !v || s.textContent.toLowerCase().includes(v) ? '' : 'none'); });
  const secs = $$('.doc section[id]');
  if (secs.length) { const sio = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting) $$('.side a').forEach(a => a.classList.toggle('on', a.getAttribute('href') === '#' + e.target.id)); }), { rootMargin: '-40% 0px -55% 0px' }); secs.forEach(s => sio.observe(s)); }

  // ---------- API playground ----------
  $$('[data-try]').forEach(b => b.addEventListener('click', async () => {
    const out = document.getElementById(b.dataset.out); out.textContent = `GET ${b.dataset.try} …`;
    const t0 = performance.now();
    try { const r = await fetch(b.dataset.try, { cache: 'no-store' }); const j = await r.json(); out.innerHTML = `<span class="c">HTTP ${r.status} · ${Math.round(performance.now() - t0)} ms</span>\n` + hl(JSON.stringify(j, null, 2)); }
    catch (e) { out.textContent = 'Request failed: ' + e.message; }
  }));
})();
