/* Shared UI helpers: navigation, sheets, toasts, icons, calculator, formatting. */
(function () {
  const CUR = (window.APP_CONFIG && APP_CONFIG.currency) || '₹';

  const ICONS = {
    home: '<path d="M3 11l9-8 9 8v9a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z"/>',
    tasks: '<rect x="4" y="3" width="16" height="18" rx="3"/><path d="M8 8h8M8 12h8M8 16h5"/>',
    chat: '<path d="M21 12a8 8 0 0 1-11.6 7.1L4 21l1.9-5.4A8 8 0 1 1 21 12z"/>',
    wallet: '<rect x="3" y="6" width="18" height="14" rx="3"/><path d="M3 10h18M16 15h2"/><path d="M6 6l9-3 2 3"/>',
    calc: '<rect x="5" y="3" width="14" height="18" rx="3"/><path d="M8 7h8M8 12h.01M12 12h.01M16 12h.01M8 16h.01M12 16h.01M16 16h.01"/>',
    users: '<circle cx="9" cy="8" r="4"/><path d="M2 21a7 7 0 0 1 14 0"/><path d="M16 4a4 4 0 0 1 0 8M22 21a7 7 0 0 0-4-6.3"/>',
    more: '<circle cx="5" cy="12" r="1.5"/><circle cx="12" cy="12" r="1.5"/><circle cx="19" cy="12" r="1.5"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    send: '<path d="M4 12l16-8-6 16-2.5-6.5z"/>',
    back: '<path d="M15 5l-7 7 7 7"/>',
    inbox: '<path d="M3 13l3-9h12l3 9v6a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z"/><path d="M3 13h5l1 3h6l1-3h5"/>',
    globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>',
    moon: '<path d="M20 15A8 8 0 0 1 9 4a8 8 0 1 0 11 11z"/>',
    logout: '<path d="M15 4h4a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1h-4M10 8l-4 4 4 4M6 12h11"/>',
    chart: '<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
    gear: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
    image: '<rect x="3" y="4" width="18" height="16" rx="3"/><circle cx="9" cy="10" r="2"/><path d="M21 16l-5-5-9 9"/>',
    trash: '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/>',
    group: '<circle cx="12" cy="7" r="3"/><circle cx="5" cy="10" r="2.3"/><circle cx="19" cy="10" r="2.3"/><path d="M7 20a5 5 0 0 1 10 0M1.5 18a3.6 3.6 0 0 1 5-3.3M22.5 18a3.6 3.6 0 0 0-5-3.3"/>',
    check: '<path d="M5 12l5 5 9-10"/>',
    x: '<path d="M6 6l12 12M18 6L6 18"/>',
    edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/>',
    search: '<circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/>'
  };
  function icon(n) {
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' + (ICONS[n] || '') + '</svg>';
  }

  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  }
  function money(n) {
    n = Number(n) || 0;
    const neg = n < 0;
    const s = Math.abs(n).toLocaleString('en-IN', { maximumFractionDigits: 2 });
    return (neg ? '-' : '') + CUR + s;
  }
  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function fmtTime(ts) { const d = new Date(ts); let h = d.getHours(); const ap = h >= 12 ? 'PM' : 'AM'; h = h % 12 || 12; return h + ':' + pad(d.getMinutes()) + ' ' + ap; }
  function fmtDate(ts) { const d = new Date(ts); return pad(d.getDate()) + '/' + pad(d.getMonth() + 1) + '/' + d.getFullYear(); }
  function fmtWhen(ts) {
    if (!ts) return '';
    const d = new Date(ts), now = new Date();
    if (d.toDateString() === now.toDateString()) return fmtTime(ts);
    const y = new Date(now); y.setDate(now.getDate() - 1);
    if (d.toDateString() === y.toDateString()) return 'Yesterday';
    return pad(d.getDate()) + '/' + pad(d.getMonth() + 1);
  }
  const COLORS = ['#ff9f1c', '#ff5e8a', '#7b6cff', '#2ec4b6', '#f15bb5', '#00bbf9', '#9b5de5', '#f77f00', '#06d6a0', '#ef476f', '#118ab2', '#e76f51'];
  function colorFor(s) { let h = 0; s = String(s || ''); for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) >>> 0; return COLORS[h % COLORS.length]; }
  function initials(n) { const p = String(n || '?').trim().split(/\s+/); return ((p[0] || '?')[0] + (p[1] ? p[1][0] : '')).toUpperCase(); }
  function avatar(name, cls, color) {
    const c = color || colorFor(name);
    return '<div class="avatar ' + (cls || '') + '" style="background:linear-gradient(135deg,' + c + ',' + c + 'aa)">' + esc(initials(name)) + '</div>';
  }
  function objList(o) { return Object.entries(o || {}).map(([id, v]) => Object.assign({ id }, v)); }

  // ---------- toast ----------
  let toastT;
  function toast(m) {
    document.querySelectorAll('.toast').forEach(t => t.remove());
    const t = document.createElement('div'); t.className = 'toast'; t.textContent = m; document.body.appendChild(t);
    clearTimeout(toastT); toastT = setTimeout(() => t.remove(), 2600);
  }

  // ---------- back stack ----------
  const stack = []; // functions that close the top-most layer
  const pageClosers = [];
  const isDesk = () => window.innerWidth >= 900;
  const isMobileDevice = /Android|iPhone|iPad|Mobile/i.test(navigator.userAgent);
  let lastClickInPage = false;
  document.addEventListener('pointerdown', e => { lastClickInPage = !!(e.target.closest && e.target.closest('.page, .sheet')); }, true);
  // Esc closes the top dialog/page on laptop (like the phone's back button)
  document.addEventListener('keydown', e => { if (e.key === 'Escape' && stack.length) { e.stopImmediatePropagation(); e.preventDefault(); window.appBack(); } });
  function applyDesk() { document.body.classList.toggle('desk', isDesk()); }
  window.addEventListener('resize', applyDesk);
  document.addEventListener('DOMContentLoaded', applyDesk); applyDesk();
  window.appBack = function () {
    const f = stack.pop();
    if (f) { f(true); return true; }
    if (UI.onRootBack) return UI.onRootBack();
    return false;
  };

  // ---------- bottom sheet ----------
  function sheet(title, html, onMount) {
    const bg = document.createElement('div'); bg.className = 'sheet-bg';
    const sh = document.createElement('div'); sh.className = 'sheet';
    sh.innerHTML = '<div class="grab"></div>' + (title ? '<h2>' + esc(title) + '</h2>' : '') + html;
    document.body.append(bg, sh);
    let closed = false;
    const close = (fromBack) => {
      if (closed) return; closed = true;
      if (!fromBack) { const i = stack.indexOf(close); if (i >= 0) stack.splice(i, 1); }
      bg.classList.add('out'); sh.classList.add('out');
      setTimeout(() => { bg.remove(); sh.remove(); }, 220);
    };
    bg.onclick = () => close();
    stack.push(close);
    if (onMount) onMount(sh, close);
    return close;
  }
  function confirmBox(msg, okText) {
    return new Promise(res => {
      let done = false;
      const close = sheet('', '<p style="font-size:16px;margin:4px 0 18px">' + esc(msg) + '</p><div class="grid2"><button class="btn ghost" data-a="n">Cancel</button><button class="btn" data-a="y">' + esc(okText || 'OK') + '</button></div>', (sh, cl) => {
        sh.querySelectorAll('button').forEach(b => b.onclick = () => { done = true; cl(); res(b.dataset.a === 'y'); });
      });
      // resolve false if dismissed
      const iv = setInterval(() => { if (!document.body.contains(document.querySelector('.sheet'))) { clearInterval(iv); if (!done) res(false); } }, 300);
      void close;
    });
  }
  /** Simple form sheet. fields: [{k,label,type,value,placeholder,options}] */
  function form(title, fields, submitText) {
    return new Promise(res => {
      let html = '';
      fields.forEach(f => {
        html += '<div class="field"><label>' + esc(f.label) + '</label>';
        if (f.type === 'textarea') html += '<textarea class="input" data-k="' + f.k + '" placeholder="' + esc(f.placeholder || '') + '">' + esc(f.value || '') + '</textarea>';
        else if (f.type === 'select') html += '<select class="input" data-k="' + f.k + '">' + f.options.map(o => '<option value="' + esc(o.v) + '"' + (String(o.v) === String(f.value) ? ' selected' : '') + '>' + esc(o.t) + '</option>').join('') + '</select>';
        else if (f.type === 'image') html += '<button class="btn ghost block" data-img="' + f.k + '">' + icon('image') + ' ' + esc(f.placeholder || 'Choose image') + '</button><img class="thumb" data-prev="' + f.k + '" style="display:none">';
        else html += '<input class="input" data-k="' + f.k + '" type="' + (f.type || 'text') + '" value="' + esc(f.value == null ? '' : f.value) + '" placeholder="' + esc(f.placeholder || '') + '"' + (f.type === 'number' ? ' inputmode="decimal" step="any"' : '') + '>';
        html += '</div>';
      });
      html += '<button class="btn block" data-go>' + esc(submitText || 'Save') + '</button>';
      let done = false;
      sheet(title, html, (sh, close) => {
        const imgs = {};
        sh.querySelectorAll('[data-img]').forEach(b => b.onclick = async () => {
          const d = await pickImage(); if (!d) return;
          imgs[b.dataset.img] = d; const p = sh.querySelector('[data-prev="' + b.dataset.img + '"]'); p.src = d; p.style.display = 'block';
        });
        const first = sh.querySelector('input,textarea'); if (first) setTimeout(() => first.focus(), 350);
        sh.querySelector('[data-go]').onclick = () => {
          const out = {};
          sh.querySelectorAll('[data-k]').forEach(i => out[i.dataset.k] = i.value.trim());
          Object.assign(out, imgs);
          done = true; close(); res(out);
        };
        const iv = setInterval(() => { if (!document.body.contains(sh)) { clearInterval(iv); if (!done) res(null); } }, 300);
      });
    });
  }

  /** Pick an image file and return a compressed JPEG data URL (max ~900px). */
  function pickImage(max) {
    max = max || 900;
    return new Promise(res => {
      const inp = document.createElement('input'); inp.type = 'file'; inp.accept = 'image/*';
      inp.onchange = () => {
        const f = inp.files && inp.files[0]; if (!f) return res(null);
        const r = new FileReader();
        r.onload = () => {
          const img = new Image();
          img.onload = () => {
            const s = Math.min(1, max / Math.max(img.width, img.height));
            const c = document.createElement('canvas'); c.width = Math.round(img.width * s); c.height = Math.round(img.height * s);
            c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
            res(c.toDataURL('image/jpeg', .72));
          };
          img.onerror = () => res(null);
          img.src = r.result;
        };
        r.readAsDataURL(f);
      };
      inp.click();
    });
  }

  // ---------- full-screen stacked page ----------
  function page(opts) {
    if (isDesk() && !lastClickInPage) pageClosers.slice().forEach(c => c());
    const el = document.createElement('div'); el.className = 'page';
    el.innerHTML = '<div class="top"><button class="iconbtn" data-back>' + icon('back') + '</button><div class="brand"><span class="t">' + (opts.titleHtml || esc(opts.title || '')) + '</span></div><div data-actions class="row"></div></div><div class="view" data-body></div>';
    document.body.appendChild(el);
    const scope = makeScope();
    let closed = false;
    const close = (fromBack) => {
      if (closed) return; closed = true;
      if (!fromBack) { const i = stack.indexOf(close); if (i >= 0) stack.splice(i, 1); }
      const j = pageClosers.indexOf(close); if (j >= 0) pageClosers.splice(j, 1);
      document.body.classList.toggle('has-page', pageClosers.length > 0);
      scope.stop(); opts.onClose && opts.onClose();
      el.classList.add('out'); setTimeout(() => el.remove(), 250);
    };
    el.querySelector('[data-back]').onclick = () => close();
    stack.push(close); pageClosers.push(close);
    document.body.classList.add('has-page');
    const api = { el, body: el.querySelector('[data-body]'), actions: el.querySelector('[data-actions]'), close, scope };
    opts.render && opts.render(api);
    return api;
  }

  // scope: collects watchers so they stop when a view/page goes away
  function makeScope() {
    const stops = [];
    return {
      watch(path, cb, ms, o) { const s = DB.watch(path, cb, ms, o); stops.push(s); return s; },
      list(path, cb, ms, last) { const w = DB.watchList(path, cb, ms, last); stops.push(() => w.stop()); return w; },
      every(fn, ms) { const t = setInterval(fn, ms); stops.push(() => clearInterval(t)); },
      stop() { stops.splice(0).forEach(s => s()); }
    };
  }

  // ---------- tabs ----------
  function tabs(defs, navEl, viewEl) {
    let cur = null, scope = makeScope();
    navEl.innerHTML = defs.map(d => '<button data-tab="' + d.id + '">' + icon(d.icon) + '<span data-tl="' + d.id + '">' + esc(typeof d.label === 'function' ? d.label() : d.label) + '</span></button>').join('');
    function go(id) {
      const d = defs.find(x => x.id === id) || defs[0];
      scope.stop(); scope = makeScope();
      if (cur !== d.id) pageClosers.slice().forEach(c => c());
      cur = d.id;
      navEl.querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.tab === cur));
      viewEl.classList.remove('enter'); void viewEl.offsetWidth; viewEl.classList.add('enter');
      viewEl.scrollTop = 0;
      d.render(viewEl, scope);
    }
    navEl.querySelectorAll('button').forEach(b => b.onclick = () => go(b.dataset.tab));
    return {
      go, get current() { return cur; },
      refreshLabels() { defs.forEach(d => { const s = navEl.querySelector('[data-tl="' + d.id + '"]'); if (s) s.textContent = typeof d.label === 'function' ? d.label() : d.label; }); },
      badge(id, n) {
        const b = navEl.querySelector('[data-tab="' + id + '"]'); if (!b) return;
        let x = b.querySelector('.badge');
        if (!n) { if (x) x.remove(); return; }
        if (!x) { x = document.createElement('span'); x.className = 'badge'; b.appendChild(x); }
        x.textContent = n > 99 ? '99+' : n;
      }
    };
  }

  // ---------- floating multilingual letters ----------
  function scriptBackground() {
    const letters = 'अआकखगभाषाAaBbΩλЖжبتع中文字あいうカナ한글ক্ষਅਆதமிழ்తెలుగుഅમગ્ઉ'.split('');
    const box = document.createElement('div'); box.id = 'scriptbg';
    for (let i = 0; i < 22; i++) {
      const s = document.createElement('span');
      s.textContent = letters[Math.floor(Math.random() * letters.length)];
      s.style.left = (Math.random() * 100) + 'vw';
      s.style.fontSize = (22 + Math.random() * 46) + 'px';
      s.style.animationDuration = (18 + Math.random() * 26) + 's';
      s.style.animationDelay = (-Math.random() * 40) + 's';
      box.appendChild(s);
    }
    document.body.prepend(box);
    const a = document.createElement('div'); a.className = 'blob a';
    const b = document.createElement('div'); b.className = 'blob b';
    document.body.prepend(a, b);
  }

  // ---------- theme ----------
  function applyTheme() { document.body.classList.toggle('light', localStorage.getItem('bg_theme') === 'light'); }
  function toggleTheme() { localStorage.setItem('bg_theme', localStorage.getItem('bg_theme') === 'light' ? 'dark' : 'light'); applyTheme(); }

  // ---------- calculator (no eval) ----------
  function evaluate(expr) {
    const s = expr.replace(/×/g, '*').replace(/÷/g, '/').replace(/−/g, '-');
    const toks = [];
    let i = 0;
    while (i < s.length) {
      const c = s[i];
      if (c === ' ') { i++; continue; }
      if (/[0-9.]/.test(c)) { let j = i; while (j < s.length && /[0-9.]/.test(s[j])) j++; toks.push({ n: parseFloat(s.slice(i, j)) }); i = j; continue; }
      if (c === '%') { toks.push({ pct: true }); i++; continue; }
      if ('+-*/()'.includes(c)) { toks.push({ o: c }); i++; continue; }
      throw new Error('bad');
    }
    let p = 0;
    function peek() { return toks[p]; }
    function expr_() {
      const t = term(); let v = t.v;
      while (peek() && (peek().o === '+' || peek().o === '-')) {
        const o = toks[p++].o; const r = term();
        const val = r.pct ? v * r.raw / 100 : r.v;   // 200 + 10% = 220
        v = o === '+' ? v + val : v - val;
      }
      return { v };
    }
    function term() {
      const f = factor(); let v = f.v, single = true;
      while (peek() && (peek().o === '*' || peek().o === '/')) {
        const o = toks[p++].o; const g = factor(); single = false;
        v = o === '*' ? v * g.v : v / g.v;
      }
      return { v, pct: single && f.pct, raw: f.raw };
    }
    function factor() {
      const t = toks[p++]; if (!t) throw new Error('bad');
      let r;
      if (t.o === '-') { const f = factor(); return { v: -f.v, pct: f.pct, raw: -f.raw }; }
      if (t.o === '+') return factor();
      if (t.o === '(') { r = expr_().v; if (peek() && peek().o === ')') p++; }
      else if (t.n !== undefined) r = t.n;
      else throw new Error('bad');
      if (peek() && peek().pct) { p++; return { v: r / 100, pct: true, raw: r }; }
      return { v: r, pct: false, raw: r };
    }
    const v = expr_().v;
    if (p < toks.length) throw new Error('bad');
    if (!isFinite(v)) throw new Error('bad');
    return Math.round(v * 1e10) / 1e10;
  }
  function calculator(el, labels) {
    labels = labels || {};
    const hist = JSON.parse(localStorage.getItem('bg_calc_hist') || '[]');
    el.innerHTML = '<div class="calc"><div class="screen"><div class="expr" data-e></div><div class="res" data-r>0</div></div><div class="keys">' +
      ['C', '(', ')', '÷', '7', '8', '9', '×', '4', '5', '6', '−', '1', '2', '3', '+', '%', '0', '.', '⌫'].map(k =>
        '<button class="k ' + ('÷×−+'.includes(k) ? 'op' : (k === 'C' || k === '(' || k === ')' || k === '%' || k === '⌫') ? 'fn' : '') + '" data-k="' + k + '">' + k + '</button>').join('') +
      '<button class="k eq" data-k="=" style="grid-column:span 4">=</button></div>' +
      '<div class="hist"><div class="row between"><b>' + esc(labels.history || 'History') + '</b><button class="btn ghost sm" data-clr>' + esc(labels.clear || 'Clear') + '</button></div><div data-h></div></div></div>';
    let e = '';
    const E = el.querySelector('[data-e]'), R = el.querySelector('[data-r]'), H = el.querySelector('[data-h]');
    function live() { try { R.textContent = e ? evaluate(e).toLocaleString('en-IN', { maximumFractionDigits: 10 }) : '0'; R.style.opacity = .55; } catch (x) { } E.textContent = e; }
    function drawHist() { H.innerHTML = hist.slice(0, 15).map(h => '<div><span class="muted">' + esc(h[0]) + '</span><b>' + esc(h[1]) + '</b></div>').join(''); }
    drawHist();
    el.querySelectorAll('[data-k]').forEach(b => b.onclick = () => {
      const k = b.dataset.k;
      if (navigator.vibrate) navigator.vibrate(8);
      if (k === 'C') { e = ''; R.textContent = '0'; R.style.opacity = 1; E.textContent = ''; return; }
      if (k === '⌫') { e = e.slice(0, -1); live(); return; }
      if (k === '=') {
        try { const v = evaluate(e); const s = v.toLocaleString('en-IN', { maximumFractionDigits: 10 }); hist.unshift([e, s]); hist.length = Math.min(hist.length, 30); localStorage.setItem('bg_calc_hist', JSON.stringify(hist)); drawHist(); e = String(v); E.textContent = ''; R.textContent = s; R.style.opacity = 1; }
        catch (x) { R.textContent = 'Error'; }
        return;
      }
      e += k; live();
    });
    el.querySelector('[data-clr]').onclick = () => { hist.length = 0; localStorage.removeItem('bg_calc_hist'); drawHist(); };
    // keyboard support (laptop): digits, + - * / % ( ) . Enter Backspace Esc
    const map = { '*': '×', '/': '÷', '-': '−', 'Enter': '=', '=': '=', 'Backspace': '⌫', 'Escape': 'C', 'Delete': 'C' };
    const onKey = (ev) => {
      if (!document.body.contains(el)) { document.removeEventListener('keydown', onKey); return; }
      if (ev.target.closest && ev.target.closest('input,textarea,select')) return;
      const k = map[ev.key] || ev.key;
      const b = el.querySelector('[data-k="' + (k === '"' ? '' : k) + '"]');
      if (b) { ev.preventDefault(); b.click(); b.classList.add('press'); setTimeout(() => b.classList.remove('press'), 120); }
    };
    document.addEventListener('keydown', onKey);
  }

  /** Simple 7-day bar chart of amounts. days: [{label, value}] */
  function bars(days) {
    const max = Math.max(1, ...days.map(d => d.value));
    return '<div class="bars">' + days.map(d => '<div class="b"><em>' + (d.value ? money(d.value).replace('.00', '') : '') + '</em><i style="height:' + Math.round(d.value / max * 100) + '%"></i><small>' + esc(d.label) + '</small></div>').join('') + '</div>';
  }
  function last7(items, getTs, getVal) {
    const out = [];
    const names = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    for (let i = 6; i >= 0; i--) {
      const d = new Date(); d.setHours(0, 0, 0, 0); d.setDate(d.getDate() - i);
      const end = d.getTime() + 864e5;
      const v = items.filter(x => { const t = getTs(x); return t >= d.getTime() && t < end; }).reduce((s, x) => s + (Number(getVal(x)) || 0), 0);
      out.push({ label: i === 0 ? 'Today' : names[d.getDay()], value: v });
    }
    return out;
  }

  /** Render a chat message list (array sorted by key). mine(m) -> bool; who(m) -> name to show or '' */
  function renderMessages(list, mine, who) {
    let html = '', lastDay = '';
    list.forEach(m => {
      const day = new Date(m.at).toDateString();
      if (day !== lastDay) { lastDay = day; html += '<div class="daysep">' + (day === new Date().toDateString() ? 'Today' : fmtDate(m.at)) + '</div>'; }
      const me = mine(m); const w = who ? who(m) : '';
      const pay = m.pay ? '<div class="paycard"><div class="pc-top">💸 ' + (me ? 'Sent' : 'Received') + (m.src === 'money' ? ' · Money Wallet' : m.src === 'wallet' ? ' · Wallet' : '') + '</div><div class="pc-amt">' + money(m.amount) + '</div><div class="pc-ok">✓ Successful</div></div>' : '';
      html += '<div class="msg ' + (me ? 'me' : 'them') + (m.pay ? ' paymsg' : '') + '" data-mid="' + esc(m.id) + '">' + (w ? '<div class="who">' + esc(w) + '</div>' : '') + pay +
        (m.text ? esc(m.text) : '') + (m.img ? '<img src="' + esc(m.img) + '">' : '') + '<div class="tm">' + fmtTime(m.at) + '</div></div>';
    });
    return html;
  }

  /** Builds a chat page body + composer; onSend(text, img) */
  function chatPage(pg, onSend, allowImg) {
    pg.el.classList.add('chatpage');
    pg.body.classList.add('chat');
    pg.body.style.paddingBottom = '10px';
    const comp = document.createElement('div'); comp.className = 'composer';
    comp.innerHTML = (allowImg ? '<button class="iconbtn" data-img style="width:46px;height:46px;border-radius:50%">' + icon('image') + '</button>' : '') +
      '<textarea class="input" rows="1" placeholder="Message…"></textarea><button class="sendbtn">' + icon('send') + '</button>';
    pg.el.appendChild(comp);
    const ta = comp.querySelector('textarea');
    ta.addEventListener('input', () => { ta.style.height = 'auto'; ta.style.height = Math.min(120, ta.scrollHeight) + 'px'; });
    const go = async () => {
      const t = ta.value.trim(); if (!t) return;
      ta.value = ''; ta.style.height = 'auto'; ta.focus();
      try { await onSend(t, null); } catch (e) { toast(e.message); }
    };
    comp.querySelector('.sendbtn').onclick = go;
    ta.addEventListener('keydown', e => { if (e.key === 'Enter' && !e.shiftKey && !isMobileDevice) { e.preventDefault(); go(); } });
    if (!isMobileDevice) setTimeout(() => ta.focus(), 350);
    if (allowImg) comp.querySelector('[data-img]').onclick = async () => { const d = await pickImage(700); if (d) try { await onSend('', d); } catch (e) { toast(e.message); } };
    return {
      ta, setPlaceholder(p) { ta.placeholder = p; },
      readOnly(msg) { comp.innerHTML = '<div class="muted small" style="flex:1;text-align:center;padding:12px">' + esc(msg) + '</div>'; },
      draw(html) {
        const atBottom = pg.body.scrollHeight - pg.body.scrollTop - pg.body.clientHeight < 120;
        pg.body.innerHTML = html;
        if (atBottom || !pg._drawn) pg.body.scrollTop = pg.body.scrollHeight;
        pg._drawn = true;
      }
    };
  }

  window.UI = {
    icon, esc, money, fmtTime, fmtDate, fmtWhen, avatar, colorFor, objList, toast, sheet, confirm: confirmBox, form, page, tabs,
    isDesk, isMobileDevice,
    scope: makeScope, scriptBackground, applyTheme, toggleTheme, calculator, evaluate, pickImage, bars, last7, renderMessages, chatPage
  };
})();
