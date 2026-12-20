// Game runtime: plays a project with physics (cannon-es), behaviours, user scripts,
// touch controls (joystick + buttons) and a HUD. Used by the editor's Play mode and by
// exported stand-alone games.
import * as THREE from 'engine';
import { CANNON, OrbitControls } from 'engine';
import { AssetLib, buildAll, buildEntity, applyWorld, makeEnvMap, makeRenderer, clone, uid, DEG, Particles, FX_PRESETS, updateWeather, terrainGrid, normalizeProject } from 'core';

const G_WORLD = 1, G_PLAYER = 2, G_TRIGGER = 4;

const HUD_CSS = `
.gs-hud{position:absolute;inset:0;pointer-events:none;font-family:system-ui,sans-serif;color:#fff;user-select:none;-webkit-user-select:none;touch-action:none;z-index:20}
.gs-hud *{box-sizing:border-box}
.gs-top{position:absolute;top:max(10px,env(safe-area-inset-top));left:12px;right:12px;display:flex;gap:8px;align-items:center}
.gs-chip{background:rgba(10,14,24,.55);backdrop-filter:blur(6px);padding:7px 12px;border-radius:999px;font-weight:700;font-size:15px;white-space:nowrap}
.gs-btn{pointer-events:auto;border:0;background:rgba(10,14,24,.6);color:#fff;border-radius:12px;padding:9px 14px;font-size:15px;font-weight:700}
.gs-sp{flex:1}
.gs-joy{position:absolute;left:max(24px,env(safe-area-inset-left));bottom:max(28px,env(safe-area-inset-bottom));width:150px;height:150px;border-radius:50%;background:rgba(255,255,255,.12);border:2px solid rgba(255,255,255,.3);pointer-events:auto;touch-action:none}
.gs-knob{position:absolute;left:50%;top:50%;width:64px;height:64px;margin:-32px 0 0 -32px;border-radius:50%;background:rgba(255,255,255,.55);box-shadow:0 2px 10px rgba(0,0,0,.4)}
.gs-acts{position:absolute;right:max(24px,env(safe-area-inset-right));bottom:max(28px,env(safe-area-inset-bottom));display:flex;gap:14px;align-items:flex-end}
.gs-act{pointer-events:auto;touch-action:none;width:78px;height:78px;border-radius:50%;border:2px solid rgba(255,255,255,.4);background:rgba(255,255,255,.18);color:#fff;font-size:26px;font-weight:800}
.gs-act.big{width:92px;height:92px;background:rgba(80,160,255,.35)}
.gs-act.on{background:rgba(255,255,255,.45)}
.gs-msg{white-space:pre-line;position:absolute;left:50%;top:22%;transform:translateX(-50%);font-size:clamp(20px,5vw,34px);font-weight:800;text-shadow:0 3px 12px rgba(0,0,0,.6);text-align:center;transition:opacity .3s;opacity:0}
.gs-over{position:absolute;inset:0;display:none;align-items:center;justify-content:center;flex-direction:column;gap:18px;background:rgba(5,8,16,.6);pointer-events:auto}
.gs-over h1{margin:0;font-size:clamp(30px,8vw,56px);text-shadow:0 4px 20px rgba(0,0,0,.6);text-align:center}
.gs-over .gs-btn{font-size:18px;padding:12px 22px;background:#3b82f6}
.gs-hp{width:130px;height:14px;border-radius:8px;background:rgba(10,14,24,.6);overflow:hidden;border:2px solid rgba(255,255,255,.35);display:none}
.gs-hp i{display:block;height:100%;width:100%;background:linear-gradient(90deg,#ef4444,#f59e0b,#22c55e);background-size:130px 100%;transition:width .2s}
.gs-cross{position:absolute;left:50%;top:50%;width:22px;height:22px;margin:-11px 0 0 -11px;border:2px solid rgba(255,255,255,.8);border-radius:50%;display:none}
.gs-dlg{position:absolute;left:50%;bottom:max(190px,24%);transform:translateX(-50%);width:min(92%,520px);background:rgba(10,14,24,.88);border:1px solid rgba(255,255,255,.25);border-radius:16px;padding:12px 14px;display:none;pointer-events:auto;font-size:16px}
.gs-dlg b{display:block;color:#fcd34d;margin-bottom:4px}.gs-dlg .gs-ch{display:flex;flex-wrap:wrap;gap:8px;margin-top:10px}
.gs-dlg button{pointer-events:auto;border:0;border-radius:10px;padding:9px 14px;font-weight:700;background:#3b82f6;color:#fff;font-size:15px}
.gs-menu{position:absolute;inset:0;display:none;align-items:center;justify-content:center;flex-direction:column;gap:14px;pointer-events:auto;text-align:center;padding:20px}
.gs-menu h1{margin:0;font-size:clamp(34px,9vw,64px);text-shadow:0 6px 24px rgba(0,0,0,.6)}
.gs-menu p{margin:0;font-size:18px;opacity:.9}.gs-menu .gs-btn{font-size:22px;padding:14px 34px;border-radius:16px}
.gs-lv{display:flex;flex-wrap:wrap;gap:8px;justify-content:center}.gs-lv .gs-btn{font-size:14px;padding:8px 12px;background:rgba(255,255,255,.18)}
.gs-err{position:absolute;left:12px;right:12px;bottom:130px;background:rgba(160,20,40,.85);border-radius:10px;padding:8px 10px;font:12px monospace;white-space:pre-wrap;display:none;pointer-events:auto;max-height:30%;overflow:auto}
`;

// ---------- audio: sound effects (synth or user files), music (built-in or user file), ambient loops ----------
const MUSIC_STYLES = {
  calm: { tempo: 78, scale: 'maj', prog: [0, 5, 9, 7], wave: 'sine', drums: 0, base: 57 },
  adventure: { tempo: 112, scale: 'maj', prog: [0, 7, 9, 5], wave: 'triangle', drums: 1, base: 55 },
  action: { tempo: 142, scale: 'min', prog: [0, 8, 3, 10], wave: 'sawtooth', drums: 2, base: 52 },
  spooky: { tempo: 66, scale: 'min', prog: [0, 1, 0, 6], wave: 'sine', drums: 0, base: 50 },
  retro: { tempo: 128, scale: 'maj', prog: [0, 5, 7, 0], wave: 'square', drums: 1, base: 60 },
};
export const MUSIC_LIST = Object.keys(MUSIC_STYLES);
export const AMBIENT_LIST = ['fire', 'water', 'wind', 'birds', 'rain', 'engine'];
export const SFX_EVENTS = ['jump', 'coin', 'hurt', 'win', 'lose', 'shoot', 'explode', 'pickup', 'enemyShoot', 'step'];
const hz = (m) => 440 * Math.pow(2, (m - 69) / 12);

class Music {
  constructor(ctx, out, style) {
    this.ctx = ctx; this.out = out; this.s = MUSIC_STYLES[style] || MUSIC_STYLES.adventure;
    this.step = 0; this.next = ctx.currentTime + 0.12;
    this.timer = setInterval(() => this.tick(), 40);
  }
  tick() {
    const ctx = this.ctx, spb = 60 / this.s.tempo / 4;
    while (this.next < ctx.currentTime + 0.25) { this.play(this.step, this.next, spb); this.next += spb; this.step++; }
  }
  note(m, t, dur, wave, vol) {
    const ctx = this.ctx, o = ctx.createOscillator(), g = ctx.createGain();
    o.type = wave; o.frequency.setValueAtTime(hz(m), t);
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + 0.02); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(g).connect(this.out); o.start(t); o.stop(t + dur + 0.05);
  }
  drum(kind, t) {
    const ctx = this.ctx;
    if (kind === 'kick') {
      const o = ctx.createOscillator(), g = ctx.createGain();
      o.frequency.setValueAtTime(140, t); o.frequency.exponentialRampToValueAtTime(40, t + 0.15);
      g.gain.setValueAtTime(0.5, t); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.18);
      o.connect(g).connect(this.out); o.start(t); o.stop(t + 0.2);
    } else {
      const src = ctx.createBufferSource(); src.buffer = noiseBuffer(ctx);
      const f = ctx.createBiquadFilter(); f.type = kind === 'hat' ? 'highpass' : 'bandpass'; f.frequency.value = kind === 'hat' ? 7000 : 1800;
      const g = ctx.createGain(); const d = kind === 'hat' ? 0.04 : 0.12;
      g.gain.setValueAtTime(kind === 'hat' ? 0.08 : 0.22, t); g.gain.exponentialRampToValueAtTime(0.0001, t + d);
      src.connect(f).connect(g).connect(this.out); src.start(t, Math.random()); src.stop(t + d + 0.02);
    }
  }
  play(step, t, spb) {
    const s = this.s, bar = Math.floor(step / 16) % s.prog.length, i = step % 16;
    const root = s.base + s.prog[bar], third = s.scale === 'min' ? 3 : 4;
    const chord = [0, third, 7, 12];
    if (i === 0) for (const c of [0, third, 7]) this.note(root + c, t, spb * 16, 'sine', 0.025);
    if (i % 8 === 0 || (s.drums > 1 && i % 4 === 0)) this.note(root - 12, t, spb * 3, 'triangle', 0.09);
    if (i % 2 === 0) this.note(root + 12 + chord[(i / 2) % 4], t, spb * 1.8, s.wave, s.wave === 'sine' ? 0.035 : 0.018);
    if (s.drums) {
      if (i % 8 === 0) this.drum('kick', t);
      if (s.drums > 1 && i % 8 === 4) this.drum('snare', t);
      if (i % (s.drums > 1 ? 2 : 4) === 2) this.drum('hat', t);
    }
  }
  stop() { clearInterval(this.timer); }
}

let _noise = null;
function noiseBuffer(ctx) {
  if (_noise && _noise.sampleRate === ctx.sampleRate) return _noise;
  _noise = ctx.createBuffer(1, ctx.sampleRate * 2, ctx.sampleRate);
  const d = _noise.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  return _noise;
}

