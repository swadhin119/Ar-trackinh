// Game runtime: plays a project with physics (cannon-es), behaviours, user scripts,
// touch controls (joystick + buttons) and a HUD. Used by the editor's Play mode and by
// exported stand-alone games.
import * as THREE from 'engine';
import { CANNON, OrbitControls } from 'engine';
import { AssetLib, buildAll, buildEntity, applyWorld, makeEnvMap, makeRenderer, clone, uid, DEG } from 'core';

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
.gs-msg{position:absolute;left:50%;top:22%;transform:translateX(-50%);font-size:clamp(20px,5vw,34px);font-weight:800;text-shadow:0 3px 12px rgba(0,0,0,.6);text-align:center;transition:opacity .3s;opacity:0}
.gs-over{position:absolute;inset:0;display:none;align-items:center;justify-content:center;flex-direction:column;gap:18px;background:rgba(5,8,16,.6);pointer-events:auto}
.gs-over h1{margin:0;font-size:clamp(30px,8vw,56px);text-shadow:0 4px 20px rgba(0,0,0,.6);text-align:center}
.gs-over .gs-btn{font-size:18px;padding:12px 22px;background:#3b82f6}
.gs-err{position:absolute;left:12px;right:12px;bottom:130px;background:rgba(160,20,40,.85);border-radius:10px;padding:8px 10px;font:12px monospace;white-space:pre-wrap;display:none;pointer-events:auto;max-height:30%;overflow:auto}
`;

class Sound {
  constructor() { this.ctx = null; }
  beep(freq = 660, dur = 0.12, type = 'sine', vol = 0.15) {
    try {
      this.ctx = this.ctx || new (window.AudioContext || window.webkitAudioContext)();
      const t = this.ctx.currentTime, o = this.ctx.createOscillator(), g = this.ctx.createGain();
      o.type = type; o.frequency.setValueAtTime(freq, t);
      o.frequency.exponentialRampToValueAtTime(Math.max(40, freq * 1.5), t + dur);
      g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
      o.connect(g).connect(this.ctx.destination); o.start(t); o.stop(t + dur + 0.02);
    } catch (e) { /* audio not available */ }
  }
  close() { try { this.ctx && this.ctx.close(); } catch (e) { } }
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
  constructor({ container, canvas, renderer, project, onExit, showExit = true }) {
    this.container = container; this.canvas = canvas;
    this.ownRenderer = !renderer;
    this.renderer = renderer || makeRenderer(canvas);
    const { assets, ...rest } = project;
    this.project = clone(rest);
    this.assets = assets || {}; // shared, read-only
    this.onExit = onExit; this.showExit = showExit;
    this.sound = new Sound();
  }

  async start() {
    const P = this.project, W = P.world;
    this.vars = {}; this.score = 0; this.time = 0; this.over = false; this.lives = W.lives || 3;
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
    for (const o of this.objs) this.setupPhysics(o);

    this.player = this.objs.find((o) => o.data.beh?.player);
    this.camEntity = this.objs.find((o) => o.data.type === 'camera');
    this.totalCollect = this.objs.filter((o) => o.data.beh?.collect).length;
    this.hasGoal = this.objs.some((o) => o.data.beh?.goal);
    this.camYaw = 0; this.camPitch = 0.35; this.camDist = this.player?.data.beh.player.camDist || 7;
    if (this.player) {
      const e = new THREE.Euler().setFromQuaternion(this.player.root.quaternion, 'YXZ');
      this.camYaw = e.y; this.facing = e.y;
      this.spawn = this.player.root.position.clone();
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
    if (W.startText) this.message(W.startText, 2.5);
    const loop = () => { if (!this.running) return; this.raf = requestAnimationFrame(loop); this.frame(); };
    loop();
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
    if (beh.player) kind = 'dynamic';
    const isTrig = !!(beh.collect || beh.goal || (beh.hazard && kind === 'none') || (beh.bounce && kind === 'none') || (beh.trigger));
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
    if (beh.player) {
      const b = localBounds(o.root); const size = b.getSize(new THREE.Vector3()).multiply(ws);
      const ctr = b.getCenter(new THREE.Vector3()).multiply(ws);
      const r = Math.max(0.15, Math.min(size.x, size.z) / 2);
      const bottom = ctr.y - size.y / 2 + r, top = Math.max(bottom, ctr.y + size.y / 2 - r);
      const n = Math.max(1, Math.ceil((top - bottom) / r));
      for (let i = 0; i <= n; i++) body.addShape(new CANNON.Sphere(r), new CANNON.Vec3(ctr.x, bottom + (top - bottom) * (i / n), ctr.z));
      body.fixedRotation = true; body.linearDamping = 0.05;
      body.material = new CANNON.Material({ friction: 0, restitution: 0 });
      body.collisionFilterGroup = G_PLAYER;
      o.footY = bottom; o.radius = r;
      body.mass = Math.max(ph.mass || 1, 0.01);
      body.allowSleep = false;
    } else {
      addShapes(body, d, o.root, ws);
      body.collisionFilterGroup = body.isTrigger ? G_TRIGGER : G_WORLD;
    }
    body.position.copy(o.root.position);
    body.quaternion.copy(o.root.quaternion);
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
    if (bh.collect) {
      this.toRemove.add(b); b.alive = false;
      this.addScore(bh.collect.points ?? 1); this.sound.beep(880, 0.15, 'triangle');
      this.collected = (this.collected || 0) + 1;
      if (!this.hasGoal && this.collected >= this.totalCollect) this.win();
    }
    if (bh.hazard) this.hurt();
    if (bh.goal) this.win(bh.goal.text);
    if (bh.bounce) { a.body.velocity.y = bh.bounce.power ?? 14; this.sound.beep(300, 0.2, 'sine'); }
  }

  hurt() {
    if (this.over || this.invuln > 0) return;
    this.lives--; this.invuln = 1;
    this.sound.beep(160, 0.35, 'sawtooth');
    if (this.lives <= 0) return this.lose();
    this.message(`💔 Lives: ${this.lives}`, 1.2);
    this.respawn();
  }

  respawn() {
    const p = this.player; if (!p) return;
    p.body.position.copy(this.spawn); p.body.velocity.set(0, 0, 0);
  }

  compileScript(o) {
    const code = (o.data.script || '').trim();
    if (!code) return;
    try {
      const f = new Function('THREE', 'game', 'obj', `"use strict";\n${code}\n;return {start: typeof start==='function'?start:null, update: typeof update==='function'?update:null, onCollide: typeof onCollide==='function'?onCollide:null, onTap: typeof onTap==='function'?onTap:null};`);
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
      hurt: () => g.hurt(), respawn: () => g.respawn(),
      sound: (f, d, type) => g.sound.beep(f, d, type),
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
    this.setupPhysics(o); this.compileScript(o); this.call(o, 'start');
    return o.handle;
  }

  addScore(n = 1) { this.score += n; this.updateHud(); }

  win(text) {
    if (this.over) return; this.over = true;
    this.sound.beep(523, 0.15, 'triangle'); setTimeout(() => this.sound.beep(784, 0.3, 'triangle'), 150);
    this.showOver(text || this.project.world.winText || 'You Win!');
  }
  lose(text) {
    if (this.over) return; this.over = true;
    this.showOver(text || this.project.world.loseText || 'Game Over');
  }
  showOver(t) {
    const ov = this.hud.querySelector('.gs-over');
    ov.querySelector('h1').textContent = t;
    ov.querySelector('.gs-final').textContent = `Score: ${this.score}  ·  Time: ${this.time.toFixed(1)}s`;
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
        <span class="gs-chip gs-score">⭐ 0</span><span class="gs-chip gs-lives">❤️ 3</span>
        <span class="gs-chip gs-time"></span><span class="gs-sp"></span>
        <button class="gs-btn gs-restart">↻</button>
      </div>
      <div class="gs-msg"></div>
      <div class="gs-joy"><div class="gs-knob"></div></div>
      <div class="gs-acts"><button class="gs-act gs-action">B</button><button class="gs-act big gs-jump">⤒</button></div>
      <div class="gs-err"></div>
      <div class="gs-over"><h1></h1><div class="gs-chip gs-final"></div>
        <div style="display:flex;gap:12px"><button class="gs-btn gs-again">↻ Play again</button>${this.showExit ? '<button class="gs-btn gs-exit2" style="background:#475569">✎ Back to editor</button>' : ''}</div></div>`;
    this.container.appendChild(h);
    this.hud = h;
    const exit = () => this.onExit && this.onExit();
    h.querySelector('.gs-exit')?.addEventListener('click', exit);
    h.querySelector('.gs-exit2')?.addEventListener('click', exit);
    h.querySelector('.gs-restart').addEventListener('click', () => this.restart());
    h.querySelector('.gs-again').addEventListener('click', () => this.restart());
  }

  updateHud() {
    if (!this.hud) return;
    this.hud.querySelector('.gs-score').textContent = this.totalCollect ? `⭐ ${this.score}  (${this.collected || 0}/${this.totalCollect})` : `⭐ ${this.score}`;
    this.hud.querySelector('.gs-lives').textContent = `❤️ ${this.lives}`;
    this.hud.querySelector('.gs-lives').style.display = this.player ? '' : 'none';
    const tl = this.project.world.timeLimit;
    const te = this.hud.querySelector('.gs-time');
    te.textContent = tl ? `⏱ ${Math.max(0, tl - this.time).toFixed(0)}` : `⏱ ${this.time.toFixed(0)}`;
  }

  async restart() {
    this.dispose(true);
    await this.start();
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
    if (!this.over) {
      this.time += dt;
      const tl = this.project.world.timeLimit;
      if (tl && this.time >= tl) this.lose('⏱ Time up!');
      this.invuln = Math.max(0, (this.invuln || 0) - dt);
      this.behaviours(dt);
      this.aiUpdate(dt);
      this.controlPlayer(dt);
      for (const o of this.objs) if (o.alive) this.call(o, 'update', dt);
      this.world.step(1 / 60, dt, 4);
      for (const o of this.objs) {
        if (!o.body || !o.alive) continue;
        if (o.body.type !== CANNON.Body.STATIC) {
          o.root.position.copy(o.body.position);
          if (o === this.player) o.root.quaternion.setFromAxisAngle(UP, this.facing || 0);
          else o.root.quaternion.copy(o.body.quaternion);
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
    this.updateCamera(dt);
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
      const st = o.ai || (o.ai = { state: 'wander', home: o.root.position.clone(), target: null, wait: Math.random(), cool: 1, avoid: 0, avoidDir: 1, said: false, yaw: o.root.rotation.y });
      const pos = o.root.position, mode = a.mode || 'enemy';
      let toP = null, dist = Infinity, sees = false;
      if (P && P.alive) {
        toP = P.root.position.clone().sub(pos); toP.y = 0; dist = toP.length();
        sees = dist < (a.sight ?? 10) && this.lineOfSight(o, P);
      }
      let dir = null, speed = 0;
      if ((mode === 'enemy' || mode === 'guard') && sees) {
        st.state = 'chase'; st.lost = 2;
      } else if (st.state === 'chase') {
        st.lost -= dt; if (st.lost <= 0) st.state = mode === 'guard' ? 'return' : 'wander';
      }
      if (mode === 'npc' && P && dist < (a.talk ?? 3)) {
        st.state = 'talk';
        if (!st.said && a.say) { this.message(`💬 ${o.data.name}: ${a.say}`, 3); st.said = true; }
      } else if (st.state === 'talk') { st.state = 'wander'; st.said = false; }

      if (st.state === 'chase' && toP) {
        const keep = a.shoot ? Math.min(a.keep ?? 6, (a.sight ?? 10) * 0.6) : 0.3;
        if (dist > keep && mode !== 'guard') { dir = toP.clone().normalize(); speed = a.chase ?? 4; }
        st.face = Math.atan2(toP.x, toP.z);
        if (a.shoot) {
          st.cool -= dt;
          if (st.cool <= 0 && sees) { st.cool = a.rate ?? 1.5; this.shoot(o, a); }
        }
      } else if (st.state === 'talk' && toP) {
        st.face = Math.atan2(toP.x, toP.z);
      } else if (st.state === 'return') {
        const h = st.home.clone().sub(pos); h.y = 0;
        if (h.length() < 0.4) { st.state = mode === 'guard' ? 'idle' : 'wander'; }
        else { dir = h.normalize(); speed = a.speed ?? 2; }
      } else if (mode !== 'guard') { // wander around home
        if (st.wait > 0) st.wait -= dt;
        else {
          if (!st.target) {
            const r = a.radius ?? 6, ang = Math.random() * Math.PI * 2, d = Math.sqrt(Math.random()) * r;
            st.target = st.home.clone().add(new THREE.Vector3(Math.cos(ang) * d, 0, Math.sin(ang) * d));
          }
          const t = st.target.clone().sub(pos); t.y = 0;
          if (t.length() < 0.4) { st.target = null; st.wait = 0.8 + Math.random() * 1.8; }
          else { dir = t.normalize(); speed = a.speed ?? 2; }
        }
      }
      // obstacle avoidance: feel ahead, steer sideways for a moment
      if (dir) {
        if (st.avoid > 0) { st.avoid -= dt; dir.applyAxisAngle(UP, st.avoidDir * Math.PI / 2); }
        else if (this.blocked(o, dir)) {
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
      if (r.body !== o.body && r.body !== st.support && r.body !== target.body) { clear = false; r.abortOnHit(); }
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
    this.bullets = this.bullets || [];
    const m = new THREE.Mesh(new THREE.SphereGeometry(0.15, 10, 8), new THREE.MeshBasicMaterial({ color: a.bulletColor || '#ff3b3b' }));
    const start = o.root.position.clone().add(new THREE.Vector3(0, 0.8, 0));
    const target = this.player.root.position.clone().add(new THREE.Vector3(0, 0.5, 0));
    const v = target.sub(start).normalize().multiplyScalar(a.bullet ?? 10);
    start.addScaledVector(v.clone().normalize(), 0.6);
    m.position.copy(start);
    this.scene.add(m);
    this.bullets.push({ m, v, life: 3, ignore: [o.body, o.ai?.support].filter(Boolean) });
    this.sound.beep(700, 0.06, 'square', 0.04);
  }

  updateBullets(dt) {
    if (!this.bullets || !this.bullets.length) return;
    const P = this.player;
    for (const b of this.bullets) {
      const from = b.m.position.clone();
      b.m.position.addScaledVector(b.v, dt); b.life -= dt;
      if (P && P.alive && b.m.position.distanceTo(P.root.position.clone().add(new THREE.Vector3(0, (P.footY || 0) + 0.3, 0))) < (P.radius || 0.4) + 0.35) {
        b.life = 0; this.hurt();
        continue;
      }
      this.world.raycastAll(new CANNON.Vec3(from.x, from.y, from.z), new CANNON.Vec3(b.m.position.x, b.m.position.y, b.m.position.z), { collisionFilterMask: G_WORLD, skipBackfaces: true }, (r) => {
        if (!b.ignore.includes(r.body) && r.body !== P?.body) { b.life = 0; r.abortOnHit(); }
      });
    }
    this.bullets = this.bullets.filter((b) => { if (b.life > 0) return true; b.m.removeFromParent(); b.m.geometry.dispose(); return false; });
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
      const b = o.data.beh; if (!b || !o.alive || o === this.player || b.ai) continue;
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

  controlPlayer(dt) {
    const p = this.player; if (!p || !p.body) return;
    const cfg = p.data.beh.player, inp = this.input, body = p.body;
    const speed = cfg.speed ?? 6, jump = cfg.jump ?? 8;
    // camera-relative movement
    const f = new THREE.Vector3(-Math.sin(this.camYaw), 0, -Math.cos(this.camYaw));
    const r = new THREE.Vector3(-f.z, 0, f.x);
    const dir = new THREE.Vector3().addScaledVector(r, inp.axis.x).addScaledVector(f, -inp.axis.y);
    const mag = Math.min(1, dir.length());
    if (mag > 0.05) { dir.normalize(); this.facing = Math.atan2(dir.x, dir.z); }
    // grounded check
    const from = new CANNON.Vec3(body.position.x, body.position.y + p.footY, body.position.z);
    const to = new CANNON.Vec3(from.x, from.y - p.radius - 0.2, from.z);
    const res = new CANNON.RaycastResult();
    this.world.raycastClosest(from, to, { collisionFilterMask: G_WORLD, skipBackfaces: true }, res);
    const grounded = res.hasHit;
    let gv = new CANNON.Vec3();
    if (grounded && res.body && res.body.type === CANNON.Body.KINEMATIC) gv = res.body.velocity; // ride platforms
    const accel = grounded ? 14 : 5;
    const tx = dir.x * speed * mag + gv.x, tz = dir.z * speed * mag + gv.z;
    body.velocity.x += (tx - body.velocity.x) * Math.min(1, accel * dt);
    body.velocity.z += (tz - body.velocity.z) * Math.min(1, accel * dt);
    if (grounded && inp.jumpPressed) { body.velocity.y = jump; this.sound.beep(420, 0.12, 'square', 0.06); }
    if (p.actions) {
      const run = findClip(p.root.userData.clips, ['run', 'walk']);
      const idle = findClip(p.root.userData.clips, ['idle']);
      const jumpA = findClip(p.root.userData.clips, ['jump']);
      if (!grounded && jumpA) this.playAnim(p, jumpA, 0.15);
      else if (mag > 0.1 && run) this.playAnim(p, run, 0.2);
      else if (idle) this.playAnim(p, idle, 0.25);
    }
  }

  updateCamera(dt) {
    const inp = this.input, cam = this.camera;
    if (this.player) {
      const cfg = this.player.data.beh.player;
      this.camYaw -= inp.look.dx * 0.006;
      this.camPitch = THREE.MathUtils.clamp(this.camPitch + inp.look.dy * 0.004, -0.6, 1.3);
      this.camDist = THREE.MathUtils.clamp(this.camDist + inp.zoom, 2, 25);
      const p = this.player.root.position;
      if (cfg.cam === 'first') {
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
    this.bullets = [];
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
const AXES = { x: new THREE.Vector3(1, 0, 0), y: new THREE.Vector3(0, 1, 0), z: new THREE.Vector3(0, 0, 1) };
function findClip(clips, words) {
  if (!clips) return null;
  for (const w of words) { const c = clips.find((c) => c.name.toLowerCase().includes(w)); if (c) return c.name; }
  return null;
}
