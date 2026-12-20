// Shared scene model for the editor and the game runtime.
// An entity is a plain JSON object; buildEntity() turns it into a THREE.Group "root"
// whose children hold the visible mesh / light. Editor and runtime both use this file.
import * as THREE from 'engine';
import { GLTFLoader, OBJLoader, STLLoader, FBXLoader, SkeletonUtils, RoomEnvironment } from 'engine';

export const DEG = Math.PI / 180;
export const uid = () => Math.random().toString(36).slice(2, 10);

export const SHAPES = ['box', 'sphere', 'cylinder', 'cone', 'capsule', 'torus', 'plane', 'pyramid', 'ramp', 'icosa'];
export const LIGHTS = ['sun', 'point', 'spot', 'hemi'];

export const TYPE_INFO = {
  box: { icon: '⬛', label: 'Cube' }, sphere: { icon: '⚪', label: 'Sphere' },
  cylinder: { icon: '🥫', label: 'Cylinder' }, cone: { icon: '🔺', label: 'Cone' },
  capsule: { icon: '💊', label: 'Capsule' }, torus: { icon: '🍩', label: 'Torus' },
  plane: { icon: '▭', label: 'Plane' }, pyramid: { icon: '△', label: 'Pyramid' },
  ramp: { icon: '◺', label: 'Ramp' }, icosa: { icon: '💎', label: 'Gem' },
  sun: { icon: '☀️', label: 'Sun Light' }, point: { icon: '💡', label: 'Point Light' },
  spot: { icon: '🔦', label: 'Spot Light' }, hemi: { icon: '🌗', label: 'Sky Light' },
  empty: { icon: '✚', label: 'Empty' }, camera: { icon: '🎥', label: 'Camera' },
  model: { icon: '📦', label: 'Model' }, text: { icon: '🔤', label: '3D Text' },
  terrain: { icon: '⛰', label: 'Terrain' }, particles: { icon: '✨', label: 'Particles' },
  audio: { icon: '🔊', label: 'Sound Source' },
};

// ---------- default data ----------
export function defaultEntity(type, extra = {}) {
  const e = {
    id: uid(), name: TYPE_INFO[type]?.label || type, type, parent: null,
    pos: [0, 0, 0], rot: [0, 0, 0], scale: [1, 1, 1], visible: true,
    shadow: { cast: true, receive: true },
    mat: { color: '#7aa2ff', metal: 0.1, rough: 0.55, emissive: '#000000', emissiveI: 0, opacity: 1, map: null, repeat: 1, wire: false, flat: false },
    physics: { body: 'none', mass: 1, friction: 0.4, bounce: 0.1, shape: 'auto' },
    beh: {},
    script: '',
    tags: '',
  };
  if (SHAPES.includes(type)) e.pos = [0, type === 'plane' ? 0.01 : 0.5, 0];
  if (type === 'plane') { e.scale = [10, 1, 10]; e.mat.color = '#9aa4b1'; }
  if (LIGHTS.includes(type)) {
    e.light = { color: '#ffffff', intensity: 1, distance: 20, angle: 35, penumbra: 0.3, shadow: type !== 'hemi', ground: '#4a3b2a' };
    if (type === 'sun') { e.pos = [6, 10, 4]; e.rot = [-55, 35, 0]; e.light.intensity = 2.2; }
    if (type === 'point') { e.pos = [0, 3, 0]; e.light.intensity = 8; }
    if (type === 'spot') { e.pos = [0, 6, 0]; e.rot = [-90, 0, 0]; e.light.intensity = 25; }
    if (type === 'hemi') { e.pos = [0, 8, 0]; e.light.color = '#cfe6ff'; e.light.intensity = 0.8; }
  }
  if (type === 'camera') { e.pos = [0, 4, 10]; e.rot = [-15, 0, 0]; e.cam = { fov: 60 }; }
  if (type === 'text') { e.text = { value: 'Hello', size: 1 }; e.pos = [0, 1, 0]; e.mat.color = '#ffd166'; }
  if (type === 'terrain') {
    e.mat = null; e.name = 'Terrain'; e.physics.body = 'static';
    e.terrain = { size: 40, res: 64, heights: null, paint: null, colors: ['#5fa35a', '#8b6b47', '#8a8f98', '#e5d3a1'], rough: 0.95 };
  }
  if (type === 'particles') { e.mat = null; e.pos = [0, 0.5, 0]; e.shadow = { cast: false, receive: false }; e.fx = { ...FX_PRESETS.fire, preset: 'fire', on: true }; }
  if (type === 'audio') { e.mat = null; e.pos = [0, 1, 0]; e.audio = { asset: '', builtin: 'fire', volume: 0.8, range: 15, loop: true, auto: true }; }
  if (type === 'model') { e.mat = null; e.anim = ''; e.fit = true; e.parts = {}; e.mall = { on: false, color: '#ffffff', metal: 0, rough: 0.6, emissive: '#000000', emissiveI: 0, opacity: 1, map: null }; }
  return deepMerge(e, extra);
}

export function deepMerge(a, b) {
  for (const k in b) {
    if (b[k] && typeof b[k] === 'object' && !Array.isArray(b[k]) && a[k] && typeof a[k] === 'object') deepMerge(a[k], b[k]);
    else a[k] = b[k];
  }
  return a;
}
export const clone = (o) => JSON.parse(JSON.stringify(o));