export class Sound {
  constructor(assets = {}, world = {}) { this.assets = assets; this.world = world; this.ctx = null; this.buffers = new Map(); this.loops = new Set(); }
  init() {
    if (this.ctx) return this.ctx;
    try {
      this.ctx = new (window.AudioContext || window.webkitAudioContext)();
      this.sfx = this.ctx.createGain(); this.sfx.gain.value = this.world.sfxVol ?? 0.9; this.sfx.connect(this.ctx.destination);
      this.mus = this.ctx.createGain(); this.mus.gain.value = this.world.musicVol ?? 0.45; this.mus.connect(this.ctx.destination);
    } catch (e) { this.ctx = null; }
    return this.ctx;
  }
  resume() { try { this.init()?.resume(); } catch (e) { } }
  async buffer(id) {
    const a = this.assets[id]; if (!a || !this.init()) return null;
    if (!this.buffers.has(id)) {
      const bin = atob(a.data), u = new Uint8Array(bin.length); for (let i = 0; i < bin.length; i++) u[i] = bin.charCodeAt(i);
      this.buffers.set(id, this.ctx.decodeAudioData(u.buffer).catch(() => null));
    }
    return this.buffers.get(id);
  }
  // play an uploaded sound (asset id) or a built-in effect name
  play(name, vol = 1) {
    if (!name || !this.init()) return;
    if (this.assets[name]) {
      this.buffer(name).then((b) => {
        if (!b) return; const s = this.ctx.createBufferSource(), g = this.ctx.createGain();
        s.buffer = b; g.gain.value = vol; s.connect(g).connect(this.sfx); s.start();
      });
    } else this.synth(name, vol);
  }
  event(evt, vol = 1) {
    const m = this.world.sounds && this.world.sounds[evt];
    if (m === 'none') return;
    this.play(m && this.assets[m] ? m : evt, vol);
  }
  tone(f0, f1, dur, type = 'square', vol = 0.1, delay = 0) {
    const ctx = this.ctx, t = ctx.currentTime + delay, o = ctx.createOscillator(), g = ctx.createGain();
    o.type = type; o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(Math.max(30, f1), t + dur);
    g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(g).connect(this.sfx); o.start(t); o.stop(t + dur + 0.02);
  }
  noise(dur, freq, vol = 0.2, type = 'lowpass', f1 = null, delay = 0) {
    const ctx = this.ctx, t = ctx.currentTime + delay, src = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain();
    src.buffer = noiseBuffer(ctx); f.type = type; f.frequency.setValueAtTime(freq, t);
    if (f1) f.frequency.exponentialRampToValueAtTime(f1, t + dur);
    g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    src.connect(f).connect(g).connect(this.sfx); src.start(t, Math.random()); src.stop(t + dur + 0.02);
  }
  synth(kind, vol = 1) {
    const v = (x) => x * vol;
    switch (kind) {
      case 'jump': return this.tone(300, 650, 0.14, 'square', v(0.06));
      case 'coin': this.tone(988, 988, 0.07, 'square', v(0.06)); return this.tone(1319, 1319, 0.22, 'square', v(0.06), 0.07);
      case 'hurt': return this.tone(260, 70, 0.35, 'sawtooth', v(0.12));
      case 'win': return [523, 659, 784, 1047].forEach((f, i) => this.tone(f, f, 0.18, 'triangle', v(0.12), i * 0.12));
      case 'lose': return [392, 330, 262, 196].forEach((f, i) => this.tone(f, f * 0.97, 0.25, 'triangle', v(0.12), i * 0.18));
      case 'shoot': this.noise(0.12, 4000, v(0.12), 'highpass'); return this.tone(900, 180, 0.1, 'square', v(0.04));
      case 'enemyShoot': return this.tone(620, 140, 0.14, 'sawtooth', v(0.04));
      case 'explode': return this.noise(0.8, 1200, v(0.45), 'lowpass', 60);
      case 'pickup': this.tone(660, 990, 0.12, 'triangle', v(0.1)); return this.tone(990, 1480, 0.18, 'triangle', v(0.1), 0.1);
      case 'step': return this.noise(0.05, 900, v(0.05));
      case 'click': return this.tone(1200, 1200, 0.03, 'square', v(0.05));
      case 'horn': this.tone(392, 392, 0.3, 'square', v(0.06)); return this.tone(494, 494, 0.3, 'square', v(0.05));
      case 'bounce': return this.tone(200, 600, 0.2, 'sine', v(0.15));
      case 'powerup': return this.tone(400, 1400, 0.45, 'triangle', v(0.1));
      default: return this.tone(660, 990, 0.12, 'sine', v(0.1));
    }
  }
  beep(freq = 660, dur = 0.12, type = 'sine', vol = 0.15) { if (this.init()) this.tone(freq, freq * 1.5, dur, type, vol); }
  music(m) {
    this.stopMusic(); if (!m || !this.init()) return;
    if (m.startsWith('builtin:')) { this.track = new Music(this.ctx, this.mus, m.slice(8)); return; }
    this.buffer(m).then((b) => {
      if (!b || this.track) return;
      const s = this.ctx.createBufferSource(); s.buffer = b; s.loop = true; s.connect(this.mus); s.start();
      this.track = { stop: () => { try { s.stop(); } catch (e) { } } };
    });
  }
  stopMusic() { if (this.track) { this.track.stop(); this.track = null; } }
  // looping sound for "Sound Source" objects: built-in ambience or an uploaded file
  loop(src) {
    if (!this.init()) return null;
    const ctx = this.ctx, g = ctx.createGain(); g.gain.value = 0; g.connect(this.sfx);
    const h = { gain: g, nodes: [], stop() { this.nodes.forEach((n) => { try { n.stop(); } catch (e) { } }); clearInterval(this.timer); g.disconnect(); } };
    if (src && this.assets[src]) {
      this.buffer(src).then((b) => { if (!b) return; const s = ctx.createBufferSource(); s.buffer = b; s.loop = true; s.connect(g); s.start(); h.nodes.push(s); });
    } else {
      const n = ctx.createBufferSource(); n.buffer = noiseBuffer(ctx); n.loop = true;
      const f = ctx.createBiquadFilter(), lg = ctx.createGain(); lg.gain.value = 1;
      n.connect(f).connect(lg).connect(g); n.start(); h.nodes.push(n);
      if (src === 'water') { f.type = 'lowpass'; f.frequency.value = 900; lg.gain.value = 0.5; }
      else if (src === 'wind') { f.type = 'bandpass'; f.frequency.value = 500; f.Q.value = 0.8; h.timer = setInterval(() => f.frequency.setTargetAtTime(300 + Math.random() * 700, ctx.currentTime, 0.8), 900); }
      else if (src === 'rain') { f.type = 'highpass'; f.frequency.value = 1500; lg.gain.value = 0.4; }
      else if (src === 'engine') { lg.gain.value = 0; const o = ctx.createOscillator(); o.type = 'sawtooth'; o.frequency.value = 55; const of = ctx.createBiquadFilter(); of.type = 'lowpass'; of.frequency.value = 400; const og = ctx.createGain(); og.gain.value = 0.25; o.connect(of).connect(og).connect(g); o.start(); h.nodes.push(o); h.osc = o; }
      else if (src === 'birds') { lg.gain.value = 0; h.timer = setInterval(() => { if (Math.random() < 0.5) return; const t = ctx.currentTime; for (let k = 0; k < 3; k++) { const o = ctx.createOscillator(), og = ctx.createGain(); const f0 = 2200 + Math.random() * 1600; o.frequency.setValueAtTime(f0, t + k * 0.09); o.frequency.exponentialRampToValueAtTime(f0 * 1.4, t + k * 0.09 + 0.07); og.gain.setValueAtTime(0.0001, t + k * 0.09); og.gain.exponentialRampToValueAtTime(0.12, t + k * 0.09 + 0.02); og.gain.exponentialRampToValueAtTime(0.0001, t + k * 0.09 + 0.08); o.connect(og).connect(g); o.start(t + k * 0.09); o.stop(t + k * 0.09 + 0.1); } }, 700); }
      else { // fire: crackle
        f.type = 'lowpass'; f.frequency.value = 600; lg.gain.value = 0.35;
        h.timer = setInterval(() => { const t = ctx.currentTime; for (let k = 0; k < 3; k++) { if (Math.random() < 0.5) continue; const s = ctx.createBufferSource(), cg = ctx.createGain(), cf = ctx.createBiquadFilter(); s.buffer = noiseBuffer(ctx); cf.type = 'highpass'; cf.frequency.value = 2500; const tt = t + Math.random() * 0.15; cg.gain.setValueAtTime(0.4, tt); cg.gain.exponentialRampToValueAtTime(0.0001, tt + 0.03); s.connect(cf).connect(cg).connect(g); s.start(tt, Math.random()); s.stop(tt + 0.05); } }, 150);
      }
    }
    this.loops.add(h);
    return h;
  }
  close() {
    this.stopMusic(); this.loops.forEach((l) => l.stop()); this.loops.clear();
    try { this.ctx && this.ctx.close(); } catch (e) { }
    this.ctx = null; this.buffers.clear();
  }
}

// ---------- physics shapes ----------
function localBounds(root) {
  root.updateMatrixWorld(true);
  const inv = new THREE.Matrix4().copy(root.matrixWorld).invert();
  const box = new THREE.Box3(), tmp = new THREE.Box3();
  root.traverse((o) => {
    if (o.isMesh && !o.userData.helper && o.geometry) {
      if (!o.geometry.boundingBox) o.geometry.computeBoundingBox();
      tmp.copy(o.geometry.boundingBox).applyMatrix4(new THREE.Matrix4().multiplyMatrices(inv, o.matrixWorld));
      box.union(tmp);
    }
  });
  if (box.isEmpty()) box.set(new THREE.Vector3(-0.5, -0.5, -0.5), new THREE.Vector3(0.5, 0.5, 0.5));
  return box; // in root-local units (before root scale)
}

function meshTriangles(root, scale) {
  root.updateMatrixWorld(true);
  const inv = new THREE.Matrix4().copy(root.matrixWorld).invert();
  const S = new THREE.Matrix4().makeScale(scale.x, scale.y, scale.z);
  const verts = [], idx = []; const v = new THREE.Vector3();
  root.traverse((o) => {
    if (!o.isMesh || o.userData.helper) return;
    const m = new THREE.Matrix4().multiplyMatrices(S, new THREE.Matrix4().multiplyMatrices(inv, o.matrixWorld));
    const g = o.geometry, pos = g.attributes.position, base = verts.length / 3;
    for (let i = 0; i < pos.count; i++) { v.fromBufferAttribute(pos, i).applyMatrix4(m); verts.push(v.x, v.y, v.z); }
    if (g.index) for (let i = 0; i < g.index.count; i++) idx.push(base + g.index.getX(i));
    else for (let i = 0; i < pos.count; i++) idx.push(base + i);
  });
  return { verts, idx };
}

function convexFrom(root, scale) {
  const { verts, idx } = meshTriangles(root, scale);
  const key = new Map(), pts = [], remap = [];
  for (let i = 0; i < verts.length / 3; i++) {
    const k = verts.slice(i * 3, i * 3 + 3).map((n) => Math.round(n * 1e4)).join(',');
    if (!key.has(k)) { key.set(k, pts.length); pts.push(new CANNON.Vec3(verts[i * 3], verts[i * 3 + 1], verts[i * 3 + 2])); }
    remap[i] = key.get(k);
  }
  const faces = [];
  for (let i = 0; i < idx.length; i += 3) {
    const a = remap[idx[i]], b = remap[idx[i + 1]], c = remap[idx[i + 2]];
    if (a !== b && b !== c && a !== c) faces.push([a, b, c]);
  }
  return new CANNON.ConvexPolyhedron({ vertices: pts, faces });
}

function addShapes(body, d, root, ws) {
  const t = d.type, shape = d.physics.shape || 'auto';
  const b = localBounds(root);
  const size = b.getSize(new THREE.Vector3()).multiply(ws);
  const ctr = b.getCenter(new THREE.Vector3()).multiply(ws);
  const off = new CANNON.Vec3(ctr.x, ctr.y, ctr.z);
  const boxShape = () => body.addShape(new CANNON.Box(new CANNON.Vec3(Math.max(size.x / 2, 0.02), Math.max(size.y / 2, 0.02), Math.max(size.z / 2, 0.02))), off);
  if (shape === 'box') return boxShape();
  if (shape === 'sphere') return body.addShape(new CANNON.Sphere(Math.max(size.x, size.y, size.z) / 2), off);
  if (shape === 'mesh') {
    if (body.type === CANNON.Body.DYNAMIC) return body.addShape(convexFrom(root, ws));
    const { verts, idx } = meshTriangles(root, ws);
    return body.addShape(new CANNON.Trimesh(verts, idx));
  }
  switch (t) {
    case 'sphere': return body.addShape(new CANNON.Sphere(0.5 * Math.max(ws.x, ws.y, ws.z)));
    case 'cylinder': return body.addShape(new CANNON.Cylinder(0.5 * ws.x, 0.5 * ws.x, ws.y, 20));
    case 'cone': return body.addShape(new CANNON.Cylinder(0.02, 0.5 * ws.x, ws.y, 20));
    case 'capsule': {
      const r = 0.35 * Math.max(ws.x, ws.z), h = 0.8 * ws.y;
      body.addShape(new CANNON.Cylinder(r, r, h, 16));
      body.addShape(new CANNON.Sphere(r), new CANNON.Vec3(0, h / 2, 0));
      body.addShape(new CANNON.Sphere(r), new CANNON.Vec3(0, -h / 2, 0));
      return;
    }
    case 'plane': return body.addShape(new CANNON.Box(new CANNON.Vec3(ws.x / 2, 0.05, ws.z / 2)), new CANNON.Vec3(0, -0.05, 0));
    case 'pyramid': case 'ramp': case 'icosa': return body.addShape(convexFrom(root, ws));
    case 'torus':
      if (body.type !== CANNON.Body.DYNAMIC) { const { verts, idx } = meshTriangles(root, ws); return body.addShape(new CANNON.Trimesh(verts, idx)); }
      return boxShape();
    default: return boxShape();
  }
}

