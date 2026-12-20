// Editor viewport: scene graph, touch-friendly camera, selection, transform gizmo, undo/redo.
import * as THREE from 'engine';
import { OrbitControls, TransformControls } from 'engine';
import { AssetLib, buildAll, buildEntity, applyEntity, applyWorld, makeEnvMap, makeRenderer, defaultEntity, clone, uid, DEG, updateWeather, updateTerrainGeometry, terrainGrid } from 'core';

export class Editor extends EventTarget {
  constructor(viewport, canvas) {
    super();
    this.viewport = viewport; this.canvas = canvas;
    this.renderer = makeRenderer(canvas);
    this.env = makeEnvMap(this.renderer);
    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(55, 1, 0.05, 3000);
    this.map = new Map();
    this.selected = null;
    this.undoStack = []; this.redoStack = [];
    this.paused = false;

    this.orbit = new OrbitControls(this.camera, canvas);
    this.orbit.enableDamping = true; this.orbit.dampingFactor = 0.12;
    this.orbit.screenSpacePanning = true;
    this.orbit.touches = { ONE: THREE.TOUCH.ROTATE, TWO: THREE.TOUCH.DOLLY_PAN };
    this.orbit.addEventListener('end', () => this.emit('camera'));

    this.gizmo = new TransformControls(this.camera, canvas);
    this.gizmo.size = matchMedia('(pointer: coarse)').matches ? 1.5 : 1;
    this.gizmoHelper = this.gizmo.getHelper();
    this.gizmo.addEventListener('dragging-changed', (e) => {
      this.orbit.enabled = !e.value;
      if (!e.value && this.selected) this.commit('transform');
    });
    this.gizmo.addEventListener('objectChange', () => this.syncFromObject());

    this.grid = new THREE.GridHelper(100, 100, 0x5b6b85, 0x2e3644);
    this.grid.material.transparent = true; this.grid.material.opacity = 0.55;
    this.grid.material.depthWrite = false; this.grid.position.y = 0.015;
    this.selBox = new THREE.BoxHelper(undefined, 0x3ba7ff); this.selBox.visible = false;
    this.selBox.material.depthTest = false; this.selBox.renderOrder = 998;
    this.snap = false; this.setSnap(false);

    this.installPicking();
    this.installSculpt();
    this.ro = new ResizeObserver(() => this.resize()); this.ro.observe(viewport);
    this.resize();
    this.lastT = performance.now();
    const loop = () => {
      this.raf = requestAnimationFrame(loop);
      const now = performance.now(), dt = Math.min(0.05, (now - this.lastT) / 1000); this.lastT = now;
      if (!this.paused) this.render(dt);
    };
    loop();
  }

  emit(type, detail) { this.dispatchEvent(new CustomEvent(type, { detail })); }

  // ---------- project ----------
  async load(project) {
    this.project = project;
    this.lib = new AssetLib(project.assets);
    this.undoStack = []; this.redoStack = [];
    await this.rebuild();
    const ec = project.editorCam;
    this.camera.position.fromArray(ec.pos); this.orbit.target.fromArray(ec.target); this.orbit.update();
    this.lastSnap = this.snapshot();
    this.emit('change'); this.emit('select');
  }

  // swap in another level (project.entities / project.world already point at it)
  async loadLevel() {
    this.undoStack = []; this.redoStack = [];
    await this.rebuild();
    this.lastSnap = this.snapshot();
    this.emit('change', 'history'); this.emit('select');
  }

  async rebuild() {
    const keep = this.selected;
    this.gizmo.detach();
    for (const r of this.map.values()) r.removeFromParent();
    this.scene.clear();
    this.scene.add(this.grid, this.gizmoHelper, this.selBox);
    applyWorld(this.scene, this.renderer, this.project.world, this.env);
    this.map = await buildAll(this.project, this.lib, this.scene, true);
    this.selected = null;
    if (keep && this.map.has(keep)) this.select(keep, true);
    else this.select(null, true);
  }

  applyWorld() { applyWorld(this.scene, this.renderer, this.project.world, this.env); }