export function defaultWorld() {
  return {
    background: 'sky', bgColor: '#20232b', skyTop: '#4d8fd6', skyBottom: '#dfe9f5',
    fog: false, fogColor: '#c9d6e6', fogDensity: 0.02,
    ambient: 0.2, envLight: true, gravity: -20, shadows: true, exposure: 1,
    killY: -30, timeLimit: 0, lives: 3, hp: 0, startText: '', winText: 'You Win! 🏆', loseText: 'Game Over',
    weather: 'none', music: '', musicVol: 0.45, sfxVol: 0.9, sounds: {},
  };
}

export function defaultMenu() { return { on: false, title: '', sub: 'Tap ▶ to play', color: '#0f1420', accent: '#3b82f6' }; }

export function newProject(name = 'My Game') {
  return { version: 2, name, world: defaultWorld(), entities: [], assets: {}, menu: defaultMenu(), levels: null, level: 0, editorCam: { pos: [8, 7, 12], target: [0, 0, 0] } };
}

// ---------- levels ----------
// The editor always works on project.entities / project.world (the active level).
// project.levels holds every level; the active one is kept in sync with syncLevels().
export function normalizeProject(p) {
  p.world = { ...defaultWorld(), ...(p.world || {}) };
  p.menu = { ...defaultMenu(), ...(p.menu || {}) };
  if (!Array.isArray(p.levels) || !p.levels.length) p.levels = [{ id: uid(), name: 'Level 1' }];
  p.level = Math.min(Math.max(0, p.level | 0), p.levels.length - 1);
  for (const l of p.levels) if (l.world) l.world = { ...defaultWorld(), ...l.world };
  syncLevels(p);
  return p;
}
export function syncLevels(p) {
  const l = p.levels[p.level];
  l.entities = p.entities; l.world = p.world;
  return p;
}
// JSON for storage: the active level's data is stored once (in entities/world).
export function serializeProject(p) {
  syncLevels(p);
  return JSON.stringify({ ...p, levels: p.levels.map((l, i) => (i === p.level ? { id: l.id, name: l.name, active: true } : l)) });
}
export function loadProjectJSON(text) {
  const p = typeof text === 'string' ? JSON.parse(text) : text;
  if (!p.version || p.version < 2 || !p.levels) { p.levels = null; }
  else {
    const i = p.levels.findIndex((l) => l.active);
    if (i >= 0) { p.level = i; delete p.levels[i].active; }
  }
  return normalizeProject(p);
}

// ---------- geometry ----------
const geoCache = new Map();
export function makeGeometry(type) {
  if (geoCache.has(type)) return geoCache.get(type);
  let g;
  switch (type) {
    case 'box': g = new THREE.BoxGeometry(1, 1, 1); break;
    case 'sphere': g = new THREE.SphereGeometry(0.5, 40, 24); break;
    case 'cylinder': g = new THREE.CylinderGeometry(0.5, 0.5, 1, 40); break;
    case 'cone': g = new THREE.ConeGeometry(0.5, 1, 40); break;
    case 'pyramid': g = new THREE.ConeGeometry(0.7071, 1, 4); g.rotateY(Math.PI / 4); break;
    case 'capsule': g = new THREE.CapsuleGeometry(0.35, 0.8, 8, 24); break;
    case 'torus': g = new THREE.TorusGeometry(0.4, 0.15, 20, 48); break;
    case 'plane': g = new THREE.PlaneGeometry(1, 1); g.rotateX(-Math.PI / 2); break;
    case 'icosa': g = new THREE.IcosahedronGeometry(0.5, 0); break;
    case 'ramp': {
      const s = new THREE.Shape(); s.moveTo(-0.5, -0.5); s.lineTo(0.5, -0.5); s.lineTo(-0.5, 0.5); s.closePath();
      g = new THREE.ExtrudeGeometry(s, { depth: 1, bevelEnabled: false }); g.translate(0, 0, -0.5);
      if (g.index) g = g.toNonIndexed(); g.computeVertexNormals();
      break;
    }
    default: g = new THREE.BoxGeometry(1, 1, 1);
  }
  geoCache.set(type, g);
  return g;
}

// ---------- assets (models + textures, stored base64 in the project) ----------
export function b64ToBuf(b64) {
  const bin = atob(b64); const u = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) u[i] = bin.charCodeAt(i);
  return u.buffer;
}
export function bufToB64(buf) {
  const u = new Uint8Array(buf); let s = '';
  for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode.apply(null, u.subarray(i, i + 0x8000));
  return btoa(s);
}

export class AssetLib {
  constructor(assets) { this.assets = assets; this.models = new Map(); this.textures = new Map(); }

  async model(id) {
    if (this.models.has(id)) return this.models.get(id);
    const a = this.assets[id];
    if (!a) return null;
    const p = parseModel(a).catch((err) => { console.warn('model load failed', a.name, err); return null; });
    this.models.set(id, p);
    return p;
  }

  texture(id) {
    if (!id || !this.assets[id]) return null;
    if (this.textures.has(id)) return this.textures.get(id);
    const a = this.assets[id];
    const tex = new THREE.TextureLoader().load(`data:${a.mime || 'image/png'};base64,${a.data}`);
    tex.colorSpace = THREE.SRGBColorSpace;
    tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
    tex.anisotropy = 4;
    this.textures.set(id, tex);
    return tex;
  }

  forget(id) { this.models.delete(id); this.textures.delete(id); }
}

