/* VidFlow – app shell, router and all pages */
(function () {
  const { data, state, save, uploads, fmt, esc, linkify, toast, uid, ic, player } = VF;
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
  const view = $('#view');
  const enc = encodeURIComponent;

  /* =========================================================
   * Lookups
   * ======================================================= */
  const allVideos = () => uploads.list.concat(data.videos);
  const byId = id => allVideos().find(v => v.id === id);
  const shortById = id => data.shorts.find(s => s.id === id);
  function hashNum(s) { let h = 2166136261; for (const c of s) h = Math.imul(h ^ c.charCodeAt(0), 16777619); return h >>> 0; }
  function chInfo(name) {
    const c = data.channels[name];
    const color = c ? c.color : `hsl(${hashNum(name) % 360} 65% 55%)`;
    const base = c ? 1000 + (hashNum(name) % 2400000) : 0;
    return { name, color, about: c ? c.about : 'Videos uploaded from this device.', subs: base + (state.subs.includes(name) ? 1 : 0) };
  }
  const isMe = name => name === (state.user.name || 'You');
  const avatar = (name, cls = '') => `<a class="avatar ${cls}" href="#/channel/${enc(name)}" style="--c:${chInfo(name).color}" aria-label="${esc(name)}">${esc(name.trim()[0] || '?').toUpperCase()}</a>`;
  const viewsOf = v => (v.views || 0) + (state.views[v.id] || 0);
  const createdOf = v => v.created || (Date.now() - (v.days || 0) * 864e5 - (hashNum(v.id) % 36e5));
  const metaLine = v => `${fmt.num(viewsOf(v))} views · ${fmt.ago(createdOf(v))}`;
  const durOf = id => state.durations[id];
  const categories = () => Array.from(new Set(allVideos().map(v => v.cat))).sort();

  /* =========================================================
   * Thumbnails: poster image → captured video frame → gradient
   * ======================================================= */
  const frameCache = new Map();
  const capQueue = []; let capActive = 0;
  function requestCapture(v, wantFrame) {
    return new Promise(res => {
      if (frameCache.has(v.id)) return res(frameCache.get(v.id));
      capQueue.push({ v, wantFrame, res }); pump();
    });
  }
  function pump() {
    while (capActive < 2 && capQueue.length) {
      const job = capQueue.shift(); capActive++;
      capture(job.v, job.wantFrame).then(c => { if (c) frameCache.set(job.v.id, c); job.res(c); })
        .finally(() => { capActive--; pump(); });
    }
  }
  function capture(v, wantFrame) {
    return new Promise(res => {
      const el = document.createElement('video');
      el.muted = true; el.playsInline = true; el.preload = wantFrame ? 'auto' : 'metadata';
      let i = 0, finished = false;
      const done = c => { if (finished) return; finished = true; clearTimeout(to); el.removeAttribute('src'); try { el.load(); } catch (e) {} res(c); };
      const to = setTimeout(() => done(null), 20000);
      el.onloadedmetadata = () => {
        if (isFinite(el.duration)) { state.durations[v.id] = el.duration; save('durations'); paintDuration(v.id); }
        if (!wantFrame) return done(null);
        el.currentTime = Math.min((el.duration || 10) * 0.2, 30);
      };
      el.onseeked = () => {
        const c = document.createElement('canvas'); c.width = 480; c.height = 270;
        drawCover(c.getContext('2d'), el, 480, 270, el.videoWidth, el.videoHeight);
        done(c);
      };
      el.onerror = () => { if (++i < v.src.length) el.src = v.src[i]; else done(null); };
      el.src = v.src[0];
    });
  }
  function drawCover(ctx, src, W, H, sw, sh) {
    const s = Math.max(W / sw, H / sh), w = sw * s, h = sh * s;
    ctx.drawImage(src, (W - w) / 2, (H - h) / 2, w, h);
  }
  function paintDuration(id) {
    const d = durOf(id); if (!d) return;
    $$(`[data-dur="${CSS.escape(id)}"]`).forEach(el => { el.textContent = fmt.time(d); el.classList.add('on'); });
  }
  function useFrame(th, v) {
    if (state.settings.dataSaver || v.upload) { th.classList.add('noimg'); return; }
    requestCapture(v, true).then(c => {
      if (!c || !th.isConnected) { th.classList.add('noimg'); return; }
      const cv = document.createElement('canvas'); cv.width = c.width; cv.height = c.height; cv.className = 'frame';
      cv.getContext('2d').drawImage(c, 0, 0);
      th.appendChild(cv); th.classList.add('loaded');
    });
  }

  const io = 'IntersectionObserver' in window ? new IntersectionObserver(entries => {
    entries.forEach(e => { if (e.isIntersecting) { io.unobserve(e.target); activateThumb(e.target); } });
  }, { rootMargin: '300px' }) : null;

  function thumbHTML(v, cls = '') {
    const d = durOf(v.id), p = state.progress[v.id];
    const pct = d && p ? Math.min(100, (p / d) * 100) : 0;
    const t = v.title.length > 34 ? v.title.slice(0, 34) + '…' : v.title;
    return `<a class="thumb ${cls}" href="#/watch/${enc(v.id)}" data-thumb="${esc(v.id)}" style="--c:${chInfo(v.channel).color}" tabindex="-1" aria-hidden="true">
      <span class="thumb-fallback">${ic('play')}<b>${esc(t)}</b></span>
      ${v.poster ? `<img alt="" decoding="async" loading="lazy" src="${esc(v.poster)}">` : ''}
      <span class="dur ${d ? 'on' : ''}" data-dur="${esc(v.id)}">${d ? fmt.time(d) : ''}</span>
      ${pct > 2 ? `<i class="wprog"><i style="width:${pct}%"></i></i>` : ''}
    </a>`;
  }
  function hydrate(root) {
    $$('.thumb[data-thumb]', root).forEach(th => { if (io) io.observe(th); else activateThumb(th); });
  }
  function activateThumb(th) {
    const v = byId(th.dataset.thumb); if (!v) return;
    const img = th.querySelector('img');
    if (img) {
      const ok = () => th.classList.add('loaded');
      if (img.complete && img.naturalWidth) ok(); else { img.onload = ok; img.onerror = () => { img.remove(); useFrame(th, v); }; }
      if (!durOf(v.id) && !state.settings.dataSaver) requestCapture(v, false);
    } else useFrame(th, v);
    if (matchMedia('(hover: hover)').matches) bindPreview(th, v);
  }
  function bindPreview(th, v) {
    let t = 0, pv = null;
    th.addEventListener('mouseenter', () => {
      if (!state.settings.hoverPreview || state.settings.dataSaver) return;
      t = setTimeout(() => {
        pv = document.createElement('video');
        pv.muted = true; pv.loop = true; pv.playsInline = true; pv.className = 'pv';
        pv.src = v.src[0];
        pv.addEventListener('loadedmetadata', () => { pv.currentTime = state.progress[v.id] || Math.min(pv.duration * 0.1, 20); });
        pv.addEventListener('playing', () => pv && pv.classList.add('on'));
        th.appendChild(pv);
        pv.play().catch(() => {});
      }, 450);
    });
    th.addEventListener('mouseleave', () => { clearTimeout(t); if (pv) { pv.pause(); pv.removeAttribute('src'); pv.load(); pv.remove(); pv = null; } });
  }

  /* =========================================================
   * Cards
   * ======================================================= */
  function card(v) {
    return `<article class="card" data-id="${esc(v.id)}">
      ${thumbHTML(v)}
      <div class="meta">
        ${avatar(v.channel)}
        <div class="info">
          <a class="title" href="#/watch/${enc(v.id)}">${esc(v.title)}</a>
          <a class="ch" href="#/channel/${enc(v.channel)}">${esc(v.channel)}</a>
          <span class="sub">${metaLine(v)}</span>
        </div>
        <button class="icon-btn more" data-more="${esc(v.id)}" aria-label="More actions">${ic('more')}</button>
      </div>
    </article>`;
  }
  function rowCard(v, extra = '', listParam = '') {
    return `<article class="row-card" data-id="${esc(v.id)}">
      ${thumbHTML(v).replace(`href="#/watch/${enc(v.id)}"`, `href="#/watch/${enc(v.id)}${listParam}"`)}
      <div class="info">
        <a class="title" href="#/watch/${enc(v.id)}${listParam}">${esc(v.title)}</a>
        <span class="sub"><a href="#/channel/${enc(v.channel)}">${esc(v.channel)}</a> · ${metaLine(v)}</span>
        <p class="desc">${esc((v.desc || '').split('\n')[0])}</p>
        ${extra}
      </div>
      <button class="icon-btn more" data-more="${esc(v.id)}" aria-label="More actions">${ic('more')}</button>
    </article>`;
  }
  function shortCard(s) {
    return `<a class="short-card" href="#/shorts/${enc(s.id)}" style="--c:${chInfo(s.channel).color}">
      <span class="sc-fallback">${ic('shorts')}</span>
      ${s.poster ? `<img alt="" loading="lazy" src="${esc(s.poster)}" onerror="this.remove()">` : ''}
      <span class="sc-info"><b>${esc(s.title)}</b><small>${fmt.num(s.likes * 7 + (hashNum(s.id) % 900))} views</small></span>
    </a>`;
  }
  const empty = (icon, title, text, action = '') => `<div class="empty">${ic(icon)}<h2>${esc(title)}</h2><p>${esc(text)}</p>${action}</div>`;

  /* =========================================================
   * Actions shared across pages
   * ======================================================= */
  function addHistory(id) {
    if (state.settings.historyPaused) return;
    state.history = state.history.filter(h => h.id !== id);
    state.history.unshift({ id, at: Date.now() });
    state.history = state.history.slice(0, 300);
    save('history');
  }
  function toggleWatchLater(id) {
    const i = state.watchLater.indexOf(id);
    if (i >= 0) { state.watchLater.splice(i, 1); toast('Removed from Watch later'); }
    else { state.watchLater.unshift(id); toast('Saved to Watch later', { label: 'Undo', fn: () => toggleWatchLater(id) }); }
    save('watchLater');
  }
  function toggleSub(name) {
    const i = state.subs.indexOf(name);
    if (i >= 0) { state.subs.splice(i, 1); toast('Unsubscribed from ' + name); }
    else { state.subs.push(name); toast('Subscribed to ' + name); }
    save('subs'); renderSidebar();
  }
  function setLike(id, val) {
    state.likes[id] = state.likes[id] === val ? 0 : val;
    if (!state.likes[id]) delete state.likes[id];
    save('likes');
    if (val === 1 && state.likes[id] === 1) toast('Added to Liked videos');
  }

  /* ---- popover menu for "⋮" ---- */
  let pop = null;
  function closePop() { if (pop) { pop.remove(); pop = null; } }
  function openPop(btn, items) {
    closePop();
    pop = document.createElement('div');
    pop.className = 'pop';
    pop.innerHTML = items.map((it, i) => `<button data-i="${i}">${ic(it.icon)}<span>${esc(it.label)}</span></button>`).join('');
    document.body.appendChild(pop);
    const r = btn.getBoundingClientRect(), pw = pop.offsetWidth, ph = pop.offsetHeight;
    let x = r.right - pw, y = r.bottom + 4;
    if (x < 8) x = 8;
    if (y + ph > innerHeight - 8) y = r.top - ph - 4;
    pop.style.left = x + 'px'; pop.style.top = Math.max(8, y) + 'px';
    pop.addEventListener('click', e => { const b = e.target.closest('button'); if (!b) return; const it = items[b.dataset.i]; closePop(); it.fn(); });
  }
  document.addEventListener('pointerdown', e => { if (pop && !pop.contains(e.target) && !e.target.closest('[data-more]')) closePop(); });
  window.addEventListener('scroll', closePop, { passive: true });
  window.addEventListener('resize', closePop);

  function moreMenu(btn, id) {
    const v = byId(id); if (!v) return;
    const r = parseRoute();
    const items = [
      { icon: 'clock', label: state.watchLater.includes(id) ? 'Remove from Watch later' : 'Save to Watch later', fn: () => { toggleWatchLater(id); if (r.path.startsWith('/playlist/wl')) route(); } },
      { icon: 'save', label: 'Save to playlist', fn: () => saveModal(id) },
      { icon: 'share', label: 'Share', fn: () => shareModal(v) }
    ];
    if (r.path === '/history') items.push({ icon: 'trash', label: 'Remove from watch history', fn: () => { state.history = state.history.filter(h => h.id !== id); save('history'); route(); } });
    const pl = r.path.match(/^\/playlist\/(pl_[\w]+)/);
    if (pl) items.push({ icon: 'trash', label: 'Remove from playlist', fn: () => { const p = state.playlists.find(p => p.id === pl[1]); if (p) { p.items = p.items.filter(x => x !== id); save('playlists'); route(); } } });
    if (v.upload) items.push({ icon: 'edit', label: 'Edit details', fn: () => editUploadModal(v) }, { icon: 'trash', label: 'Delete video', fn: () => deleteUpload(v) });
    else if (r.path === '/' || r.path === '/trending') items.push({ icon: 'close', label: 'Not interested', fn: () => { state.hidden.push(id); save('hidden'); const c = $(`.card[data-id="${CSS.escape(id)}"]`); if (c) c.classList.add('gone'); setTimeout(route, 260); toast('Video removed from your feed', { label: 'Undo', fn: () => { state.hidden = state.hidden.filter(x => x !== id); save('hidden'); route(); } }); } });
    openPop(btn, items);
  }
  document.addEventListener('click', e => {
    const m = e.target.closest('[data-more]');
    if (m) { e.preventDefault(); e.stopPropagation(); moreMenu(m, m.dataset.more); return; }
    const s = e.target.closest('[data-seek]');
    if (s) { e.preventDefault(); player.seek(+s.dataset.seek); }
  });

  /* ---- modal / sheet ---- */
  const modal = $('#modal'), modalCard = $('#modalCard');
  function openModal(html, onMount) {
    modalCard.innerHTML = html;
    modal.classList.add('open');
    onMount && onMount(modalCard);
    const f = modalCard.querySelector('[autofocus]'); if (f) setTimeout(() => f.focus(), 50);
  }
  function closeModal() { modal.classList.remove('open'); }
  modal.addEventListener('click', e => { if (e.target === modal || e.target.closest('[data-close]')) closeModal(); });
  document.addEventListener('keydown', e => { if (e.key === 'Escape') { closeModal(); closeSheet(); closePop(); } });

  const sheet = $('#sheet'), sheetCard = $('#sheetCard');
  function openSheet(html, onMount) { sheetCard.innerHTML = html; sheet.classList.add('open'); onMount && onMount(sheetCard); }
  function closeSheet() { sheet.classList.remove('open'); }
  sheet.addEventListener('click', e => { if (e.target === sheet || e.target.closest('[data-close]')) closeSheet(); });

  function saveModal(id) {
    const render = () => `
      <div class="m-head"><h3>Save video to…</h3><button class="icon-btn" data-close>${ic('close')}</button></div>
      <label class="check"><input type="checkbox" data-pl="wl" ${state.watchLater.includes(id) ? 'checked' : ''}><span></span>Watch later</label>
      ${state.playlists.map(p => `<label class="check"><input type="checkbox" data-pl="${p.id}" ${p.items.includes(id) ? 'checked' : ''}><span></span>${esc(p.name)}</label>`).join('')}
      <form class="newpl"><input name="n" placeholder="New playlist name" maxlength="80"><button class="btn">${ic('plus')} Create</button></form>`;
    openModal(render(), card => {
      card.addEventListener('change', e => {
        const pl = e.target.dataset.pl; if (!pl) return;
        if (pl === 'wl') { toggleWatchLater(id); return; }
        const p = state.playlists.find(p => p.id === pl);
        if (e.target.checked) { p.items.unshift(id); toast('Saved to ' + p.name); } else { p.items = p.items.filter(x => x !== id); toast('Removed from ' + p.name); }
        save('playlists'); renderSidebar();
      });
      card.addEventListener('submit', e => {
        if (!e.target.classList.contains('newpl')) return;
        e.preventDefault();
        const n = e.target.n.value.trim(); if (!n) return;
        state.playlists.unshift({ id: 'pl_' + uid(), name: n, items: [id], created: Date.now() });
        save('playlists'); renderSidebar(); toast('Saved to ' + n);
        card.innerHTML = render();
      });
    });
  }

  function shareModal(v, time, kind = 'watch') {
    const base = location.href.split('#')[0] + '#/' + kind + '/' + enc(v.id);
    const t = time != null ? Math.floor(time) : (player.item && player.item.id === v.id ? Math.floor(player.video.currentTime) : 0);
    openModal(`
      <div class="m-head"><h3>Share</h3><button class="icon-btn" data-close>${ic('close')}</button></div>
      <div class="share-targets">
        ${navigator.share ? `<button class="st" data-st="native"><i style="--c:#7c5cff">${ic('share')}</i>More</button>` : ''}
        <a class="st" target="_blank" rel="noopener" data-st="wa"><i style="--c:#25d366">W</i>WhatsApp</a>
        <a class="st" target="_blank" rel="noopener" data-st="x"><i style="--c:#111">X</i>X</a>
        <a class="st" target="_blank" rel="noopener" data-st="fb"><i style="--c:#1877f2">f</i>Facebook</a>
        <a class="st" target="_blank" rel="noopener" data-st="tg"><i style="--c:#29a9eb">T</i>Telegram</a>
        <a class="st" data-st="mail"><i style="--c:#888">@</i>Email</a>
      </div>
      <div class="copyrow"><input readonly id="shareUrl"><button class="btn" id="copyBtn">Copy</button></div>
      ${t > 0 ? `<label class="check"><input type="checkbox" id="atTime"><span></span>Start at ${fmt.time(t)}</label>` : ''}
      ${v.upload ? '<p class="small muted">Note: uploaded videos are stored only on this device, so the link works only here.</p>' : ''}`,
    card => {
      const inp = card.querySelector('#shareUrl');
      const url = () => base + (card.querySelector('#atTime') && card.querySelector('#atTime').checked ? '?t=' + t : '');
      const upd = () => {
        const u = url(), txt = v.title + ' ' + u;
        inp.value = u;
        const set = (k, h) => { const a = card.querySelector(`[data-st="${k}"]`); if (a) a.href = h; };
        set('wa', 'https://wa.me/?text=' + enc(txt));
        set('x', 'https://twitter.com/intent/tweet?text=' + enc(v.title) + '&url=' + enc(u));
        set('fb', 'https://www.facebook.com/sharer/sharer.php?u=' + enc(u));
        set('tg', 'https://t.me/share/url?url=' + enc(u) + '&text=' + enc(v.title));
        set('mail', 'mailto:?subject=' + enc(v.title) + '&body=' + enc(u));
      };
      upd();
      card.addEventListener('change', upd);
      card.querySelector('#copyBtn').onclick = () => copy(inp.value);
      const n = card.querySelector('[data-st="native"]');
      if (n) n.onclick = () => navigator.share({ title: v.title, url: url() }).catch(() => {});
    });
  }
  function copy(text) {
    (navigator.clipboard ? navigator.clipboard.writeText(text) : Promise.reject()).then(() => toast('Link copied to clipboard'))
      .catch(() => { const t = document.createElement('textarea'); t.value = text; document.body.appendChild(t); t.select(); try { document.execCommand('copy'); toast('Link copied'); } catch (e) {} t.remove(); });
  }

  /* =========================================================
   * Shell: sidebar, bottom nav, header, search, theme
   * ======================================================= */
  $('#logo').innerHTML = VF.logo();
  $('#menuBtn').innerHTML = ic('menu');
  $('#searchBtn').innerHTML = ic('search');
  $('#searchOpen').innerHTML = ic('search');
  $('#searchBack').innerHTML = ic('back');
  $('#voiceBtn').innerHTML = ic('mic');
  $('#createBtn').innerHTML = ic('create') + '<span>Create</span>';

  function renderSidebar() {
    const link = (href, icon, label) => `<a href="${href}" data-nav="${href}">${ic(icon)}<span>${esc(label)}</span></a>`;
    const subs = state.subs.slice(0, 7).map(n => `<a href="#/channel/${enc(n)}" data-nav="#/channel/${enc(n)}"><i class="avatar xs" style="--c:${chInfo(n).color}">${esc(n[0])}</i><span>${esc(n)}</span></a>`).join('');
    const pls = state.playlists.slice(0, 5).map(p => link('#/playlist/' + p.id, 'save', p.name)).join('');
    const cats = ['Music', 'Animation', 'Cars', 'Science', 'Nature', 'Movies'].map(c => link('#/search?q=' + enc(c) + '&cat=1', catIcon(c), c)).join('');
    $('#sidebar').innerHTML = `
      <div class="sb-sec">${link('#/', 'home', 'Home')}${link('#/shorts', 'shorts', 'Shorts')}${link('#/subscriptions', 'subs', 'Subscriptions')}</div>
      <div class="sb-sec full"><h4>You ${ic('chevron')}</h4>
        ${link('#/library', 'library', 'Library')}${link('#/history', 'history', 'History')}${link('#/upload', 'create', 'Your videos')}
        ${link('#/playlist/wl', 'clock', 'Watch later')}${link('#/playlist/liked', 'up', 'Liked videos')}${pls}</div>
      ${subs ? `<div class="sb-sec full"><h4>Subscriptions</h4>${subs}</div>` : ''}
      <div class="sb-sec full"><h4>Explore</h4>${link('#/trending', 'trend', 'Trending')}${cats}</div>
      <div class="sb-sec full">${link('#/settings', 'gear', 'Settings')}</div>
      <p class="sb-foot full">VidFlow · made with ♥<br>Works offline · No account needed</p>`;
    markNav();
  }
  function catIcon(c) { return { Music: 'speed', Animation: 'play', Cars: 'trend', Science: 'gear', Nature: 'sun', Movies: 'theater' }[c] || 'play'; }
  function renderBottomNav() {
    const b = (href, icon, label, cls = '') => `<a href="${href}" data-nav="${href}" class="${cls}">${ic(icon)}<span>${label}</span></a>`;
    $('#bottomnav').innerHTML = b('#/', 'home', 'Home') + b('#/shorts', 'shorts', 'Shorts') + `<a href="#/upload" class="bn-create" aria-label="Upload">${ic('plus')}</a>` + b('#/subscriptions', 'subs', 'Subscriptions') + b('#/library', 'library', 'You');
  }
  function markNav() {
    const h = location.hash || '#/';
    $$('[data-nav]').forEach(a => {
      const n = a.dataset.nav;
      a.classList.toggle('active', n === '#/' ? (h === '#/' || h === '#' || h === '') : (h === n || h.startsWith(n + '/') || h.startsWith(n + '?')));
    });
  }

  // sidebar collapse / drawer
  const mqDesktop = matchMedia('(min-width: 1100px)');
  function toggleMenu() {
    if (mqDesktop.matches && !document.body.classList.contains('route-watch')) {
      document.body.classList.toggle('sb-collapsed');
      state.settings.sbCollapsed = document.body.classList.contains('sb-collapsed'); save('settings');
    } else document.body.classList.toggle('drawer-open');
  }
  $('#menuBtn').onclick = toggleMenu;
  $('#scrim').onclick = () => document.body.classList.remove('drawer-open');
  $('#sidebar').addEventListener('click', e => { if (e.target.closest('a')) document.body.classList.remove('drawer-open'); });
  if (state.settings.sbCollapsed) document.body.classList.add('sb-collapsed');

  // theme
  function applyTheme() {
    const t = state.settings.theme;
    if (t === 'system') delete document.documentElement.dataset.theme; else document.documentElement.dataset.theme = t;
    const dark = t === 'dark' || (t === 'system' && matchMedia('(prefers-color-scheme: dark)').matches);
    $('#themeBtn').innerHTML = ic(dark ? 'sun' : 'moon');
    $('#themeBtn').title = dark ? 'Switch to light theme' : 'Switch to dark theme';
  }
  $('#themeBtn').onclick = () => {
    const dark = document.documentElement.dataset.theme === 'dark' || (!document.documentElement.dataset.theme && matchMedia('(prefers-color-scheme: dark)').matches);
    state.settings.theme = dark ? 'light' : 'dark'; save('settings'); applyTheme();
  };
  matchMedia('(prefers-color-scheme: dark)').addEventListener('change', applyTheme);
  applyTheme();

  // auto-hide header on scroll down (mobile)
  let lastY = 0;
  window.addEventListener('scroll', () => {
    const y = scrollY;
    document.body.classList.toggle('scrolled', y > 4);
    if (innerWidth < 760 && !document.body.classList.contains('search-mode')) document.body.classList.toggle('hide-top', y > lastY && y > 120);
    lastY = y;
  }, { passive: true });

  /* ---- search ---- */
  const q = $('#q'), sug = $('#suggest');
  let sugIdx = -1;
  function suggestions(text) {
    const t = text.trim().toLowerCase();
    const hist = state.searches.filter(s => !t || s.toLowerCase().includes(t)).slice(0, t ? 3 : 8).map(s => ({ s, h: 1 }));
    const pool = new Set();
    if (t) {
      allVideos().forEach(v => {
        if (v.title.toLowerCase().includes(t)) pool.add(v.title.toLowerCase());
        (v.tags || []).forEach(tag => { if (tag.includes(t)) pool.add(tag); });
        if (v.channel.toLowerCase().includes(t)) pool.add(v.channel.toLowerCase());
      });
    }
    const rest = [...pool].filter(s => !hist.some(h => h.s.toLowerCase() === s)).slice(0, 8 - hist.length).map(s => ({ s }));
    return hist.concat(rest);
  }
  function showSuggest() {
    const list = suggestions(q.value); sugIdx = -1;
    if (!list.length) { sug.classList.remove('on'); return; }
    sug.innerHTML = list.map((x, i) => `<li data-i="${i}" data-s="${esc(x.s)}" role="option">${ic(x.h ? 'history' : 'search')}<span>${hl(x.s, q.value)}</span>${x.h ? `<button type="button" class="rm" data-rm="${esc(x.s)}" aria-label="Remove">×</button>` : ''}</li>`).join('');
    sug.classList.add('on');
  }
  const hl = (s, t) => { t = t.trim(); if (!t) return esc(s); const i = s.toLowerCase().indexOf(t.toLowerCase()); return i < 0 ? esc(s) : esc(s.slice(0, i)) + '<b>' + esc(s.slice(i, i + t.length)) + '</b>' + esc(s.slice(i + t.length)); };
  q.addEventListener('input', () => { showSuggest(); $('#qClear').classList.toggle('on', !!q.value); });
  q.addEventListener('focus', showSuggest);
  q.addEventListener('blur', () => setTimeout(() => sug.classList.remove('on'), 150));
  q.addEventListener('keydown', e => {
    const items = $$('li', sug); if (!items.length) return;
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      sugIdx = (sugIdx + (e.key === 'ArrowDown' ? 1 : -1) + items.length + 1) % (items.length + 1) - (0);
      if (sugIdx >= items.length) sugIdx = -1;
      items.forEach((li, i) => li.classList.toggle('sel', i === sugIdx));
      if (sugIdx >= 0) q.value = items[sugIdx].dataset.s;
    }
  });
  sug.addEventListener('mousedown', e => {
    e.preventDefault();
    const rm = e.target.closest('[data-rm]');
    if (rm) { state.searches = state.searches.filter(s => s !== rm.dataset.rm); save('searches'); showSuggest(); return; }
    const li = e.target.closest('li'); if (li) { q.value = li.dataset.s; doSearch(); }
  });
  $('#qClear').onclick = () => { q.value = ''; q.focus(); $('#qClear').classList.remove('on'); showSuggest(); };
  $('#searchForm').addEventListener('submit', e => { e.preventDefault(); doSearch(); });
  function doSearch() {
    const t = q.value.trim(); if (!t) return;
    state.searches = [t].concat(state.searches.filter(s => s.toLowerCase() !== t.toLowerCase())).slice(0, 20); save('searches');
    sug.classList.remove('on'); q.blur();
    document.body.classList.remove('search-mode');
    location.hash = '#/search?q=' + enc(t);
  }
  $('#searchOpen').onclick = () => { document.body.classList.add('search-mode'); setTimeout(() => q.focus(), 30); };
  $('#searchBack').onclick = () => { document.body.classList.remove('search-mode'); q.blur(); };

  // voice search
  const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
  if (!SR) $('#voiceBtn').style.display = 'none';
  else {
    let rec = null;
    $('#voiceBtn').onclick = () => {
      rec = new SR(); rec.lang = navigator.language || 'en-US'; rec.interimResults = true;
      $('#voiceOverlay').classList.add('on'); $('#voiceText').textContent = 'Listening…';
      rec.onresult = e => { const r = e.results[e.results.length - 1]; $('#voiceText').textContent = r[0].transcript; if (r.isFinal) { q.value = r[0].transcript; $('#voiceOverlay').classList.remove('on'); doSearch(); } };
      rec.onerror = ev => { $('#voiceText').textContent = ev.error === 'not-allowed' ? 'Microphone permission denied' : 'Didn\'t catch that. Try again.'; setTimeout(() => $('#voiceOverlay').classList.remove('on'), 1400); };
      rec.onend = () => setTimeout(() => $('#voiceOverlay').classList.remove('on'), 300);
      rec.start();
    };
    $('#voiceCancel').onclick = () => { try { rec && rec.abort(); } catch (e) {} $('#voiceOverlay').classList.remove('on'); };
  }

  /* =========================================================
   * Router
   * ======================================================= */
  function parseRoute() {
    const [path, qs] = (location.hash.slice(1) || '/').split('?');
    let p = path || '/';
    try { p = decodeURIComponent(p); } catch (e) {}
    return { path: p, params: new URLSearchParams(qs || '') };
  }
  const routes = [
    [/^\/$/, home],
    [/^\/watch\/(.+)$/, watch],
    [/^\/shorts(?:\/(.+))?$/, shorts],
    [/^\/search$/, search],
    [/^\/subscriptions$/, subscriptions],
    [/^\/library$/, library],
    [/^\/history$/, historyPage],
    [/^\/playlist\/(.+)$/, playlistPage],
    [/^\/channel\/(.+)$/, channelPage],
    [/^\/upload$/, uploadPage],
    [/^\/settings$/, settingsPage],
    [/^\/trending$/, trending]
  ];
  const scrollPos = new Map();
  let cleanup = null, prevKey = null, navDepth = 0;
  window.addEventListener('hashchange', () => { navDepth++; route(); });

  function route() {
    if (prevKey != null) scrollPos.set(prevKey, scrollY);
    if (cleanup) { try { cleanup(); } catch (e) {} cleanup = null; }
    closePop(); closeModal(); closeSheet();
    document.body.classList.remove('drawer-open', 'hide-top', 'search-mode');
    const r = parseRoute();
    const key = location.hash || '#/';
    let match = null, fn = notFound;
    for (const [re, f] of routes) { const m = r.path.match(re); if (m) { match = m; fn = f; break; } }
    const name = fn.name;
    document.body.className = document.body.className.replace(/\broute-\S+/g, '').trim();
    document.body.classList.add('route-' + name);
    if (name !== 'watch' && player.item) {
      if (name === 'shorts') player.pause();
      if (!player.isMini()) player.mini();
    }
    if (name !== 'search') q.value = '';
    view.classList.remove('enter'); void view.offsetWidth; view.classList.add('enter');
    fn(match, r.params);
    hydrate(view);
    markNav();
    const y = scrollPos.get(key);
    if (name === 'watch') window.scrollTo(0, 0);
    else requestAnimationFrame(() => window.scrollTo(0, y || 0));
    prevKey = key;
  }

  player.onMiniRequest = () => { if (navDepth > 0) history.back(); else location.hash = '#/'; };
  player.onExpand = () => { if (player.item) location.hash = '#/watch/' + enc(player.item.id) + (watchCtx.list ? '?list=' + enc(watchCtx.list) : ''); };
  player.onClose = () => {};
  player.onNavigateNext = n => {
    const onWatch = document.body.classList.contains('route-watch');
    if (onWatch) location.hash = '#/watch/' + enc(n.id) + (watchCtx.list ? '?list=' + enc(watchCtx.list) : '');
    else { player.load(n); addHistory(n.id); watchCtx.current = n.id; player.updateNextBtn(); }
  };
  player.onTheater = () => {
    state.settings.theater = !state.settings.theater; save('settings');
    const w = $('.watch'); if (w) w.classList.toggle('theater', state.settings.theater);
  };
  const watchCtx = { current: null, list: null, shuffle: false, loopList: false };
  player.getNext = () => {
    const cur = watchCtx.current; if (!cur) return null;
    if (watchCtx.list) {
      const items = listItems(watchCtx.list);
      const i = items.findIndex(v => v.id === cur);
      if (watchCtx.shuffle && items.length > 1) { const others = items.filter(v => v.id !== cur); return others[Math.floor(Math.random() * others.length)]; }
      if (i >= 0 && i < items.length - 1) return items[i + 1];
      if (watchCtx.loopList && items.length) return items[0];
      return null;
    }
    return upNext(byId(cur))[0] || null;
  };

  /* =========================================================
   * Pages
   * ======================================================= */
  let homeChip = 'All';
  function home() {
    const cats = ['All'].concat(categories()).concat(['Recently uploaded', 'Watched', 'New to you']);
    let list = allVideos().filter(v => !state.hidden.includes(v.id));
    if (homeChip === 'Recently uploaded') list = list.slice().sort((a, b) => createdOf(b) - createdOf(a));
    else if (homeChip === 'Watched') list = list.filter(v => state.history.some(h => h.id === v.id));
    else if (homeChip === 'New to you') list = list.filter(v => !state.history.some(h => h.id === v.id));
    else if (homeChip !== 'All') list = list.filter(v => v.cat === homeChip);
    else list = personalise(list);

    const cont = state.history.map(h => byId(h.id)).filter(v => v && state.progress[v.id] > 5 && (!durOf(v.id) || state.progress[v.id] < durOf(v.id) - 8)).slice(0, 8);
    const cards = list.map(card);
    const shelf = `<section class="shelf"><h2 class="shelf-h">${ic('shorts', 'accent')} Shorts</h2><div class="hscroll">${data.shorts.map(shortCard).join('')}</div></section>`;
    if (homeChip === 'All' && cards.length > 4) cards.splice(Math.min(8, cards.length), 0, shelf);

    view.innerHTML = `
      <div class="chips-bar"><div class="chips" id="chips">${cats.map(c => `<button class="chip ${c === homeChip ? 'on' : ''}" data-chip="${esc(c)}">${esc(c)}</button>`).join('')}</div></div>
      ${homeChip === 'All' && cont.length ? `<section class="shelf"><h2 class="shelf-h">${ic('history', 'accent')} Continue watching</h2><div class="hscroll cont">${cont.map(card).join('')}</div></section>` : ''}
      ${cards.length ? `<div class="grid">${cards.join('')}</div>` : empty('play', 'Nothing here yet', homeChip === 'Watched' ? 'Videos you watch will appear here.' : 'Try another filter.')}`;
    $('#chips').addEventListener('click', e => {
      const c = e.target.closest('[data-chip]'); if (!c) return;
      homeChip = c.dataset.chip; scrollPos.delete('#/'); route();
      const nb = $(`[data-chip="${CSS.escape(homeChip)}"]`); if (nb) nb.scrollIntoView({ inline: 'center', block: 'nearest', behavior: 'smooth' });
    });
  }
  // light personalisation: boost subscribed channels and categories you watch
  function personalise(list) {
    const catScore = {};
    state.history.slice(0, 30).forEach((h, i) => { const v = byId(h.id); if (v) catScore[v.cat] = (catScore[v.cat] || 0) + (30 - i); });
    const watched = new Set(state.history.map(h => h.id));
    return list.map((v, i) => ({ v, s: (v.upload ? 1000 : 0) + (state.subs.includes(v.channel) ? 40 : 0) + (catScore[v.cat] || 0) * 0.8 - (watched.has(v.id) ? 25 : 0) - i * 0.5 }))
      .sort((a, b) => b.s - a.s).map(x => x.v);
  }

  function trending() {
    const list = allVideos().slice().sort((a, b) => viewsOf(b) / Math.max(1, (Date.now() - createdOf(b)) / 864e5) - viewsOf(a) / Math.max(1, (Date.now() - createdOf(a)) / 864e5));
    view.innerHTML = `<div class="page narrow"><h1 class="page-h">${ic('trend', 'accent')} Trending</h1>
      <div class="list">${list.map((v, i) => rowCard(v).replace('<div class="info">', `<span class="rank">#${i + 1}</span><div class="info">`)).join('')}</div></div>`;
  }

  /* ---------------- watch ---------------- */
  function upNext(v) {
    if (!v) return [];
    return allVideos().filter(x => x.id !== v.id).map(x => ({ x, s: (x.channel === v.channel ? 3 : 0) + (x.cat === v.cat ? 2 : 0) + ((x.tags || []).filter(t => (v.tags || []).includes(t)).length) + (state.history.some(h => h.id === x.id) ? -2 : 0) }))
      .sort((a, b) => b.s - a.s).map(o => o.x);
  }
  function listItems(list) {
    if (list === 'wl') return state.watchLater.map(byId).filter(Boolean);
    if (list === 'liked') return Object.keys(state.likes).filter(k => state.likes[k] === 1).map(byId).filter(Boolean);
    if (list === 'uploads') return uploads.list.slice();
    const p = state.playlists.find(p => p.id === list);
    return p ? p.items.map(byId).filter(Boolean) : [];
  }
  function listName(list) {
    return list === 'wl' ? 'Watch later' : list === 'liked' ? 'Liked videos' : list === 'uploads' ? 'Your videos' : (state.playlists.find(p => p.id === list) || {}).name || 'Playlist';
  }

  let commentSort = 'top';
  function watch(m, params) {
    const v = byId(m[1]);
    if (!v) { view.innerHTML = empty('play', 'Video unavailable', 'This video may have been deleted.', '<a class="btn" href="#/">Go home</a>'); return; }
    const list = params.get('list');
    if (watchCtx.list !== list) { watchCtx.shuffle = false; watchCtx.loopList = false; }
    watchCtx.current = v.id; watchCtx.list = list;
    const t = params.get('t');
    document.title = v.title + ' – VidFlow';

    const info = chInfo(v.channel);
    const nexts = upNext(v);
    const like = state.likes[v.id] || 0;
    const likes = (v.upload ? 0 : Math.round(viewsOf(v) * 0.04)) + (like === 1 ? 1 : 0);
    const subbed = state.subs.includes(v.channel);
    view.innerHTML = `
      <div class="watch ${state.settings.theater ? 'theater' : ''}">
        <div class="w-player"><div class="w-slot" id="slot"></div></div>
        <div class="w-primary">
          <h1 class="w-title">${esc(v.title)}</h1>
          <div class="w-bar">
            <div class="w-owner">
              ${avatar(v.channel, 'md')}
              <div class="w-ch"><a href="#/channel/${enc(v.channel)}"><b>${esc(v.channel)}</b></a><small>${fmt.num(info.subs)} subscribers</small></div>
              ${isMe(v.channel) ? `<a class="btn ghost" href="#/upload">Manage videos</a>` : `<button class="btn sub ${subbed ? 'subbed' : ''}" id="subBtn">${subbed ? ic('bell') + ' Subscribed' : 'Subscribe'}</button>`}
            </div>
            <div class="w-actions">
              <div class="pill-group">
                <button class="pill ${like === 1 ? 'on' : ''}" id="likeBtn" aria-label="Like">${ic('up')}<span>${fmt.num(likes)}</span></button>
                <button class="pill ${like === -1 ? 'on' : ''}" id="dislikeBtn" aria-label="Dislike">${ic('down')}</button>
              </div>
              <button class="pill" id="shareBtn">${ic('share')}<span>Share</span></button>
              <button class="pill ${state.watchLater.includes(v.id) ? 'on' : ''}" id="wlBtn">${ic('clock')}<span>Later</span></button>
              <button class="pill" id="saveBtn">${ic('save')}<span>Save</span></button>
              ${v.upload ? `<a class="pill" href="${esc(v.src[0])}" download="${esc(v.name || v.title + '.mp4')}">${ic('download')}<span>Download</span></a>` : ''}
              <button class="pill icon" data-more="${esc(v.id)}" aria-label="More">${ic('more')}</button>
            </div>
          </div>
          <div class="w-desc collapsed" id="desc">
            <b>${fmt.num(viewsOf(v))} views · ${fmt.ago(createdOf(v))}</b> ${(v.tags || []).slice(0, 4).map(t => `<a class="tag" href="#/search?q=${enc('#' + t.replace(/\s+/g, ''))}">#${esc(t.replace(/\s+/g, ''))}</a>`).join(' ')}
            <div class="w-desc-body">${linkify(v.desc || 'No description.')}</div>
            <div class="w-desc-ch">${avatar(v.channel, 'md')}<div><b>${esc(v.channel)}</b><small>${esc(info.about)}</small></div></div>
            <button class="w-more" id="descMore">…more</button>
          </div>
          <section class="comments" id="comments"></section>
        </div>
        <aside class="w-side">
          ${list ? playlistPanel(list, v.id) : ''}
          <div class="chips small"><button class="chip on" data-un="all">All</button><button class="chip" data-un="ch">From ${esc(v.channel)}</button><button class="chip" data-un="cat">${esc(v.cat)}</button></div>
          <div class="upnext" id="upnext">${nexts.map(x => compact(x)).join('')}</div>
        </aside>
      </div>`;

    // player
    const slot = $('#slot');
    if (player.item && player.item.id === v.id) {
      player.mount(slot);
      if (t != null) player.video.currentTime = +t;
    } else {
      player.mount(slot);
      player.load(v, { start: t != null ? +t : undefined });
      addHistory(v.id);
    }
    player.updateNextBtn();

    // swipe down on mobile player → mini player
    let sy = null;
    const ts = e => { if (player.root.classList.contains('fs')) return; sy = e.touches[0].clientY; };
    const te = e => { if (sy == null) return; const dy = e.changedTouches[0].clientY - sy; sy = null; if (dy > 90 && innerWidth < 900) player.onMiniRequest(); };
    player.root.addEventListener('touchstart', ts, { passive: true });
    player.root.addEventListener('touchend', te, { passive: true });
    cleanup = () => { player.root.removeEventListener('touchstart', ts); player.root.removeEventListener('touchend', te); document.title = 'VidFlow'; };

    // actions
    const sb = $('#subBtn');
    if (sb) sb.onclick = () => { toggleSub(v.channel); const on = state.subs.includes(v.channel); sb.classList.toggle('subbed', on); sb.innerHTML = on ? ic('bell') + ' Subscribed' : 'Subscribe'; $('.w-ch small').textContent = fmt.num(chInfo(v.channel).subs) + ' subscribers'; };
    const paintLikes = () => {
      const l = state.likes[v.id] || 0;
      $('#likeBtn').classList.toggle('on', l === 1); $('#dislikeBtn').classList.toggle('on', l === -1);
      $('#likeBtn span').textContent = fmt.num((v.upload ? 0 : Math.round(viewsOf(v) * 0.04)) + (l === 1 ? 1 : 0));
    };
    $('#likeBtn').onclick = e => { setLike(v.id, 1); paintLikes(); pulse(e.currentTarget); };
    $('#dislikeBtn').onclick = e => { setLike(v.id, -1); paintLikes(); pulse(e.currentTarget); };
    $('#shareBtn').onclick = () => shareModal(v);
    $('#wlBtn').onclick = e => { toggleWatchLater(v.id); e.currentTarget.classList.toggle('on', state.watchLater.includes(v.id)); };
    $('#saveBtn').onclick = () => saveModal(v.id);
    const desc = $('#desc');
    desc.addEventListener('click', e => { if (desc.classList.contains('collapsed') && !e.target.closest('a')) { desc.classList.remove('collapsed'); $('#descMore').textContent = 'Show less'; } });
    $('#descMore').onclick = e => { e.stopPropagation(); const c = desc.classList.toggle('collapsed'); e.target.textContent = c ? '…more' : 'Show less'; };

    // up next filters
    $('.w-side .chips').addEventListener('click', e => {
      const c = e.target.closest('[data-un]'); if (!c) return;
      $$('.w-side .chips .chip').forEach(x => x.classList.toggle('on', x === c));
      const f = c.dataset.un;
      const l = nexts.filter(x => f === 'all' || (f === 'ch' ? x.channel === v.channel : x.cat === v.cat));
      $('#upnext').innerHTML = l.length ? l.map(x => compact(x)).join('') : '<p class="muted small pad">No more videos here.</p>';
      hydrate($('#upnext'));
    });
    const pp = $('.pl-panel');
    if (pp) {
      pp.addEventListener('click', e => {
        const b = e.target.closest('[data-plact]'); if (!b) return;
        if (b.dataset.plact === 'shuffle') watchCtx.shuffle = !watchCtx.shuffle;
        if (b.dataset.plact === 'loop') watchCtx.loopList = !watchCtx.loopList;
        if (b.dataset.plact === 'toggle') pp.classList.toggle('closed');
        b.classList.toggle('on', b.dataset.plact === 'shuffle' ? watchCtx.shuffle : watchCtx.loopList);
        player.updateNextBtn();
      });
      const cur = pp.querySelector('.cur'); if (cur) cur.scrollIntoView({ block: 'nearest' });
    }
    renderComments(v);
  }
  function pulse(el) { el.classList.remove('pulse'); void el.offsetWidth; el.classList.add('pulse'); }
  function compact(x, listParam = '') {
    return `<a class="compact" href="#/watch/${enc(x.id)}${listParam}">
      ${thumbHTML(x).replace(/^<a /, '<span ').replace(/<\/a>\s*$/, '</span>').replace(/href="[^"]*"/, '')}
      <span class="c-info"><b>${esc(x.title)}</b><small>${esc(x.channel)}</small><small>${metaLine(x)}</small></span>
    </a>`;
  }
  function playlistPanel(list, cur) {
    const items = listItems(list);
    const i = items.findIndex(x => x.id === cur);
    return `<div class="pl-panel">
      <div class="pl-head"><div><b>${esc(listName(list))}</b><small>${i + 1} / ${items.length}</small></div>
        <div class="pl-tools"><button class="icon-btn ${watchCtx.loopList ? 'on' : ''}" data-plact="loop" title="Loop playlist">${ic('loop')}</button><button class="icon-btn ${watchCtx.shuffle ? 'on' : ''}" data-plact="shuffle" title="Shuffle">${ic('shuffle')}</button><button class="icon-btn" data-plact="toggle" title="Collapse">${ic('chevron')}</button></div></div>
      <div class="pl-items">${items.map((x, n) => `<a class="pl-item ${x.id === cur ? 'cur' : ''}" href="#/watch/${enc(x.id)}?list=${enc(list)}"><span class="n">${x.id === cur ? ic('play') : n + 1}</span>${compact(x).replace(/^<a [^>]*>/, '<span class="compact">').replace(/<\/a>\s*$/, '</span>')}</a>`).join('')}</div>
    </div>`;
  }

  /* ---------------- comments ---------------- */
  function renderComments(v) {
    const box = $('#comments'); if (!box) return;
    const list = (state.comments[v.id] || []).slice();
    if (commentSort === 'top') list.sort((a, b) => b.likes - a.likes || b.at - a.at); else list.sort((a, b) => b.at - a.at);
    const me = state.user.name || 'You';
    box.innerHTML = `
      <div class="c-head"><h3>${list.length} Comment${list.length === 1 ? '' : 's'}</h3>
        <button class="sortbtn" id="cSort">${ic('sort')} ${commentSort === 'top' ? 'Top comments' : 'Newest first'}</button></div>
      <form class="c-form" id="cForm">
        <i class="avatar" style="--c:${chInfo(me).color}">${esc(me[0])}</i>
        <div class="c-input"><textarea name="t" rows="1" placeholder="Add a comment…" maxlength="2000"></textarea>
          <div class="c-btns"><span class="emojis">${['😀', '😂', '😍', '🔥', '👏', '🙏'].map(e => `<button type="button" data-emo="${e}">${e}</button>`).join('')}</span><button type="button" class="btn ghost" id="cCancel">Cancel</button><button class="btn" id="cSend" disabled>Comment</button></div></div>
      </form>
      ${list.length ? list.map(c => `
        <div class="c" data-cid="${c.id}">
          <i class="avatar" style="--c:${chInfo(c.author).color}">${esc(c.author[0])}</i>
          <div class="c-body">
            <div class="c-meta"><b>@${esc(c.author.replace(/\s+/g, '').toLowerCase())}</b> <small>${fmt.ago(c.at)}${c.edited ? ' (edited)' : ''}</small></div>
            <div class="c-text">${linkify(c.text)}</div>
            <div class="c-acts"><button class="icon-btn sm ${c.liked ? 'on' : ''}" data-clike>${ic('up')}</button><span>${c.likes || ''}</span>
              <button class="icon-btn sm" data-cedit title="Edit">${ic('edit')}</button><button class="icon-btn sm" data-cdel title="Delete">${ic('trash')}</button></div>
          </div>
        </div>`).join('') : `<p class="muted pad">No comments yet. Be the first to say something!</p>`}`;
    const form = $('#cForm'), ta = form.t;
    const fit = () => { ta.style.height = 'auto'; ta.style.height = ta.scrollHeight + 'px'; $('#cSend').disabled = !ta.value.trim(); };
    ta.addEventListener('focus', () => form.classList.add('open'));
    ta.addEventListener('input', fit);
    ta.addEventListener('keydown', e => { if (e.key === 'Enter' && (e.ctrlKey || e.metaKey)) form.requestSubmit(); });
    form.addEventListener('click', e => { const em = e.target.closest('[data-emo]'); if (em) { ta.setRangeText(em.dataset.emo, ta.selectionStart, ta.selectionEnd, 'end'); ta.focus(); fit(); } });
    $('#cCancel').onclick = () => { ta.value = ''; fit(); form.classList.remove('open'); };
    form.addEventListener('submit', e => {
      e.preventDefault();
      const t = ta.value.trim(); if (!t) return;
      (state.comments[v.id] = state.comments[v.id] || []).push({ id: uid(), text: t, at: Date.now(), likes: 0, author: me });
      save('comments'); commentSort = 'new'; renderComments(v); toast('Comment added');
    });
    $('#cSort').onclick = () => { commentSort = commentSort === 'top' ? 'new' : 'top'; renderComments(v); };
    box._v = v;
    if (box._bound) return;
    box._bound = true;
    box.addEventListener('click', e => {
      const v = box._v;
      const c = e.target.closest('.c'); if (!c || !c.dataset.cid) return;
      const arr = state.comments[v.id]; const cm = arr.find(x => x.id === c.dataset.cid); if (!cm) return;
      if (e.target.closest('[data-clike]')) { cm.liked = !cm.liked; cm.likes = (cm.likes || 0) + (cm.liked ? 1 : -1); save('comments'); renderComments(v); }
      else if (e.target.closest('[data-cdel]')) { state.comments[v.id] = arr.filter(x => x !== cm); save('comments'); renderComments(v); toast('Comment deleted'); }
      else if (e.target.closest('[data-cedit]')) {
        const txt = c.querySelector('.c-text');
        txt.innerHTML = `<form class="c-edit"><textarea rows="2">${esc(cm.text)}</textarea><div class="c-btns"><button type="button" class="btn ghost" data-x>Cancel</button><button class="btn">Save</button></div></form>`;
        const f = txt.querySelector('form'); f.querySelector('textarea').focus();
        f.querySelector('[data-x]').onclick = () => renderComments(v);
        f.onsubmit = ev => { ev.preventDefault(); const nt = f.querySelector('textarea').value.trim(); if (nt) { cm.text = nt; cm.edited = true; save('comments'); } renderComments(v); };
      }
    });
  }

  /* ---------------- shorts ---------------- */
  function shorts(m) {
    const startId = m && m[1];
    const list = data.shorts.slice();
    if (startId) { const i = list.findIndex(s => s.id === startId); if (i > 0) list.push(...list.splice(0, i)); }
    view.innerHTML = `<div class="shorts" id="shorts">${list.map(s => {
      const liked = state.shortLikes[s.id] === 1;
      return `<section class="short" data-sid="${esc(s.id)}" style="--c:${chInfo(s.channel).color}">
        <div class="s-frame">
          <video playsinline webkit-playsinline loop preload="none" ${s.poster ? `poster="${esc(s.poster)}"` : ''}></video>
          <div class="s-state">${ic('play')}</div>
          <div class="s-spin"></div>
          <div class="s-info">
            <div class="s-ch">${avatar(s.channel, 'sm')}<a href="#/channel/${enc(s.channel)}">@${esc(s.channel.replace(/\s+/g, '').toLowerCase())}</a>
              ${isMe(s.channel) ? '' : `<button class="btn sm sub ${state.subs.includes(s.channel) ? 'subbed' : ''}" data-ssub>${state.subs.includes(s.channel) ? 'Subscribed' : 'Subscribe'}</button>`}</div>
            <p>${esc(s.title)}</p>
          </div>
          <div class="s-prog"><i></i></div>
        </div>
        <div class="s-actions">
          <button data-slike class="${liked ? 'on' : ''}"><i>${ic('up')}</i><span>${fmt.num(s.likes + (liked ? 1 : 0))}</span></button>
          <button data-sdis class="${state.shortLikes[s.id] === -1 ? 'on' : ''}"><i>${ic('down')}</i><span>Dislike</span></button>
          <button data-scom><i>${ic('comment')}</i><span>${(state.comments[s.id] || []).length || 'Comments'}</span></button>
          <button data-sshare><i>${ic('share')}</i><span>Share</span></button>
          <button data-smute><i class="mute-ic">${ic(state.settings.shortsMuted ? 'mute' : 'vol')}</i><span>Sound</span></button>
        </div>
      </section>`;
    }).join('')}</div>`;
    const feed = $('#shorts');
    const vids = new Map();
    let active = null;
    const activate = sec => {
      if (active === sec) return;
      if (active) { const ov = active.querySelector('video'); ov.pause(); }
      active = sec;
      const id = sec.dataset.sid;
      if (history.replaceState) history.replaceState(null, '', '#/shorts/' + enc(id));
      const s = shortById(id);
      const vEl = sec.querySelector('video');
      prime(sec);
      // preload neighbours for instant swipes
      [sec.previousElementSibling, sec.nextElementSibling].forEach(n => n && prime(n, true));
      vEl.muted = !!state.settings.shortsMuted;
      vEl.currentTime = 0;
      const p = vEl.play(); if (p && p.catch) p.catch(() => { vEl.muted = true; vEl.play().catch(() => {}); sec.querySelector('.mute-ic').innerHTML = ic('mute'); });
      sec.classList.remove('paused');
      if (!state.history.some(h => h.id === s.id)) { /* shorts don't go to watch history */ }
    };
    function prime(sec, pre) {
      const vEl = sec.querySelector('video'); if (vEl.dataset.ready) return;
      const s = shortById(sec.dataset.sid);
      let i = 0;
      vEl.dataset.ready = 1;
      vEl.preload = pre ? 'metadata' : 'auto';
      vEl.src = s.src[0];
      vEl.onerror = () => { if (++i < s.src.length) { vEl.src = s.src[i]; if (sec === active) vEl.play().catch(() => {}); } else sec.classList.add('failed'); };
      vEl.onwaiting = () => sec.classList.add('loading');
      vEl.onplaying = () => sec.classList.remove('loading');
      vEl.ontimeupdate = () => { sec.querySelector('.s-prog i').style.transform = `scaleX(${vEl.currentTime / (vEl.duration || 1)})`; };
    }
    const obs = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting && e.intersectionRatio > 0.6) activate(e.target); }), { root: feed, threshold: [0.6] });
    $$('.short', feed).forEach(s => obs.observe(s));
    feed.addEventListener('click', e => {
      const sec = e.target.closest('.short'); if (!sec) return;
      const s = shortById(sec.dataset.sid), vEl = sec.querySelector('video');
      const btn = e.target.closest('button');
      if (btn) {
        if (btn.hasAttribute('data-slike') || btn.hasAttribute('data-sdis')) {
          const val = btn.hasAttribute('data-slike') ? 1 : -1;
          state.shortLikes[s.id] = state.shortLikes[s.id] === val ? 0 : val; save('shortLikes');
          sec.querySelector('[data-slike]').classList.toggle('on', state.shortLikes[s.id] === 1);
          sec.querySelector('[data-sdis]').classList.toggle('on', state.shortLikes[s.id] === -1);
          sec.querySelector('[data-slike] span').textContent = fmt.num(s.likes + (state.shortLikes[s.id] === 1 ? 1 : 0));
          pulse(btn);
        } else if (btn.hasAttribute('data-smute')) {
          state.settings.shortsMuted = !state.settings.shortsMuted; save('settings');
          $$('.short video', feed).forEach(x => { x.muted = state.settings.shortsMuted; });
          $$('.mute-ic', feed).forEach(x => { x.innerHTML = ic(state.settings.shortsMuted ? 'mute' : 'vol'); });
        } else if (btn.hasAttribute('data-sshare')) shareModal(s, 0, 'shorts');
        else if (btn.hasAttribute('data-scom')) shortComments(s, sec);
        else if (btn.hasAttribute('data-ssub')) { toggleSub(s.channel); $$(`.short [data-ssub]`, feed).forEach(b => { const sc = shortById(b.closest('.short').dataset.sid); if (sc.channel === s.channel) { b.classList.toggle('subbed', state.subs.includes(s.channel)); b.textContent = state.subs.includes(s.channel) ? 'Subscribed' : 'Subscribe'; } }); }
        return;
      }
      if (e.target.closest('a')) return;
      const now = Date.now();
      if (now - lastTapAt < 300) { // double tap = like
        clearTimeout(tapT); lastTapAt = 0;
        if (state.shortLikes[s.id] !== 1) sec.querySelector('[data-slike]').click();
        const h = document.createElement('div'); h.className = 's-heart'; h.innerHTML = ic('up');
        const r = sec.querySelector('.s-frame').getBoundingClientRect();
        h.style.left = e.clientX - r.left + 'px'; h.style.top = e.clientY - r.top + 'px';
        sec.querySelector('.s-frame').appendChild(h); setTimeout(() => h.remove(), 800);
        return;
      }
      lastTapAt = now;
      tapT = setTimeout(() => toggleShort(sec), 260);
    });
    let tapT = 0, lastTapAt = 0;
    function toggleShort(sec) {
      const vEl = sec.querySelector('video');
      if (vEl.paused) { vEl.play().catch(() => {}); sec.classList.remove('paused'); } else { vEl.pause(); sec.classList.add('paused'); }
    }
    const key = e => {
      if (e.target.closest('input, textarea')) return;
      if (e.key === 'ArrowDown' || e.key === 'j') { e.preventDefault(); feed.scrollBy({ top: feed.clientHeight, behavior: 'smooth' }); }
      if (e.key === 'ArrowUp') { e.preventDefault(); feed.scrollBy({ top: -feed.clientHeight, behavior: 'smooth' }); }
      if ((e.key === ' ' || e.key === 'k') && active) { e.preventDefault(); toggleShort(active); }
      if (e.key === 'm') active && active.querySelector('[data-smute]').click();
    };
    document.addEventListener('keydown', key);
    cleanup = () => { obs.disconnect(); document.removeEventListener('keydown', key); $$('video', feed).forEach(v => { v.pause(); v.removeAttribute('src'); v.load(); }); };
    const first = feed.firstElementChild; if (first) requestAnimationFrame(() => activate(first));
  }
  function shortComments(s, sec) {
    const draw = () => {
      const list = (state.comments[s.id] || []).slice().reverse();
      openSheet(`<div class="m-head"><h3>Comments <small class="muted">${list.length}</small></h3><button class="icon-btn" data-close>${ic('close')}</button></div>
        <div class="sheet-body">${list.length ? list.map(c => `<div class="c"><i class="avatar" style="--c:${chInfo(c.author).color}">${esc(c.author[0])}</i><div class="c-body"><div class="c-meta"><b>@${esc(c.author.toLowerCase())}</b> <small>${fmt.ago(c.at)}</small></div><div class="c-text">${linkify(c.text)}</div></div></div>`).join('') : '<p class="muted pad">No comments yet.</p>'}</div>
        <form class="sheet-form"><input name="t" placeholder="Add a comment…" maxlength="500" autocomplete="off"><button class="btn">Post</button></form>`, card => {
        card.querySelector('form').onsubmit = e => {
          e.preventDefault(); const t = e.target.t.value.trim(); if (!t) return;
          (state.comments[s.id] = state.comments[s.id] || []).push({ id: uid(), text: t, at: Date.now(), likes: 0, author: state.user.name || 'You' });
          save('comments'); sec.querySelector('[data-scom] span').textContent = state.comments[s.id].length; draw();
        };
      });
    };
    draw();
  }

  /* ---------------- search ---------------- */
  function search(m, params) {
    const raw = params.get('q') || '';
    q.value = raw;
    const type = params.get('type') || 'all', sort = params.get('sort') || 'rel', dur = params.get('dur') || 'any';
    const terms = raw.toLowerCase().replace(/^#/, '').split(/\s+/).filter(Boolean);
    const score = v => {
      let s = 0;
      const title = v.title.toLowerCase(), tags = (v.tags || []).join(' ').toLowerCase().replace(/\s+/g, ''), desc = (v.desc || '').toLowerCase();
      for (const t of terms) {
        if (title.includes(t)) s += 5;
        if (tags.includes(t)) s += 3;
        if (v.channel.toLowerCase().includes(t)) s += 3;
        if ((v.cat || '').toLowerCase() === t) s += 4;
        if (desc.includes(t)) s += 1;
      }
      return s;
    };
    let vids = allVideos().map(v => ({ v, s: score(v) })).filter(x => x.s > 0);
    if (dur !== 'any') vids = vids.filter(({ v }) => { const d = durOf(v.id); if (!d) return false; return dur === 'short' ? d < 240 : dur === 'mid' ? d >= 240 && d <= 1200 : d > 1200; });
    if (sort === 'date') vids.sort((a, b) => createdOf(b.v) - createdOf(a.v));
    else if (sort === 'views') vids.sort((a, b) => viewsOf(b.v) - viewsOf(a.v));
    else vids.sort((a, b) => b.s - a.s || viewsOf(b.v) - viewsOf(a.v));
    const chans = Object.keys(data.channels).filter(n => terms.some(t => n.toLowerCase().includes(t)));
    const sh = data.shorts.filter(s => terms.some(t => s.title.toLowerCase().includes(t) || s.channel.toLowerCase().includes(t)));
    const chip = (k, val, label, cur) => `<a class="chip ${cur === val ? 'on' : ''}" href="#/search?${new URLSearchParams(Object.assign({ q: raw, type, sort, dur }, { [k]: val }))}">${label}</a>`;
    view.innerHTML = `<div class="page narrow">
      <div class="filters">
        <div class="chips">${chip('type', 'all', 'All', type)}${chip('type', 'videos', 'Videos', type)}${chip('type', 'shorts', 'Shorts', type)}${chip('type', 'channels', 'Channels', type)}</div>
        <div class="chips">${chip('sort', 'rel', 'Relevance', sort)}${chip('sort', 'date', 'Upload date', sort)}${chip('sort', 'views', 'View count', sort)}
          ${chip('dur', 'any', 'Any length', dur)}${chip('dur', 'short', 'Under 4 min', dur)}${chip('dur', 'mid', '4–20 min', dur)}${chip('dur', 'long', 'Over 20 min', dur)}</div>
      </div>
      ${(type === 'all' || type === 'channels') ? chans.map(n => { const c = chInfo(n); return `<div class="ch-row">${avatar(n, 'xl')}<div><a href="#/channel/${enc(n)}"><b>${esc(n)}</b></a><small>${fmt.num(c.subs)} subscribers · ${allVideos().filter(v => v.channel === n).length} videos</small><p class="muted small">${esc(c.about)}</p></div><button class="btn sub ${state.subs.includes(n) ? 'subbed' : ''}" data-subch="${esc(n)}">${state.subs.includes(n) ? 'Subscribed' : 'Subscribe'}</button></div>`; }).join('') : ''}
      ${(type === 'all' || type === 'shorts') && sh.length ? `<section class="shelf"><h2 class="shelf-h">${ic('shorts', 'accent')} Shorts</h2><div class="hscroll">${sh.map(shortCard).join('')}</div></section>` : ''}
      ${type === 'all' || type === 'videos' ? `<div class="list">${vids.map(x => rowCard(x.v)).join('')}</div>` : ''}
      ${!vids.length && !chans.length && !sh.length ? empty('search', 'No results found', 'Try different keywords or remove search filters.') : ''}
    </div>`;
    view.addEventListener('click', subChHandler);
    cleanup = () => view.removeEventListener('click', subChHandler);
  }
  function subChHandler(e) {
    const b = e.target.closest('[data-subch]'); if (!b) return;
    toggleSub(b.dataset.subch);
    const on = state.subs.includes(b.dataset.subch);
    b.classList.toggle('subbed', on); b.innerHTML = on ? ic('bell') + ' Subscribed' : 'Subscribe';
  }

  /* ---------------- subscriptions ---------------- */
  function subscriptions() {
    if (!state.subs.length) {
      const sugg = Object.keys(data.channels);
      view.innerHTML = `<div class="page">${empty('subs', "Don't miss new videos", 'Subscribe to channels to see their latest videos here.')}
        <h2 class="shelf-h center">Channels you may like</h2>
        <div class="ch-grid">${sugg.map(n => `<div class="ch-tile">${avatar(n, 'xl')}<b>${esc(n)}</b><small>${fmt.num(chInfo(n).subs)} subscribers</small><button class="btn sub sm" data-subch="${esc(n)}">Subscribe</button></div>`).join('')}</div></div>`;
      const h = e => { if (e.target.closest('[data-subch]')) { subChHandler(e); if (state.subs.length === 1) setTimeout(route, 400); } };
      view.addEventListener('click', h); cleanup = () => view.removeEventListener('click', h);
      return;
    }
    const vids = allVideos().filter(v => state.subs.includes(v.channel)).sort((a, b) => createdOf(b) - createdOf(a));
    view.innerHTML = `
      <div class="subs-strip">${state.subs.map(n => `<a href="#/channel/${enc(n)}" class="ss">${avatar(n, 'lg').replace(/<a /, '<span ').replace(/<\/a>/, '</span>').replace(/href="[^"]*"/, '')}<span>${esc(n)}</span></a>`).join('')}</div>
      <h2 class="shelf-h pad">Latest</h2>
      <div class="grid">${vids.map(card).join('')}</div>`;
  }

  /* ---------------- library ---------------- */
  function library() {
    const hist = state.history.map(h => byId(h.id)).filter(Boolean).slice(0, 12);
    const wl = listItems('wl'), liked = listItems('liked');
    const sec = (icon, title, href, items, count) => `<section class="lib-sec"><div class="lib-h"><h2>${ic(icon)} ${title} ${count != null ? `<small>${count}</small>` : ''}</h2>${href ? `<a class="btn ghost sm" href="${href}">See all</a>` : ''}</div>
      ${items.length ? `<div class="hscroll">${items.map(card).join('')}</div>` : `<p class="muted small pad">Nothing here yet.</p>`}</section>`;
    const plTile = (href, name, items, sub) => {
      const f = items[0];
      return `<a class="pl-tile" href="${href}"><span class="pl-cover" style="--c:${f ? chInfo(f.channel).color : '#666'}">${f && f.poster ? `<img src="${esc(f.poster)}" alt="" loading="lazy" onerror="this.remove()">` : ''}<span class="pl-count">${ic('save')} ${items.length}</span></span><b>${esc(name)}</b><small>${esc(sub)}</small></a>`;
    };
    view.innerHTML = `<div class="page">
      <div class="lib-me"><span class="avatar xl" style="--c:${chInfo(state.user.name || 'You').color}">${esc((state.user.name || 'Y')[0])}</span>
        <div><h1>${esc(state.user.name || 'You')}</h1><small class="muted">${state.subs.length} subscriptions · ${uploads.list.length} uploads · ${state.history.length} watched</small>
        <div class="row-btns"><button class="btn ghost sm" id="rename">${ic('edit')} Change name</button><a class="btn ghost sm" href="#/settings">${ic('gear')} Settings</a></div></div></div>
      ${sec('history', 'History', '#/history', hist)}
      <section class="lib-sec"><div class="lib-h"><h2>${ic('save')} Playlists</h2><button class="btn ghost sm" id="newPl">${ic('plus')} New playlist</button></div>
        <div class="pl-grid">
          ${plTile('#/playlist/wl', 'Watch later', wl, 'Private · ' + wl.length + ' videos')}
          ${plTile('#/playlist/liked', 'Liked videos', liked, 'Private · ' + liked.length + ' videos')}
          ${uploads.list.length ? plTile('#/playlist/uploads', 'Your videos', uploads.list, uploads.list.length + ' videos') : ''}
          ${state.playlists.map(p => plTile('#/playlist/' + p.id, p.name, listItems(p.id), 'Playlist · ' + p.items.length + ' videos')).join('')}
        </div></section>
      ${sec('clock', 'Watch later', '#/playlist/wl', wl.slice(0, 12), wl.length)}
      ${sec('up', 'Liked videos', '#/playlist/liked', liked.slice(0, 12), liked.length)}
    </div>`;
    $('#newPl').onclick = () => openModal(`<div class="m-head"><h3>New playlist</h3><button class="icon-btn" data-close>${ic('close')}</button></div>
      <form id="npf" class="stack"><input name="n" placeholder="Title" maxlength="80" autofocus required><div class="row-btns end"><button type="button" class="btn ghost" data-close>Cancel</button><button class="btn">Create</button></div></form>`, c => {
      c.querySelector('#npf').onsubmit = e => { e.preventDefault(); state.playlists.unshift({ id: 'pl_' + uid(), name: e.target.n.value.trim(), items: [], created: Date.now() }); save('playlists'); renderSidebar(); closeModal(); route(); toast('Playlist created'); };
    });
    $('#rename').onclick = () => openModal(`<div class="m-head"><h3>Your name</h3><button class="icon-btn" data-close>${ic('close')}</button></div>
      <form id="rnf" class="stack"><input name="n" value="${esc(state.user.name || 'You')}" maxlength="40" autofocus required><p class="small muted">Shown on your comments and uploads.</p><div class="row-btns end"><button class="btn">Save</button></div></form>`, c => {
      c.querySelector('#rnf').onsubmit = async e => {
        e.preventDefault();
        const old = state.user.name || 'You', n = e.target.n.value.trim() || 'You';
        state.user.name = n; save('user');
        Object.values(state.comments).forEach(arr => arr.forEach(cm => { if (cm.author === old) cm.author = n; })); save('comments');
        await uploads.load(); closeModal(); route(); $('.avatar.me').textContent = n[0].toUpperCase();
      };
    });
  }

  /* ---------------- history ---------------- */
  function historyPage(m, params) {
    const f = (params.get('f') || '').toLowerCase();
    const rows = state.history.map(h => ({ h, v: byId(h.id) })).filter(x => x.v && (!f || x.v.title.toLowerCase().includes(f) || x.v.channel.toLowerCase().includes(f)));
    const groups = [];
    const dayKey = ts => { const d = new Date(ts), t = new Date(); const diff = Math.floor((new Date(t.toDateString()) - new Date(d.toDateString())) / 864e5); return diff === 0 ? 'Today' : diff === 1 ? 'Yesterday' : diff < 7 ? d.toLocaleDateString(undefined, { weekday: 'long' }) : d.toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' }); };
    rows.forEach(x => { const k = dayKey(x.h.at); let g = groups.find(g => g.k === k); if (!g) groups.push(g = { k, items: [] }); g.items.push(x.v); });
    view.innerHTML = `<div class="page split">
      <div class="split-main"><h1 class="page-h">Watch history</h1>
        ${groups.length ? groups.map(g => `<h3 class="day">${esc(g.k)}</h3><div class="list">${g.items.map(v => rowCard(v)).join('')}</div>`).join('') : empty('history', f ? 'No matches' : 'No watch history', state.settings.historyPaused ? 'Watch history is paused.' : 'Videos you watch will show up here.')}
      </div>
      <aside class="split-side">
        <form class="hsearch" id="hsf">${ic('search')}<input name="f" placeholder="Search watch history" value="${esc(f)}"></form>
        <button class="side-act" id="clearH">${ic('trash')} Clear all watch history</button>
        <button class="side-act" id="pauseH">${ic(state.settings.historyPaused ? 'play' : 'pause')} ${state.settings.historyPaused ? 'Turn on watch history' : 'Pause watch history'}</button>
        <button class="side-act" id="clearS">${ic('search')} Clear search history</button>
      </aside></div>`;
    $('#hsf').onsubmit = e => { e.preventDefault(); location.hash = '#/history' + (e.target.f.value ? '?f=' + enc(e.target.f.value) : ''); };
    $('#clearH').onclick = () => confirmBox('Clear watch history?', 'Your VidFlow watch history and resume positions will be cleared from this device.', 'Clear', () => { state.history = []; state.progress = {}; save('history'); save('progress'); route(); toast('Watch history cleared'); });
    $('#pauseH').onclick = () => { state.settings.historyPaused = !state.settings.historyPaused; save('settings'); route(); toast(state.settings.historyPaused ? 'Watch history paused' : 'Watch history on'); };
    $('#clearS').onclick = () => { state.searches = []; save('searches'); toast('Search history cleared'); };
  }
  function confirmBox(title, text, ok, fn) {
    openModal(`<h3>${esc(title)}</h3><p class="muted">${esc(text)}</p><div class="row-btns end"><button class="btn ghost" data-close>Cancel</button><button class="btn danger" id="okBtn">${esc(ok)}</button></div>`,
      c => { c.querySelector('#okBtn').onclick = () => { closeModal(); fn(); }; });
  }

  /* ---------------- playlist ---------------- */
  function playlistPage(m) {
    const id = m[1];
    const items = listItems(id);
    const custom = id.startsWith('pl_') ? state.playlists.find(p => p.id === id) : null;
    if (id.startsWith('pl_') && !custom) { view.innerHTML = empty('save', 'Playlist not found', 'It may have been deleted.'); return; }
    const f = items[0];
    const lp = '?list=' + enc(id);
    view.innerHTML = `<div class="page playlist">
      <div class="pl-hero" style="--c:${f ? chInfo(f.channel).color : '#7c5cff'}">
        <div class="pl-hero-cover">${f && f.poster ? `<img src="${esc(f.poster)}" alt="" onerror="this.remove()">` : ic('save')}</div>
        <h1>${esc(listName(id))}</h1>
        <small>${esc(state.user.name || 'You')} · ${items.length} videos · ${id === 'wl' || id === 'liked' ? 'Private' : 'On this device'}</small>
        <div class="row-btns">
          ${items.length ? `<a class="btn light" href="#/watch/${enc(items[0].id)}${lp}">${ic('play')} Play all</a><button class="btn ghost" id="shuf">${ic('shuffle')} Shuffle</button>` : ''}
          ${custom ? `<button class="icon-btn" id="plRen" title="Rename">${ic('edit')}</button><button class="icon-btn" id="plDel" title="Delete playlist">${ic('trash')}</button>` : ''}
        </div>
      </div>
      <div class="pl-list">${items.length ? items.map((v, i) => `<div class="pl-row" draggable="${custom ? 'true' : 'false'}" data-i="${i}"><span class="n">${i + 1}</span>${rowCard(v, '', lp)}</div>`).join('') : empty('save', 'No videos in this playlist yet', 'Use "Save" on any video to add it here.')}</div>
    </div>`;
    const sh = $('#shuf');
    if (sh) sh.onclick = () => { watchCtx.shuffle = true; watchCtx.list = id; const r = items[Math.floor(Math.random() * items.length)]; location.hash = '#/watch/' + enc(r.id) + lp; setTimeout(() => { watchCtx.shuffle = true; }, 0); };
    if (custom) {
      $('#plDel').onclick = () => confirmBox('Delete playlist?', `"${custom.name}" will be deleted.`, 'Delete', () => { state.playlists = state.playlists.filter(p => p !== custom); save('playlists'); renderSidebar(); location.hash = '#/library'; });
      $('#plRen').onclick = () => openModal(`<div class="m-head"><h3>Rename playlist</h3><button class="icon-btn" data-close>${ic('close')}</button></div><form class="stack" id="rf"><input name="n" value="${esc(custom.name)}" maxlength="80" autofocus required><div class="row-btns end"><button class="btn">Save</button></div></form>`,
        c => { c.querySelector('#rf').onsubmit = e => { e.preventDefault(); custom.name = e.target.n.value.trim(); save('playlists'); renderSidebar(); closeModal(); route(); }; });
      // drag to reorder
      let from = null;
      view.addEventListener('dragstart', e => { const r = e.target.closest('.pl-row'); if (r) { from = +r.dataset.i; r.classList.add('dragging'); } });
      view.addEventListener('dragover', e => { if (from != null) e.preventDefault(); });
      view.addEventListener('drop', e => {
        const r = e.target.closest('.pl-row'); if (!r || from == null) return; e.preventDefault();
        const to = +r.dataset.i; const [x] = custom.items.splice(from, 1); custom.items.splice(to, 0, x); from = null; save('playlists'); route();
      });
      view.addEventListener('dragend', () => { from = null; $$('.dragging').forEach(x => x.classList.remove('dragging')); });
    }
  }

  /* ---------------- channel ---------------- */
  function channelPage(m, params) {
    const name = m[1];
    const c = chInfo(name);
    const tab = params.get('tab') || 'videos', sort = params.get('sort') || 'new';
    let vids = allVideos().filter(v => v.channel === name);
    vids.sort(sort === 'popular' ? (a, b) => viewsOf(b) - viewsOf(a) : sort === 'old' ? (a, b) => createdOf(a) - createdOf(b) : (a, b) => createdOf(b) - createdOf(a));
    const sh = data.shorts.filter(s => s.channel === name);
    const t = (k, l) => `<a class="tab ${tab === k ? 'on' : ''}" href="#/channel/${enc(name)}?tab=${k}">${l}</a>`;
    const total = vids.reduce((a, v) => a + viewsOf(v), 0);
    view.innerHTML = `<div class="page channel">
      <div class="banner" style="--c:${c.color}"></div>
      <div class="ch-head">${avatar(name, 'xxl')}
        <div><h1>${esc(name)}</h1><small class="muted">@${esc(name.replace(/\s+/g, '').toLowerCase())} · ${fmt.num(c.subs)} subscribers · ${vids.length} videos</small><p class="muted small">${esc(c.about)}</p>
        ${isMe(name) ? `<a class="btn" href="#/upload">${ic('create')} Upload video</a>` : `<button class="btn sub ${state.subs.includes(name) ? 'subbed' : ''}" data-subch="${esc(name)}">${state.subs.includes(name) ? ic('bell') + ' Subscribed' : 'Subscribe'}</button>`}</div></div>
      <nav class="tabs">${t('videos', 'Videos')}${sh.length ? t('shorts', 'Shorts') : ''}${t('about', 'About')}</nav>
      ${tab === 'videos' ? `<div class="chips small">${['new', 'popular', 'old'].map(s => `<a class="chip ${sort === s ? 'on' : ''}" href="#/channel/${enc(name)}?tab=videos&sort=${s}">${{ new: 'Latest', popular: 'Popular', old: 'Oldest' }[s]}</a>`).join('')}</div>
        ${vids.length ? `<div class="grid">${vids.map(card).join('')}</div>` : empty('play', 'No videos', 'This channel has no videos yet.')}` : ''}
      ${tab === 'shorts' ? `<div class="shorts-grid">${sh.map(shortCard).join('')}</div>` : ''}
      ${tab === 'about' ? `<div class="about"><h3>Description</h3><p>${esc(c.about)}</p><h3>Stats</h3><p>${vids.length} videos · ${fmt.num(total)} total views</p></div>` : ''}
    </div>`;
    view.addEventListener('click', subChHandler);
    cleanup = () => view.removeEventListener('click', subChHandler);
  }

  /* ---------------- upload ---------------- */
  function uploadPage() {
    view.innerHTML = `<div class="page narrow">
      <h1 class="page-h">${ic('create', 'accent')} Your videos</h1>
      <label class="drop" id="drop">
        <input type="file" id="file" accept="video/*" multiple hidden>
        <span class="drop-ic">${ic('cloud')}</span>
        <b>Drag and drop video files to upload</b>
        <span class="muted small">or tap to choose from your device · Videos stay private on this device</span>
        <span class="btn">Select files</span>
      </label>
      <div id="upQueue"></div>
      <div class="lib-h"><h2>Uploaded (${uploads.list.length})</h2><small class="muted" id="quota"></small></div>
      <div class="list">${uploads.list.length ? uploads.list.map(v => rowCard(v, `<span class="small muted">${fmt.bytes(v.size)} · ${esc(v.cat)}</span>`)).join('') : '<p class="muted pad">No uploads yet.</p>'}</div>
    </div>`;
    const drop = $('#drop'), file = $('#file');
    file.onchange = () => { [...file.files].forEach(processFile); file.value = ''; };
    ['dragenter', 'dragover'].forEach(ev => drop.addEventListener(ev, e => { e.preventDefault(); drop.classList.add('over'); }));
    ['dragleave', 'drop'].forEach(ev => drop.addEventListener(ev, e => { e.preventDefault(); drop.classList.remove('over'); }));
    drop.addEventListener('drop', e => [...e.dataTransfer.files].filter(f => f.type.startsWith('video/')).forEach(processFile));
    if (navigator.storage && navigator.storage.estimate) navigator.storage.estimate().then(e => { const el = $('#quota'); if (el) el.textContent = `Storage used ${fmt.bytes(e.usage || 0)} of ${fmt.bytes(e.quota || 0)}`; });
  }
  async function makeThumbs(f) {
    // grab 3 candidate frames from the local file
    return new Promise(res => {
      const url = URL.createObjectURL(f);
      const v = document.createElement('video'); v.muted = true; v.playsInline = true; v.preload = 'auto'; v.src = url;
      const out = []; let pts = [];
      const fail = setTimeout(() => finish(), 15000);
      function finish() { clearTimeout(fail); URL.revokeObjectURL(url); res({ thumbs: out, duration: v.duration, w: v.videoWidth, h: v.videoHeight }); }
      v.onloadedmetadata = () => { const d = v.duration || 1; pts = [0.15, 0.45, 0.75].map(p => Math.min(d - 0.1, d * p)); v.currentTime = pts[0]; };
      v.onseeked = () => {
        const c = document.createElement('canvas'); c.width = 640; c.height = 360;
        const ctx = c.getContext('2d'); ctx.fillStyle = '#000'; ctx.fillRect(0, 0, 640, 360);
        const s = Math.min(640 / v.videoWidth, 360 / v.videoHeight), w = v.videoWidth * s, h = v.videoHeight * s;
        ctx.drawImage(v, (640 - w) / 2, (360 - h) / 2, w, h);
        c.toBlob(b => { out.push(b); if (out.length < pts.length) v.currentTime = pts[out.length]; else finish(); }, 'image/jpeg', 0.82);
      };
      v.onerror = () => finish();
    });
  }
  async function processFile(f) {
    const q = $('#upQueue'); if (!q) return;
    const row = document.createElement('div'); row.className = 'up-item';
    row.innerHTML = `<div class="up-prev"><div class="spinner"></div></div><div class="up-form"><b>${esc(f.name)}</b><small class="muted">${fmt.bytes(f.size)} · Reading video…</small><div class="bar"><i></i></div></div>`;
    q.prepend(row);
    if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => {});
    const meta = await makeThumbs(f);
    if (!meta.thumbs.length && !meta.duration) { row.querySelector('small').textContent = 'This file format is not supported by your browser.'; row.classList.add('bad'); return; }
    let sel = Math.min(1, meta.thumbs.length - 1);
    const urls = meta.thumbs.map(b => URL.createObjectURL(b));
    const cats = ['Uploads', 'Music', 'Gaming', 'Education', 'Comedy', 'Travel', 'Vlog', 'Science', 'Animation', 'Sports', 'News'];
    row.innerHTML = `
      <div class="up-prev"><img src="${urls[sel] || ''}" alt=""><span class="dur on">${fmt.time(meta.duration)}</span></div>
      <form class="up-form stack">
        <label>Title<input name="title" required maxlength="100" value="${esc(f.name.replace(/\.[^.]+$/, '').replace(/[_-]+/g, ' '))}"></label>
        <label>Description<textarea name="desc" rows="3" maxlength="5000" placeholder="Tell viewers about your video (#hashtags and 1:23 timestamps work)"></textarea></label>
        <label>Category<select name="cat">${cats.map(c => `<option>${c}</option>`).join('')}</select></label>
        ${urls.length > 1 ? `<div><span class="lbl">Thumbnail</span><div class="thumb-pick">${urls.map((u, i) => `<button type="button" data-t="${i}" class="${i === sel ? 'on' : ''}"><img src="${u}" alt="Option ${i + 1}"></button>`).join('')}</div></div>` : ''}
        <div class="row-btns end"><button type="button" class="btn ghost" data-cancel>Cancel</button><button class="btn">${ic('cloud')} Publish</button></div>
      </form>`;
    row.addEventListener('click', e => {
      const t = e.target.closest('[data-t]');
      if (t) { sel = +t.dataset.t; $$('[data-t]', row).forEach(b => b.classList.toggle('on', b === t)); row.querySelector('.up-prev img').src = urls[sel]; }
      if (e.target.closest('[data-cancel]')) { urls.forEach(URL.revokeObjectURL); row.remove(); }
    });
    row.querySelector('form').onsubmit = async e => {
      e.preventDefault();
      const fd = new FormData(e.target);
      const id = 'up_' + uid();
      const desc = String(fd.get('desc') || '');
      const tags = (desc.match(/#(\w+)/g) || []).map(t => t.slice(1).toLowerCase());
      e.target.querySelector('button:not([data-cancel])').disabled = true;
      try {
        await uploads.add({ id, title: String(fd.get('title')).trim() || f.name, desc, cat: fd.get('cat'), tags, blob: f, thumb: meta.thumbs[sel] || null, created: Date.now(), name: f.name });
        if (meta.duration) { state.durations[id] = meta.duration; save('durations'); }
        urls.forEach(URL.revokeObjectURL);
        toast('Video published', { label: 'Watch', fn: () => { location.hash = '#/watch/' + id; } });
        route();
      } catch (err) {
        e.target.querySelector('button:not([data-cancel])').disabled = false;
        toast('Could not save video – your device storage may be full');
      }
    };
  }
  function editUploadModal(v) {
    openModal(`<div class="m-head"><h3>Edit details</h3><button class="icon-btn" data-close>${ic('close')}</button></div>
      <form class="stack" id="ef"><label>Title<input name="title" value="${esc(v.title)}" maxlength="100" required></label>
      <label>Description<textarea name="desc" rows="4">${esc(v.desc)}</textarea></label>
      <div class="row-btns end"><button type="button" class="btn ghost" data-close>Cancel</button><button class="btn">Save</button></div></form>`, c => {
      c.querySelector('#ef').onsubmit = async e => {
        e.preventDefault();
        const desc = e.target.desc.value;
        await uploads.update(v.id, { title: e.target.title.value.trim(), desc, tags: (desc.match(/#(\w+)/g) || []).map(t => t.slice(1).toLowerCase()) });
        closeModal(); route(); toast('Changes saved');
      };
    });
  }
  function deleteUpload(v) {
    confirmBox('Delete video permanently?', `"${v.title}" will be removed from this device. This can't be undone.`, 'Delete', async () => {
      if (player.item && player.item.id === v.id) player.close();
      await uploads.remove(v.id);
      state.watchLater = state.watchLater.filter(x => x !== v.id); save('watchLater');
      state.history = state.history.filter(h => h.id !== v.id); save('history');
      toast('Video deleted');
      if (location.hash.startsWith('#/watch/')) location.hash = '#/upload'; else route();
    });
  }

  /* ---------------- settings ---------------- */
  let installEvt = null;
  window.addEventListener('beforeinstallprompt', e => { e.preventDefault(); installEvt = e; });
  function settingsPage() {
    const s = state.settings;
    const sw = (k, label, help) => `<label class="setting"><div><b>${label}</b><small class="muted">${help}</small></div><span class="switch"><input type="checkbox" data-set="${k}" ${s[k] ? 'checked' : ''}><i></i></span></label>`;
    view.innerHTML = `<div class="page narrow settings">
      <h1 class="page-h">${ic('gear', 'accent')} Settings</h1>
      <section><h3>Appearance</h3>
        <div class="seg" id="themeSeg">${['system', 'dark', 'light'].map(t => `<button data-theme="${t}" class="${s.theme === t ? 'on' : ''}">${t[0].toUpperCase() + t.slice(1)}</button>`).join('')}</div></section>
      <section><h3>Playback</h3>
        ${sw('autoplay', 'Autoplay next video', 'Play the next recommended video when one ends')}
        ${sw('hoverPreview', 'Preview on hover', 'Play a muted preview when you point at a thumbnail')}
        ${sw('dataSaver', 'Data saver', 'No previews or frame thumbnails — uses less mobile data')}
        ${sw('theater', 'Theater mode by default', 'Wide player on large screens')}</section>
      <section><h3>Privacy</h3>
        ${sw('historyPaused', 'Pause watch history', 'Videos you watch won\'t be saved')}
        <button class="side-act" id="clrAll">${ic('trash')} Reset everything (likes, history, playlists, uploads)</button></section>
      <section><h3>App</h3>
        <button class="side-act" id="install">${ic('download')} Install VidFlow on this device</button>
        <p class="small muted" id="storeInfo"></p></section>
      <section><h3>Keyboard shortcuts</h3>
        <div class="keys">${[['K / Space', 'Play / pause'], ['J / L', 'Back / forward 10s'], ['← / →', 'Back / forward 5s'], ['↑ / ↓', 'Volume'], ['M', 'Mute'], ['F', 'Full screen'], ['T', 'Theater mode'], ['I', 'Mini player'], ['P', 'Picture in picture'], ['Shift+N', 'Next video'], ['< / >', 'Speed'], ['0–9', 'Jump to 0–90%'], ['/', 'Search']].map(([k, d]) => `<div><kbd>${k}</kbd><span>${d}</span></div>`).join('')}</div></section>
      <section><h3>Touch gestures</h3>
        <div class="keys">${[['Double-tap left/right', 'Seek ±10s'], ['Double-tap middle', 'Full screen'], ['Swipe down on player', 'Mini player'], ['Double-tap a short', 'Like'], ['Swipe up/down in Shorts', 'Next / previous']].map(([k, d]) => `<div><kbd>${k}</kbd><span>${d}</span></div>`).join('')}</div></section>
    </div>`;
    view.addEventListener('change', setHandler);
    cleanup = () => view.removeEventListener('change', setHandler);
    $('#themeSeg').onclick = e => { const b = e.target.closest('[data-theme]'); if (!b) return; s.theme = b.dataset.theme; save('settings'); applyTheme(); $$('#themeSeg button').forEach(x => x.classList.toggle('on', x === b)); };
    $('#install').onclick = () => {
      if (installEvt) { installEvt.prompt(); installEvt = null; }
      else toast(/iphone|ipad/i.test(navigator.userAgent) ? 'Tap Share → "Add to Home Screen"' : 'Use your browser menu → "Install app" / "Add to Home screen"');
    };
    $('#clrAll').onclick = () => confirmBox('Reset VidFlow?', 'All your likes, subscriptions, history, playlists, comments and uploaded videos on this device will be deleted.', 'Reset', async () => {
      for (const v of uploads.list.slice()) await uploads.remove(v.id);
      Object.keys(localStorage).filter(k => k.startsWith('vf:')).forEach(k => localStorage.removeItem(k));
      location.hash = '#/'; location.reload();
    });
    if (navigator.storage && navigator.storage.estimate) navigator.storage.estimate().then(e => { const el = $('#storeInfo'); if (el) el.textContent = `Using ${fmt.bytes(e.usage || 0)} of storage on this device.`; });
  }
  function setHandler(e) {
    const k = e.target.dataset.set; if (!k) return;
    state.settings[k] = e.target.checked; save('settings');
    if (k === 'autoplay') { const a = player.root.querySelector('.p-autoplay'); if (a) a.checked = e.target.checked; }
    toast('Saved');
  }

  function notFound() { view.innerHTML = empty('search', 'Page not found', 'This page isn\'t available.', '<a class="btn" href="#/">Go home</a>'); }

  // "/" focuses search
  document.addEventListener('keydown', e => {
    if (e.key === '/' && !e.target.closest('input, textarea')) { e.preventDefault(); if (innerWidth < 760) document.body.classList.add('search-mode'); q.focus(); }
  });

  // keep the mini player's next button and up-next fresh when data changes
  VF.onChange(k => { if (k === 'uploads') player.updateNextBtn(); });

  /* =========================================================
   * Boot
   * ======================================================= */
  renderSidebar();
  renderBottomNav();
  $('.avatar.me').textContent = (state.user.name || 'Y')[0].toUpperCase();
  $('.avatar.me').style.setProperty('--c', chInfo(state.user.name || 'You').color);
  uploads.load().then(() => route());
  window.addEventListener('online', () => toast('Back online'));
  window.addEventListener('offline', () => toast('You are offline – bundled & uploaded videos still work'));

  if ('serviceWorker' in navigator && location.protocol.startsWith('http')) {
    window.addEventListener('load', () => navigator.serviceWorker.register('sw.js').catch(() => {}));
  }
})();