  entity(id) { return this.project.entities.find((e) => e.id === id); }
  get sel() { return this.selected ? this.entity(this.selected) : null; }

  async add(type, extra = {}, opts = {}) {
    const d = defaultEntity(type, extra);
    if (!opts.keepPos && !extra.pos) {
      // drop it in front of the camera, on the ground
      const t = this.orbit.target;
      d.pos = [snapN(t.x, 0.5), d.pos[1], snapN(t.z, 0.5)];
      if (type === 'sun' || type === 'hemi') d.pos = [t.x + 6, 10, t.z + 4];
    }
    d.name = this.uniqueName(d.name);
    this.project.entities.push(d);
    const root = await buildEntity(d, this.lib, true);
    this.scene.add(root); this.map.set(d.id, root);
    this.commit('add');
    this.select(d.id);
    return d;
  }

  // Add a ready-made group (library item or saved prefab). children: entities whose
  // parent is null are attached to a new Empty group; deeper links are kept.
  // Entities for a ready-made group (library item / saved prefab) without touching the scene.
  // children whose parent is null hang under a new Empty; deeper links are kept.
  groupEntities(name, children, pos) {
    const t = this.orbit.target;
    const grp = defaultEntity('empty', { name: this.uniqueName(name), pos: pos || [snapN(t.x, 0.5), 0, snapN(t.z, 0.5)] });
    const idMap = new Map(children.map((c) => [c.id, uid()]));
    const ents = [grp];
    for (const c0 of children) {
      const c = clone(c0); c.id = idMap.get(c0.id);
      c.parent = c0.parent && idMap.has(c0.parent) ? idMap.get(c0.parent) : grp.id;
      ents.push(c);
    }
    return ents;
  }

  async addGroup(name, children, opts = {}) {
    const ents = this.groupEntities(name, children, opts.pos);
    this.project.entities.push(...ents);
    await this.rebuild();
    this.commit('add');
    this.select(ents[0].id);
    return ents[0];
  }

  uniqueName(base) {
    const names = new Set(this.project.entities.map((e) => e.name));
    if (!names.has(base)) return base;
    const stem = base.replace(/\s*\d+$/, '');
    let i = 2; while (names.has(`${stem} ${i}`)) i++;
    return `${stem} ${i}`;
  }

  async duplicate() {
    const d0 = this.sel; if (!d0) return;
    const ids = this.subtree(d0.id);
    const idMap = new Map(ids.map((id) => [id, uid()]));
    let first = null;
    for (const id of ids) {
      const d = clone(this.entity(id));
      d.id = idMap.get(id);
      if (id === d0.id) { d.name = this.uniqueName(d.name); d.pos = [d.pos[0] + 1, d.pos[1], d.pos[2] + 1]; first = d; }
      else d.parent = idMap.get(d.parent) || d.parent;
      this.project.entities.push(d);
    }
    await this.rebuild();
    this.commit('duplicate');
    this.select(first.id);
  }

  subtree(id) {
    const out = [id];
    for (let i = 0; i < out.length; i++) for (const e of this.project.entities) if (e.parent === out[i]) out.push(e.id);
    return out;
  }

  remove(id = this.selected) {
    if (!id) return;
    const ids = new Set(this.subtree(id));
    this.project.entities = this.project.entities.filter((e) => !ids.has(e.id));
    for (const i of ids) { const r = this.map.get(i); if (r) r.removeFromParent(); this.map.delete(i); }
    this.select(null);
    this.commit('delete');
  }

  setParent(id, parentId) {
    if (parentId && this.subtree(id).includes(parentId)) return false;
    const d = this.entity(id), root = this.map.get(id);
    d.parent = parentId || null;
    const p = parentId ? this.map.get(parentId) : this.scene;
    p.attach(root);
    this.readTransform(d, root);
    this.commit('parent');
    return true;
  }

  moveInList(id, dir) {
    const arr = this.project.entities; const i = arr.findIndex((e) => e.id === id); const j = i + dir;
    if (i < 0 || j < 0 || j >= arr.length) return;
    [arr[i], arr[j]] = [arr[j], arr[i]];
    this.commit('order');
  }