async function parseModel(a) {
  const ext = a.ext;
  const buf = b64ToBuf(a.data);
  let obj, clips = [];
  if (ext === 'glb' || ext === 'gltf') {
    const gltf = await new Promise((res, rej) => new GLTFLoader().parse(buf, '', res, rej));
    obj = gltf.scene; clips = gltf.animations || [];
  } else if (ext === 'obj') {
    obj = new OBJLoader().parse(new TextDecoder().decode(buf));
  } else if (ext === 'stl') {
    const geo = new STLLoader().parse(buf); geo.computeVertexNormals();
    obj = new THREE.Mesh(geo, new THREE.MeshStandardMaterial({ color: 0xb0b8c8, roughness: 0.5 }));
  } else if (ext === 'fbx') {
    obj = new FBXLoader().parse(buf, ''); clips = obj.animations || [];
  } else throw new Error('Unsupported model: ' + ext);
  // normalise: centre on X/Z, sit on y=0; "__fit" scales it into ~2 units (can be turned off)
  obj.updateMatrixWorld(true);
  const box = new THREE.Box3().setFromObject(obj);
  const size = box.getSize(new THREE.Vector3());
  const k = 2 / Math.max(size.x, size.y, size.z, 1e-6);
  const holder = new THREE.Group();
  const c = box.getCenter(new THREE.Vector3());
  obj.position.sub(new THREE.Vector3(c.x, box.min.y, c.z));
  const scaler = new THREE.Group(); scaler.name = '__fit'; scaler.userData.k = k; scaler.scale.setScalar(k); scaler.add(obj);
  holder.add(scaler);
  holder.traverse((o) => { if (o.isMesh) { o.castShadow = o.receiveShadow = true; } });
  holder.userData.size = size.toArray();
  return { obj: holder, clips };
}

// Every mesh of a model is a "part" that can be recoloured, re-textured, hidden or nudged.
function collectParts(inst) {
  const parts = [];
  inst.traverse((o) => {
    if (!o.isMesh) return;
    o.material = Array.isArray(o.material) ? o.material.map((m) => m.clone()) : o.material.clone();
    const mats = [].concat(o.material);
    const m0 = mats[0];
    parts.push({
      mesh: o, name: o.name || m0.name || `Part ${parts.length + 1}`, mats,
      orig: mats.map((m) => ({
        color: m.color ? '#' + m.color.getHexString() : '#ffffff', metal: m.metalness ?? 0, rough: m.roughness ?? 0.7,
        emissive: m.emissive ? '#' + m.emissive.getHexString() : '#000000', emissiveI: m.emissiveIntensity ?? 1,
        opacity: m.opacity ?? 1, transparent: !!m.transparent, map: m.map || null, wire: !!m.wireframe,
      })),
      basePos: o.position.clone(), baseQ: o.quaternion.clone(), baseScale: o.scale.clone(),
    });
  });
  return parts;
}

export function partInfo(p, d) {
  const o = p.orig[0], ov = (d.parts && d.parts[p.index]) || {};
  return { ...o, ...(d.mall && d.mall.on ? stripOn(d.mall) : {}), ...ov };
}
const stripOn = (o) => { const { on, ...r } = o; return r; };

function applyModel(root, d, lib) {
  const fit = root.getObjectByName('__fit');
  if (fit) fit.scale.setScalar(d.fit === false ? 1 : fit.userData.k);
  const parts = root.userData.parts; if (!parts) return;
  root.updateMatrixWorld(true);
  const inv = new THREE.Matrix4().copy(root.matrixWorld).invert();
  const all = d.mall && d.mall.on ? stripOn(d.mall) : null;
  const v = new THREE.Vector3(), q = new THREE.Quaternion(), sc = new THREE.Vector3(), M = new THREE.Matrix4();
  parts.forEach((p, i) => {
    p.index = i;
    const ov = (d.parts && d.parts[i]) || {};
    p.mesh.visible = ov.visible !== false;
    p.mats.forEach((m, j) => {
      const o = { ...p.orig[j], ...(all || {}), ...ov };
      if (m.color) m.color.set(o.color);
      if ('metalness' in m) m.metalness = o.metal;
      if ('roughness' in m) m.roughness = o.rough;
      if (m.emissive) { m.emissive.set(o.emissive); m.emissiveIntensity = o.emissiveI; }
      m.opacity = o.opacity; m.transparent = p.orig[j].transparent || o.opacity < 1;
      m.wireframe = !!o.wire;
      const tex = typeof o.map === 'string' ? lib && lib.texture(o.map) : o.map;
      if (tex && typeof o.map === 'string') tex.repeat.set(o.repeat || 1, o.repeat || 1);
      if (m.map !== tex) { m.map = tex || null; m.needsUpdate = true; }
    });
    // offsets are given in root (editor) units; convert into the mesh parent's space
    const par = p.mesh.parent;
    M.multiplyMatrices(inv, par.matrixWorld).decompose(v, q, sc);
    const u = 1 / Math.max(sc.x, 1e-9);
    const off = ov.pos || [0, 0, 0], rot = ov.rot || [0, 0, 0], s = ov.scale ?? 1;
    p.mesh.position.copy(p.basePos).add(new THREE.Vector3(off[0], off[1], off[2]).applyQuaternion(q.clone().invert()).multiplyScalar(u));
    p.mesh.quaternion.copy(p.baseQ).multiply(new THREE.Quaternion().setFromEuler(new THREE.Euler(rot[0] * DEG, rot[1] * DEG, rot[2] * DEG)));
    p.mesh.scale.copy(p.baseScale).multiplyScalar(s);
    p.mesh.castShadow = d.shadow.cast; p.mesh.receiveShadow = d.shadow.receive;
  });
}

// ---------- build / apply ----------
const helperMat = new THREE.MeshBasicMaterial({ color: 0xffd166, wireframe: true, depthTest: false, transparent: true, opacity: 0.85 });

