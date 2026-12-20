// 📱 Builds a real, installable Android APK for a game — fully on the device, no server.
// Template: player/player.apk (tiny WebView shell built from android/player). We:
//   1. unzip it, 2. rename the package + set the app name and versionCode in the binary manifest,
//   3. add the game as assets/game/index.html, 4. swap the icon for the game's thumbnail,
//   5. zip it again (resources.arsc stored + 4-byte aligned), 6. sign it with APK Signature Scheme v2
//      using an RSA key made on this device (kept in IndexedDB so later exports can update the app).
import { unzipSync, deflateSync } from 'engine';

// ---------------- binary AndroidManifest (AXML) ----------------
const RES_STRING_POOL = 0x0001, RES_XML_START_ELEMENT = 0x0102, UTF8_FLAG = 0x100;

function readPool(buf, off) {
  const dv = new DataView(buf.buffer, buf.byteOffset);
  const hdr = dv.getUint16(off + 2, true), size = dv.getUint32(off + 4, true), count = dv.getUint32(off + 8, true);
  const styles = dv.getUint32(off + 12, true), flags = dv.getUint32(off + 16, true), sStart = dv.getUint32(off + 20, true);
  if (styles) throw new Error('styled string pools are not supported');
  const utf8 = !!(flags & UTF8_FLAG), strs = [];
  for (let i = 0; i < count; i++) {
    let p = off + sStart + dv.getUint32(off + hdr + i * 4, true);
    if (utf8) {
      let n = buf[p++]; if (n & 0x80) p++; // char length
      let b = buf[p++]; if (b & 0x80) b = ((b & 0x7f) << 8) | buf[p++];
      strs.push(new TextDecoder().decode(buf.subarray(p, p + b)));
    } else {
      let n = dv.getUint16(p, true); p += 2; if (n & 0x8000) { n = ((n & 0x7fff) << 16) | dv.getUint16(p, true); p += 2; }
      let s = ''; for (let k = 0; k < n; k++) s += String.fromCharCode(dv.getUint16(p + k * 2, true));
      strs.push(s);
    }
  }
  return { size, strs, utf8, flags };
}
function writePool(strs, utf8, flags) {
  const enc = new TextEncoder(), datas = [];
  for (const s of strs) {
    if (utf8) {
      const b = enc.encode(s), parts = [];
      const len = (n) => (n > 0x7f ? [0x80 | (n >> 8), n & 0xff] : [n]);
      parts.push(...len(s.length), ...len(b.length)); datas.push(new Uint8Array([...parts, ...b, 0]));
    } else {
      const n = s.length, head = n > 0x7fff ? [0x8000 | (n >> 16), n & 0xffff] : [n];
      const u = new Uint16Array(head.length + n + 1); u.set(head); for (let k = 0; k < n; k++) u[head.length + k] = s.charCodeAt(k);
      datas.push(new Uint8Array(u.buffer));
    }
  }
  let dataLen = datas.reduce((a, d) => a + d.length, 0); const pad = (4 - (dataLen % 4)) % 4; dataLen += pad;
  const hdr = 28, sStart = hdr + strs.length * 4, size = sStart + dataLen;
  const out = new Uint8Array(size), dv = new DataView(out.buffer);
  dv.setUint16(0, RES_STRING_POOL, true); dv.setUint16(2, hdr, true); dv.setUint32(4, size, true);
  dv.setUint32(8, strs.length, true); dv.setUint32(12, 0, true); dv.setUint32(16, flags & ~1 /* not sorted */, true); dv.setUint32(20, sStart, true); dv.setUint32(24, 0, true);
  let o = 0; datas.forEach((d, i) => { dv.setUint32(hdr + i * 4, o, true); out.set(d, sStart + o); o += d.length; });
  return out;
}