// ---------- input ----------
class Input {
  constructor(hud, canvas) {
    this.axis = { x: 0, y: 0 }; this.jump = false; this.action = false;
    this.jumpPressed = false; this.actionPressed = false;
    this.look = { dx: 0, dy: 0 }; this.zoom = 0; this.taps = [];
    this.keys = new Set(); this.joy = { x: 0, y: 0 };
    this._h = [];
    const on = (el, ev, fn, opt) => { el.addEventListener(ev, fn, opt); this._h.push(() => el.removeEventListener(ev, fn, opt)); };

    // joystick
    const joy = hud.querySelector('.gs-joy'), knob = hud.querySelector('.gs-knob');
    let jid = null;
    const joyMove = (e) => {
      const r = joy.getBoundingClientRect(), R = r.width / 2;
      let x = (e.clientX - r.left - R) / R, y = (e.clientY - r.top - R) / R;
      const l = Math.hypot(x, y); if (l > 1) { x /= l; y /= l; }
      this.joy.x = x; this.joy.y = y;
      knob.style.transform = `translate(${x * R * 0.6}px,${y * R * 0.6}px)`;
    };
    on(joy, 'pointerdown', (e) => { jid = e.pointerId; joy.setPointerCapture(jid); joyMove(e); e.preventDefault(); });
    on(joy, 'pointermove', (e) => { if (e.pointerId === jid) joyMove(e); });
    const joyEnd = (e) => { if (e.pointerId === jid) { jid = null; this.joy.x = this.joy.y = 0; knob.style.transform = ''; } };
    on(joy, 'pointerup', joyEnd); on(joy, 'pointercancel', joyEnd);

    const btn = (sel, prop) => {
      const el = hud.querySelector(sel); if (!el) return;
      on(el, 'pointerdown', (e) => { this[prop] = true; this[prop + 'Pressed'] = true; el.classList.add('on'); el.setPointerCapture(e.pointerId); e.preventDefault(); });
      const up = () => { this[prop] = false; el.classList.remove('on'); };
      on(el, 'pointerup', up); on(el, 'pointercancel', up);
    };
    btn('.gs-jump', 'jump'); btn('.gs-action', 'action');

    // look / tap on the canvas area
    const looks = new Map();
    on(canvas, 'pointerdown', (e) => { looks.set(e.pointerId, { x: e.clientX, y: e.clientY, sx: e.clientX, sy: e.clientY, t: performance.now() }); });
    on(canvas, 'pointermove', (e) => {
      const p = looks.get(e.pointerId); if (!p) return;
      if (looks.size === 2) {
        const [a, b] = [...looks.values()];
        const before = Math.hypot(a.x - b.x, a.y - b.y);
        p.x = e.clientX; p.y = e.clientY;
        const after = Math.hypot(a.x - b.x, a.y - b.y);
        this.zoom += (before - after) * 0.02;
        return;
      }
      this.look.dx += e.clientX - p.x; this.look.dy += e.clientY - p.y;
      p.x = e.clientX; p.y = e.clientY;
    });
    const end = (e) => {
      const p = looks.get(e.pointerId); looks.delete(e.pointerId);
      if (p && Math.hypot(e.clientX - p.sx, e.clientY - p.sy) < 8 && performance.now() - p.t < 350) this.taps.push({ x: e.clientX, y: e.clientY });
    };
    on(canvas, 'pointerup', end); on(canvas, 'pointercancel', end);
    on(canvas, 'wheel', (e) => { this.zoom += e.deltaY * 0.01; }, { passive: true });

    on(window, 'keydown', (e) => {
      this.keys.add(e.code);
      if (e.code === 'Space') { this.jump = true; this.jumpPressed = true; }
      if (e.code === 'KeyE' || e.code === 'KeyF') { this.action = true; this.actionPressed = true; }
    });
    on(window, 'keyup', (e) => {
      this.keys.delete(e.code);
      if (e.code === 'Space') this.jump = false;
      if (e.code === 'KeyE' || e.code === 'KeyF') this.action = false;
    });
  }
  update() {
    const k = this.keys;
    let x = (k.has('KeyD') || k.has('ArrowRight') ? 1 : 0) - (k.has('KeyA') || k.has('ArrowLeft') ? 1 : 0);
    let y = (k.has('KeyS') || k.has('ArrowDown') ? 1 : 0) - (k.has('KeyW') || k.has('ArrowUp') ? 1 : 0);
    if (!x && !y) { x = this.joy.x; y = this.joy.y; }
    this.axis.x = x; this.axis.y = y;
  }
  endFrame() { this.jumpPressed = this.actionPressed = false; this.look.dx = this.look.dy = 0; this.zoom = 0; this.taps.length = 0; }
  dispose() { this._h.forEach((f) => f()); }
}

// ---------- game ----------
export class Game {
  constructor({ container, canvas, renderer, project, onExit, showExit = true, level = 0, menu = true }) {
    this.container = container; this.canvas = canvas;
    this.ownRenderer = !renderer;
    this.renderer = renderer || makeRenderer(canvas);
    const { assets, ...rest } = project;
    this.full = normalizeProject(clone(rest)); // all levels + start menu
    this.assets = assets || {}; // shared, read-only
    this.onExit = onExit; this.showExit = showExit;
    this.levelIdx = Math.min(level, this.full.levels.length - 1);
    this.useMenu = menu && !!this.full.menu?.on;
    this.carry = null;
  }

  get levelCount() { return this.full.levels.length; }

  async start() {
    const L = this.full.levels[this.levelIdx];
    this.project = { name: this.full.name, world: clone(L.world), entities: clone(L.entities), editorCam: this.full.editorCam };
    const P = this.project, W = P.world;
    this.vars = this.carry?.vars || {}; this.score = this.carry?.score || 0; this.time = 0; this.over = false;
    this.lives = this.carry?.lives || W.lives || 3;
    this.hpMax = W.hp > 0 ? W.hp : 0; this.hp = this.hpMax;
    this.ammo = 0; this.boost = {}; this.bullets = []; this.effects = []; this.killed = 0;
    this.sound = this.sound || new Sound(this.assets, W);
    this.sound.world = W;
    this.lib = new AssetLib(this.assets);
    this.scene = new THREE.Scene();
    this.env = this.env || makeEnvMap(this.renderer);
    applyWorld(this.scene, this.renderer, W, this.env);
    this.camera = new THREE.PerspectiveCamera(60, 1, 0.1, 2000);
    this.buildHud();
    this.input = new Input(this.hud, this.canvas);

    this.world = new CANNON.World({ gravity: new CANNON.Vec3(0, W.gravity ?? -20, 0) });
    this.world.broadphase = new CANNON.SAPBroadphase(this.world);
    this.world.defaultContactMaterial.friction = 0.4;
    this.world.defaultContactMaterial.restitution = 0.05;
    this.world.solver.iterations = 12;

    this.objs = []; this.byBody = new Map(); this.toRemove = new Set();
    const map = await buildAll(P, this.lib, this.scene, false);
    for (const d of P.entities) this.register(d, map.get(d.id));
    // parts of a player / vehicle group ride along with it: no physics of their own
    const riders = new Set(), byId = new Map(P.entities.map((d) => [d.id, d]));
    for (const d of P.entities) for (let q = byId.get(d.parent); q; q = byId.get(q.parent)) if (q.beh?.player || q.beh?.vehicle) { riders.add(d.id); break; }
    for (const o of this.objs) if (!riders.has(o.data.id)) this.setupPhysics(o);

    this.player = this.objs.find((o) => o.data.beh?.player) || this.objs.find((o) => o.data.beh?.vehicle);
    this.car = !!this.player?.data.beh.vehicle && !this.player.data.beh.player;
    this.camEntity = this.objs.find((o) => o.data.type === 'camera');
    this.totalCollect = this.objs.filter((o) => o.data.beh?.collect).length;
    this.hasGoal = this.objs.some((o) => o.data.beh?.goal);
    for (const o of this.objs) if (isKillable(o.data)) { o.hp = o.hpMax = o.data.beh.health?.hp ?? (o.data.beh.ai ? 2 : 3); }
    this.totalEnemies = this.objs.filter((o) => o.hpMax && isEnemy(o.data)).length;
    const pcfg = this.player?.data.beh.player || this.player?.data.beh.vehicle || {};
    this.ammo = pcfg.ammo || 0;
    this.camYaw = 0; this.camPitch = this.car ? 0.32 : 0.35; this.camDist = pcfg.camDist || (this.car ? 9 : 7);
    if (this.player) {
      const e = new THREE.Euler().setFromQuaternion(this.player.root.quaternion, 'YXZ');
      this.camYaw = this.car ? e.y + Math.PI : e.y; this.facing = e.y; this.heading = e.y; this.runYaw = this.camYaw;
      this.spawn = this.player.root.position.clone(); this.spawnYaw = e.y;
    } else if (this.camEntity) {
      this.camera.fov = this.camEntity.data.cam?.fov || 60;
    } else {
      const ec = P.editorCam;
      this.camera.position.fromArray(ec.pos);
      this.orbit = new OrbitControls(this.camera, this.canvas);
      this.orbit.target.fromArray(ec.target); this.orbit.enableDamping = true;
    }
    this.hud.querySelector('.gs-joy').style.display = this.player ? '' : 'none';
    this.hud.querySelector('.gs-jump').style.display = this.player ? '' : 'none';
    if (this.car) { this.hud.querySelector('.gs-jump').textContent = '⛔'; this.hud.querySelector('.gs-action').textContent = '🔥'; }
    else if (pcfg.gun) this.hud.querySelector('.gs-action').textContent = '🔫';
    this.hud.querySelector('.gs-cross').style.display = pcfg.gun && pcfg.cam === 'first' ? 'block' : 'none';
    if (this.hpMax) this.hud.querySelector('.gs-hp').style.display = 'block';
    // health bars over damageable objects
    for (const o of this.objs) if (o.hpMax && o.data.beh.health?.bar !== false) this.makeBar(o);
    // sound sources
    for (const o of this.objs) if (o.data.type === 'audio' && o.data.audio?.auto !== false) this.startAudio(o);
    if (this.car) { this.engine = this.sound.loop('engine'); }

    // animations
    for (const o of this.objs) {
      const clips = o.root.userData.clips;
      if (clips && clips.length) {
        o.mixer = new THREE.AnimationMixer(o.root);
        o.actions = Object.fromEntries(clips.map((c) => [c.name, o.mixer.clipAction(c)]));
        const pick = o.data.anim && o.actions[o.data.anim] ? o.data.anim : (o.data.beh?.player ? findClip(clips, ['idle']) : clips[0].name);
        if (pick) { o.curAnim = pick; o.actions[pick].play(); }
      }
    }

    // scripts
    for (const o of this.objs) this.compileScript(o);
    for (const o of this.objs) this.call(o, 'start');

    this.resize();
    this.ro = new ResizeObserver(() => this.resize()); this.ro.observe(this.container);
    this.last = performance.now(); this.running = true;
    this.updateHud();
    this.paused = false;
    if (this.useMenu && !this.menuDone) this.showMenu();
    else this.begin();
    const loop = () => { if (!this.running) return; this.raf = requestAnimationFrame(loop); this.frame(); };
    loop();
  }

  begin() {
    this.paused = false; this.sound.resume();
    const W = this.project.world;
    if (W.music && this.sound.trackFor !== W.music) { this.sound.music(W.music); this.sound.trackFor = W.music; }
    else if (!W.music) { this.sound.stopMusic(); this.sound.trackFor = ''; }
    const lv = this.levelCount > 1 ? `Level ${this.levelIdx + 1}: ${this.full.levels[this.levelIdx].name || ''}` : '';
    if (W.startText || lv) this.message([lv, W.startText].filter(Boolean).join('\n'), 2.8);
  }

  showMenu() {
    this.paused = true;
    const m = this.full.menu, el = this.hud.querySelector('.gs-menu');
    el.style.display = 'flex'; el.style.background = `linear-gradient(180deg, ${m.color}cc, ${m.color}f2)`;
    el.querySelector('h1').textContent = m.title || this.full.name || 'My Game';
    el.querySelector('p').textContent = m.sub || '';
    const go = el.querySelector('.gs-go'); go.style.background = m.accent || '#3b82f6';
    const lv = el.querySelector('.gs-lv'); lv.innerHTML = '';
    if (this.levelCount > 1) this.full.levels.forEach((l, i) => {
      const b = document.createElement('button'); b.className = 'gs-btn'; b.textContent = `${i + 1}. ${l.name || 'Level'}`;
      b.onclick = () => { this.menuDone = true; this.carry = null; this.goLevel(i); };
      lv.appendChild(b);
    });
    go.onclick = () => { el.style.display = 'none'; this.menuDone = true; this.begin(); };
  }

  async goLevel(i) {
    this.levelIdx = i;
    this.dispose(true);
    await this.start();
  }

  register(d, root) {
    const o = { data: d, root, base: root.position.clone(), baseQ: root.quaternion.clone(), alive: true, env: {} };
    o.handle = this.makeHandle(o);
    this.objs.push(o);
    return o;
  }

