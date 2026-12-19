// Model importer: accepts any common 3D format, single files, multi-file sets
// (glTF + .bin + textures, OBJ + MTL + textures) or a .zip (e.g. a Sketchfab download).
// Everything is converted once into a self-contained GLB so the editor, the runtime and
// exported games only ever need the GLTF loader.
import * as THREE from 'engine';
import {
  GLTFLoader, DRACOLoader, MeshoptDecoder, OBJLoader, MTLLoader, FBXLoader, STLLoader, PLYLoader,
  ColladaLoader, TDSLoader, ThreeMFLoader, GLTFExporter, unzipSync,
} from 'engine';

export const MODEL_EXT = ['glb', 'gltf', 'fbx', 'obj', 'dae', '3mf', 'ply', 'stl', '3ds'];
export const ACCEPT = MODEL_EXT.map((e) => '.' + e).join(',') + ',.zip,.mtl,.bin,.png,.jpg,.jpeg,.webp,.tga,.bmp';
const PRIORITY = MODEL_EXT;

const extOf = (n) => (n.split('.').pop() || '').toLowerCase();
const base = (n) => n.split(/[\\/]/).pop();

// files: [{name, data: Uint8Array}] -> { obj, clips, name }
async function parseSet(files) {
  // expand zips
  const all = [];
  for (const f of files) {
    if (extOf(f.name) === 'zip') {
      const z = unzipSync(f.data);
      for (const p in z) if (!p.endsWith('/') && !p.startsWith('__MACOSX')) all.push({ name: p, data: z[p] });
    } else all.push(f);
  }
  const main = PRIORITY.map((e) => all.find((f) => extOf(f.name) === e)).find(Boolean);
  if (!main) throw new Error('Is file mein koi 3D model nahi mila');

  // resource resolver: match by full path, then by file name (case-insensitive)
  const urls = new Map(); const made = [];
  const blobFor = (f) => {
    if (!urls.has(f)) {
      const ext = extOf(f.name);
      const type = { png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', webp: 'image/webp' }[ext] || 'application/octet-stream';
      const u = URL.createObjectURL(new Blob([f.data], { type })); made.push(u); urls.set(f, u);
    }
    return urls.get(f);
  };
  const find = (url) => {
    const clean = decodeURIComponent(url.split('?')[0]).replace(/^\.\//, '').replace(/\\/g, '/');
    const lc = clean.toLowerCase(), b = base(lc);
    return all.find((f) => f.name.toLowerCase().replace(/\\/g, '/').endsWith(lc)) || all.find((f) => base(f.name).toLowerCase() === b);
  };
  const manager = new THREE.LoadingManager();
  let pending = 0; const waiters = [];
  const s0 = manager.itemStart.bind(manager), e0 = manager.itemEnd.bind(manager), r0 = manager.itemError.bind(manager);
  manager.itemStart = (u) => { pending++; s0(u); };
  const done = () => { if (--pending <= 0) waiters.splice(0).forEach((f) => f()); };
  manager.itemEnd = (u) => { e0(u); done(); };
  manager.itemError = (u) => { r0(u); };
  const idle = (ms) => Promise.race([new Promise((r) => (pending <= 0 ? r() : waiters.push(r))), new Promise((r) => setTimeout(r, ms))]);
  manager.setURLModifier((url) => {
    if (/^(data|blob):/.test(url)) return url;
    const f = find(url);
    return f ? blobFor(f) : url;
  });

  const buf = main.data.buffer.slice(main.data.byteOffset, main.data.byteOffset + main.data.byteLength);
  const text = () => new TextDecoder().decode(main.data);
  const ext = extOf(main.name);
  let obj, clips = [];
  try {
    if (ext === 'glb' || ext === 'gltf') {
      const l = new GLTFLoader(manager);
      const draco = new DRACOLoader(); draco.setDecoderPath(new URL('./vendor/draco/', import.meta.url).href);
      l.setDRACOLoader(draco); l.setMeshoptDecoder(MeshoptDecoder);
      const g = await new Promise((res, rej) => l.parse(buf, '', res, rej));
      draco.dispose();
      obj = g.scene; clips = g.animations || [];
    } else if (ext === 'fbx') {
      obj = new FBXLoader(manager).parse(buf, ''); clips = obj.animations || [];
    } else if (ext === 'obj') {
      const loader = new OBJLoader(manager);
      const mtl = all.find((f) => extOf(f.name) === 'mtl');
      if (mtl) {
        const mats = new MTLLoader(manager).parse(new TextDecoder().decode(mtl.data), '');
        mats.preload(); loader.setMaterials(mats);
      }
      obj = loader.parse(text());
    } else if (ext === 'dae') {
      const c = new ColladaLoader(manager).parse(text(), ''); obj = c.scene; clips = c.scene.animations || [];
    } else if (ext === '3mf') {
      obj = new ThreeMFLoader(manager).parse(buf);
    } else if (ext === '3ds') {
      obj = new TDSLoader(manager).parse(buf, '');
    } else if (ext === 'ply' || ext === 'stl') {
      const geo = ext === 'ply' ? new PLYLoader(manager).parse(buf) : new STLLoader(manager).parse(buf);
      if (!geo.attributes.normal) geo.computeVertexNormals();
      obj = new THREE.Mesh(geo, new THREE.MeshStandardMaterial({ color: 0xb8c0cc, roughness: 0.55, vertexColors: !!geo.attributes.color }));
    }
    // give textures a chance to finish loading before we export
    await new Promise((r) => setTimeout(r, 0));
    await idle(10000);
    await waitForTextures(obj);
    dropBrokenTextures(obj);
  } finally {
    setTimeout(() => made.forEach((u) => URL.revokeObjectURL(u)), 30000);
  }
  return { obj, clips, name: base(main.name).replace(/\.[^.]+$/, '') };
}

function waitForTextures(obj, timeout = 6000) {
  const imgs = [];
  obj.traverse((o) => {
    if (!o.material) return;
    for (const m of [].concat(o.material)) for (const k in m) {
      const t = m[k];
      if (t && t.isTexture && t.image && t.image instanceof HTMLImageElement && !t.image.complete) imgs.push(t.image);
    }
  });
  if (!imgs.length) return Promise.resolve();
  return Promise.race([
    Promise.all(imgs.map((i) => new Promise((r) => { i.addEventListener('load', r, { once: true }); i.addEventListener('error', r, { once: true }); }))),
    new Promise((r) => setTimeout(r, timeout)),
  ]);
}

function dropBrokenTextures(obj) {
  obj.traverse((o) => {
    if (!o.material) return;
    for (const m of [].concat(o.material)) for (const k of Object.keys(m)) {
      const t = m[k];
      if (!t || !t.isTexture) continue;
      const img = t.image;
      const ok = img && ((img.width > 0 && img.height > 0) || (img.data && img.data.length) || (img.naturalWidth > 0));
      if (!ok) { m[k] = null; m.needsUpdate = true; }
    }
  });
}

// Convert non-standard materials so the exporter (and our editor) handle them uniformly.
function toStandard(obj) {
  obj.traverse((o) => {
    if (!o.isMesh && !o.isSkinnedMesh) return;
    const conv = (m) => {
      if (!m || m.isMeshStandardMaterial) return m;
      const s = new THREE.MeshStandardMaterial({
        name: m.name, color: m.color ? m.color.clone() : new THREE.Color(0xffffff), map: m.map || null,
        normalMap: m.normalMap || null, emissive: m.emissive ? m.emissive.clone() : new THREE.Color(0),
        emissiveMap: m.emissiveMap || null, alphaMap: m.alphaMap || null, aoMap: m.aoMap || null,
        transparent: m.transparent, opacity: m.opacity ?? 1, side: m.side, vertexColors: m.vertexColors,
        alphaTest: m.alphaTest || 0, roughness: m.shininess != null ? THREE.MathUtils.clamp(1 - m.shininess / 100, 0.15, 1) : 0.7, metalness: 0,
      });
      return s;
    };
    o.material = Array.isArray(o.material) ? o.material.map(conv) : conv(o.material);
  });
}

export async function modelToGLB(obj, clips) {
  return new GLTFExporter().parseAsync(obj, { binary: true, animations: clips || [], onlyVisible: false, maxTextureSize: 2048 });
}

// Public: files from <input type=file> -> { glb: ArrayBuffer, name, clips: n, parts: n }
export async function importFiles(fileList) {
  const files = await Promise.all([...fileList].map(async (f) => ({ name: f.name, data: new Uint8Array(await f.arrayBuffer()) })));
  const { obj, clips, name } = await parseSet(files);
  toStandard(obj);
  let parts = 0; obj.traverse((o) => { if (o.isMesh) parts++; });
  if (!parts) throw new Error('Model mein koi mesh nahi hai');
  const glb = await modelToGLB(obj, clips);
  return { glb, name, clips: clips.length, parts };
}