export async function buildEntity(data, lib, editor) {
  const root = new THREE.Group();
  root.userData.entity = data;
  root.userData.id = data.id;
  const t = data.type;
  if (SHAPES.includes(t)) {
    const mesh = new THREE.Mesh(makeGeometry(t), new THREE.MeshStandardMaterial());
    mesh.name = '__body';
    root.add(mesh);
  } else if (t === 'text') {
    const mesh = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.MeshStandardMaterial({ transparent: true, side: THREE.DoubleSide }));
    mesh.name = '__body';
    root.add(mesh);
  } else if (t === 'model') {
    const m = await lib.model(data.asset);
    if (m) {
      const inst = SkeletonUtils.clone(m.obj);
      inst.name = '__body';
      root.add(inst);
      root.userData.clips = m.clips;
      root.userData.parts = collectParts(inst);
      root.userData.size = m.obj.userData.size;
    } else {
      const ph = new THREE.Mesh(makeGeometry('box'), new THREE.MeshStandardMaterial({ color: 0xff4466, wireframe: true }));
      ph.name = '__body'; root.add(ph);
    }
  } else if (t === 'terrain') {
    const mesh = new THREE.Mesh(buildTerrainGeometry(data.terrain), new THREE.MeshStandardMaterial({ vertexColors: true, roughness: data.terrain.rough ?? 0.95, metalness: 0 }));
    mesh.name = '__body'; mesh.userData.terrain = true;
    root.add(mesh);
  } else if (t === 'particles') {
    const fx = new Particles(data.fx?.preset === 'rain' ? 4000 : 1500); fx.name = '__fx';
    root.add(fx); root.userData.fx = fx;
  } else if (LIGHTS.includes(t)) {
    let light;
    if (t === 'sun') {
      light = new THREE.DirectionalLight();
      light.shadow.mapSize.set(2048, 2048);
      const sc = light.shadow.camera; sc.left = sc.bottom = -25; sc.right = sc.top = 25; sc.near = 0.5; sc.far = 120;
      light.shadow.bias = -0.0004; light.shadow.normalBias = 0.02;
      light.target.position.set(0, 0, -1);
      root.add(light.target);
    } else if (t === 'point') {
      light = new THREE.PointLight(); light.shadow.mapSize.set(1024, 1024); light.shadow.bias = -0.002;
    } else if (t === 'spot') {
      light = new THREE.SpotLight(); light.shadow.mapSize.set(1024, 1024); light.shadow.bias = -0.0005;
      light.target.position.set(0, 0, -1); root.add(light.target);
    } else {
      light = new THREE.HemisphereLight();
    }
    light.name = '__light';
    root.add(light);
  }
  if (editor) addEditorHelper(root, t);
  applyEntity(root, data, lib);
  return root;
}

function addEditorHelper(root, t) {
  let h = null;
  if (LIGHTS.includes(t)) {
    h = new THREE.Group();
    h.add(new THREE.Mesh(new THREE.OctahedronGeometry(0.3), helperMat));
    if (t === 'sun' || t === 'spot') {
      const arrow = new THREE.ArrowHelper(new THREE.Vector3(0, 0, -1), new THREE.Vector3(), 1.6, 0xffd166, 0.35, 0.2);
      h.add(arrow);
    }
  } else if (t === 'camera') {
    h = new THREE.Group();
    const body = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.35, 0.6), helperMat);
    const lens = new THREE.Mesh(new THREE.ConeGeometry(0.25, 0.4, 4), helperMat);
    lens.rotation.x = Math.PI / 2; lens.position.z = -0.45;
    h.add(body, lens);
  } else if (t === 'particles' || t === 'audio') {
    h = new THREE.Group();
    const m = new THREE.Mesh(t === 'audio' ? new THREE.ConeGeometry(0.22, 0.4, 8) : new THREE.OctahedronGeometry(0.22), helperMat);
    if (t === 'audio') m.rotation.z = Math.PI / 2;
    h.add(m);
    if (t === 'audio') h.add(new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.02, 6, 16, Math.PI / 1.5), helperMat));
  } else if (t === 'empty') {
    h = new THREE.AxesHelper(0.8);
    h.add(new THREE.Mesh(new THREE.SphereGeometry(0.12, 8, 6), helperMat));
  }
  if (h) { h.name = '__helper'; h.userData.helper = true; h.renderOrder = 999; root.add(h); }
}

const textCanvases = new WeakMap();
function textTexture(mesh, text, color) {
  let c = textCanvases.get(mesh);
  if (!c) { c = document.createElement('canvas'); textCanvases.set(mesh, c); }
  const ctx = c.getContext('2d');
  const font = 'bold 128px system-ui, sans-serif';
  ctx.font = font;
  const w = Math.max(64, Math.ceil(ctx.measureText(text).width) + 40);
  c.width = w; c.height = 170;
  ctx.font = font; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
  ctx.lineWidth = 10; ctx.strokeStyle = 'rgba(0,0,0,0.6)';
  ctx.strokeText(text, w / 2, 88);
  ctx.fillStyle = color; ctx.fillText(text, w / 2, 88);
  const tex = new THREE.CanvasTexture(c); tex.colorSpace = THREE.SRGBColorSpace;
  return { tex, aspect: w / 170 };
}

