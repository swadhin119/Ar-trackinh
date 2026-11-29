/* VidFlow – persistent state (localStorage) + uploaded videos (IndexedDB) + helpers */
(function () {
  const P = 'vf:';
  const ls = {
    get(k, d) { try { const v = localStorage.getItem(P + k); return v == null ? d : JSON.parse(v); } catch (e) { return d; } },
    set(k, v) { try { localStorage.setItem(P + k, JSON.stringify(v)); } catch (e) { /* storage full / blocked */ } }
  };

  const defaults = {
    settings: { theme: 'system', autoplay: true, historyPaused: false, volume: 1, muted: false, speed: 1, hoverPreview: true, dataSaver: false },
    likes: {},          // id -> 1 | -1
    subs: [],           // channel names
    history: [],        // [{id, at}]
    progress: {},       // id -> seconds
    durations: {},      // id -> seconds
    playlists: [],      // [{id, name, items:[id], created}]
    watchLater: [],
    comments: {},       // id -> [{id, text, at, likes, liked, author}]
    views: {},          // id -> local plays
    searches: [],
    hidden: [],         // "not interested"
    shortLikes: {},
    user: { name: 'You' }
  };

  const state = {};
  for (const k in defaults) {
    const v = ls.get(k, null);
    state[k] = v == null ? structuredCloneSafe(defaults[k]) : v;
  }
  state.settings = Object.assign({}, defaults.settings, state.settings);

  function structuredCloneSafe(o) { return JSON.parse(JSON.stringify(o)); }

  const listeners = new Set();
  const saveTimers = {};
  function save(k) {
    clearTimeout(saveTimers[k]);
    saveTimers[k] = setTimeout(() => ls.set(k, state[k]), 120);
    listeners.forEach(fn => fn(k));
  }
  window.addEventListener('pagehide', () => { for (const k in saveTimers) ls.set(k, state[k]); });

  /* ---------------- IndexedDB for uploads ---------------- */
  let dbp = null;
  function db() {
    if (dbp) return dbp;
    dbp = new Promise((res, rej) => {
      if (!('indexedDB' in window)) return rej(new Error('IndexedDB not supported'));
      const r = indexedDB.open('vidflow', 1);
      r.onupgradeneeded = () => r.result.createObjectStore('uploads', { keyPath: 'id' });
      r.onsuccess = () => res(r.result);
      r.onerror = () => rej(r.error);
    });
    return dbp;
  }
  async function tx(mode, fn) {
    const d = await db();
    return new Promise((res, rej) => {
      const t = d.transaction('uploads', mode);
      const s = t.objectStore('uploads');
      const out = fn(s);
      t.oncomplete = () => res(out && out.result !== undefined ? out.result : out);
      t.onerror = () => rej(t.error);
      t.onabort = () => rej(t.error || new Error('aborted'));
    });
  }

  const uploads = {
    list: [],      // hydrated video objects
    async load() {
      try {
        const rows = await tx('readonly', s => s.getAll()) || [];
        const ids = new Set(rows.map(r => r.id));
        // keep object URLs stable (a playing upload must not lose its source); free removed ones
        for (const [id, u] of urlCache) if (!ids.has(id)) { URL.revokeObjectURL(u.src); if (u.poster) URL.revokeObjectURL(u.poster); urlCache.delete(id); }
        uploads.list = rows.sort((a, b) => b.created - a.created).map(hydrate);
      } catch (e) { uploads.list = []; }
      return uploads.list;
    },
    async add(rec) { await tx('readwrite', s => s.put(rec)); await uploads.load(); save('uploads'); },
    async update(id, patch) {
      const rec = await tx('readonly', s => s.get(id));
      if (!rec) return;
      Object.assign(rec, patch);
      await tx('readwrite', s => s.put(rec));
      await uploads.load(); save('uploads');
    },
    async remove(id) { await tx('readwrite', s => s.delete(id)); await uploads.load(); save('uploads'); }
  };
  const urlCache = new Map();
  function hydrate(r) {
    let u = urlCache.get(r.id);
    if (!u) { u = { src: URL.createObjectURL(r.blob), poster: r.thumb ? URL.createObjectURL(r.thumb) : '' }; urlCache.set(r.id, u); }
    return {
      id: r.id, title: r.title, channel: state.user.name || 'You', cat: r.cat || 'Uploads', desc: r.desc || '',
      tags: r.tags || [], src: [u.src], poster: u.poster,
      views: 0, created: r.created, upload: true, size: r.blob.size, type: r.blob.type, name: r.name
    };
  }

  /* ---------------- helpers ---------------- */
  const fmt = {
    time(s) {
      if (!isFinite(s) || s < 0) s = 0;
      s = Math.floor(s);
      const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
      return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(sec).padStart(2, '0');
    },
    num(n) {
      if (n < 1000) return String(n);
      if (n < 1e6) return (n / 1e3).toFixed(n < 1e4 ? 1 : 0).replace(/\.0$/, '') + 'K';
      if (n < 1e9) return (n / 1e6).toFixed(n < 1e7 ? 1 : 0).replace(/\.0$/, '') + 'M';
      return (n / 1e9).toFixed(1).replace(/\.0$/, '') + 'B';
    },
    ago(ms) {
      const s = Math.max(1, (Date.now() - ms) / 1000);
      const u = [[31536000, 'year'], [2592000, 'month'], [604800, 'week'], [86400, 'day'], [3600, 'hour'], [60, 'minute'], [1, 'second']];
      for (const [d, n] of u) if (s >= d) { const v = Math.floor(s / d); return v + ' ' + n + (v > 1 ? 's' : '') + ' ago'; }
      return 'just now';
    },
    bytes(b) { return b > 1e9 ? (b / 1e9).toFixed(1) + ' GB' : b > 1e6 ? (b / 1e6).toFixed(1) + ' MB' : Math.round(b / 1e3) + ' KB'; }
  };

  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])); }
  function linkify(s) {
    return esc(s)
      .replace(/(https?:\/\/[^\s<]+)/g, '<a href="$1" target="_blank" rel="noopener">$1</a>')
      .replace(/(^|\s)#(\w+)/g, '$1<a href="#/search?q=%23$2">#$2</a>')
      .replace(/\b(\d{1,2}):(\d{2})\b/g, (m, a, b) => `<a href="#" data-seek="${(+a) * 60 + (+b)}">${m}</a>`)
      .replace(/\n/g, '<br>');
  }

  let toastTimer;
  function toast(msg, action) {
    const el = document.getElementById('toast');
    el.innerHTML = '<span>' + esc(msg) + '</span>' + (action ? '<button>' + esc(action.label) + '</button>' : '');
    if (action) el.querySelector('button').onclick = () => { action.fn(); el.classList.remove('show'); };
    el.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove('show'), 3200);
  }

  function uid() { return Date.now().toString(36) + Math.random().toString(36).slice(2, 7); }

  Object.assign(VF, { state, save, uploads, fmt, esc, linkify, toast, uid, onChange: fn => listeners.add(fn) });
})();