  // Apply data -> object after the inspector edits an entity.
  refresh(id = this.selected, commit = false) {
    const d = this.entity(id), r = this.map.get(id);
    if (!d || !r) return;
    applyEntity(r, d, this.lib);
    if (commit) this.commit('edit'); else this.emit('live');
  }

  async replaceAsset(id) { // rebuild one entity (e.g. after its model changed)
    const d = this.entity(id), old = this.map.get(id);
    const root = await buildEntity(d, this.lib, true);
    (old.parent || this.scene).add(root);
    for (const c of [...old.children]) if (c.userData.id) root.add(c);
    old.removeFromParent(); this.map.set(id, root);
    if (this.selected === id) this.select(id, true);
  }

  // ---------- selection ----------
  select(id, silent) {
    this.selected = id && this.map.has(id) ? id : null;
    const r = this.selected && this.map.get(this.selected);
    if (r && this.sculpt?.on && this.entity(this.selected)?.type !== 'terrain') this.setSculpt({ on: false });
    if (r) { if (!this.sculpt?.on) this.gizmo.attach(r); this.selBox.setFromObject(r); this.selBox.visible = true; }
    else { this.gizmo.detach(); this.selBox.visible = false; }
    this.emit('select');
  }

  highlightPart(id, idx) {
    const r = this.map.get(id), p = r?.userData.parts?.[idx];
    if (!p) return;
    if (!this.partBox) { this.partBox = new THREE.BoxHelper(undefined, 0xffd166); this.partBox.material.depthTest = false; this.partBox.renderOrder = 999; }
    this.scene.add(this.partBox);
    this.partBox.setFromObject(p.mesh); this.partBox.visible = true;
    clearTimeout(this._pbT); this._pbT = setTimeout(() => { this.partBox.visible = false; }, 1800);
  }

  setMode(m) { this.gizmo.setMode(m); this.mode = m; }
  setSpace(s) { this.gizmo.setSpace(s); }
  setSnap(on) {
    this.snap = on;
    this.gizmo.setTranslationSnap(on ? 0.5 : null);
    this.gizmo.setRotationSnap(on ? 15 * DEG : null);
    this.gizmo.setScaleSnap(on ? 0.25 : null);
  }

  focus() {
    const r = this.selected && this.map.get(this.selected);
    const box = new THREE.Box3();
    if (r) box.setFromObject(r); else for (const x of this.map.values()) box.expandByObject(x);
    if (box.isEmpty()) box.set(new THREE.Vector3(-2, 0, -2), new THREE.Vector3(2, 2, 2));
    const c = box.getCenter(new THREE.Vector3()), s = Math.max(box.getSize(new THREE.Vector3()).length(), 1.5);
    const dir = this.camera.position.clone().sub(this.orbit.target).normalize();
    this.orbit.target.copy(c);
    this.camera.position.copy(c).addScaledVector(dir, s * 1.4);
    this.orbit.update(); this.emit('camera');
  }

  syncFromObject() {
    const d = this.sel, r = this.selected && this.map.get(this.selected);
    if (!d || !r) return;
    this.readTransform(d, r);
    this.emit('live');
  }

  readTransform(d, r) {
    const f = (n) => Math.round(n * 1000) / 1000;
    d.pos = r.position.toArray().map(f);
    d.rot = [r.rotation.x, r.rotation.y, r.rotation.z].map((a) => f(a / DEG));
    d.scale = r.scale.toArray().map(f);
  }