export function applyEntity(root, d, lib) {
  root.name = d.name;
  root.position.fromArray(d.pos);
  root.rotation.set(d.rot[0] * DEG, d.rot[1] * DEG, d.rot[2] * DEG);
  root.scale.fromArray(d.scale);
  root.visible = d.visible !== false;
  const body = root.getObjectByName('__body');
  if (body && d.type === 'text') {
    const m = body.material;
    if (m.map) m.map.dispose();
    const { tex, aspect } = textTexture(body, d.text.value || ' ', d.mat.color);
    m.map = tex; m.color.set('#ffffff'); m.alphaTest = 0.05; m.needsUpdate = true;
    const s = d.text.size || 1;
    body.scale.set(s * aspect * 0.6, s * 0.6, 1);
    body.castShadow = d.shadow.cast; body.receiveShadow = false;
  } else if (body && d.mat) {
    const m = body.material, p = d.mat;
    m.color.set(p.color); m.metalness = p.metal; m.roughness = p.rough;
    m.emissive.set(p.emissive); m.emissiveIntensity = p.emissiveI;
    m.opacity = p.opacity; m.transparent = p.opacity < 1; m.wireframe = !!p.wire; m.flatShading = !!p.flat;
    m.side = d.type === 'plane' ? THREE.DoubleSide : THREE.FrontSide;
    const tex = lib ? lib.texture(p.map) : null;
    if (tex) { tex.repeat.set(p.repeat || 1, p.repeat || 1); }
    if (m.map !== tex) { m.map = tex; }
    m.needsUpdate = true;
    body.castShadow = d.shadow.cast; body.receiveShadow = d.shadow.receive;
  } else if (body && d.type === 'terrain') {
    const t = d.terrain, n = (t.res | 0) + 1;
    if (body.geometry.userData.n !== n) { body.geometry.dispose(); body.geometry = buildTerrainGeometry(t); }
    else updateTerrainGeometry(body.geometry, t);
    body.material.roughness = t.rough ?? 0.95;
    body.castShadow = d.shadow.cast; body.receiveShadow = d.shadow.receive;
  } else if (body && d.type === 'model') {
    applyModel(root, d, lib);
  } else if (body) {
    body.traverse((o) => { if (o.isMesh) { o.castShadow = d.shadow.cast; o.receiveShadow = d.shadow.receive; } });
  }
  if (root.userData.fx && d.fx) root.userData.fx.set(d.fx);
  const light = root.getObjectByName('__light');
  if (light) {
    const L = d.light;
    light.color.set(L.color); light.intensity = L.intensity;
    if (light.isHemisphereLight) light.groundColor.set(L.ground);
    if (light.isPointLight || light.isSpotLight) { light.distance = L.distance; light.decay = 2; }
    if (light.isSpotLight) { light.angle = L.angle * DEG; light.penumbra = L.penumbra; }
    if ('castShadow' in light && !light.isHemisphereLight) light.castShadow = !!L.shadow;
    const h = root.getObjectByName('__helper');
    if (h) h.traverse((o) => { if (o.material && o.material !== helperMat && o.material.color) o.material.color.set(L.color); });
  }
}

// ---------- world ----------
let skyTex = null;
export function applyWorld(scene, renderer, w, envMap) {
  if (w.background === 'sky') {
    if (skyTex) skyTex.dispose();
    const c = document.createElement('canvas'); c.width = 4; c.height = 256;
    const g = c.getContext('2d'); const gr = g.createLinearGradient(0, 0, 0, 256);
    gr.addColorStop(0, w.skyTop); gr.addColorStop(0.55, w.skyBottom); gr.addColorStop(1, w.skyBottom);
    g.fillStyle = gr; g.fillRect(0, 0, 4, 256);
    skyTex = new THREE.CanvasTexture(c); skyTex.colorSpace = THREE.SRGBColorSpace;
    skyTex.mapping = THREE.EquirectangularReflectionMapping;
    scene.background = skyTex;
  } else {
    scene.background = new THREE.Color(w.bgColor);
  }
  scene.fog = w.fog ? new THREE.FogExp2(w.fogColor, w.fogDensity) : null;
  scene.environment = w.envLight ? envMap : null;
  scene.environmentIntensity = 0.45;
  let amb = scene.getObjectByName('__ambient');
  if (!amb) { amb = new THREE.AmbientLight(0xffffff, 0.3); amb.name = '__ambient'; scene.add(amb); }
  amb.intensity = w.ambient;
  renderer.shadowMap.enabled = !!w.shadows;
  renderer.toneMappingExposure = w.exposure;
  // weather: a rain / snow emitter that follows the camera (see updateWeather)
  let wx = scene.getObjectByName('__weather');
  if (w.weather === 'rain' || w.weather === 'snow') {
    if (!wx || wx.userData.kind !== w.weather) {
      if (wx) { wx.removeFromParent(); wx.dispose(); }
      wx = new Particles(w.weather === 'rain' ? 5000 : 2500); wx.name = '__weather'; wx.userData.kind = w.weather; wx.userData.helper = true;
      wx.set({ ...FX_PRESETS[w.weather], preset: w.weather, area: 44, rate: w.weather === 'rain' ? 1400 : 260 });
      scene.add(wx);
    }
  } else if (wx) { wx.removeFromParent(); wx.dispose(); }
}

export function updateWeather(scene, camera, dt) {
  const wx = scene.getObjectByName('__weather');
  if (!wx) return;
  wx.position.set(camera.position.x, Math.max(camera.position.y - 6, -2), camera.position.z);
  wx.update(dt);
}

export function makeRenderer(canvas) {
  const r = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance', preserveDrawingBuffer: false });
  r.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  r.outputColorSpace = THREE.SRGBColorSpace;
  r.toneMapping = THREE.ACESFilmicToneMapping;
  r.shadowMap.enabled = true;
  r.shadowMap.type = THREE.PCFShadowMap;
  return r;
}