export function patchManifest(axml, { pkg, label, versionCode, oldPkg = 'com.gamestudio3d.player', oldLabel = 'GS3D_GAME_LABEL_PLACEHOLDER' }) {
  const dv0 = new DataView(axml.buffer, axml.byteOffset, axml.byteLength);
  if (dv0.getUint16(0, true) !== 0x0003) throw new Error('not a binary XML');
  const poolOff = 8;
  if (dv0.getUint16(poolOff, true) !== RES_STRING_POOL) throw new Error('string pool missing');
  const pool = readPool(axml, poolOff);
  const strs = pool.strs.map((s) => (s === oldPkg ? pkg : s === oldLabel ? label : s));
  if (!strs.includes(pkg)) throw new Error('package string not found');
  const np = writePool(strs, pool.utf8, pool.flags);
  const rest = axml.subarray(poolOff + pool.size);
  const out = new Uint8Array(8 + np.length + rest.length);
  out.set(axml.subarray(0, 8)); out.set(np, 8); out.set(rest, 8 + np.length);
  const dv = new DataView(out.buffer); dv.setUint32(4, out.length, true);
  // versionCode: <manifest android:versionCode> is an int attribute with resource id 0x0101021b
  if (versionCode != null) {
    let resMap = []; let p = 8 + np.length;
    while (p < out.length) {
      const type = dv.getUint16(p, true), hs = dv.getUint16(p + 2, true), sz = dv.getUint32(p + 4, true);
      if (type === 0x0180) { for (let q = p + hs; q < p + sz; q += 4) resMap.push(dv.getUint32(q, true)); }
      if (type === RES_XML_START_ELEMENT) {
        const ext = p + hs, aStart = dv.getUint16(ext + 8, true), aSize = dv.getUint16(ext + 10, true), aCount = dv.getUint16(ext + 12, true);
        for (let i = 0; i < aCount; i++) {
          const a = ext + aStart + i * aSize, name = dv.getUint32(a + 4, true);
          if (resMap[name] === 0x0101021b && out[a + 15] === 0x10) dv.setUint32(a + 16, versionCode >>> 0, true);
        }
      }
      if (!sz) break; p += sz;
    }
  }
  return out;
}

// ---------------- zip writer ----------------
const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
export function crc32(u) { let c = 0xffffffff; for (let i = 0; i < u.length; i++) c = CRC[(c ^ u[i]) & 0xff] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; }

// files: [{ name, data: Uint8Array, store?: bool }]  -> { body (entries), cd, eocd }
export function writeZip(files) {
  const enc = new TextEncoder(), parts = [], cds = []; let off = 0;
  const DOS_TIME = 0x0821, DOS_DATE = 0x0021; // 1981-01-01 01:01 like the Android build tools
  for (const f of files) {
    const name = enc.encode(f.name), crc = crc32(f.data);
    const store = f.store || f.data.length < 64;
    const comp = store ? f.data : deflateSync(f.data, { level: 9 });
    const method = store ? 0 : 8;
    let extraLen = 0;
    if (store) { const dataStart = off + 30 + name.length; extraLen = (4 - (dataStart % 4)) % 4; } // align stored data (zipalign)
    const lh = new Uint8Array(30 + name.length + extraLen), dv = new DataView(lh.buffer);
    dv.setUint32(0, 0x04034b50, true); dv.setUint16(4, method ? 20 : 10, true); dv.setUint16(6, 0x0800, true); dv.setUint16(8, method, true);
    dv.setUint16(10, DOS_TIME, true); dv.setUint16(12, DOS_DATE, true); dv.setUint32(14, crc, true);
    dv.setUint32(18, comp.length, true); dv.setUint32(22, f.data.length, true); dv.setUint16(26, name.length, true); dv.setUint16(28, extraLen, true);
    lh.set(name, 30);
    const ch = new Uint8Array(46 + name.length), cv = new DataView(ch.buffer);
    cv.setUint32(0, 0x02014b50, true); cv.setUint16(4, 20, true); cv.setUint16(6, method ? 20 : 10, true); cv.setUint16(8, 0x0800, true); cv.setUint16(10, method, true);
    cv.setUint16(12, DOS_TIME, true); cv.setUint16(14, DOS_DATE, true); cv.setUint32(16, crc, true); cv.setUint32(20, comp.length, true); cv.setUint32(24, f.data.length, true);
    cv.setUint16(28, name.length, true); cv.setUint32(42, off, true); ch.set(name, 46);
    parts.push(lh, comp); cds.push(ch); off += lh.length + comp.length;
  }
  const body = concat(parts), cd = concat(cds);
  const eocd = new Uint8Array(22), ev = new DataView(eocd.buffer);
  ev.setUint32(0, 0x06054b50, true); ev.setUint16(8, files.length, true); ev.setUint16(10, files.length, true);
  ev.setUint32(12, cd.length, true); ev.setUint32(16, body.length, true);
  return { body, cd, eocd };
}
function concat(arr) { const n = arr.reduce((a, b) => a + b.length, 0), o = new Uint8Array(n); let p = 0; for (const a of arr) { o.set(a, p); p += a.length; } return o; }