  installPicking() {
    const ray = new THREE.Raycaster(), v = new THREE.Vector2();
    let down = null;
    this.canvas.addEventListener('pointerdown', (e) => {
      if (!e.isPrimary) { down = null; return; }
      down = { x: e.clientX, y: e.clientY, t: performance.now() };
    });
    this.canvas.addEventListener('pointerup', (e) => {
      if (!down || this.paused || !e.isPrimary) return;
      const moved = Math.hypot(e.clientX - down.x, e.clientY - down.y);
      const quick = performance.now() - down.t < 450;
      down = null;
      if (moved > 7 || !quick || this.gizmo.dragging) return;
      if (this.terrainTarget()) return; // tapping paints/sculpts instead of selecting
      if (this.gizmo.axis && this.selected) return; // tapped the gizmo itself
      const rect = this.canvas.getBoundingClientRect();
      v.set(((e.clientX - rect.left) / rect.width) * 2 - 1, -((e.clientY - rect.top) / rect.height) * 2 + 1);
      ray.setFromCamera(v, this.camera);
      const hits = ray.intersectObjects([...this.map.values()], true).filter((h) => h.object.visible && !h.object.isLine && !h.object.isPoints);
      const hit = hits.find((h) => { let n = h.object; while (n && !n.userData.id) n = n.parent; return !!n; });
      if (!hit) { this.select(null); return; }
      // chain of entity ids from the tapped part up to its top-level group
      const chain = [];
      for (let n = hit.object; n; n = n.parent) if (n.userData.id) chain.push(n.userData.id);
      const leaf = chain[0], top = chain[chain.length - 1];
      if (this.partPick && this.selected === leaf && this.sel?.type === 'model') {
        const parts = this.map.get(leaf).userData.parts || [];
        const idx = parts.findIndex((p) => p.mesh === hit.object);
        if (idx >= 0) { this.highlightPart(leaf, idx); this.emit('part', idx); }
        return;
      }
      // first tap selects the whole group, tapping again goes one level deeper
      const k = chain.indexOf(this.selected);
      this.select(k > 0 ? chain[k - 1] : top);
    });
  }

  // ---------- history ----------
  snapshot() { return JSON.stringify({ e: this.project.entities, w: this.project.world }); }

  commit(label) {
    const s = this.snapshot();
    if (s === this.lastSnap) return;
    this.undoStack.push(this.lastSnap);
    if (this.undoStack.length > 60) this.undoStack.shift();
    this.redoStack = [];
    this.lastSnap = s;
    if (this.selected) { const r = this.map.get(this.selected); if (r) this.selBox.setFromObject(r); }
    this.emit('change', label);
  }

  async undo() { if (this.undoStack.length) { this.redoStack.push(this.lastSnap); await this.restore(this.undoStack.pop()); } }
  async redo() { if (this.redoStack.length) { this.undoStack.push(this.lastSnap); await this.restore(this.redoStack.pop()); } }
  async restore(s) {
    const o = JSON.parse(s);
    this.project.entities = o.e; this.project.world = o.w; this.lastSnap = s;
    await this.rebuild();
    this.emit('change', 'history');
  }

  saveCam() {
    this.project.editorCam = { pos: this.camera.position.toArray().map((n) => +n.toFixed(3)), target: this.orbit.target.toArray().map((n) => +n.toFixed(3)) };
  }

  // ---------- render ----------
  resize() {
    const w = this.viewport.clientWidth, h = this.viewport.clientHeight;
    if (!w || !h) return;
    this.renderer.setSize(w, h, false);
    this.camera.aspect = w / h; this.camera.updateProjectionMatrix();
  }

  render(dt = 0.016) {
    this.orbit.update();
    for (const r of this.map.values()) if (r.userData.fx && r.visible) r.userData.fx.update(dt);
    updateWeather(this.scene, this.camera, dt);
    if (this.stroke) this.applyBrush(dt);
    if (this.selBox.visible && this.gizmo.dragging) { const r = this.map.get(this.selected); r && this.selBox.setFromObject(r); }
    this.renderer.render(this.scene, this.camera);
  }

  thumbnail() {
    const helpers = [this.grid, this.gizmoHelper, this.selBox];
    const vis = helpers.map((h) => h.visible);
    helpers.forEach((h) => (h.visible = false));
    const hidden = [];
    this.scene.traverse((o) => { if (o.userData.helper && o.visible) { o.visible = false; hidden.push(o); } });
    this.renderer.render(this.scene, this.camera);
    const c = document.createElement('canvas'); c.width = 240; c.height = 150;
    const src = this.renderer.domElement;
    const k = Math.max(240 / src.width, 150 / src.height);
    c.getContext('2d').drawImage(src, (240 - src.width * k) / 2, (150 - src.height * k) / 2, src.width * k, src.height * k);
    helpers.forEach((h, i) => (h.visible = vis[i]));
    hidden.forEach((o) => (o.visible = true));
    return c.toDataURL('image/jpeg', 0.7);
  }