  setupPhysics(o) {
    const d = o.data, ph = d.physics || {};
    const beh = d.beh || {};
    let kind = ph.body || 'none';
    if (beh.player || (beh.vehicle && this.objs.find((x) => x.data.beh?.player) == null)) kind = 'dynamic';
    const isTrig = !!(beh.collect || beh.goal || beh.pickup || (beh.hazard && kind === 'none') || (beh.bounce && kind === 'none') || (beh.trigger));
    if (kind === 'none' && !isTrig) return;
    // detach from parent so the body owns the world transform
    if (o.root.parent !== this.scene) this.scene.attach(o.root);
    o.root.updateMatrixWorld(true);
    const ws = o.root.getWorldScale(new THREE.Vector3());
    const movingStatic = kind === 'static' && (beh.move || beh.rotate || beh.follow || beh.ai);
    const type = kind === 'dynamic' ? CANNON.Body.DYNAMIC : (kind === 'kinematic' || movingStatic || (kind === 'none' && (beh.move || beh.rotate || beh.follow || beh.ai))) ? CANNON.Body.KINEMATIC : CANNON.Body.STATIC;
    const mat = new CANNON.Material({ friction: ph.friction ?? 0.4, restitution: ph.bounce ?? 0.1 });
    const body = new CANNON.Body({ mass: type === CANNON.Body.DYNAMIC ? Math.max(ph.mass || 1, 0.01) : 0, type, material: mat });
    body.isTrigger = kind === 'none' && isTrig;
    const asPlayer = beh.player || (beh.vehicle && kind === 'dynamic');
    if (d.type === 'terrain' && d.terrain) {
      // heightfield: grid in the XY plane, heights along Z, turned so Z points up
      const t = d.terrain, n = terrainGrid(t), step = t.size / (n - 1);
      const data = [];
      for (let i = 0; i < n; i++) { const col = []; for (let jj = 0; jj < n; jj++) col.push(t.heights[(n - 1 - jj) * n + i] * ws.y); data.push(col); }
      body.addShape(new CANNON.Heightfield(data, { elementSize: step * ws.x }));
      body.collisionFilterGroup = G_WORLD; body.type = CANNON.Body.STATIC; body.mass = 0;
      const q = o.root.quaternion.clone().multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(1, 0, 0), -Math.PI / 2));
      const off = new THREE.Vector3(-t.size / 2 * ws.x, 0, t.size / 2 * ws.x).applyQuaternion(o.root.quaternion).add(o.root.position);
      body.position.set(off.x, off.y, off.z); body.quaternion.set(q.x, q.y, q.z, q.w);
      body.updateMassProperties(); this.world.addBody(body);
      o.body = body; o.fixedBody = true; this.byBody.set(body, o);
      return;
    }
    if (asPlayer) {
      const b = localBounds(o.root); const size = b.getSize(new THREE.Vector3()).multiply(ws);
      const ctr = b.getCenter(new THREE.Vector3()).multiply(ws);
      if (beh.vehicle) {
        // a row of spheres along the car; offsets are turned with the heading every frame
        const r = Math.max(0.2, Math.min(size.x, size.y) / 2), bottom = ctr.y - size.y / 2 + r;
        const half = Math.max(0, size.z / 2 - r), m = Math.max(1, Math.round(half / r) + 1);
        o.carOffsets = [];
        for (let i = 0; i < m; i++) {
          const z = m === 1 ? 0 : -half + (2 * half) * (i / (m - 1));
          const v = new CANNON.Vec3(ctr.x, bottom, ctr.z + z); o.carOffsets.push(v.clone());
          body.addShape(new CANNON.Sphere(r), v);
        }
        o.footY = bottom; o.radius = r;
      } else {
        const r = Math.max(0.15, Math.min(size.x, size.z) / 2);
        const bottom = ctr.y - size.y / 2 + r, top = Math.max(bottom, ctr.y + size.y / 2 - r);
        const n = Math.max(1, Math.ceil((top - bottom) / r));
        for (let i = 0; i <= n; i++) body.addShape(new CANNON.Sphere(r), new CANNON.Vec3(ctr.x, bottom + (top - bottom) * (i / n), ctr.z));
        o.footY = bottom; o.radius = r;
      }
      body.fixedRotation = true; body.linearDamping = 0.05;
      body.material = new CANNON.Material({ friction: 0, restitution: 0 });
      body.collisionFilterGroup = G_PLAYER;
      body.mass = Math.max(ph.mass || 1, 0.01);
      body.allowSleep = false;
    } else {
      addShapes(body, d, o.root, ws);
      body.collisionFilterGroup = body.isTrigger ? G_TRIGGER : G_WORLD;
    }
    body.position.copy(o.root.position);
    body.quaternion.copy(o.root.quaternion);
    if (asPlayer) body.quaternion.set(0, 0, 0, 1);
    body.updateMassProperties();
    this.world.addBody(body);
    o.body = body; this.byBody.set(body, o);
    body.addEventListener('collide', (e) => {
      const other = this.byBody.get(e.body);
      if (other) this.onContact(o, other, e);
    });
  }

  onContact(a, b, e) {
    if (!a.alive || !b.alive) return;
    this.call(a, 'onCollide', b.handle);
    if (a !== this.player) return;
    const bh = b.data.beh || {};
    const at = b.root.getWorldPosition(new THREE.Vector3());
    if (bh.collect) {
      this.toRemove.add(b); b.alive = false;
      this.addScore(bh.collect.points ?? 1); this.sound.event('coin');
      this.effect('sparkle', at, { burst: 24, color: b.data.mat?.color });
      this.collected = (this.collected || 0) + 1;
      if (!this.hasGoal && this.collected >= this.totalCollect) this.win();
    }
    if (bh.pickup) { this.toRemove.add(b); b.alive = false; this.pickup(bh.pickup, at); }
    if (bh.hazard) this.hurt(bh.hazard.damage);
    if (bh.goal) this.win(bh.goal.text);
    if (bh.bounce) { a.body.velocity.y = bh.bounce.power ?? 14; this.sound.event('bounce'); }
  }

  pickup(pk, at) {
    const n = pk.amount, cfg = this.player.data.beh.player || this.player.data.beh.vehicle || {};
    let msg = '';
    switch (pk.kind) {
      case 'health':
        if (this.hpMax) { this.hp = Math.min(this.hpMax, this.hp + (n || 30)); msg = `❤️ +${n || 30}`; }
        else { this.lives++; msg = '❤️ +1 life'; }
        break;
      case 'life': this.lives += n || 1; msg = `❤️ +${n || 1} life`; break;
      case 'ammo': this.ammo += n || 15; msg = `🔫 +${n || 15} ammo`; break;
      case 'speed': this.boost.speed = this.time + (n || 6); msg = '⚡ Speed boost!'; break;
      case 'jump': this.boost.jump = this.time + (n || 8); msg = '🦘 Super jump!'; break;
      case 'shield': this.invuln = n || 6; msg = '🛡 Shield!'; break;
      default: this.addScore(n || 5); msg = `⭐ +${n || 5}`;
    }
    void cfg;
    this.sound.event('pickup'); this.effect('magic', at, { burst: 30 });
    this.message(msg, 1.2); this.updateHud();
  }

  // damage the player. With world.hp > 0 the player has a health bar; otherwise each hit costs a life.
  hurt(dmg) {
    if (this.over || this.invuln > 0) return;
    if (this.hpMax) {
      this.hp -= dmg ?? 25; this.invuln = 0.5;
      this.sound.event('hurt');
      if (this.hp > 0) { this.updateHud(); return; }
      this.hp = this.hpMax;
    }
    this.lives--; this.invuln = 1;
    this.sound.event('hurt');
    if (this.lives <= 0) return this.lose();
    this.message(`💔 Lives: ${this.lives}`, 1.2);
    this.respawn();
  }

  respawn() {
    const p = this.player; if (!p) return;
    p.body.position.copy(this.spawn); p.body.velocity.set(0, 0, 0);
    if (this.car) { this.heading = this.spawnYaw; this.carSpeed = 0; }
  }

  // ----- damage to objects (player bullets, scripts) -----
  damage(o, n = 1) {
    if (!o || !o.alive || !o.hpMax) return;
    o.hp -= n; o.hitT = 0.15;
    if (o.ai) { o.ai.state = 'chase'; o.ai.lost = 4; if (this.player) o.ai.lastSeen = this.player.root.position.clone(); }
    if (o.bar) this.drawBar(o);
    if (o.hp <= 0) this.kill(o);
    else this.sound.synth('click', 2);
  }

  kill(o) {
    if (!o.alive) return;
    const at = o.root.getWorldPosition(new THREE.Vector3()).add(new THREE.Vector3(0, o.hitC?.y || 0.5, 0));
    this.call(o, 'onDeath');
    o.alive = false; this.toRemove.add(o);
    this.effect('explosion', at, { burst: 90 }); this.sound.event('explode');
    this.addScore(o.data.beh.health?.score ?? 5);
    if (isEnemy(o.data)) {
      this.killed++;
      if (!this.hasGoal && !this.totalCollect && this.totalEnemies && this.killed >= this.totalEnemies) setTimeout(() => this.win(), 600);
    }
  }

  makeBar(o) {
    const c = document.createElement('canvas'); c.width = 64; c.height = 10;
    const tex = new THREE.CanvasTexture(c); tex.colorSpace = THREE.SRGBColorSpace;
    const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: tex, depthTest: false, transparent: true }));
    sp.renderOrder = 990; sp.scale.set(1.1, 0.17, 1); sp.visible = false;
    this.scene.add(sp);
    const b = localBounds(o.root), ws = o.root.getWorldScale(new THREE.Vector3());
    o.hitC = b.getCenter(new THREE.Vector3()).multiply(ws); o.barY = b.max.y * ws.y + 0.35;
    o.bar = { sp, c, tex };
    this.drawBar(o);
  }
  drawBar(o) {
    const { c, tex } = o.bar, g = c.getContext('2d'), k = Math.max(0, o.hp / o.hpMax);
    g.clearRect(0, 0, 64, 10); g.fillStyle = 'rgba(0,0,0,.65)'; g.fillRect(0, 0, 64, 10);
    g.fillStyle = k > 0.5 ? '#22c55e' : k > 0.25 ? '#f59e0b' : '#ef4444'; g.fillRect(1, 1, 62 * k, 8);
    tex.needsUpdate = true; o.bar.sp.visible = k < 1;
  }
  updateBars(dt) {
    for (const o of this.objs) {
      if (!o.bar) continue;
      if (!o.alive) { o.bar.sp.visible = false; continue; }
      o.bar.sp.position.copy(o.root.position).add(new THREE.Vector3(0, o.barY, 0));
      if (o.hitT > 0) { o.hitT -= dt; o.root.traverse((m) => { if (m.isMesh && m.material?.emissive) { m.userData.e0 = m.userData.e0 ?? m.material.emissiveIntensity; m.material.emissiveIntensity = o.hitT > 0 ? 2 : m.userData.e0; } }); }
    }
  }

  // ----- particle effects -----
  effect(preset, pos, opts = {}) {
    const p = new Particles(400);
    p.set({ ...FX_PRESETS[preset] || FX_PRESETS.sparkle, preset, ...(opts.color ? { color: opts.color } : {}), on: !opts.burst && !(FX_PRESETS[preset]?.burst) });
    p.auto = false;
    p.position.copy(pos);
    this.scene.add(p);
    if (opts.burst || FX_PRESETS[preset]?.burst) p.burst(opts.burst || FX_PRESETS[preset].rate);
    this.effects.push({ p, t: (opts.time || 0) + p.fx.life * 1.6 + 0.2 });
    return p;
  }
  updateEffects(dt) {
    for (const e of this.effects) {
      e.t -= dt; if (e.t < (e.p.fx.life * 1.6)) e.p.fx.on = false;
      e.p.update(dt);
    }
    this.effects = this.effects.filter((e) => { if (e.t > 0) return true; e.p.removeFromParent(); e.p.dispose(); return false; });
    for (const o of this.objs) if (o.alive && o.root.userData.fx && o.root.visible) o.root.userData.fx.update(dt);
  }

  // ----- sound sources -----
  startAudio(o) {
    const a = o.data.audio || {};
    o.loop = a.loop === false ? null : this.sound.loop(a.asset || a.builtin || 'fire');
    if (a.loop === false) this.sound.play(a.asset || a.builtin, a.volume ?? 0.8);
  }
  updateAudio() {
    const ear = this.player ? this.player.root.position : this.camera.position;
    for (const o of this.objs) {
      if (!o.loop) continue;
      const a = o.data.audio || {}, d = o.root.position.distanceTo(ear);
      const k = o.alive ? Math.pow(Math.max(0, 1 - d / (a.range || 15)), 1.5) * (a.volume ?? 0.8) : 0;
      o.loop.gain.gain.setTargetAtTime(k, this.sound.ctx.currentTime, 0.1);
    }
    if (this.engine && this.player) {
      const v = this.player.body ? Math.hypot(this.player.body.velocity.x, this.player.body.velocity.z) : 0;
      this.engine.gain.gain.setTargetAtTime(this.over || this.paused ? 0 : 0.22, this.sound.ctx.currentTime, 0.2);
      this.engine.osc?.frequency.setTargetAtTime(45 + v * 5, this.sound.ctx.currentTime, 0.1);
    }
  }

  compileScript(o) {
    const code = (o.data.script || '').trim();
    if (!code) return;
    try {
      const f = new Function('THREE', 'game', 'obj', `"use strict";\n${code}\n;return {start: typeof start==='function'?start:null, update: typeof update==='function'?update:null, onCollide: typeof onCollide==='function'?onCollide:null, onTap: typeof onTap==='function'?onTap:null, onDeath: typeof onDeath==='function'?onDeath:null};`);
      o.script = f(THREE, this.api, o.handle);
    } catch (err) { this.error(o, err); }
  }

  call(o, fn, ...args) {
    if (!o.script || !o.script[fn] || !o.alive) return;
    try { o.script[fn].call(o.handle, ...args); } catch (err) { this.error(o, err); o.script[fn] = null; }
  }

  error(o, err) {
    console.error(err);
    const box = this.hud.querySelector('.gs-err');
    box.style.display = 'block';
    box.textContent += `⚠ Script "${o.data.name}": ${err && err.message}\n`;
  }

  get api() {
    if (this._api) return this._api;
    const g = this;
    this._api = {
      THREE, get time() { return g.time; }, get dt() { return g.dt; }, get score() { return g.score; },
      get lives() { return g.lives; }, set lives(v) { g.lives = v; g.updateHud(); },
      get input() { return g.input; }, get camera() { return g.camera; }, get scene() { return g.scene; },
      get player() { return g.player?.handle; }, vars: g.vars,
      addScore: (n) => g.addScore(n), setScore: (n) => { g.score = n; g.updateHud(); },
      win: (t) => g.win(t), lose: (t) => g.lose(t), message: (t, s) => g.message(t, s),
      hurt: (n) => g.hurt(n), respawn: () => g.respawn(),
      get hp() { return g.hp; }, set hp(v) { g.hp = Math.max(0, Math.min(g.hpMax || v, v)); g.updateHud(); },
      get ammo() { return g.ammo; }, set ammo(v) { g.ammo = v; g.updateHud(); },
      get level() { return g.levelIdx + 1; }, get levels() { return g.levelCount; },
      nextLevel: () => g.nextLevel(), gotoLevel: (n) => { g.carry = { score: g.score, lives: g.lives, vars: g.vars }; g.goLevel(Math.max(0, Math.min(g.levelCount - 1, n - 1))); },
      sound: (f, d, type) => (typeof f === 'string' ? g.sound.play(f, d ?? 1) : g.sound.beep(f, d, type)),
      playSound: (name, vol) => g.sound.play(name, vol ?? 1),
      music: (m) => { g.sound.music(m); g.sound.trackFor = m; }, stopMusic: () => g.sound.stopMusic(),
      effect: (preset, pos, opts) => g.effect(preset, pos && pos.isVector3 ? pos : new THREE.Vector3(pos?.x ?? pos?.[0] ?? 0, pos?.y ?? pos?.[1] ?? 0, pos?.z ?? pos?.[2] ?? 0), opts || {}),
      damage: (h, n) => { const o = g.objs.find((x) => x.handle === h); if (o) { if (!o.hpMax) o.hp = o.hpMax = 1; g.damage(o, n ?? 1); } },
      say: (name, text) => g.openDialog(name, String(text).split('\n')),
      find: (name) => g.objs.find((o) => o.alive && o.data.name === name)?.handle || null,
      findAll: (tag) => g.objs.filter((o) => o.alive && (o.data.name === tag || (o.data.tags || '').split(',').map((s) => s.trim()).includes(tag))).map((o) => o.handle),
      spawn: (name, pos) => g.spawnCopy(name, pos),
      destroy: (h) => { const o = g.objs.find((x) => x.handle === h); if (o) { o.alive = false; g.toRemove.add(o); } },
    };
    return this._api;
  }

  makeHandle(o) {
    const g = this;
    return {
      get name() { return o.data.name; }, get data() { return o.data; }, get object() { return o.root; },
      get body() { return o.body; }, get position() { return o.root.position; }, get rotation() { return o.root.rotation; },
      get alive() { return o.alive; }, vars: o.env,
      setPosition(x, y, z) { o.root.position.set(x, y, z); if (o.body) { o.body.position.set(x, y, z); o.body.velocity.set(0, 0, 0); } },
      setVelocity(x, y, z) { if (o.body) o.body.velocity.set(x, y, z); },
      getVelocity() { return o.body ? new THREE.Vector3(o.body.velocity.x, o.body.velocity.y, o.body.velocity.z) : new THREE.Vector3(); },
      impulse(x, y, z) { if (o.body) o.body.applyImpulse(new CANNON.Vec3(x, y, z)); },
      setColor(c) { o.root.traverse((m) => { if (m.isMesh && m.material?.color) m.material.color.set(c); }); },
      show(v = true) { o.root.visible = v; },
      playAnim(name, fade = 0.2) { g.playAnim(o, name, fade); },
      destroy() { o.alive = false; g.toRemove.add(o); },
      distanceTo(h) { return o.root.position.distanceTo(h.position); },
    };
  }

  playAnim(o, name, fade) {
    if (!o.actions || !o.actions[name] || o.curAnim === name) return;
    const next = o.actions[name], prev = o.actions[o.curAnim];
    next.reset().play(); if (prev) next.crossFadeFrom(prev, fade, true);
    o.curAnim = name;
  }

  async spawnCopy(name, pos) {
    const src = this.objs.find((o) => o.data.name === name);
    if (!src) return null;
    const d = clone(src.data); d.id = uid(); d.parent = null;
    if (pos) d.pos = [pos.x ?? pos[0], pos.y ?? pos[1], pos.z ?? pos[2]];
    const root = await buildEntity(d, this.lib, false);
    this.scene.add(root);
    const o = this.register(d, root);
    if (d.beh?.collect) this.totalCollect++;
    this.setupPhysics(o);
    if (isKillable(d)) { o.hp = o.hpMax = d.beh.health?.hp ?? (d.beh.ai ? 2 : 3); if (isEnemy(d)) this.totalEnemies++; if (d.beh.health?.bar !== false) this.makeBar(o); }
    if (d.type === 'audio' && d.audio?.auto !== false) this.startAudio(o);
    this.compileScript(o); this.call(o, 'start');
    return o.handle;
  }

  addScore(n = 1) { this.score += n; this.updateHud(); }

  win(text) {
    if (this.over) return; this.over = true;
    this.sound.event('win');
    const next = this.levelIdx < this.levelCount - 1;
    this.showOver(text || this.project.world.winText || 'You Win!', next);
  }
  lose(text) {
    if (this.over) return; this.over = true;
    this.sound.event('lose');
    this.showOver(text || this.project.world.loseText || 'Game Over', false, true);
  }
  nextLevel() {
    if (this.levelIdx >= this.levelCount - 1) return this.win();
    this.carry = { score: this.score, lives: this.lives, vars: this.vars };
    this.goLevel(this.levelIdx + 1);
  }
  showOver(t, next, lost) {
    const ov = this.hud.querySelector('.gs-over');
    ov.querySelector('h1').textContent = t;
    ov.querySelector('.gs-final').textContent = `Score: ${this.score}  ·  Time: ${this.time.toFixed(1)}s`;
    const nb = ov.querySelector('.gs-next'); nb.style.display = next ? '' : 'none';
    ov.querySelector('.gs-again').textContent = lost ? '↻ Try again' : '↻ Play again';
    ov.querySelector('.gs-home').style.display = this.useMenu ? '' : 'none';
    ov.style.display = 'flex';
  }

  message(t, secs = 2) {
    const m = this.hud.querySelector('.gs-msg');
    m.textContent = t; m.style.opacity = 1;
    clearTimeout(this._mt); this._mt = setTimeout(() => (m.style.opacity = 0), secs * 1000);
  }

  buildHud() {
    if (!document.getElementById('gs-hud-style')) {
      const st = document.createElement('style'); st.id = 'gs-hud-style'; st.textContent = HUD_CSS; document.head.appendChild(st);
    }
    const h = document.createElement('div');
    h.className = 'gs-hud';
    h.innerHTML = `
      <div class="gs-top">
        ${this.showExit ? '<button class="gs-btn gs-exit">■ Stop</button>' : ''}
        <span class="gs-chip gs-score">⭐ 0</span><span class="gs-chip gs-lives">❤️ 3</span><div class="gs-hp"><i></i></div>
        <span class="gs-chip gs-ammo" style="display:none"></span><span class="gs-chip gs-foes" style="display:none"></span>
        <span class="gs-chip gs-time"></span><span class="gs-sp"></span>
        <button class="gs-btn gs-restart">↻</button>
      </div>
      <div class="gs-msg"></div><div class="gs-cross"></div>
      <div class="gs-joy"><div class="gs-knob"></div></div>
      <div class="gs-acts"><button class="gs-act gs-action">B</button><button class="gs-act big gs-jump">⤒</button></div>
      <div class="gs-dlg"><b></b><div class="gs-dt"></div><div class="gs-ch"></div></div>
      <div class="gs-err"></div>
      <div class="gs-over"><h1></h1><div class="gs-chip gs-final"></div>
        <div style="display:flex;gap:12px;flex-wrap:wrap;justify-content:center"><button class="gs-btn gs-next" style="background:#22c55e">▶ Next level</button><button class="gs-btn gs-again">↻ Play again</button><button class="gs-btn gs-home" style="background:#475569">🏠 Menu</button>${this.showExit ? '<button class="gs-btn gs-exit2" style="background:#475569">✎ Back to editor</button>' : ''}</div></div>
      <div class="gs-menu"><h1></h1><p></p><button class="gs-btn gs-go">▶ Play</button><div class="gs-lv"></div></div>`;
    this.container.appendChild(h);
    this.hud = h;
    const exit = () => this.onExit && this.onExit();
    h.querySelector('.gs-exit')?.addEventListener('click', exit);
    h.querySelector('.gs-exit2')?.addEventListener('click', exit);
    h.querySelector('.gs-restart').addEventListener('click', () => this.restart());
    h.querySelector('.gs-again').addEventListener('click', () => this.restart());
    h.querySelector('.gs-next').addEventListener('click', () => this.nextLevel());
    h.querySelector('.gs-home').addEventListener('click', () => { this.menuDone = false; this.carry = null; this.goLevel(0); });
  }

  updateHud() {
    if (!this.hud) return;
    this.hud.querySelector('.gs-score').textContent = this.totalCollect ? `⭐ ${this.score}  (${this.collected || 0}/${this.totalCollect})` : `⭐ ${this.score}`;
    this.hud.querySelector('.gs-lives').textContent = `❤️ ${this.lives}`;
    this.hud.querySelector('.gs-lives').style.display = this.player ? '' : 'none';
    if (this.hpMax) this.hud.querySelector('.gs-hp i').style.width = Math.max(0, this.hp / this.hpMax * 100) + '%';
    const am = this.hud.querySelector('.gs-ammo'), cfg = this.player?.data.beh.player;
    am.style.display = cfg?.gun && cfg.ammo ? '' : 'none'; am.textContent = `🔫 ${this.ammo}`;
    const fo = this.hud.querySelector('.gs-foes');
    fo.style.display = this.totalEnemies && !this.hasGoal && !this.totalCollect ? '' : 'none'; fo.textContent = `👾 ${this.totalEnemies - this.killed}`;
    const tl = this.project.world.timeLimit;
    const te = this.hud.querySelector('.gs-time');
    te.textContent = tl ? `⏱ ${Math.max(0, tl - this.time).toFixed(0)}` : `⏱ ${this.time.toFixed(0)}`;
  }

  async restart() {
    this.dispose(true);
    await this.start();
  }

  // ----- NPC dialogue: lines, "? choice => 3 ; other => end" and "! command" -----
  openDialog(name, lines, o) {
    const steps = lines.map((l) => l.trim()).filter(Boolean);
    if (!steps.length) return;
    this.dlg = { name, steps, i: 0, o };
    this.showDialogStep();
  }
  showDialogStep() {
    const D = this.dlg, el = this.hud.querySelector('.gs-dlg');
    if (!D || D.i >= D.steps.length) return this.closeDialog();
    const line = D.steps[D.i];
    if (line.startsWith('!')) { this.dialogCmd(line.slice(1).trim()); D.i++; return this.showDialogStep(); }
    const ch = el.querySelector('.gs-ch'); ch.innerHTML = '';
    el.querySelector('b').textContent = D.name;
    const btn = (label, fn) => { const b = document.createElement('button'); b.textContent = label; b.onclick = (e) => { e.stopPropagation(); this.sound.synth('click'); fn(); }; ch.appendChild(b); };
    if (line.startsWith('?')) {
      el.querySelector('.gs-dt').textContent = '';
      for (const opt of line.slice(1).split(';')) {
        const [label, to] = opt.split('=>').map((x) => (x || '').trim());
        if (!label) continue;
        btn(label, () => { if (!to || /^end$/i.test(to)) return this.closeDialog(); const n = parseInt(to, 10); D.i = isFinite(n) ? n - 1 : D.i + 1; this.showDialogStep(); });
      }
    } else {
      el.querySelector('.gs-dt').textContent = line;
      btn(D.i < D.steps.length - 1 ? '▶ Next' : '✓ OK', () => { D.i++; this.showDialogStep(); });
    }
    el.style.display = 'block';
  }
  dialogCmd(c) {
    const [cmd, ...rest] = c.split(/\s+/), arg = rest.join(' '), n = parseFloat(arg);
    switch ((cmd || '').toLowerCase()) {
      case 'score': this.addScore(isFinite(n) ? n : 5); break;
      case 'heal': if (this.hpMax) this.hp = Math.min(this.hpMax, this.hp + (n || 30)); break;
      case 'life': this.lives += n || 1; break;
      case 'ammo': this.ammo += n || 10; break;
      case 'win': this.win(arg || undefined); break;
      case 'lose': this.lose(arg || undefined); break;
      case 'hurt': this.hurt(n || undefined); break;
      case 'next': this.nextLevel(); break;
      case 'music': this.sound.music(arg); break;
      case 'sound': this.sound.play(arg); break;
      case 'open': case 'remove': { const t = this.objs.find((o) => o.alive && o.data.name === arg); if (t) { t.alive = false; this.toRemove.add(t); this.effect('sparkle', t.root.position, { burst: 30 }); } break; }
      case 'spawn': this.spawnCopy(arg); break;
      case 'set': { const [k, v] = rest; if (k) this.vars[k] = isNaN(+v) ? v : +v; break; }
      default: break;
    }
    this.updateHud();
  }
  closeDialog() {
    const D = this.dlg; this.dlg = null;
    this.hud.querySelector('.gs-dlg').style.display = 'none';
    if (D?.o?.ai) D.o.ai.talkCool = 4;
  }

  resize() {
    const w = this.container.clientWidth, h = this.container.clientHeight;
    if (!w || !h) return;
    this.renderer.setSize(w, h, false);
    this.camera.aspect = w / h; this.camera.updateProjectionMatrix();
  }

  frame() {
    const now = performance.now();
    const dt = Math.min(0.05, (now - this.last) / 1000); this.last = now;
    this.dt = dt;
    const inp = this.input; inp.update();
    if (!this.over && !this.paused) {
      this.time += dt;
      const tl = this.project.world.timeLimit;
      if (tl && this.time >= tl) this.lose('⏱ Time up!');
      this.invuln = Math.max(0, (this.invuln || 0) - dt);
      this.behaviours(dt);
      this.aiUpdate(dt);
      if (this.car) this.controlCar(dt); else this.controlPlayer(dt);
      this.playerGun(dt);
      for (const o of this.objs) if (o.alive) this.call(o, 'update', dt);
      this.world.step(1 / 60, dt, 4);
      for (const o of this.objs) {
        if (!o.body || !o.alive || o.fixedBody) continue;
        if (o.body.type !== CANNON.Body.STATIC) {
          o.root.position.copy(o.body.position);
          if (o === this.player) {
            const yawQ = new THREE.Quaternion().setFromAxisAngle(UP, this.facing || 0);
            if (this.car && this.carNormal) o.root.quaternion.setFromUnitVectors(UP, this.carNormal).multiply(yawQ);
            else o.root.quaternion.copy(yawQ);
          } else o.root.quaternion.copy(o.body.quaternion);
        }
      }
      // fall out of the world
      const killY = this.project.world.killY ?? -30;
      if (this.player && this.player.root.position.y < killY) this.hurt();
      for (const o of this.objs) if (o.alive && o !== this.player && o.body && o.body.type === CANNON.Body.DYNAMIC && o.root.position.y < killY - 50) { o.alive = false; this.toRemove.add(o); }
      // taps
      if (inp.taps.length) {
        const ray = new THREE.Raycaster();
        for (const t of inp.taps) {
          const r = this.canvas.getBoundingClientRect();
          ray.setFromCamera(new THREE.Vector2(((t.x - r.left) / r.width) * 2 - 1, -((t.y - r.top) / r.height) * 2 + 1), this.camera);
          const hit = ray.intersectObjects(this.scene.children, true)[0];
          if (hit) {
            let n = hit.object; while (n && !n.userData.id) n = n.parent;
            const o = n && this.objs.find((x) => x.root === n);
            if (o) this.call(o, 'onTap', hit.point);
          }
        }
      }
    }
    for (const o of this.toRemove) this.removeObj(o);
    this.toRemove.clear();
    for (const o of this.objs) if (o.mixer) o.mixer.update(dt);
    this.updateEffects(dt);
    this.updateBars(dt);
    if (this.paused && this.useMenu) { this.camYaw += dt * 0.15; } // slow turn behind the start menu
    this.updateCamera(dt);
    updateWeather(this.scene, this.camera, dt);
    if (this.sound.ctx) this.updateAudio();
    if (this.dlg && this.dlg.o && this.player && this.dlg.o.root.position.distanceTo(this.player.root.position) > (this.dlg.o.data.beh.ai?.talk ?? 3) + 2.5) this.closeDialog();
    if (this.dlg && inp.actionPressed && !this.player?.data.beh.player?.gun) { const b = this.hud.querySelector('.gs-dlg .gs-ch button'); if (b && this.hud.querySelectorAll('.gs-dlg .gs-ch button').length === 1) b.click(); }
    this.updateHud();
    if (this.player) this.player.root.visible = !(this.invuln > 0 && Math.floor(this.time * 12) % 2) && this.player.data.visible !== false;
    inp.endFrame();
    this.renderer.render(this.scene, this.camera);
  }

  // ---------- game AI: wander / patrol, sight + chase, guard, shooting, NPC talk ----------
  aiUpdate(dt) {
    const P = this.player;
    for (const o of this.objs) {
      const a = o.data.beh?.ai; if (!a || !o.alive) continue;
      const st = o.ai || (o.ai = { state: 'wander', home: o.root.position.clone(), target: null, wait: Math.random(), cool: 1, avoid: 0, avoidDir: 1, yaw: o.root.rotation.y, talkCool: 0, pathT: 0 });
      const pos = o.root.position, mode = a.mode || 'enemy';
      let toP = null, dist = Infinity, sees = false;
      if (P && P.alive) {
        toP = P.root.position.clone().sub(pos); toP.y = 0; dist = toP.length();
        sees = dist < (a.sight ?? 10) && this.lineOfSight(o, P);
      }
      let dest = null, speed = 0;
      if ((mode === 'enemy' || mode === 'guard') && sees) {
        if (st.state !== 'chase') this.alertAllies(o, a); // tell nearby enemies
        st.state = 'chase'; st.lost = 3; st.lastSeen = P.root.position.clone();
      } else if (st.state === 'chase') {
        st.lost -= dt; if (st.lost <= 0) { st.state = mode === 'guard' ? 'return' : 'wander'; st.path = null; }
      }
      // NPC talk
      st.talkCool = Math.max(0, st.talkCool - dt);
      if (mode === 'npc' && P && dist < (a.talk ?? 3)) {
        if (st.state !== 'talk' && st.talkCool <= 0 && a.say) {
          const lines = String(a.say).split(/\n|\|/).map((x) => x.trim()).filter(Boolean);
          if (lines.length > 1 || lines.some((l) => /^[?!]/.test(l))) { if (!this.dlg) this.openDialog(o.data.name, lines, o); }
          else this.message(`💬 ${o.data.name}: ${lines[0]}`, 3);
        }
        st.state = 'talk';
      } else if (st.state === 'talk') { st.state = 'wander'; st.talkCool = Math.max(st.talkCool, 2); }

      if (st.state === 'chase' && toP) {
        const keep = a.shoot ? Math.min(a.keep ?? 6, (a.sight ?? 10) * 0.6) : 0.3;
        const goal = sees ? P.root.position : st.lastSeen;
        const dg = goal ? Math.hypot(goal.x - pos.x, goal.z - pos.z) : 0;
        if (mode !== 'guard' && goal && (sees ? dist > keep : dg > 0.6)) { dest = goal; speed = a.chase ?? 4; }
        if (sees) st.face = Math.atan2(toP.x, toP.z);
        if (a.shoot) {
          st.cool -= dt;
          if (st.cool <= 0 && sees) { st.cool = a.rate ?? 1.5; this.shoot(o, a); }
        }
      } else if (st.state === 'talk' && toP) {
        st.face = Math.atan2(toP.x, toP.z);
      } else if (st.state === 'return') {
        const h = st.home.clone().sub(pos); h.y = 0;
        if (h.length() < 0.5) { st.state = mode === 'guard' ? 'idle' : 'wander'; st.path = null; }
        else { dest = st.home; speed = a.speed ?? 2; }
      } else if (mode !== 'guard') { // wander around home
        if (st.wait > 0) st.wait -= dt;
        else {
          if (!st.target) {
            const r = a.radius ?? 6, ang = Math.random() * Math.PI * 2, d = Math.sqrt(Math.random()) * r;
            st.target = st.home.clone().add(new THREE.Vector3(Math.cos(ang) * d, 0, Math.sin(ang) * d));
          }
          const t = st.target.clone().sub(pos); t.y = 0;
          if (t.length() < 0.4) { st.target = null; st.wait = 0.8 + Math.random() * 1.8; }
          else { dest = st.target; speed = a.speed ?? 2; }
        }
      }
      // steering: straight line if clear, otherwise follow an A* path around walls
      let dir = null;
      if (dest) {
        const straight = new THREE.Vector3(dest.x - pos.x, 0, dest.z - pos.z);
        const clear = a.path === false || !this.wallBetween(o, dest);
        if (clear) { dir = straight.normalize(); st.path = null; }
        else {
          st.pathT -= dt;
          if (!st.path || st.pathT <= 0 || (st.pathDest && st.pathDest.distanceTo(dest) > 2)) {
            st.path = this.findPath(o, pos, dest); st.pathT = 0.7; st.pathDest = dest.clone();
            if (!st.path && st.state === 'wander') st.target = null;
          }
          if (st.path && st.path.length) {
            while (st.path.length > 1 && Math.hypot(st.path[0].x - pos.x, st.path[0].z - pos.z) < 0.6) st.path.shift();
            const wp = st.path[0]; dir = new THREE.Vector3(wp.x - pos.x, 0, wp.z - pos.z).normalize();
          } else dir = straight.normalize();
        }
      }
      // obstacle avoidance: feel ahead, steer sideways for a moment
      if (dir) {
        if (st.avoid > 0) { st.avoid -= dt; dir.applyAxisAngle(UP, st.avoidDir * Math.PI / 2); }
        else if (!st.path && this.blocked(o, dir)) {
          st.avoidDir = this.blocked(o, dir.clone().applyAxisAngle(UP, Math.PI / 2)) ? -1 : 1;
          st.avoid = 0.6; dir.applyAxisAngle(UP, st.avoidDir * Math.PI / 2);
          if (st.state === 'wander') st.target = null;
        }
        st.face = Math.atan2(dir.x, dir.z);
        // don't walk off ledges (towers, platform edges)
        if (!a.jump && this.ledge(o, dir)) { dir = null; speed = 0; if (st.state === 'wander') { st.target = null; st.wait = 0.5; } }
      }
      const vx = dir ? dir.x * speed : 0, vz = dir ? dir.z * speed : 0;
      // turn smoothly toward facing
      if (st.face != null) {
        let d = st.face - st.yaw; d = Math.atan2(Math.sin(d), Math.cos(d));
        st.yaw += d * Math.min(1, dt * 8);
      }
      const b = o.body;
      if (b && b.type === CANNON.Body.DYNAMIC) {
        b.velocity.x = vx; b.velocity.z = vz;
        if (a.jump && dir && this.blocked(o, dir) && Math.abs(b.velocity.y) < 0.1) b.velocity.y = a.jumpPower ?? 7;
        b.quaternion.setFromEuler(0, st.yaw, 0); b.angularVelocity.set(0, 0, 0); b.fixedRotation = true;
      } else if (b && b.type === CANNON.Body.KINEMATIC) {
        b.velocity.set(vx, 0, vz); b.quaternion.setFromEuler(0, st.yaw, 0);
      } else {
        pos.x += vx * dt; pos.z += vz * dt; o.root.rotation.y = st.yaw;
        if (b) { b.position.copy(pos); b.quaternion.copy(o.root.quaternion); }
      }
      // simple animation for models
      if (o.actions) {
        const clips = o.root.userData.clips;
        const run = findClip(clips, speed > 3 ? ['run', 'walk'] : ['walk', 'run']), idle = findClip(clips, ['idle']);
        if (speed > 0.1 && run) this.playAnim(o, run, 0.2); else if (idle) this.playAnim(o, idle, 0.25);
      }
    }
    this.updateBullets(dt);
  }

  alertAllies(o, a) {
    const R = a.alert ?? 12; if (!R || !this.player) return;
    for (const x of this.objs) {
      const b = x.data.beh?.ai;
      if (x === o || !x.alive || !b || (b.mode !== 'enemy' && b.mode !== 'guard' && b.mode)) continue;
      if (x.root.position.distanceTo(o.root.position) > R) continue;
      const st = x.ai; if (!st || st.state === 'chase') continue;
      st.state = 'chase'; st.lost = 4; st.lastSeen = this.player.root.position.clone();
    }
  }

  wallBetween(o, dest) {
    const p = o.root.position, y = p.y + 0.3;
    let hit = false;
    this.world.raycastAll(new CANNON.Vec3(p.x, y, p.z), new CANNON.Vec3(dest.x, y, dest.z), { collisionFilterMask: G_WORLD, skipBackfaces: true }, (r) => {
      if (r.body !== o.body && !(r.body.shapes[0] instanceof CANNON.Heightfield) && r.body.type !== CANNON.Body.DYNAMIC && r.body !== o.ai?.support) { hit = true; r.abort(); }
    });
    return hit;
  }

  // ----- navigation grid + A* (1 m cells, built per floor height on demand) -----
  navGrid(o) {
    const st = o.ai;
    if (st.floorY == null) {
      const p = o.root.position, res = new CANNON.RaycastResult();
      this.world.raycastClosest(new CANNON.Vec3(p.x, p.y + 0.2, p.z), new CANNON.Vec3(p.x, p.y - 4, p.z), { collisionFilterMask: G_WORLD, skipBackfaces: true }, res);
      st.floorY = res.hasHit ? res.hitPointWorld.y : p.y - 0.5;
    }
    const key = Math.round(st.floorY * 2) / 2;
    this.navs = this.navs || new Map();
    if (this.navs.has(key)) return this.navs.get(key);
    const fy = key, C = 1;
    let minX = Infinity, minZ = Infinity, maxX = -Infinity, maxZ = -Infinity;
    for (const b of this.world.bodies) {
      if (b.collisionFilterGroup !== G_WORLD || b.type === CANNON.Body.DYNAMIC) continue;
      b.updateAABB?.(); const A = b.aabb;
      if (A.upperBound.y < fy - 1.2 || A.lowerBound.y > fy + 2) continue;
      minX = Math.min(minX, A.lowerBound.x); minZ = Math.min(minZ, A.lowerBound.z); maxX = Math.max(maxX, A.upperBound.x); maxZ = Math.max(maxZ, A.upperBound.z);
    }
    const c = o.root.position;
    minX = Math.max(minX, c.x - 70); maxX = Math.min(maxX, c.x + 70); minZ = Math.max(minZ, c.z - 70); maxZ = Math.min(maxZ, c.z + 70);
    if (!isFinite(minX) || maxX <= minX) { this.navs.set(key, null); return null; }
    const w = Math.ceil((maxX - minX) / C), hgt = Math.ceil((maxZ - minZ) / C);
    const free = new Uint8Array(w * hgt), opt = { collisionFilterMask: G_WORLD, skipBackfaces: false };
    // moving things (AIs, platforms) are not part of the map
    const hidden = this.world.bodies.filter((b) => b.type === CANNON.Body.KINEMATIC && b.collisionFilterGroup === G_WORLD);
    hidden.forEach((b) => { b.collisionFilterGroup = 0; });
    for (let j = 0; j < hgt; j++) for (let i = 0; i < w; i++) {
      const x = minX + (i + 0.5) * C, z = minZ + (j + 0.5) * C;
      // floor under the cell?
      const down = new CANNON.RaycastResult();
      this.world.raycastClosest(new CANNON.Vec3(x, fy + 0.6, z), new CANNON.Vec3(x, fy - 1.5, z), opt, down);
      if (!down.hasHit) continue;
      if (down.hitPointWorld.y > fy + 0.45) continue; // something tall stands here
      // wall in the cell at body height?
      let wall = false;
      for (const [dx, dz] of [[-0.45, 0], [0.45, 0], [0, -0.45], [0, 0.45]]) {
        const r = new CANNON.RaycastResult();
        this.world.raycastClosest(new CANNON.Vec3(x, fy + 0.5, z), new CANNON.Vec3(x + dx, fy + 0.5, z + dz), opt, r);
        if (r.hasHit && !(r.body.shapes[0] instanceof CANNON.Heightfield) && r.body.type !== CANNON.Body.DYNAMIC) { wall = true; break; }
      }
      if (!wall) free[j * w + i] = 1;
    }
    hidden.forEach((b) => { b.collisionFilterGroup = G_WORLD; });
    const g = { minX, minZ, w, h: hgt, C, free, fy };
    this.navs.set(key, g);
    return g;
  }

  findPath(o, from, to) {
    const g = this.navGrid(o); if (!g) return null;
    const cell = (p) => [Math.floor((p.x - g.minX) / g.C), Math.floor((p.z - g.minZ) / g.C)];
    const ok = (i, j) => i >= 0 && j >= 0 && i < g.w && j < g.h && g.free[j * g.w + i];
    let [si, sj] = cell(from); const [ti, tj] = cell(to);
    if (!ok(si, sj)) { // start inside a blocked cell: use the nearest free neighbour
      let found = false;
      for (const [dx, dz] of [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1], [1, -1], [-1, 1]]) if (ok(si + dx, sj + dz)) { si += dx; sj += dz; found = true; break; }
      if (!found) return null;
    }
    const W = g.w, start = sj * W + si;
    let goal = ok(ti, tj) ? tj * W + ti : -1;
    const gs = new Float32Array(g.w * g.h).fill(Infinity), prev = new Int32Array(g.w * g.h).fill(-1), closed = new Uint8Array(g.w * g.h);
    const open = [start]; gs[start] = 0;
    const hfn = (k) => { const i = k % W, j = (k / W) | 0, dx = Math.abs(i - ti), dz = Math.abs(j - tj); return Math.max(dx, dz) + 0.414 * Math.min(dx, dz); };
    let best = start, bestH = hfn(start), it = 0;
    while (open.length && it++ < 6000) {
      let bi = 0; for (let q = 1; q < open.length; q++) if (gs[open[q]] + hfn(open[q]) < gs[open[bi]] + hfn(open[bi])) bi = q;
      const k = open[bi]; open[bi] = open[open.length - 1]; open.pop();
      if (closed[k]) continue; closed[k] = 1;
      const hk = hfn(k); if (hk < bestH) { bestH = hk; best = k; }
      if (k === goal) break;
      const i = k % W, j = (k / W) | 0;
      for (const [dx, dz] of [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1], [1, -1], [-1, 1]]) {
        const ni = i + dx, nj = j + dz; if (!ok(ni, nj)) continue;
        if (dx && dz && (!ok(i + dx, j) || !ok(i, j + dz))) continue; // no corner cutting
        const nk = nj * W + ni, cost = gs[k] + (dx && dz ? 1.414 : 1);
        if (cost < gs[nk]) { gs[nk] = cost; prev[nk] = k; open.push(nk); }
      }
    }
    if (goal < 0 || !closed[goal]) goal = best; // unreachable: go as close as possible
    const path = [];
    for (let k = goal; k !== -1 && k !== start; k = prev[k]) path.push(new THREE.Vector3(g.minX + ((k % W) + 0.5) * g.C, g.fy, g.minZ + (((k / W) | 0) + 0.5) * g.C));
    path.reverse();
    if (goal === (ok(ti, tj) ? tj * W + ti : -2)) path.push(new THREE.Vector3(to.x, g.fy, to.z));
    return path.length ? path : null;
  }

  lineOfSight(o, target) {
    const from = new CANNON.Vec3(o.root.position.x, o.root.position.y + 0.5, o.root.position.z);
    const tp = target.root.position;
    const to = new CANNON.Vec3(tp.x, tp.y + 0.5, tp.z);
    // ignore the body the AI stands on (a guard on a tower must still see the ground below)
    const st = o.ai || {};
    if (!st.supT || st.supT < this.time) {
      st.supT = this.time + 0.5;
      const down = new CANNON.RaycastResult();
      this.world.raycastClosest(from, new CANNON.Vec3(from.x, from.y - 3, from.z), { collisionFilterMask: G_WORLD, skipBackfaces: true }, down);
      st.support = down.hasHit && down.body !== o.body ? down.body : null;
    }
    let clear = true;
    this.world.raycastAll(from, to, { collisionFilterMask: G_WORLD, skipBackfaces: true }, (r) => {
      if (r.body !== o.body && r.body !== st.support && r.body !== target.body) { clear = false; r.abort(); }
    });
    return clear;
  }

  ledge(o, dir) {
    const p = o.root.position, half = (o.root.userData.size?.y || o.root.scale.y || 1) / 2;
    const opt = { collisionFilterMask: G_WORLD, skipBackfaces: true }, bottom = p.y - half - 1.2;
    const under = new CANNON.RaycastResult();
    this.world.raycastClosest(new CANNON.Vec3(p.x, p.y, p.z), new CANNON.Vec3(p.x, bottom, p.z), opt, under);
    if (!under.hasHit) return false; // flying / floating AI: no ledge rule
    const res = new CANNON.RaycastResult();
    this.world.raycastClosest(new CANNON.Vec3(p.x + dir.x * 0.7, p.y, p.z + dir.z * 0.7), new CANNON.Vec3(p.x + dir.x * 0.7, bottom, p.z + dir.z * 0.7), opt, res);
    return !res.hasHit;
  }

  blocked(o, dir) {
    const p = o.root.position;
    const from = new CANNON.Vec3(p.x, p.y + 0.4, p.z);
    const to = new CANNON.Vec3(p.x + dir.x * 1.3, p.y + 0.4, p.z + dir.z * 1.3);
    const res = new CANNON.RaycastResult();
    this.world.raycastClosest(from, to, { collisionFilterMask: G_WORLD, skipBackfaces: true }, res);
    return res.hasHit && res.body !== o.body;
  }

  shoot(o, a) {
    if (!this.player) return;
    const start = o.root.position.clone().add(new THREE.Vector3(0, 0.8, 0));
    const target = this.player.root.position.clone().add(new THREE.Vector3(0, (this.player.footY || 0) + 0.3, 0));
    const dir = target.sub(start).normalize();
    start.addScaledVector(dir, 0.6);
    this.addBullet(start, dir.multiplyScalar(a.bullet ?? 10), 'enemy', a.damage ?? (this.hpMax ? 10 : 1), a.bulletColor || '#ff3b3b', [o.body, o.ai?.support]);
    this.sound.event('enemyShoot', 0.7);
  }

  updateBullets(dt) {
    if (!this.bullets.length) return;
    const P = this.player;
    for (const b of this.bullets) {
      const from = b.m.position.clone();
      b.m.position.addScaledVector(b.v, dt); b.life -= dt;
      if (b.from === 'enemy') {
        if (P && P.alive && b.m.position.distanceTo(P.root.position.clone().add(new THREE.Vector3(0, (P.footY || 0) + 0.3, 0))) < (P.radius || 0.4) + 0.35) {
          b.life = 0; this.hurt(b.dmg); continue;
        }
      } else {
        let hit = null;
        for (const o of this.objs) {
          if (!o.alive || !o.hpMax) continue;
          const c = o.root.position.clone().add(o.hitC || new THREE.Vector3(0, 0.5, 0));
          const r = o.hitR || (o.hitR = Math.max(0.45, localBounds(o.root).getSize(new THREE.Vector3()).multiply(o.root.getWorldScale(new THREE.Vector3())).length() * 0.38));
          if (distToSegment(c, from, b.m.position) < r) { hit = o; break; }
        }
        if (hit) { b.life = 0; this.effect('sparkle', b.m.position.clone(), { burst: 10, color: '#fde047' }); this.damage(hit, b.dmg); continue; }
      }
      this.world.raycastAll(new CANNON.Vec3(from.x, from.y, from.z), new CANNON.Vec3(b.m.position.x, b.m.position.y, b.m.position.z), { collisionFilterMask: G_WORLD, skipBackfaces: true }, (r) => {
        if (!b.ignore.includes(r.body) && r.body !== P?.body && !this.byBody.get(r.body)?.hpMax) { b.life = 0; r.abort(); }
      });
    }
    this.bullets = this.bullets.filter((b) => { if (b.life > 0) return true; b.m.removeFromParent(); b.m.material.dispose(); return false; });
  }

  removeObj(o) {
    o.alive = false;
    if (o.body) { this.world.removeBody(o.body); this.byBody.delete(o.body); o.body = null; }
    o.root.removeFromParent();
    const i = this.objs.indexOf(o); if (i >= 0) this.objs.splice(i, 1);
  }

  behaviours(dt) {
    const t = this.time;
    for (const o of this.objs) {
      const b = o.data.beh; if (!b || !o.alive || o === this.player || b.ai || o.fixedBody) continue;
      const kin = o.body && o.body.type === CANNON.Body.KINEMATIC;
      const dyn = o.body && o.body.type === CANNON.Body.DYNAMIC;
      const vel = new THREE.Vector3(), ang = new THREE.Vector3();
      if (b.move) {
        const ax = AXES[b.move.axis || 'x'], dist = b.move.dist ?? 3, sp = b.move.speed ?? 1;
        const w = sp * Math.PI * 2 / Math.max(dist * 2, 0.1) * 1.0;
        if (kin) vel.addScaledVector(ax, dist * w * Math.cos(t * w));
        else if (!dyn) o.root.position.copy(o.base).addScaledVector(ax, dist * Math.sin(t * w));
      }
      if (b.rotate) {
        ang.set((b.rotate.x || 0) * DEG, (b.rotate.y || 0) * DEG, (b.rotate.z || 0) * DEG);
        if (!kin && !dyn) { o.root.rotation.x += ang.x * dt; o.root.rotation.y += ang.y * dt; o.root.rotation.z += ang.z * dt; }
      }
      if (b.follow && this.player) {
        const to = this.player.root.position.clone().sub(o.root.position); to.y = 0;
        const d = to.length();
        if (d < (b.follow.range ?? 10) && d > 0.3) {
          to.normalize().multiplyScalar(b.follow.speed ?? 2.5);
          if (kin) vel.add(to);
          else if (dyn) { o.body.velocity.x = to.x; o.body.velocity.z = to.z; }
          else o.root.position.addScaledVector(to, dt);
          if (!dyn) { const yaw = Math.atan2(to.x, to.z); if (kin) o.body.quaternion.setFromEuler(0, yaw, 0); else o.root.rotation.y = yaw; }
        } else if (kin) { /* idle */ }
      }
      if (kin) {
        o.body.velocity.set(vel.x, vel.y, vel.z);
        if (b.rotate) o.body.angularVelocity.set(ang.x, ang.y, ang.z);
      } else if (o.body && o.body.type === CANNON.Body.STATIC) {
        o.body.position.copy(o.root.position); o.body.quaternion.copy(o.root.quaternion);
      }
      if (o.body && o.body.isTrigger) { o.body.position.copy(o.root.position); o.body.quaternion.copy(o.root.quaternion); }
    }
  }

  grounded(p) {
    const body = p.body;
    const from = new CANNON.Vec3(body.position.x, body.position.y + p.footY, body.position.z);
    const to = new CANNON.Vec3(from.x, from.y - p.radius - 0.25, from.z);
    const res = new CANNON.RaycastResult();
    this.world.raycastClosest(from, to, { collisionFilterMask: G_WORLD, skipBackfaces: true }, res);
    return res.hasHit ? res : null;
  }

  controlPlayer(dt) {
    const p = this.player; if (!p || !p.body) return;
    const cfg = p.data.beh.player, inp = this.input, body = p.body;
    const speed = (cfg.speed ?? 6) * (this.boost.speed > this.time ? 1.6 : 1);
    const jump = (cfg.jump ?? 8) * (this.boost.jump > this.time ? 1.45 : 1);
    let dir, mag;
    if (cfg.runner) {
      // endless runner: always forward, joystick steers sideways
      const f = new THREE.Vector3(-Math.sin(this.runYaw), 0, -Math.cos(this.runYaw)), r = new THREE.Vector3(-f.z, 0, f.x);
      this.runSpeed = Math.min((cfg.runSpeed ?? 9) * 2, (this.runSpeed || cfg.runSpeed || 9) + (cfg.speedUp ?? 0.15) * dt);
      dir = f.clone().multiplyScalar(this.runSpeed / speed).addScaledVector(r, inp.axis.x);
      mag = 1; this.facing = Math.atan2(f.x, f.z) + inp.axis.x * -0.35;
    } else {
      const f = new THREE.Vector3(-Math.sin(this.camYaw), 0, -Math.cos(this.camYaw));
      const r = new THREE.Vector3(-f.z, 0, f.x);
      dir = new THREE.Vector3().addScaledVector(r, inp.axis.x).addScaledVector(f, -inp.axis.y);
      mag = Math.min(1, dir.length());
      if (mag > 0.05) { dir.normalize(); this.facing = Math.atan2(dir.x, dir.z); }
    }
    const res = this.grounded(p), grounded = !!res;
    if (grounded) this.jumps = 0;
    let gv = new CANNON.Vec3();
    if (grounded && res.body && res.body.type === CANNON.Body.KINEMATIC) gv = res.body.velocity; // ride platforms
    const accel = grounded ? 14 : 5;
    const tx = dir.x * speed * mag + gv.x, tz = dir.z * speed * mag + gv.z;
    body.velocity.x += (tx - body.velocity.x) * Math.min(1, accel * dt);
    body.velocity.z += (tz - body.velocity.z) * Math.min(1, accel * dt);
    if (inp.jumpPressed && (grounded || (cfg.doubleJump && (this.jumps || 0) < 1))) {
      if (!grounded) this.jumps = (this.jumps || 0) + 1;
      body.velocity.y = jump; this.sound.event('jump');
    }
    if (p.actions) {
      const run = findClip(p.root.userData.clips, ['run', 'walk']);
      const idle = findClip(p.root.userData.clips, ['idle']);
      const jumpA = findClip(p.root.userData.clips, ['jump']);
      if (!grounded && jumpA) this.playAnim(p, jumpA, 0.15);
      else if (mag > 0.1 && run) this.playAnim(p, run, 0.2);
      else if (idle) this.playAnim(p, idle, 0.25);
    }
  }

  // arcade car: throttle / brake on the joystick, steer left-right, ⛔ = handbrake drift, 🔥 = boost
  controlCar(dt) {
    const p = this.player; if (!p || !p.body) return;
    const c = p.data.beh.vehicle, inp = this.input, body = p.body;
    const thr = -inp.axis.y, steer = inp.axis.x, hand = inp.jump, boost = inp.action || this.boost.speed > this.time;
    const max = (c.speed ?? 18) * (boost ? 1.45 : 1), acc = (c.accel ?? 10) * (boost ? 1.6 : 1);
    let h = this.heading || 0;
    const fwd = new THREE.Vector3(Math.sin(h), 0, Math.cos(h));
    const v = new THREE.Vector3(body.velocity.x, 0, body.velocity.z);
    let fs = v.dot(fwd);
    const res = this.grounded(p);
    if (res) {
      if (thr > 0.05) fs += acc * thr * dt;
      else if (thr < -0.05) fs += (fs > 0.5 ? -acc * 2.2 : -acc * 0.7) * -thr * dt;
      else fs *= Math.exp(-0.7 * dt);
      fs = THREE.MathUtils.clamp(fs, -max * 0.4, max);
      h -= steer * (c.turn ?? 2.2) * dt * THREE.MathUtils.clamp(fs / 6, -1, 1);
      const nf = new THREE.Vector3(Math.sin(h), 0, Math.cos(h));
      const lat = v.clone().addScaledVector(fwd, -v.dot(fwd));
      const grip = hand ? 0.12 : (c.grip ?? 0.85);
      lat.multiplyScalar(Math.exp(-grip * 10 * dt));
      const nv = nf.multiplyScalar(fs).add(lat);
      body.velocity.x = nv.x; body.velocity.z = nv.z;
      const n = res.hitNormalWorld; this.carNormal = (this.carNormal || UP.clone()).lerp(new THREE.Vector3(n.x, n.y, n.z), Math.min(1, dt * 8)).normalize();
      if (hand && Math.abs(fs) > 6 && Math.abs(steer) > 0.3 && Math.random() < 0.4) this.effect('dust', p.root.position.clone().addScaledVector(fwd, -1.5), { burst: 4 });
    } else {
      h -= steer * (c.turn ?? 2.2) * dt * 0.3;
      this.carNormal = (this.carNormal || UP.clone()).lerp(UP, Math.min(1, dt * 2)).normalize();
    }
    if (boost && Math.random() < 0.5) this.effect('fire', p.root.position.clone().addScaledVector(fwd, -2).add(new THREE.Vector3(0, 0.5, 0)), { burst: 3 });
    this.heading = h; this.facing = h; this.carSpeed = fs;
    // turn the collision spheres with the car
    const q = new CANNON.Quaternion().setFromEuler(0, h, 0);
    p.carOffsets.forEach((off, i) => { q.vmult(off, body.shapeOffsets[i]); });
    body.updateBoundingRadius(); body.aabbNeedsUpdate = true;
  }

  // player shooting (B button when the Player behaviour has "gun")
  playerGun(dt) {
    const p = this.player; if (!p || !p.alive) return;
    const cfg = p.data.beh.player; this.gunCool = (this.gunCool || 0) - dt;
    if (!cfg?.gun || !this.input.action || this.gunCool > 0 || this.dlg) return;
    if (cfg.ammo && this.ammo <= 0) { if (this.input.actionPressed) this.message('🔫 Ammo khatam!', 0.8); return; }
    this.gunCool = cfg.fireRate ?? 0.25;
    if (cfg.ammo) this.ammo--;
    const start = p.root.position.clone().add(new THREE.Vector3(0, (p.footY || 0) + 0.6, 0));
    let dir;
    if (cfg.cam === 'first') { dir = new THREE.Vector3(); this.camera.getWorldDirection(dir); start.copy(this.camera.position); }
    else {
      dir = new THREE.Vector3(Math.sin(this.facing || 0), 0, Math.cos(this.facing || 0));
      // light auto-aim: nearest enemy inside a 30° cone
      let best = null, bd = 28;
      for (const o of this.objs) {
        if (!o.alive || !o.hpMax) continue;
        const c = o.root.position.clone().add(o.hitC || new THREE.Vector3()), to = c.clone().sub(start), d = to.length();
        if (d < bd && to.clone().setY(0).normalize().dot(dir) > 0.86) { best = c; bd = d; }
      }
      if (best) dir = best.sub(start).normalize();
    }
    start.addScaledVector(dir, 0.6);
    this.addBullet(start, dir.multiplyScalar(cfg.bulletSpeed ?? 26), 'player', cfg.damage ?? 1, '#fde047', [p.body]);
    this.sound.event('shoot');
  }

  addBullet(pos, vel, from, dmg, color, ignore = []) {
    const m = new THREE.Mesh(BULLET_GEO, new THREE.MeshBasicMaterial({ color }));
    m.position.copy(pos); if (from === 'player') m.scale.setScalar(0.8);
    this.scene.add(m);
    this.bullets.push({ m, v: vel, life: 2.5, from, dmg, ignore: ignore.filter(Boolean) });
  }

  updateCamera(dt) {
    const inp = this.input, cam = this.camera;
    if (this.player) {
      const cfg = this.player.data.beh.player || this.player.data.beh.vehicle;
      const looking = inp.look.dx || inp.look.dy;
      if (looking) this.lookT = this.time;
      this.camYaw -= inp.look.dx * 0.006;
      this.camPitch = THREE.MathUtils.clamp(this.camPitch + inp.look.dy * 0.004, -0.6, 1.3);
      this.camDist = THREE.MathUtils.clamp(this.camDist + inp.zoom, 2, 30);
      if ((this.car || cfg.runner) && !this.paused && this.time - (this.lookT ?? -9) > 1.2) {
        // chase camera: swing back behind the car / runner
        const want = this.car ? this.heading + Math.PI : this.runYaw;
        let d = want - this.camYaw; d = Math.atan2(Math.sin(d), Math.cos(d));
        this.camYaw += d * Math.min(1, dt * (this.car ? 3 : 5));
      }
      const p = this.player.root.position;
      if (cfg.cam === 'first' && !this.car) {
        const eye = new THREE.Vector3(p.x, p.y + (this.player.footY || 0) + 1.2, p.z);
        cam.position.copy(eye);
        cam.rotation.set(-this.camPitch + 0.35, this.camYaw, 0, 'YXZ');
        this.player.root.visible = false;
        this.facing = this.camYaw + Math.PI;
      } else {
        const target = new THREE.Vector3(p.x, p.y + 1, p.z);
        const off = new THREE.Vector3(Math.sin(this.camYaw) * Math.cos(this.camPitch), Math.sin(this.camPitch), Math.cos(this.camYaw) * Math.cos(this.camPitch)).multiplyScalar(this.camDist);
        const want = target.clone().add(off);
        cam.position.lerp(want, 1 - Math.exp(-dt * 10));
        cam.lookAt(target);
      }
    } else if (this.camEntity && this.camEntity.alive) {
      this.camEntity.root.updateMatrixWorld();
      this.camEntity.root.matrixWorld.decompose(cam.position, cam.quaternion, new THREE.Vector3());
    } else if (this.orbit) {
      this.orbit.update();
    }
  }

  dispose(keepRenderer) {
    this.running = false;
    for (const b of this.bullets || []) b.m.removeFromParent();
    this.bullets = []; this.effects = []; this.navs = null; this.dlg = null;
    if (this.sound) { this.sound.loops.forEach((l) => l.stop()); this.sound.loops.clear(); this.engine = null; }
    cancelAnimationFrame(this.raf);
    this.ro && this.ro.disconnect();
    this.input && this.input.dispose();
    this.orbit && this.orbit.dispose(); this.orbit = null;
    this.hud && this.hud.remove(); this.hud = null;
    this._api = null;
    if (this.scene) this.scene.traverse((o) => { if (o.isMesh && o.material && o.material.map && o.material.map.isCanvasTexture) o.material.map.dispose(); });
    if (!keepRenderer) {
      this.sound.close();
      if (this.ownRenderer) this.renderer.dispose();
    }
  }
}

