/*
 * Shared data layer for the Admin and User apps.
 *
 * Cloud mode: Firebase Realtime Database over its REST API (no SDK needed).
 *   Set the database URL in common/config.js (or inside the app's Settings screen).
 * Local mode: when no URL is configured, everything is stored in this phone's
 *   localStorage so the app can be tried out. Admin and User apps only talk to each
 *   other in cloud mode.
 */
(function () {
  const LS_URL = 'bg_fb_url';
  const LS_LOCAL = 'bg_local_db';

  function cleanUrl(u) {
    u = (u || '').trim();
    if (!u) return '';
    if (!/^https?:\/\//.test(u)) u = 'https://' + u;
    return u.replace(/\/+$/, '');
  }

  function newKey() {
    // time-sortable key, safe for Firebase paths
    const t = Date.now().toString(36).padStart(9, '0');
    const r = Math.random().toString(36).slice(2, 8);
    return t + r;
  }

  // ---------- local adapter ----------
  function loadLocal() {
    try { return JSON.parse(localStorage.getItem(LS_LOCAL)) || {}; } catch (e) { return {}; }
  }
  function saveLocal(d) { localStorage.setItem(LS_LOCAL, JSON.stringify(d)); }
  function parts(path) { return path.split('/').filter(Boolean); }
  function localGet(path) {
    let cur = loadLocal();
    for (const p of parts(path)) { if (cur == null || typeof cur !== 'object') return null; cur = cur[p]; }
    return cur === undefined ? null : JSON.parse(JSON.stringify(cur));
  }
  function resolveSv(v, old) {
    if (v && typeof v === 'object' && v['.sv'] && v['.sv'].increment !== undefined) {
      return (Number(old) || 0) + Number(v['.sv'].increment);
    }
    if (v && typeof v === 'object' && v['.sv'] === 'timestamp') return Date.now();
    return v;
  }
  function localSet(path, val) {
    const d = loadLocal();
    const ps = parts(path);
    if (!ps.length) { saveLocal(val || {}); return; }
    let cur = d;
    for (let i = 0; i < ps.length - 1; i++) {
      if (cur[ps[i]] == null || typeof cur[ps[i]] !== 'object') cur[ps[i]] = {};
      cur = cur[ps[i]];
    }
    const last = ps[ps.length - 1];
    const v = resolveSv(val, cur[last]);
    if (v === null || v === undefined) delete cur[last]; else cur[last] = v;
    saveLocal(d);
  }

  // ---------- cloud adapter ----------
  async function rest(method, path, body, query) {
    const url = DB.url + '/' + parts(path).join('/') + '.json' + (query ? '?' + query : '');
    const opt = { method, headers: {} };
    if (body !== undefined) { opt.body = JSON.stringify(body); opt.headers['Content-Type'] = 'application/json'; }
    const res = await fetch(url, opt);
    if (!res.ok) {
      let msg = res.status + '';
      try { msg = (await res.json()).error || msg; } catch (e) { }
      throw new Error('Server: ' + msg);
    }
    return res.json();
  }

  const DB = {
    url: cleanUrl(localStorage.getItem(LS_URL) || (window.APP_CONFIG && window.APP_CONFIG.firebaseUrl) || ''),
    get cloud() { return !!this.url; },
    setUrl(u) {
      u = cleanUrl(u);
      if (u) localStorage.setItem(LS_URL, u); else localStorage.removeItem(LS_URL);
      this.url = u;
    },
    key: newKey,

    async get(path, opts) {
      opts = opts || {};
      if (!this.cloud) {
        let v = localGet(path);
        if (v && opts.after) {
          const o = {}; Object.keys(v).filter(k => k >= opts.after).forEach(k => o[k] = v[k]); v = o;
        }
        if (v && opts.last) {
          const ks = Object.keys(v).sort().slice(-opts.last);
          const o = {}; ks.forEach(k => o[k] = v[k]); v = o;
        }
        return v;
      }
      let q = '';
      if (opts.after) q = 'orderBy=%22%24key%22&startAt=' + encodeURIComponent(JSON.stringify(opts.after));
      else if (opts.last) q = 'orderBy=%22%24key%22&limitToLast=' + opts.last;
      return rest('GET', path, undefined, q);
    },
    async set(path, val) {
      if (!this.cloud) return localSet(path, val);
      return rest('PUT', path, val);
    },
    async update(path, obj) {
      // multi-path update: keys may contain '/'
      if (!this.cloud) {
        for (const k of Object.keys(obj)) localSet(path + '/' + k, obj[k]);
        return;
      }
      return rest('PATCH', path, obj);
    },
    async push(path, val) {
      const k = newKey();
      await this.set(path + '/' + k, val);
      return k;
    },
    async remove(path) { return this.set(path, null); },
    inc(n) { return { '.sv': { increment: Number(n) } }; },

    /** Poll a path and call cb(value) whenever it changes. Returns a stop() function. */
    watch(path, cb, ms, opts) {
      let last = '__none__', stopped = false, timer = null;
      const tick = async () => {
        if (stopped) return;
        if (!document.hidden) {
          try {
            const v = await DB.get(path, opts);
            const s = JSON.stringify(v);
            if (s !== last) { last = s; cb(v); }
          } catch (e) { DB.onError && DB.onError(e); }
        }
        if (!stopped) timer = setTimeout(tick, ms || 3000);
      };
      tick();
      return () => { stopped = true; clearTimeout(timer); };
    },
    /** Like watch() but for append-only lists (chat): loads the last N, then only fetches new keys. */
    watchList(path, cb, ms, last) {
      // Every 8th poll re-reads the last N items so deletions/edits made elsewhere show up too.
      let items = {}, lastKey = null, stopped = false, timer = null, first = true, n = 0;
      const emit = () => cb(Object.keys(items).sort().map(k => Object.assign({ id: k }, items[k])));
      const tick = async () => {
        if (stopped) return;
        if (!document.hidden) {
          try {
            const full = !lastKey || (n++ % 8 === 0);
            const v = (await DB.get(path, full ? { last: last || 150 } : { after: lastKey })) || {};
            let changed = first; first = false;
            if (full) {
              const before = JSON.stringify(items);
              items = v; lastKey = Object.keys(v).sort().pop() || lastKey;
              if (JSON.stringify(items) !== before) changed = true;
            } else {
              Object.keys(v).forEach(k => { if (!items[k]) { items[k] = v[k]; changed = true; } if (!lastKey || k > lastKey) lastKey = k; });
            }
            if (changed) emit();
          } catch (e) { DB.onError && DB.onError(e); }
        }
        if (!stopped) timer = setTimeout(tick, ms || 2500);
      };
      tick();
      return {
        stop() { stopped = true; clearTimeout(timer); },
        now() { clearTimeout(timer); tick(); },
        drop(id) { delete items[id]; emit(); },
        clear() { items = {}; emit(); }
      };
    },
    async test() {
      if (!this.cloud) return true;
      await rest('GET', 'config', undefined, 'shallow=true');
      return true;
    }
  };

  window.DB = DB;
})();