// ---------------- DER / X.509 ----------------
function derLen(n) { if (n < 0x80) return [n]; const b = []; while (n) { b.unshift(n & 0xff); n >>= 8; } return [0x80 | b.length, ...b]; }
const der = (tag, ...content) => { const c = concat(content.map((x) => (x instanceof Uint8Array ? x : new Uint8Array(x)))); return concat([new Uint8Array([tag, ...derLen(c.length)]), c]); };
const SEQ = (...c) => der(0x30, ...c), SET = (...c) => der(0x31, ...c);
function OID(s) { const p = s.split('.').map(Number), out = [40 * p[0] + p[1]]; for (const v of p.slice(2)) { const b = [v & 0x7f]; let x = v >> 7; while (x) { b.unshift(0x80 | (x & 0x7f)); x >>= 7; } out.push(...b); } return der(0x06, out); }
const UTF8 = (s) => der(0x0c, new TextEncoder().encode(s));
const NULL = () => new Uint8Array([0x05, 0x00]);
const time = (d, gen) => { const z = (n, l = 2) => String(n).padStart(l, '0'); const s = (gen ? z(d.getUTCFullYear(), 4) : z(d.getUTCFullYear() % 100)) + z(d.getUTCMonth() + 1) + z(d.getUTCDate()) + z(d.getUTCHours()) + z(d.getUTCMinutes()) + z(d.getUTCSeconds()) + 'Z'; return der(gen ? 0x18 : 0x17, new TextEncoder().encode(s)); };