const UP = new THREE.Vector3(0, 1, 0);
const BULLET_GEO = new THREE.SphereGeometry(0.15, 10, 8);
const isEnemy = (d) => { const b = d.beh || {}; return !!(b.health || (b.ai && (b.ai.mode === 'enemy' || b.ai.mode === 'guard' || !b.ai.mode))) && !b.player && !b.vehicle && b.health?.enemy !== false && !(b.ai?.mode === 'npc'); };
const isKillable = (d) => { const b = d.beh || {}; return !!(b.health || (b.ai && b.ai.mode !== 'npc' && b.ai.mode !== 'wander')) && !b.player && !b.vehicle; };
function distToSegment(p, a, b) {
  const ab = b.clone().sub(a), t = THREE.MathUtils.clamp(p.clone().sub(a).dot(ab) / Math.max(1e-9, ab.lengthSq()), 0, 1);
  return a.clone().addScaledVector(ab, t).distanceTo(p);
}
const AXES = { x: new THREE.Vector3(1, 0, 0), y: new THREE.Vector3(0, 1, 0), z: new THREE.Vector3(0, 0, 1) };
function findClip(clips, words) {
  if (!clips) return null;
  for (const w of words) { const c = clips.find((c) => c.name.toLowerCase().includes(w)); if (c) return c.name; }
  return null;
}