  // Render just one object (and its children), framed, for library thumbnails.
  objectThumbnail(id) {
    const r = this.map.get(id); if (!r) return this.thumbnail();
    const hidden = [];
    for (const [, o] of this.map) if (o !== r && !isAncestor(r, o) && !isAncestor(o, r) && o.visible) { o.visible = false; hidden.push(o); }
    const extra = [this.grid, this.gizmoHelper, this.selBox, this.partBox].filter((x) => x && x.visible);
    extra.forEach((x) => (x.visible = false));
    const box = new THREE.Box3().setFromObject(r);
    const c = box.getCenter(new THREE.Vector3()), rad = Math.max(box.getSize(new THREE.Vector3()).length() / 2, 0.3);
    const cam = new THREE.PerspectiveCamera(40, 240 / 150, 0.01, 1000);
    cam.position.copy(c).add(new THREE.Vector3(1, 0.7, 1.2).normalize().multiplyScalar(rad / Math.sin(20 * DEG) * 1.05));
    cam.lookAt(c);
    const W = this.renderer.domElement.width, H = this.renderer.domElement.height;
    this.renderer.setViewport(0, 0, 240 / this.renderer.getPixelRatio(), 150 / this.renderer.getPixelRatio());
    this.renderer.setScissorTest(false);
    this.renderer.render(this.scene, cam);
    const out = document.createElement('canvas'); out.width = 240; out.height = 150;
    out.getContext('2d').drawImage(this.renderer.domElement, 0, H - 150, 240, 150, 0, 0, 240, 150);
    this.renderer.setViewport(0, 0, W / this.renderer.getPixelRatio(), H / this.renderer.getPixelRatio());
    hidden.forEach((o) => (o.visible = true)); extra.forEach((x) => (x.visible = true));
    return out.toDataURL('image/jpeg', 0.75);
  }

  // ---------- terrain sculpt / paint ----------
  setSculpt(opts) {
    this.sculpt = { ...(this.sculpt || { tool: 'raise', size: 4, strength: 0.5, layer: 0 }), ...opts };
    const on = !!this.sculpt.on;
    this.orbit.enableRotate = !on;
    if (on) this.gizmo.detach(); else if (this.selected) this.gizmo.attach(this.map.get(this.selected));
    if (this.brush) this.brush.visible = false;
  }

  terrainTarget() {
    if (!this.sculpt?.on) return null;
    const d = this.sel; if (!d || d.type !== 'terrain') return null;
    const r = this.map.get(d.id); const body = r && r.getObjectByName('__body');
    return body ? { d, r, body } : null;
  }

