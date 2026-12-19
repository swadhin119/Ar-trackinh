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
    killY: -30, timeLimit: 0, lives: 3, startText: '', winText: 'You Win! 🏆', loseText: 'Game Over',
  };
}

export function newProject(name = 'My Game') {
  return { version: 1, name, world: defaultWorld(), entities: [], assets: {}, editorCam: { pos: [8, 7, 12], target: [0, 0, 0] } };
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
  } else if (body && d.type === 'model') {
    applyModel(root, d, lib);
  } else if (body) {
    body.traverse((o) => { if (o.isMesh) { o.castShadow = d.shadow.cast; o.receiveShadow = d.shadow.receive; } });
  }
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