export function makeEnvMap(renderer) {
  const pm = new THREE.PMREMGenerator(renderer);
  const env = pm.fromScene(new RoomEnvironment(), 0.04).texture;
  pm.dispose();
  return env;
}

// Build all entities of a project into a scene, honouring parent links.
export async function buildAll(project, lib, scene, editor) {
  const map = new Map();
  for (const d of project.entities) map.set(d.id, await buildEntity(d, lib, editor));
  for (const d of project.entities) {
    const r = map.get(d.id);
    const p = d.parent && map.get(d.parent);
    (p || scene).add(r);
  }
  return map;
}

// ---------- particles (fire, smoke, rain, snow, explosion ...) ----------
export const FX_PRESETS = {
  fire: { rate: 60, life: 0.9, speed: 1.4, spread: 0.35, size: 0.7, endSize: 0.1, color: '#ffd27a', color2: '#ff3300', gravity: 1.2, area: 0.3, additive: true, burst: false, alpha: 1 },
  smoke: { rate: 14, life: 3.2, speed: 0.9, spread: 0.25, size: 0.6, endSize: 2.2, color: '#9ca3af', color2: '#374151', gravity: 0.3, area: 0.3, additive: false, burst: false, alpha: 0.45 },
  sparkle: { rate: 25, life: 1.1, speed: 0.6, spread: 1, size: 0.28, endSize: 0, color: '#fffbe0', color2: '#ffd000', gravity: 0, area: 0.6, additive: true, burst: false, alpha: 1 },
  magic: { rate: 45, life: 1.6, speed: 0.8, spread: 1, size: 0.35, endSize: 0, color: '#c084fc', color2: '#22d3ee', gravity: 0.6, area: 0.5, additive: true, burst: false, alpha: 1, swirl: 3 },
  fountain: { rate: 90, life: 1.6, speed: 6, spread: 0.18, size: 0.22, endSize: 0.1, color: '#cfe8ff', color2: '#3b82f6', gravity: -9, area: 0.1, additive: false, burst: false, alpha: 0.85 },
  explosion: { rate: 140, life: 0.9, speed: 6, spread: 1, size: 0.9, endSize: 0, color: '#fff3b0', color2: '#ff4500', gravity: -2, area: 0.2, additive: true, burst: true, alpha: 1, drag: 2.5 },
  rain: { rate: 700, life: 1.1, speed: 18, spread: 0.02, size: 0.12, endSize: 0.12, color: '#bcd4ff', color2: '#8fb2f0', gravity: 0, area: 30, additive: false, burst: false, alpha: 0.6, down: true, height: 14 },
  snow: { rate: 160, life: 7, speed: 1.3, spread: 0.3, size: 0.25, endSize: 0.25, color: '#ffffff', color2: '#e5eefc', gravity: 0, area: 30, additive: false, burst: false, alpha: 0.95, down: true, height: 12, drift: 0.8 },
  dust: { rate: 30, life: 2.5, speed: 0.5, spread: 1, size: 0.5, endSize: 1.4, color: '#d6c29a', color2: '#a08a63', gravity: 0.15, area: 1.5, additive: false, burst: false, alpha: 0.35 },
};

let dotTex = null;
function softDot() {
  if (dotTex) return dotTex;
  const c = document.createElement('canvas'); c.width = c.height = 64;
  const g = c.getContext('2d'), gr = g.createRadialGradient(32, 32, 0, 32, 32, 32);
  gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.35, 'rgba(255,255,255,.75)'); gr.addColorStop(1, 'rgba(255,255,255,0)');
  g.fillStyle = gr; g.fillRect(0, 0, 64, 64);
  dotTex = new THREE.CanvasTexture(c);
  return dotTex;
}