async function makeCert(keys, cn) {
  const spki = new Uint8Array(await crypto.subtle.exportKey('spki', keys.publicKey));
  const serial = crypto.getRandomValues(new Uint8Array(9)); serial[0] &= 0x7f; serial[0] |= 0x01;
  const alg = SEQ(OID('1.2.840.113549.1.1.11'), NULL());
  const name = SEQ(SET(SEQ(OID('2.5.4.3'), UTF8(cn))), SET(SEQ(OID('2.5.4.10'), UTF8('Game Studio 3D'))));
  const now = new Date(), until = new Date(Date.UTC(now.getUTCFullYear() + 30, 0, 1));
  const tbs = SEQ(der(0xa0, der(0x02, [2])), der(0x02, serial), alg, name, SEQ(time(now, false), time(until, true)), name, spki);
  const sig = new Uint8Array(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', keys.privateKey, tbs));
  return { cert: SEQ(tbs, alg, der(0x03, [0], sig)), spki };
}

// signing identity, made once per device and kept in IndexedDB (CryptoKey objects are storable)
function idb() { return new Promise((res, rej) => { const q = indexedDB.open('gs-sign', 1); q.onupgradeneeded = () => q.result.createObjectStore('k'); q.onsuccess = () => res(q.result); q.onerror = () => rej(q.error); }); }
async function idbGet(k) { const db = await idb(); return new Promise((res) => { const q = db.transaction('k').objectStore('k').get(k); q.onsuccess = () => res(q.result); q.onerror = () => res(null); }); }
async function idbPut(k, v) { const db = await idb(); return new Promise((res, rej) => { const t = db.transaction('k', 'readwrite'); t.objectStore('k').put(v, k); t.oncomplete = res; t.onerror = () => rej(t.error); }); }
export async function signingIdentity() {
  let id = await idbGet('id');
  if (id && id.keys && id.cert) return id;
  const keys = await crypto.subtle.generateKey({ name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' }, false, ['sign', 'verify']);
  const { cert, spki } = await makeCert(keys, 'Game Studio 3D Player');
  id = { keys, cert, spki, made: Date.now() };
  try { await idbPut('id', id); } catch (e) { console.warn('could not store signing key', e); }
  return id;
}

// ---------------- APK Signature Scheme v2 ----------------
const u32 = (n) => { const b = new Uint8Array(4); new DataView(b.buffer).setUint32(0, n >>> 0, true); return b; };
const u64 = (n) => { const b = new Uint8Array(8); const dv = new DataView(b.buffer); dv.setUint32(0, n % 0x100000000, true); dv.setUint32(4, Math.floor(n / 0x100000000), true); return b; };
const lp = (b) => concat([u32(b.length), b]);
const sha256 = async (b) => new Uint8Array(await crypto.subtle.digest('SHA-256', b));

async function contentDigest(sections) {
  const CH = 1 << 20, digests = [];
  for (const s of sections) for (let i = 0; i < s.length; i += CH) {
    const c = s.subarray(i, Math.min(s.length, i + CH));
    digests.push(await sha256(concat([new Uint8Array([0xa5]), u32(c.length), c])));
  }
  return sha256(concat([new Uint8Array([0x5a]), u32(digests.length), ...digests]));
}

export async function signV2({ body, cd, eocd }, id) {
  const ALG = 0x0103; // RSASSA-PKCS1-v1_5 with SHA2-256
  const eocdD = eocd.slice(); new DataView(eocdD.buffer).setUint32(16, body.length, true);
  const digest = await contentDigest([body, cd, eocdD]);
  const signedData = concat([lp(lp(concat([u32(ALG), lp(digest)]))), lp(lp(id.cert)), lp(new Uint8Array(0))]);
  const sig = new Uint8Array(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', id.keys.privateKey, signedData));
  const signer = concat([lp(signedData), lp(lp(concat([u32(ALG), lp(sig)]))), lp(id.spki)]);
  const value = lp(lp(signer));
  const pair = concat([u32(0x7109871a), value]);
  const pairs = concat([u64(pair.length), pair]);
  const blockSize = pairs.length + 8 + 16; // size field excludes the first uint64 itself
  const block = concat([u64(blockSize), pairs, u64(blockSize), new TextEncoder().encode('APK Sig Block 42')]);
  const eocd2 = eocd.slice(); new DataView(eocd2.buffer).setUint32(16, body.length + block.length, true);
  return concat([body, block, cd, eocd2]);
}

// ---------------- main ----------------
export function packageName(name, projectId) {
  const base = (name || 'game').toLowerCase().normalize('NFKD').replace(/[^a-z0-9]+/g, '').slice(0, 20) || 'game';
  const tail = String(projectId || '').toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 8) || 'x';
  return `com.gamestudio3d.g${tail}.${/^[a-z]/.test(base) ? base : 'g' + base}`;
}

export async function buildAPK({ html, label, pkg, iconPng, templateUrl = 'player/player.apk' }) {
  const res = await fetch(templateUrl);
  if (!res.ok) throw new Error('APK template nahi mila (' + res.status + ')');
  const files = unzipSync(new Uint8Array(await res.arrayBuffer()));
  const versionCode = Math.max(1, Math.floor(Date.now() / 60000) - 29000000); // grows with time, so re-exports update the app
  const out = [];
  const order = ['AndroidManifest.xml', 'classes.dex', 'resources.arsc'];
  const names = Object.keys(files).filter((n) => !n.startsWith('META-INF/') && n !== 'assets/game/index.html')
    .sort((a, b) => (order.indexOf(a) + 1 || 99) - (order.indexOf(b) + 1 || 99));
  for (const n of names) {
    let data = files[n];
    if (n === 'AndroidManifest.xml') data = patchManifest(data, { pkg, label, versionCode });
    else if (iconPng && /^res\/.*\.png$/.test(n)) data = iconPng;
    out.push({ name: n, data, store: n === 'resources.arsc' || n.endsWith('.png') });
  }
  out.push({ name: 'assets/game/index.html', data: new TextEncoder().encode(html) });
  const zip = writeZip(out);
  const id = await signingIdentity();
  return { apk: await signV2(zip, id), versionCode };
}