  installSculpt() {
    const ray = new THREE.Raycaster(), v = new THREE.Vector2();
    const pointers = new Set();
    const hitAt = (e, tt) => {
      const rect = this.canvas.getBoundingClientRect();
      v.set(((e.clientX - rect.left) / rect.width) * 2 - 1, -((e.clientY - rect.top) / rect.height) * 2 + 1);
      ray.setFromCamera(v, this.camera);
      return ray.intersectObject(tt.body, false)[0] || null;
    };
    const showBrush = (hit, tt) => {
      if (!this.brush) {
        this.brush = new THREE.Mesh(new THREE.RingGeometry(0.92, 1, 48), new THREE.MeshBasicMaterial({ color: 0xffd166, transparent: true, opacity: 0.9, depthTest: false, side: THREE.DoubleSide }));
        this.brush.rotation.x = -Math.PI / 2; this.brush.renderOrder = 999; this.brush.userData.helper = true;
      }
      if (this.brush.parent !== this.scene) this.scene.add(this.brush);
      const ws = tt.r.getWorldScale(new THREE.Vector3()).x;
      this.brush.scale.setScalar(this.sculpt.size * ws);
      this.brush.position.copy(hit.point).add(new THREE.Vector3(0, 0.05, 0));
      this.brush.visible = true;
    };
    this.canvas.addEventListener('pointerdown', (e) => {
      pointers.add(e.pointerId);
      const tt = this.terrainTarget(); if (!tt) return;
      if (pointers.size > 1) { this.endStroke(); return; }
      const hit = hitAt(e, tt); if (!hit) return;
      const local = tt.r.worldToLocal(hit.point.clone());
      this.stroke = { tt, local, start: local.clone() };
      this.stroke.flat = terrainAt(tt.d.terrain, local.x, local.z);
      showBrush(hit, tt);
    });
    this.canvas.addEventListener('pointermove', (e) => {
      const tt = this.terrainTarget(); if (!tt) return;
      const hit = hitAt(e, tt); if (!hit) return;
      showBrush(hit, tt);
      if (this.stroke && pointers.size === 1) this.stroke.local = tt.r.worldToLocal(hit.point.clone());
    });
    const up = (e) => { pointers.delete(e.pointerId); if (this.stroke) this.endStroke(); };
    this.canvas.addEventListener('pointerup', up); this.canvas.addEventListener('pointercancel', up);
  }

  endStroke() {
    if (!this.stroke) return;
    const d = this.stroke.tt.d; this.stroke = null;
    const t = d.terrain; t.heights = t.heights.map((h) => Math.round(h * 100) / 100);
    this.commit('sculpt');
  }

  applyBrush(dt) {
    const { tt, local } = this.stroke, t = tt.d.terrain, sc = this.sculpt;
    const n = terrainGrid(t), step = t.size / (n - 1), R = sc.size, H = t.heights;
    const i0 = Math.max(0, Math.floor((local.x + t.size / 2 - R) / step)), i1 = Math.min(n - 1, Math.ceil((local.x + t.size / 2 + R) / step));
    const j0 = Math.max(0, Math.floor((local.z + t.size / 2 - R) / step)), j1 = Math.min(n - 1, Math.ceil((local.z + t.size / 2 + R) / step));
    const k = sc.strength * dt;
    for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) {
      const x = -t.size / 2 + i * step, z = -t.size / 2 + j * step;
      const dd = Math.hypot(x - local.x, z - local.z) / R; if (dd >= 1) continue;
      const w = 1 - dd * dd * (3 - 2 * dd), q = j * n + i;
      if (sc.tool === 'raise') H[q] += w * k * 6;
      else if (sc.tool === 'lower') H[q] -= w * k * 6;
      else if (sc.tool === 'flatten') H[q] += (this.stroke.flat - H[q]) * Math.min(1, w * k * 8);
      else if (sc.tool === 'smooth') {
        const a = (H[q - 1 >= j * n ? q - 1 : q] + H[i + 1 < n ? q + 1 : q] + H[j > 0 ? q - n : q] + H[j + 1 < n ? q + n : q]) / 4;
        H[q] += (a - H[q]) * Math.min(1, w * k * 10);
      } else if (sc.tool === 'noise') H[q] += (Math.random() - 0.5) * w * k * 8;
      else if (sc.tool === 'paint' && w > 0.25) t.paint[q] = sc.layer | 0;
    }
    updateTerrainGeometry(tt.body.geometry, t);
    this.emit('live');
  }

  pause(on) {
    this.paused = on;
    this.orbit.enabled = !on; this.gizmo.enabled = !on;
    if (!on) { this.applyWorld(); this.resize(); }
  }
}

function terrainAt(t, x, z) {
  const n = terrainGrid(t), step = t.size / (n - 1);
  const i = Math.max(0, Math.min(n - 1, Math.round((x + t.size / 2) / step))), j = Math.max(0, Math.min(n - 1, Math.round((z + t.size / 2) / step)));
  return t.heights[j * n + i];
}
function isAncestor(a, b) { for (let n = b.parent; n; n = n.parent) if (n === a) return true; return false; }
function snapN(n, s) { return Math.round(n / s) * s; }