export class Particles extends THREE.Points {
  constructor(max = 1500) {
    const geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(new Float32Array(max * 3), 3).setUsage(THREE.DynamicDrawUsage));
    geo.setAttribute('aColor', new THREE.BufferAttribute(new Float32Array(max * 4), 4).setUsage(THREE.DynamicDrawUsage));
    geo.setAttribute('aSize', new THREE.BufferAttribute(new Float32Array(max), 1).setUsage(THREE.DynamicDrawUsage));
    geo.setDrawRange(0, 0);
    const mat = new THREE.ShaderMaterial({
      uniforms: { map: { value: softDot() }, uScale: { value: 400 } },
      vertexShader: `attribute float aSize; attribute vec4 aColor; varying vec4 vC; uniform float uScale;
        void main(){ vC = aColor; vec4 mv = modelViewMatrix * vec4(position, 1.0); gl_PointSize = aSize * uScale / max(0.01, -mv.z); gl_Position = projectionMatrix * mv; }`,
      fragmentShader: `uniform sampler2D map; varying vec4 vC;
        void main(){ float a = vC.a * texture2D(map, gl_PointCoord).a; if (a < 0.01) discard; gl_FragColor = vec4(vC.rgb, a);
        #include <colorspace_fragment>
        }`,
      transparent: true, depthWrite: false,
    });
    super(geo, mat);
    this.max = max; this.n = 0; this.acc = 0; this.frustumCulled = false; this.renderOrder = 5;
    this.p = new Float32Array(max * 3); this.v = new Float32Array(max * 3); this.age = new Float32Array(max); this.life = new Float32Array(max);
    this.c1 = new THREE.Color(); this.c2 = new THREE.Color(); this.tc = new THREE.Color();
    this.userData.isFX = true;
    this.set({ ...FX_PRESETS.fire, on: true });
    this.onBeforeRender = (renderer, scene, camera) => {
      const h = renderer.getDrawingBufferSize(new THREE.Vector2()).y;
      this.material.uniforms.uScale.value = camera.isPerspectiveCamera ? h / (2 * Math.tan(camera.fov * DEG / 2)) : h / 10;
    };
  }

  set(fx) {
    this.fx = { ...FX_PRESETS[fx.preset] || FX_PRESETS.fire, ...fx };
    const f = this.fx;
    this.c1.set(f.color); this.c2.set(f.color2);
    this.material.blending = f.additive ? THREE.AdditiveBlending : THREE.NormalBlending;
    this.material.needsUpdate = true;
    if (f.burst && this.burstT == null) this.burstT = 0;
  }

  emit(count) {
    const f = this.fx;
    for (let k = 0; k < count && this.n < this.max; k++) {
      const i = this.n++, i3 = i * 3;
      let x, y, z, vx, vy, vz;
      if (f.down) { // rain / snow: a wide box above the emitter
        x = (Math.random() - 0.5) * f.area; z = (Math.random() - 0.5) * f.area; y = (f.height || 12) * (0.4 + Math.random() * 0.6);
        vx = (Math.random() - 0.5) * (f.drift || 0); vz = (Math.random() - 0.5) * (f.drift || 0); vy = -f.speed * (0.8 + Math.random() * 0.4);
      } else {
        const a = Math.random() * Math.PI * 2, r = Math.sqrt(Math.random()) * f.area;
        x = Math.cos(a) * r; z = Math.sin(a) * r; y = 0;
        // direction: mostly up, widened by spread (spread 1 = any direction)
        const u = Math.random() * 2 - 1, th = Math.random() * Math.PI * 2;
        let dx = Math.sqrt(1 - u * u) * Math.cos(th), dz = Math.sqrt(1 - u * u) * Math.sin(th), dy = Math.abs(u);
        dx *= f.spread; dz *= f.spread; dy = f.spread >= 1 ? u : 1 - f.spread * 0.5 + dy * f.spread * 0.5;
        const l = Math.hypot(dx, dy, dz) || 1, sp = f.speed * (0.6 + Math.random() * 0.8);
        vx = dx / l * sp; vy = dy / l * sp; vz = dz / l * sp;
      }
      this.p[i3] = x; this.p[i3 + 1] = y; this.p[i3 + 2] = z;
      this.v[i3] = vx; this.v[i3 + 1] = vy; this.v[i3 + 2] = vz;
      this.age[i] = 0; this.life[i] = f.life * (0.7 + Math.random() * 0.6);
    }
  }

  burst(count) { this.emit(count || this.fx.rate); }

  update(dt) {
    const f = this.fx;
    if (f.on !== false && this.visible) {
      if (f.burst) {
        if (this.auto !== false) { this.burstT -= dt; if (this.burstT <= 0) { this.burst(f.rate); this.burstT = f.life + 1.2; } }
      } else {
        this.acc += f.rate * dt; const k = Math.floor(this.acc); this.acc -= k; this.emit(k);
      }
    }
    const pos = this.geometry.attributes.position.array, col = this.geometry.attributes.aColor.array, siz = this.geometry.attributes.aSize.array;
    const drag = Math.exp(-(f.drag || 0) * dt), t = performance.now() / 1000;
    for (let i = 0; i < this.n;) {
      this.age[i] += dt;
      if (this.age[i] >= this.life[i]) { // swap-remove
        const j = --this.n, i3 = i * 3, j3 = j * 3;
        for (let q = 0; q < 3; q++) { this.p[i3 + q] = this.p[j3 + q]; this.v[i3 + q] = this.v[j3 + q]; }
        this.age[i] = this.age[j]; this.life[i] = this.life[j];
        continue;
      }
      const i3 = i * 3;
      this.v[i3 + 1] += f.gravity * dt;
      if (f.drag) { this.v[i3] *= drag; this.v[i3 + 1] *= drag; this.v[i3 + 2] *= drag; }
      if (f.swirl) { const vx = this.v[i3], vz = this.v[i3 + 2], w = f.swirl * dt; this.v[i3] = vx * Math.cos(w) - vz * Math.sin(w); this.v[i3 + 2] = vx * Math.sin(w) + vz * Math.cos(w); }
      if (f.drift) this.v[i3] += Math.sin(t * 1.3 + i) * f.drift * dt;
      this.p[i3] += this.v[i3] * dt; this.p[i3 + 1] += this.v[i3 + 1] * dt; this.p[i3 + 2] += this.v[i3 + 2] * dt;
      const k = this.age[i] / this.life[i];
      pos[i3] = this.p[i3]; pos[i3 + 1] = this.p[i3 + 1]; pos[i3 + 2] = this.p[i3 + 2];
      this.tc.copy(this.c1).lerp(this.c2, k);
      const i4 = i * 4;
      col[i4] = this.tc.r; col[i4 + 1] = this.tc.g; col[i4 + 2] = this.tc.b;
      col[i4 + 3] = f.alpha * (f.down ? 1 : Math.min(1, k * 8) * (1 - k));
      siz[i] = f.size + (f.endSize - f.size) * k;
      i++;
    }
    this.geometry.setDrawRange(0, this.n);
    this.geometry.attributes.position.needsUpdate = true;
    this.geometry.attributes.aColor.needsUpdate = true;
    this.geometry.attributes.aSize.needsUpdate = true;
  }

  dispose() { this.geometry.dispose(); this.material.dispose(); }
}

// ---------- terrain (heightmap, sculpt + paint) ----------
export function terrainGrid(t) {
  const n = (t.res | 0) + 1;
  if (!Array.isArray(t.heights) || t.heights.length !== n * n) t.heights = new Array(n * n).fill(0);
  if (!Array.isArray(t.paint) || t.paint.length !== n * n) t.paint = new Array(n * n).fill(0);
  return n;
}
const hash = (i) => { const x = Math.sin(i * 127.1 + 311.7) * 43758.5453; return x - Math.floor(x); };

export function buildTerrainGeometry(t) {
  const n = terrainGrid(t);
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.BufferAttribute(new Float32Array(n * n * 3), 3));
  geo.setAttribute('color', new THREE.BufferAttribute(new Float32Array(n * n * 3), 3));
  const idx = [];
  for (let j = 0; j < n - 1; j++) for (let i = 0; i < n - 1; i++) {
    const a = j * n + i, b = a + 1, c = a + n, d = c + 1;
    idx.push(a, c, b, b, c, d);
  }
  geo.setIndex(idx);
  geo.userData.n = n;
  updateTerrainGeometry(geo, t);
  return geo;
}

export function updateTerrainGeometry(geo, t) {
  const n = terrainGrid(t), S = t.size, step = S / (n - 1);
  const pos = geo.attributes.position.array, col = geo.attributes.color.array;
  const cols = (t.colors || []).map((c) => new THREE.Color(c));
  const tmp = new THREE.Color();
  for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
    const k = j * n + i;
    pos[k * 3] = -S / 2 + i * step; pos[k * 3 + 1] = t.heights[k]; pos[k * 3 + 2] = -S / 2 + j * step;
    tmp.copy(cols[t.paint[k]] || cols[0] || tmp.set('#5fa35a')).multiplyScalar(0.88 + hash(k) * 0.24);
    col[k * 3] = tmp.r; col[k * 3 + 1] = tmp.g; col[k * 3 + 2] = tmp.b;
  }
  geo.attributes.position.needsUpdate = true; geo.attributes.color.needsUpdate = true;
  geo.computeVertexNormals(); geo.computeBoundingBox(); geo.computeBoundingSphere();
}

export function terrainHeightAt(t, x, z) {
  const n = terrainGrid(t), S = t.size, step = S / (n - 1);
  const fx = THREE.MathUtils.clamp((x + S / 2) / step, 0, n - 1.001), fz = THREE.MathUtils.clamp((z + S / 2) / step, 0, n - 1.001);
  const i = Math.floor(fx), j = Math.floor(fz), u = fx - i, v = fz - j, H = t.heights;
  return (H[j * n + i] * (1 - u) + H[j * n + i + 1] * u) * (1 - v) + (H[(j + 1) * n + i] * (1 - u) + H[(j + 1) * n + i + 1] * u) * v;
}

function noise2(x, y, seed) { // smooth value noise
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const r = (a, b) => hash(a * 57 + b * 131 + seed * 17.3);
  const s = (q) => q * q * (3 - 2 * q);
  const a = r(xi, yi), b = r(xi + 1, yi), c = r(xi, yi + 1), d = r(xi + 1, yi + 1);
  return (a + (b - a) * s(xf)) * (1 - s(yf)) + (c + (d - c) * s(xf)) * s(yf);
}
export function generateTerrain(t, preset = 'hills', height = 6, seed = Math.random() * 1000) {
  const n = terrainGrid(t), S = t.size;
  for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
    const x = i / (n - 1), z = j / (n - 1), k = j * n + i;
    let f = 0, amp = 1, fr = 3, tot = 0;
    for (let o = 0; o < 4; o++) { f += noise2(x * fr, z * fr, seed + o) * amp; tot += amp; amp *= 0.5; fr *= 2; }
    f /= tot;
    const dx = x - 0.5, dz = z - 0.5, r = Math.sqrt(dx * dx + dz * dz) * 2;
    let h = 0;
    if (preset === 'flat') h = 0;
    else if (preset === 'hills') h = (f - 0.35) * height * 1.6 * Math.min(1, r * 1.6);
    else if (preset === 'mountains') h = Math.pow(f, 2.2) * height * 3 * Math.min(1, r * 1.3);
    else if (preset === 'island') h = Math.max(-1.2, (1 - r * 1.25) * height * 0.8 + (f - 0.5) * height * 0.6);
    else if (preset === 'valley') h = Math.pow(Math.min(1, r), 2) * height * 1.4 + (f - 0.5) * height * 0.3;
    else if (preset === 'crater') h = (Math.exp(-Math.pow((r - 0.55) * 5, 2)) * height) + (f - 0.5) * height * 0.2;
    t.heights[k] = Math.round(h * 100) / 100;
  }
  autoPaint(t);
  void S;
}
// paint by height and slope: sand low, grass, dirt on slopes, rock high
export function autoPaint(t) {
  const n = terrainGrid(t), H = t.heights, step = t.size / (n - 1);
  let max = 0.01; for (const h of H) max = Math.max(max, h);
  for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
    const k = j * n + i, h = H[k];
    const gx = (H[j * n + Math.min(n - 1, i + 1)] - H[j * n + Math.max(0, i - 1)]) / (2 * step);
    const gz = (H[Math.min(n - 1, j + 1) * n + i] - H[Math.max(0, j - 1) * n + i]) / (2 * step);
    const slope = Math.hypot(gx, gz);
    t.paint[k] = h < 0.15 && max > 1 ? 3 : h > max * 0.72 && max > 3 ? 2 : slope > 0.75 ? 1 : 0;
  }
}
