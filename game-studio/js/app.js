// Game Studio 3D — UI shell: panels, inspector, menus, play mode, save/export.
import { Editor } from './editor.js';
import { Game, Sound, MUSIC_LIST, AMBIENT_LIST, SFX_EVENTS } from 'runtime';
import { TYPE_INFO, SHAPES, LIGHTS, uid, bufToB64, clone, newProject, partInfo, defaultEntity, normalizeProject, serializeProject, loadProjectJSON, syncLevels, FX_PRESETS, generateTerrain, autoPaint, terrainGrid, defaultWorld } from 'core';
import { TEMPLATES } from './templates.js';
import { testGame, applyFix } from './tester.js';
import { buildAPK, packageName } from './apk.js';
import { LIBRARY } from './library.js';
import { importFiles, ACCEPT, MODEL_EXT } from './importer.js';
import { askClaude, localAssistant, describeError, MODELS, DEFAULT_MODEL } from './assistant.js';
import { store, prefabs, pickFiles, readText, saveFile } from './storage.js';

const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
const app = $('#app');

function h(tag, attrs = {}, ...kids) {
  const e = document.createElement(tag);
  for (const k in attrs) {
    const v = attrs[k];
    if (k.startsWith('on') && typeof v === 'function') e.addEventListener(k.slice(2), v);
    else if (k === 'class') e.className = v;
    else if (k === 'style') e.style.cssText = v;
    else if (v === true) e.setAttribute(k, '');
    else if (v !== false && v != null) e.setAttribute(k, v);
  }
  for (const c of kids.flat()) if (c != null && c !== false) e.append(c.nodeType ? c : document.createTextNode(c));
  return e;
}

let toastT;
function toast(msg, ms = 2200) {
  const t = $('#toast'); t.textContent = msg; t.classList.add('on');
  clearTimeout(toastT); toastT = setTimeout(() => t.classList.remove('on'), ms);
}

const editor = new Editor($('#viewport'), $('#c'));
window.gsEditor = editor;
let projectId = null, game = null, tab = 'add';

// ---------------- persistence ----------------
let saveTimer = null;
function scheduleSave() {
  $('#saveState').textContent = '● unsaved';
  clearTimeout(saveTimer); saveTimer = setTimeout(saveNow, 1200);
}
async function saveNow() {
  clearTimeout(saveTimer);
  if (!projectId || game) return;
  editor.saveCam();
  try {
    await store.put(projectId, editor.project, editor.thumbnail());
    localStorage.setItem('gs.current', projectId);
    $('#saveState').textContent = '✓ saved';
  } catch (e) {
    $('#saveState').textContent = '⚠ save failed';
    console.error(e);
  }
}

async function openProject(p, id = uid()) {
  if (projectId) await saveNow();
  projectId = id;
  p.assets = p.assets || {};
  normalizeProject(p);
  await editor.load(p);
  $('#projName').value = p.name;
  localStorage.setItem('gs.current', id);
  renderAll();
  await saveNow();
}

// ---------------- tabs / dock ----------------
function setTab(t) {
  tab = t;
  $$('#tabs [data-tab]').forEach((b) => b.classList.toggle('on', b.dataset.tab === t));
  $$('.panel').forEach((p) => p.classList.toggle('on', p.id === 'tab-' + t));
  app.classList.remove('collapsed');
  $('#dockToggle').textContent = '▾';
  renderTab();
}
$$('#tabs [data-tab]').forEach((b) => b.addEventListener('click', () => setTab(b.dataset.tab)));
$('#dockToggle').addEventListener('click', () => {
  app.classList.toggle('collapsed');
  $('#dockToggle').textContent = app.classList.contains('collapsed') ? '▴' : '▾';
});

function renderAll() { renderTab(); updateTop(); }
function renderTab() {
  if (tab === 'add') renderAdd();
  if (tab === 'scene') renderTree();
  if (tab === 'props') renderInspector();
  if (tab === 'world') renderWorld();
  if (tab === 'ai') renderAI();
}
function updateTop() {
  $('#btnUndo').disabled = !editor.undoStack.length;
  $('#btnRedo').disabled = !editor.redoStack.length;
  const d = editor.sel;
  $('#selLabel').textContent = d ? `${TYPE_INFO[d.type]?.icon || ''} ${d.name}` : '';
}

// ---------------- toolbar ----------------
$$('#tools [data-mode]').forEach((b) => b.addEventListener('click', () => {
  editor.setMode(b.dataset.mode);
  $$('#tools [data-mode]').forEach((x) => x.classList.toggle('on', x === b));
}));
$('#tSnap').addEventListener('click', (e) => { editor.setSnap(!editor.snap); e.currentTarget.classList.toggle('on', editor.snap); toast(editor.snap ? 'Snap ON (0.5 / 15°)' : 'Snap OFF'); });
let local = false;
$('#tSpace').addEventListener('click', (e) => { local = !local; editor.setSpace(local ? 'local' : 'world'); e.currentTarget.classList.toggle('on', local); toast(local ? 'Local axes' : 'World axes'); });
$('#tFocus').addEventListener('click', () => editor.focus());
$('#tDup').addEventListener('click', () => editor.sel ? editor.duplicate() : toast('Pehle koi object select karo'));
$('#tDel').addEventListener('click', () => editor.sel ? editor.remove() : toast('Pehle koi object select karo'));
$('#btnUndo').addEventListener('click', () => editor.undo());
$('#btnRedo').addEventListener('click', () => editor.redo());
$('#projName').addEventListener('change', (e) => { editor.project.name = e.target.value.trim() || 'My Game'; scheduleSave(); });
$('#btnPlay').addEventListener('click', () => play(false));
$('#btnMenu').addEventListener('click', () => openMenu());

window.addEventListener('keydown', (e) => {
  if (game || /INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName)) return;
  const k = e.key.toLowerCase();
  if ((e.ctrlKey || e.metaKey) && k === 'z') { e.preventDefault(); e.shiftKey ? editor.redo() : editor.undo(); }
  else if ((e.ctrlKey || e.metaKey) && k === 'y') { e.preventDefault(); editor.redo(); }
  else if ((e.ctrlKey || e.metaKey) && k === 'd') { e.preventDefault(); editor.duplicate(); }
  else if ((e.ctrlKey || e.metaKey) && k === 's') { e.preventDefault(); saveNow(); }
  else if (k === 'delete' || k === 'backspace') editor.remove();
  else if (k === 'w') $('#tools [data-mode=translate]').click();
  else if (k === 'e') $('#tools [data-mode=rotate]').click();
  else if (k === 'r') $('#tools [data-mode=scale]').click();
  else if (k === 'f') editor.focus();
});

editor.addEventListener('select', () => {
  updateTop();
  if (tab === 'props' || tab === 'scene') renderTab();
  else if (editor.sel && tab === 'add' && justAdded) { justAdded = false; }
});
editor.addEventListener('live', () => syncTransformInputs());
editor.addEventListener('change', (e) => {
  updateTop(); scheduleSave();
  const structural = ['history', 'add', 'delete', 'duplicate', 'parent', 'order'].includes(e.detail);
  if (tab === 'scene' || (tab === 'props' && structural) || (tab === 'world' && e.detail === 'history')) renderTab();
  else if (tab === 'props') syncTransformInputs();
});
editor.addEventListener('camera', () => scheduleSave());

// ---------------- ADD panel ----------------
let justAdded = false;
const GAME_OBJECTS = [
  { icon: '🏃', label: 'Player', type: 'capsule', extra: { name: 'Player', pos: [0, 1, 0], mat: { color: '#ff7a59' }, beh: { player: { speed: 6, jump: 9, camDist: 8, cam: 'third' } } } },
  { icon: '🪙', label: 'Coin', type: 'torus', extra: { name: 'Coin', pos: [0, 1, 0], scale: [0.8, 0.8, 0.8], tags: 'coin', mat: { color: '#ffcc33', metal: 1, rough: 0.25, emissive: '#ff9900', emissiveI: 0.35 }, beh: { collect: { points: 1 }, rotate: { x: 0, y: 140, z: 0 } } } },
  { icon: '👾', label: 'Smart Enemy', type: 'sphere', extra: { name: 'Enemy', pos: [0, 0.5, 0], mat: { color: '#7c3aed' }, beh: { ai: { mode: 'enemy', speed: 2, chase: 4, sight: 10, radius: 6, shoot: false }, hazard: {} } } },
  { icon: '🔫', label: 'Shooter Enemy', type: 'capsule', extra: { name: 'Shooter', pos: [0, 0.75, 0], mat: { color: '#dc2626' }, beh: { ai: { mode: 'guard', speed: 2, chase: 3, sight: 14, radius: 4, shoot: true, rate: 1.5, bullet: 10, keep: 7 }, hazard: {} } } },
  { icon: '💂', label: 'Guard', type: 'box', extra: { name: 'Guard', pos: [0, 0.75, 0], scale: [0.8, 1.5, 0.8], mat: { color: '#0f766e' }, beh: { ai: { mode: 'guard', speed: 2, chase: 4.5, sight: 8, radius: 4 }, hazard: {} } } },
  { icon: '🧑‍🌾', label: 'Talking NPC', type: 'capsule', extra: { name: 'Villager', pos: [0, 0.75, 0], mat: { color: '#eab308' }, beh: { ai: { mode: 'npc', speed: 1.2, radius: 5, say: 'Namaste! Coins jama karo aur 💎 tak pahucho.', talk: 3 } } } },
  { icon: '🏁', label: 'Goal', type: 'icosa', extra: { name: 'Goal', pos: [0, 1, 0], scale: [1.2, 1.2, 1.2], mat: { color: '#38bdf8', emissive: '#0ea5e9', emissiveI: 0.8, rough: 0.1 }, beh: { goal: { text: 'Level Complete! 🏆' }, rotate: { x: 0, y: 90, z: 0 } } } },
  { icon: '🟫', label: 'Platform', type: 'box', extra: { name: 'Platform', pos: [0, 1, 0], scale: [3, 0.4, 3], mat: { color: '#d8c49a' }, physics: { body: 'static' } } },
  { icon: '↔️', label: 'Moving Platform', type: 'box', extra: { name: 'Moving Platform', pos: [0, 1.5, 0], scale: [3, 0.4, 3], mat: { color: '#8ecae6' }, physics: { body: 'static' }, beh: { move: { axis: 'x', dist: 3, speed: 2 } } } },
  { icon: '🔥', label: 'Lava / Spikes', type: 'box', extra: { name: 'Lava', pos: [0, 0.05, 0], scale: [3, 0.1, 3], mat: { color: '#f97316', emissive: '#ea580c', emissiveI: 1.2 }, physics: { body: 'static' }, beh: { hazard: {} } } },
  { icon: '🦘', label: 'Bounce Pad', type: 'cylinder', extra: { name: 'Bounce Pad', pos: [0, 0.1, 0], scale: [2, 0.2, 2], mat: { color: '#22d3ee', emissive: '#0891b2', emissiveI: 0.6 }, physics: { body: 'static' }, beh: { bounce: { power: 16 } } } },
  { icon: '📦', label: 'Physics Crate', type: 'box', extra: { name: 'Crate', pos: [0, 2, 0], mat: { color: '#b08968' }, physics: { body: 'dynamic', mass: 1 } } },
  { icon: '🏀', label: 'Physics Ball', type: 'sphere', extra: { name: 'Ball', pos: [0, 3, 0], mat: { color: '#f97316' }, physics: { body: 'dynamic', mass: 1, bounce: 0.7 } } },
  { icon: '🔫', label: 'Gun Player', type: 'capsule', extra: { name: 'Player', pos: [0, 1, 0], mat: { color: '#0ea5e9' }, beh: { player: { speed: 6, jump: 9, camDist: 8, cam: 'third', gun: true, fireRate: 0.25, damage: 1, ammo: 0 } } } },
  { icon: '🏎', label: 'Race Car', lib: 'Car', group: { beh: { vehicle: { speed: 20, accel: 11, turn: 2.2, grip: 0.85, camDist: 9 } } } },
  { icon: '🎯', label: 'Target / Destructible', type: 'box', extra: { name: 'Target', pos: [0, 0.6, 0], scale: [1.2, 1.2, 1.2], mat: { color: '#f43f5e' }, physics: { body: 'static' }, beh: { health: { hp: 3, score: 10, bar: true } } } },
  { icon: '❤️', label: 'Health Pack', type: 'box', extra: { name: 'Health Pack', pos: [0, 0.5, 0], scale: [0.6, 0.6, 0.6], mat: { color: '#ef4444', emissive: '#b91c1c', emissiveI: 0.5 }, beh: { pickup: { kind: 'health', amount: 30 }, rotate: { x: 0, y: 90, z: 0 } } } },
  { icon: '🧰', label: 'Ammo Box', type: 'box', extra: { name: 'Ammo', pos: [0, 0.4, 0], scale: [0.7, 0.45, 0.45], mat: { color: '#65a30d' }, beh: { pickup: { kind: 'ammo', amount: 15 }, rotate: { x: 0, y: 90, z: 0 } } } },
  { icon: '⚡', label: 'Speed Boost', type: 'icosa', extra: { name: 'Speed Boost', pos: [0, 0.8, 0], scale: [0.6, 0.6, 0.6], mat: { color: '#facc15', emissive: '#eab308', emissiveI: 1 }, beh: { pickup: { kind: 'speed', amount: 6 }, rotate: { x: 0, y: 120, z: 0 } } } },
  { icon: '🛡', label: 'Shield', type: 'sphere', extra: { name: 'Shield', pos: [0, 0.8, 0], scale: [0.6, 0.6, 0.6], mat: { color: '#38bdf8', emissive: '#0284c7', emissiveI: 0.8, opacity: 0.8 }, beh: { pickup: { kind: 'shield', amount: 6 } } } },
  { icon: '🎥', label: 'Camera', type: 'camera', extra: {} },
  { icon: '🔤', label: '3D Text', type: 'text', extra: {} },
  { icon: '✚', label: 'Empty', type: 'empty', extra: {} },
];

async function addThing(type, extra) {
  const d = await editor.add(type, clone(extra || {}));
  justAdded = true;
  toast(`${TYPE_INFO[type]?.icon || ''} ${d.name} add ho gaya`);
  return d;
}

async function addLibrary(it, groupExtra) {
  let kids = it.make();
  if (groupExtra?.beh?.vehicle) kids = kids.map((k) => ({ ...k, physics: { ...k.physics, body: 'none' } })); // the car body moves as one
  const g = await editor.addGroup(groupExtra?.name || it.label, kids);
  if (groupExtra) { Object.assign(g, clone(groupExtra), { name: g.name }); editor.refresh(g.id, true); }
  justAdded = true;
  toast(`${it.icon} ${g.name} add ho gaya · dubara tap = part select`);
}

const FX_TILES = [['fire', '🔥', 'Fire'], ['smoke', '💨', 'Smoke'], ['sparkle', '✨', 'Sparkle'], ['magic', '🔮', 'Magic'], ['fountain', '⛲', 'Fountain'], ['explosion', '💥', 'Explosion'], ['rain', '🌧', 'Rain area'], ['snow', '❄️', 'Snow area'], ['dust', '🌫', 'Dust']];
let libCat = localStorage.getItem('gs.libCat') || 'Nature';

function renderAdd() {
  const p = $('#tab-add'); p.innerHTML = '';
  const tile = (icon, label, fn) => h('button', { class: 'tile', onclick: fn }, h('b', {}, icon), label);
  const cats = [...new Set(LIBRARY.map((l) => l.cat || 'Other'))];
  const libGrid = h('div', { class: 'grid' });
  const drawLib = () => { libGrid.innerHTML = ''; LIBRARY.filter((l) => (l.cat || 'Other') === libCat).forEach((it) => libGrid.append(tile(it.icon, it.label, () => addLibrary(it)))); };
  const catBar = h('div', { class: 'chips-row' }, cats.map((c) => h('button', { class: 'chip' + (c === libCat ? ' on' : ''), onclick: (e) => { libCat = c; localStorage.setItem('gs.libCat', c); $$('.chips-row .chip', p).forEach((x) => x.classList.toggle('on', x === e.currentTarget)); drawLib(); } }, c)));
  drawLib();
  p.append(
    h('h4', {}, '3D Shapes'),
    h('div', { class: 'grid' }, SHAPES.map((t) => tile(TYPE_INFO[t].icon, TYPE_INFO[t].label, () => addThing(t)))),
    h('h4', {}, 'Game Objects (ready behaviours)'),
    h('div', { class: 'grid' }, GAME_OBJECTS.map((g) => tile(g.icon, g.label, () => (g.lib ? addLibrary(LIBRARY.find((l) => l.label === g.lib), { name: g.label, ...g.group }) : addThing(g.type, g.extra))))),
    h('h4', {}, `📚 Model Library (${LIBRARY.length} models, har part customize ho sakta hai)`),
    catBar, libGrid,
    h('h4', {}, '⛰ Terrain · ✨ Effects · 🔊 Sound'),
    h('div', { class: 'grid' },
      tile('⛰', 'Terrain (hills)', async () => { const d = await addThing('terrain', { pos: [0, 0, 0] }); generateTerrain(d.terrain, 'hills', 5); editor.refresh(d.id, true); setTab('props'); }),
      tile('🏝', 'Island terrain', async () => { const d = await addThing('terrain', { pos: [0, 0, 0], name: 'Island' }); generateTerrain(d.terrain, 'island', 6); editor.refresh(d.id, true); }),
      ...FX_TILES.map(([k, icon, label]) => tile(icon, label, () => addThing('particles', { name: label, fx: { ...FX_PRESETS[k], preset: k, on: true }, pos: [0, k === 'rain' || k === 'snow' ? 0 : 0.5, 0] }))),
      tile('🔊', 'Sound Source', () => addThing('audio'))),
    h('h4', {}, 'Lights'),
    h('div', { class: 'grid' }, LIGHTS.map((t) => tile(TYPE_INFO[t].icon, TYPE_INFO[t].label, () => addThing(t)))),
    h('h4', {}, 'Import'),
    h('div', { class: 'grid' },
      tile('📥', 'Any 3D model (GLB, GLTF, FBX, OBJ, DAE, STL, PLY, 3DS, 3MF, ZIP)', importModel),
      tile('🎵', 'Sound / music file (MP3, WAV, OGG)', async () => { const id = await pickAudioAsset(); if (id) toast('🎵 Sound add ho gaya: World → 🔊 Sound mein use karo'); }),
      tile('🗂', 'Open project file', importProject)),
  );
  const myLib = h('div', { class: 'grid' });
  p.append(h('h4', {}, '⭐ My Library (saved models)'), myLib);
  prefabs.list().then((items) => {
    if (!items.length) { myLib.replaceWith(h('div', { class: 'muted' }, 'Koi object customize karke Props → "⭐ Save to My Library" dabao, wo yahan aayega aur har project mein use ho sakega.')); return; }
    for (const it of items) {
      const t = tile(it.thumb ? h('img', { src: it.thumb, style: 'width:56px;height:36px;object-fit:cover;border-radius:6px' }) : '⭐', it.name, () => placePrefab(it.id));
      t.style.position = 'relative';
      t.append(h('span', { style: 'position:absolute;top:2px;right:6px;font-size:14px;opacity:.7', onclick: async (e) => {
        e.stopPropagation(); if (!confirm(`"${it.name}" library se hatayein?`)) return; await prefabs.del(it.id); renderAdd();
      } }, '✕'));
      myLib.append(t);
    }
  });
  const models = Object.entries(editor.project.assets).filter(([, a]) => a.kind === 'model');
  if (models.length) {
    p.append(h('h4', {}, 'My Models'), h('div', { class: 'grid' }, models.map(([id, a]) =>
      tile('📦', a.name, () => addThing('model', { name: a.name.replace(/\.[^.]+$/, ''), asset: id, pos: [0, 0, 0] })))));
  }
}

async function importModel() {
  const files = await pickFiles(ACCEPT, true);
  if (!files.length) return;
  const isMain = (f) => [...MODEL_EXT, 'zip'].includes(f.name.split('.').pop().toLowerCase());
  const mains = files.filter(isMain), extras = files.filter((f) => !isMain(f));
  if (!mains.length) { toast('❌ Koi 3D model file nahi chuni (.glb .fbx .obj .zip …)'); return; }
  // one model + its resources, or several independent models
  const sets = mains.length === 1 ? [files] : mains.map((m) => [m, ...extras]);
  for (const set of sets) {
    const label = set.find(isMain).name;
    toast('⏳ ' + label + ' load ho raha hai…', 20000);
    try {
      const res = await importFiles(set);
      const id = uid();
      editor.project.assets[id] = { kind: 'model', name: res.name + '.glb', ext: 'glb', data: bufToB64(res.glb) };
      const m = await editor.lib.model(id);
      if (!m) { delete editor.project.assets[id]; editor.lib.forget(id); throw new Error('convert fail'); }
      await addThing('model', { name: res.name, asset: id, pos: [0, 0, 0] });
      toast(`✓ ${res.name}: ${res.parts} parts${res.clips ? `, ${res.clips} animations` : ''} · Props mein customize karo`, 3500);
      setTab('props');
    } catch (e) {
      console.error(e);
      toast('❌ ' + label + ': ' + (e.message || e), 4500);
    }
  }
}

async function placePrefab(id) {
  const pf = await prefabs.get(id); if (!pf) return;
  Object.assign(editor.project.assets, pf.assets || {});
  const top = pf.entities.find((e) => !e.parent || !pf.entities.some((x) => x.id === e.parent));
  if (pf.entities.length === 1) {
    const { id: _i, parent: _p, ...rest } = clone(top);
    const t = editor.orbit.target;
    rest.pos = [Math.round(t.x * 2) / 2, top.pos[1], Math.round(t.z * 2) / 2];
    await addThing(top.type, rest);
  } else {
    const kids = pf.entities.filter((e) => e !== top).map((e) => (e.parent === top.id ? { ...e, parent: null } : e));
    await editor.addGroup(pf.name, kids);
    const g = editor.sel; if (g) { g.rot = top.rot; g.scale = top.scale; editor.refresh(g.id, true); }
  }
  toast('⭐ ' + pf.name + ' add ho gaya');
}

// Pick an image, downscale it and store it as a project asset; returns the asset id.
async function pickImageAsset() {
  const [f] = await pickFiles('image/*'); if (!f) return null;
  const url = URL.createObjectURL(f);
  const img = await new Promise((res, rej) => { const i = new Image(); i.onload = () => res(i); i.onerror = rej; i.src = url; });
  const k = Math.min(1, 1024 / Math.max(img.width, img.height));
  const c = document.createElement('canvas'); c.width = Math.round(img.width * k); c.height = Math.round(img.height * k);
  c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
  URL.revokeObjectURL(url);
  const mime = f.type === 'image/png' ? 'image/png' : 'image/jpeg';
  const id = uid();
  editor.project.assets[id] = { kind: 'image', name: f.name, mime, data: c.toDataURL(mime, 0.85).split(',')[1] };
  return id;
}

// Pick a sound file and keep it in the project (base64). Returns the asset id.
async function pickAudioAsset() {
  const [f] = await pickFiles('audio/*,.mp3,.wav,.ogg,.m4a'); if (!f) return null;
  if (f.size > 8 * 1024 * 1024) { toast('❌ File bahut badi hai (8 MB max). Chhota MP3 lo.'); return null; }
  const buf = await f.arrayBuffer();
  const id = uid();
  editor.project.assets[id] = { kind: 'audio', name: f.name, mime: f.type || 'audio/mpeg', data: bufToB64(buf) };
  scheduleSave();
  return id;
}
const audioAssets = () => Object.entries(editor.project.assets).filter(([, a]) => a.kind === 'audio');

async function importTexture(d) {
  const id = await pickImageAsset(); if (!id) return;
  d.mat.map = id;
  if (d.mat.color === '#7aa2ff') d.mat.color = '#ffffff';
  editor.refresh(d.id, true);
  renderInspector();
}

// ---------------- SCENE tree ----------------
function renderTree() {
  const p = $('#tab-scene'); p.innerHTML = '';
  const ents = editor.project.entities, P = editor.project;
  if (P.levels && P.levels.length > 1) {
    const ls = h('select', { style: 'flex:1' }, P.levels.map((l, i) => h('option', { value: i, selected: i === P.level }, `🗺 ${i + 1}. ${l.name}`)));
    ls.addEventListener('change', () => switchLevel(+ls.value));
    p.append(h('div', { class: 'row', style: 'margin:6px 8px' }, ls));
  }
  if (!ents.length) { p.append(h('div', { class: 'empty' }, 'Scene khali hai. ➕ Add tab se objects daalo.')); return; }
  const kids = new Map();
  for (const e of ents) { const k = e.parent && ents.some((x) => x.id === e.parent) ? e.parent : null; if (!kids.has(k)) kids.set(k, []); kids.get(k).push(e); }
  const ul = h('ul', { class: 'tree' });
  const walk = (parent, depth) => {
    for (const e of kids.get(parent) || []) {
      const li = h('li', { class: 'node' + (e.id === editor.selected ? ' sel' : '') + (e.visible === false ? ' hidden' : ''), style: `padding-left:${8 + depth * 18}px` },
        h('span', {}, TYPE_INFO[e.type]?.icon || '•'),
        h('span', { class: 'nm' }, e.name, behBadges(e)),
        h('button', { class: 'eye', title: 'Show/Hide', onclick: (ev) => { ev.stopPropagation(); e.visible = e.visible === false; editor.refresh(e.id, true); } }, e.visible === false ? '🙈' : '👁'));
      li.addEventListener('click', () => { editor.select(e.id); });
      li.addEventListener('dblclick', () => { editor.select(e.id); editor.focus(); });
      ul.append(li);
      walk(e.id, depth + 1);
    }
  };
  walk(null, 0);
  p.append(ul);
  if (editor.sel) {
    p.append(h('div', { class: 'btns' },
      h('button', { class: 'btn small', onclick: () => editor.moveInList(editor.selected, -1) }, '▲ Up'),
      h('button', { class: 'btn small', onclick: () => editor.moveInList(editor.selected, 1) }, '▼ Down'),
      h('button', { class: 'btn small', onclick: () => editor.focus() }, '🎯 Focus'),
      h('button', { class: 'btn small', onclick: () => setTab('props') }, '🔧 Edit'),
      h('button', { class: 'btn small', onclick: () => editor.duplicate() }, '⧉ Duplicate'),
      h('button', { class: 'btn small danger', onclick: () => editor.remove() }, '🗑 Delete')));
  }
  p.append(h('div', { class: 'muted', style: 'margin-top:8px' }, `${ents.length} objects · double-tap = focus`));
}
function behBadges(e) {
  const b = e.beh || {}; const s = [];
  if (b.player) s.push('🏃'); if (b.collect) s.push('⭐'); if (b.hazard) s.push('☠️'); if (b.goal) s.push('🏁');
  if (b.move) s.push('↔'); if (b.rotate) s.push('🔄'); if (b.follow) s.push('👾'); if (b.bounce) s.push('🦘');
  if (b.vehicle) s.push('🚗'); if (b.ai) s.push('🧠'); if (b.health) s.push('❤️'); if (b.pickup) s.push('🎁');
  if (e.physics && e.physics.body !== 'none') s.push(e.physics.body === 'dynamic' ? '⚙️' : '🧱');
  if (e.script && e.script.trim()) s.push('📜');
  return s.length ? '  ' + s.join('') : '';
}

// ---------------- inspector widgets ----------------
let tfInputs = null;
const commit = (d) => editor.refresh(d.id, true);
const live = (d) => editor.refresh(d.id, false);

function row(label, ...ctl) { return h('div', { class: 'row' }, h('label', {}, label), h('div', { class: 'ctl' }, ...ctl)); }
function sec(title, open, ...kids) { return h('details', { class: 'sec', open }, h('summary', {}, title), ...kids); }

function numIn(obj, key, d, { step = 0.1, min, max, idx, onset } = {}) {
  const get = () => (idx != null ? obj[key][idx] : obj[key]);
  const i = h('input', { type: 'number', step, inputmode: 'decimal', min, max, value: +(+get()).toFixed(3) });
  i.addEventListener('input', () => {
    const v = parseFloat(i.value); if (!isFinite(v)) return;
    if (idx != null) obj[key][idx] = v; else obj[key] = v;
    onset ? onset(v) : live(d);
  });
  i.addEventListener('change', () => commit(d));
  i._sync = () => { if (document.activeElement !== i) i.value = +(+get()).toFixed(3); };
  return i;
}
function vecIn(obj, key, d, step) {
  const a = [0, 1, 2].map((idx) => numIn(obj, key, d, { step, idx }));
  return h('div', { class: 'vec' }, a);
}
function rangeIn(obj, key, d, min, max, step = 0.01) {
  const val = h('span', { class: 'val' }, (+obj[key]).toFixed(2));
  const r = h('input', { type: 'range', min, max, step, value: obj[key] });
  r.addEventListener('input', () => { obj[key] = parseFloat(r.value); val.textContent = (+r.value).toFixed(2); live(d); });
  r.addEventListener('change', () => commit(d));
  return [r, val];
}
function colorIn(obj, key, d) {
  const c = h('input', { type: 'color', value: obj[key] });
  c.addEventListener('input', () => { obj[key] = c.value; live(d); });
  c.addEventListener('change', () => commit(d));
  return c;
}
function checkIn(obj, key, d, after) {
  const c = h('input', { type: 'checkbox' }); c.checked = !!obj[key];
  c.addEventListener('change', () => { obj[key] = c.checked; commit(d); after && after(); });
  return c;
}
function selectIn(obj, key, d, opts, after) {
  const s = h('select', {}, opts.map(([v, l]) => h('option', { value: v, selected: obj[key] === v }, l)));
  s.addEventListener('change', () => { obj[key] = s.value; commit(d); after && after(); });
  return s;
}
function textIn(obj, key, d, after) {
  const t = h('input', { type: 'text', value: obj[key] ?? '' });
  t.addEventListener('input', () => { obj[key] = t.value; live(d); after && after(); });
  t.addEventListener('change', () => commit(d));
  return t;
}

function syncTransformInputs() {
  if (!tfInputs) return;
  tfInputs.forEach((i) => i._sync());
  updateTop();
}

const BEHAVIOURS = [
  { key: 'player', title: '🏃 Player Controller', def: { speed: 6, jump: 9, camDist: 8, cam: 'third' }, desc: 'Joystick se chalega, ⤒ se jump. Camera iske peeche rahega. Gun on karo to 🔫 button se goli chalegi.',
    fields: [['speed', 'Speed', 0.5], ['jump', 'Jump', 0.5], ['camDist', 'Cam distance', 0.5], ['cam', 'Camera', [['third', '3rd person'], ['first', '1st person']]],
      ['doubleJump', 'Double jump', 'bool'], ['gun', 'Has gun 🔫', 'bool'], ['fireRate', 'Sec per shot', 0.05], ['damage', 'Gun damage', 1], ['ammo', 'Ammo (0 = ∞)', 5],
      ['runner', 'Endless runner', 'bool'], ['runSpeed', 'Runner speed', 0.5], ['speedUp', 'Speed up / sec', 0.05]] },
  { key: 'vehicle', title: '🚗 Vehicle (Car)', def: { speed: 18, accel: 10, turn: 2.2, grip: 0.85, camDist: 9 }, desc: 'Joystick upar = gas, neeche = brake/reverse, ⛔ = handbrake drift, 🔥 = boost. Player Controller off rakho.',
    fields: [['speed', 'Top speed', 1], ['accel', 'Acceleration', 0.5], ['turn', 'Steering', 0.1], ['grip', 'Grip (0-1)', 0.05], ['camDist', 'Cam distance', 0.5]] },
  { key: 'rotate', title: '🔄 Rotate', def: { x: 0, y: 90, z: 0 }, desc: 'Degree per second', fields: [['x', 'X °/s', 5], ['y', 'Y °/s', 5], ['z', 'Z °/s', 5]] },
  { key: 'move', title: '↔️ Move back & forth', def: { axis: 'x', dist: 3, speed: 2 }, desc: 'Moving platform / door',
    fields: [['axis', 'Axis', [['x', 'X'], ['y', 'Y (up)'], ['z', 'Z']]], ['dist', 'Distance', 0.5], ['speed', 'Speed', 0.5]] },
  { key: 'follow', title: '👾 Chase player', def: { speed: 2.2, range: 9 }, desc: 'Player paas aaye to uske peeche bhaagega', fields: [['speed', 'Speed', 0.2], ['range', 'Range', 1]] },
  { key: 'collect', title: '⭐ Collectible', def: { points: 1 }, desc: 'Player chhue to gayab + score. Goal na ho to sab collect = win', fields: [['points', 'Points', 1]] },
  { key: 'pickup', title: '🎁 Pickup / Power-up', def: { kind: 'health', amount: 30 }, desc: 'Chhoone par power milega aur gayab ho jayega.',
    fields: [['kind', 'Type', [['health', '❤️ Health'], ['life', '💗 Extra life'], ['ammo', '🔫 Ammo'], ['speed', '⚡ Speed boost'], ['jump', '🦘 Super jump'], ['shield', '🛡 Shield'], ['points', '⭐ Points']]], ['amount', 'Amount / seconds', 1]] },
  { key: 'health', title: '❤️ Health (can be destroyed)', def: { hp: 3, score: 5, bar: true }, desc: 'Player ki goli se damage hoga. 0 hone par phat jayega aur score milega. Sab enemy khatam = jeet (agar goal nahi hai).',
    fields: [['hp', 'Health', 1], ['score', 'Score on kill', 1], ['bar', 'Show health bar', 'bool']] },
  { key: 'hazard', title: '☠️ Hazard', def: { damage: 25 }, desc: 'Chhoone par damage. World mein Player HP 0 ho to seedha 1 life jaayegi.', fields: [['damage', 'Damage', 5]] },
  { key: 'goal', title: '🏁 Goal / Finish', def: { text: 'Level Complete! 🏆' }, desc: 'Chhoone par jeet (agla level ho to wahan jaayenge)', fields: [['text', 'Win text', 'text']] },
  { key: 'bounce', title: '🦘 Bounce pad', def: { power: 16 }, desc: 'Player ko upar uchhaalta hai', fields: [['power', 'Power', 1]] },
  { key: 'ai', title: '🧠 Smart AI (Enemy / NPC)', def: { mode: 'enemy', speed: 2, chase: 4, sight: 10, radius: 6, shoot: false, rate: 1.5, bullet: 10, keep: 6, jump: false, say: '', talk: 3, alert: 12, damage: 10 },
    desc: 'Enemy: ghoomta hai, player dikhe to peecha + doston ko bulata hai. Guard: rakhwali. Wander: ghoomna. NPC: baat karta hai. Deewar ke peeche ho to rasta (pathfinding) dhoondhta hai.',
    fields: [['mode', 'Type', [['enemy', '👾 Enemy (patrol + chase)'], ['guard', '💂 Guard'], ['wander', '🚶 Wander'], ['npc', '💬 Talking NPC']]],
      ['speed', 'Walk speed', 0.5], ['chase', 'Chase speed', 0.5], ['sight', 'Sight range', 1], ['radius', 'Roam radius', 1],
      ['shoot', 'Shoot bullets', 'bool'], ['rate', 'Fire every s', 0.1], ['bullet', 'Bullet speed', 1], ['damage', 'Bullet damage', 1], ['keep', 'Keep distance', 0.5],
      ['alert', 'Call friends within', 1], ['path', 'Pathfinding', 'booltrue'],
      ['jump', 'Jump obstacles', 'bool'], ['say', 'NPC dialogue', 'longtext'], ['talk', 'Talk range', 0.5]],
    help: 'Dialogue: har line ek baat. Choice: "? Haan => 3 ; Nahi => end" (=> line number). Action: "! score 10", "! heal", "! win", "! open Door", "! next".' },
];

const SCRIPT_TEMPLATE = `// Runs once when the game starts
function start() {
  // obj.vars.speed = 2;
}

// Runs every frame. dt = seconds since last frame
function update(dt) {
  // obj.object.rotation.y += dt;
  // if (game.input.actionPressed) game.message('B dabaya!');
}

// Called when this object touches another one
function onCollide(other) {
  // if (other.name === 'Player') game.addScore(5);
}

// Called when the player taps this object on screen
function onTap(point) {
  // obj.setColor('#ff0000');
}
`;

const HELP = `SCRIPT API  (JavaScript)

obj  = ye object
  obj.name, obj.position, obj.rotation, obj.object (THREE.Object3D)
  obj.setPosition(x,y,z)   obj.setVelocity(x,y,z)   obj.impulse(x,y,z)
  obj.getVelocity()        obj.setColor('#ff0000')  obj.show(true/false)
  obj.playAnim('Run')      obj.destroy()            obj.distanceTo(other)
  obj.vars  -> apna data rakhne ke liye

game
  game.time, game.dt, game.score, game.lives, game.vars
  game.addScore(n)  game.setScore(n)  game.message('Hi', 2)
  game.win('Jeet gaye')  game.lose('Haar gaye')  game.hurt()  game.respawn()
  game.find('Name')  game.findAll('tag')  game.player
  game.spawn('Name', {x,y,z})  -> us object ki copy banata hai
  game.destroy(handle)   game.sound(freq, duration, 'sine'|'square'|'triangle')
  game.hp  game.ammo  game.level  game.levels  game.nextLevel()  game.gotoLevel(i)
  game.playSound('coin'|'jump'|'explode'|'shoot'|'win'…)  game.music('builtin:action')  game.stopMusic()
  game.effect('explosion'|'fire'|'sparkle'|'magic'|'smoke', obj.position, { burst: 60 })
  game.damage(handle, n)   game.say('Naam', 'line 1\nline 2')
  game.input.axis.x / .y (joystick)   game.input.jump / jumpPressed
  game.input.action / actionPressed (B button, E key)
  game.camera, game.scene, THREE (pura three.js)

Functions jo aap likh sakte ho:
  start()  update(dt)  onCollide(other)  onTap(point)

NPC dialogue (AI behaviour → NPC dialogue box):
  har line ek baat · "? Haan => 3 ; Nahi => end" = choice
  "! score 10" "! heal" "! life" "! ammo" "! win" "! next" "! open Door" "! spawn Coin" = action

Keyboard (PC): WASD/Arrows = move, Space = jump, E = B button (gun / talk)`;

// ---------------- PROPS panel ----------------
function renderInspector() {
  const p = $('#tab-props'); p.innerHTML = ''; tfInputs = null;
  const d = editor.sel;
  if (editor.selected !== openPartOf) { openPart = null; openPartOf = editor.selected; editor.partPick = false; }
  if (!d) { p.append(h('div', { class: 'empty' }, 'Koi object select nahi hai.', h('br'), 'Viewport mein tap karo ya 🌲 Scene se chuno.')); return; }
  const root = editor.map.get(d.id);
  const rerender = () => renderInspector();

  // header
  const name = textIn(d, 'name', d, () => updateTop());
  name.addEventListener('change', () => { if (tab === 'scene') renderTree(); });
  p.append(sec(`${TYPE_INFO[d.type]?.icon || ''} ${TYPE_INFO[d.type]?.label || d.type}`, true,
    row('Name', name),
    row('Tags', textIn(d, 'tags', d)),
    row('Visible', checkIn(d, 'visible', d)),
    row('Parent', parentSelect(d)),
  ));

  // transform
  const pos = vecIn(d, 'pos', d, 0.1), rot = vecIn(d, 'rot', d, 5), scl = vecIn(d, 'scale', d, 0.1);
  tfInputs = [...pos.children, ...rot.children, ...scl.children];
  p.append(sec('📐 Transform', true,
    row('Position', pos), row('Rotation °', rot), row('Scale', scl),
    h('div', { class: 'btns' },
      h('button', { class: 'btn small', onclick: () => { d.pos = [0, d.pos[1], 0]; commit(d); syncTransformInputs(); } }, 'Center'),
      h('button', { class: 'btn small', onclick: () => { d.rot = [0, 0, 0]; commit(d); syncTransformInputs(); } }, 'Reset rot'),
      h('button', { class: 'btn small', onclick: () => { d.scale = [1, 1, 1]; commit(d); syncTransformInputs(); } }, 'Reset scale'),
      h('button', { class: 'btn small', onclick: () => dropToGround(d) }, '⬇ Ground'))));

  // look
  if (d.type === 'text') {
    p.append(sec('🔤 Text', true, row('Text', textIn(d.text, 'value', d)), row('Size', numIn(d.text, 'size', d, { step: 0.1 })), row('Color', colorIn(d.mat, 'color', d))));
  } else if (d.mat) {
    const m = d.mat;
    const texRow = row('Texture',
      m.map ? h('span', { class: 'muted', style: 'flex:1;overflow:hidden;text-overflow:ellipsis' }, editor.project.assets[m.map]?.name || 'image') : h('span', { class: 'muted', style: 'flex:1' }, 'none'),
      h('button', { class: 'btn small', onclick: () => importTexture(d) }, '🖼 Pick'),
      m.map ? h('button', { class: 'btn small', onclick: () => { m.map = null; commit(d); rerender(); } }, '✕') : null);
    p.append(sec('🎨 Material', true,
      row('Color', colorIn(m, 'color', d), h('div', { class: 'sp' }), ...swatches(m, d)),
      row('Metal', ...rangeIn(m, 'metal', d, 0, 1)),
      row('Rough', ...rangeIn(m, 'rough', d, 0, 1)),
      row('Glow', colorIn(m, 'emissive', d), ...rangeIn(m, 'emissiveI', d, 0, 4)),
      row('Opacity', ...rangeIn(m, 'opacity', d, 0, 1)),
      texRow,
      m.map ? row('Tiling', numIn(m, 'repeat', d, { step: 1, min: 1 })) : null,
      row('Wireframe', checkIn(m, 'wire', d), h('label', { class: 'muted', style: 'margin-left:12px' }, 'Flat'), checkIn(m, 'flat', d)),
      row('Shadows', h('span', { class: 'muted' }, 'cast'), checkIn(d.shadow, 'cast', d), h('span', { class: 'muted', style: 'margin-left:10px' }, 'receive'), checkIn(d.shadow, 'receive', d)),
    ));
  } else if (d.type === 'model') {
    const clips = root?.userData.clips || [];
    const sz = root?.userData.size;
    p.append(sec('📦 Model', true,
      row('File', h('span', { class: 'muted' }, editor.project.assets[d.asset]?.name || 'missing')),
      row('Auto size', checkIn(d, 'fit', d), h('span', { class: 'muted' }, d.fit === false && sz ? `original: ${sz.map((n) => +n.toFixed(2)).join(' × ')}` : 'fit in 2 m')),
      clips.length ? row('Animation', selectIn(d, 'anim', d, [['', 'Auto'], ...clips.map((c) => [c.name, c.name])])) : row('Animation', h('span', { class: 'muted' }, 'none')),
      row('Shadows', h('span', { class: 'muted' }, 'cast'), checkIn(d.shadow, 'cast', d), h('span', { class: 'muted', style: 'margin-left:10px' }, 'receive'), checkIn(d.shadow, 'receive', d))));
    modelCustomizer(p, d, root);
  }

  if (d.type === 'terrain') terrainSection(p, d, rerender);
  if (d.type === 'particles') {
    const f = d.fx;
    const applyPreset = () => { const keep = { preset: f.preset, on: f.on }; for (const k of Object.keys(f)) delete f[k]; Object.assign(f, clone(FX_PRESETS[f.preset] || FX_PRESETS.fire), keep); commit(d); rerender(); };
    p.append(sec('✨ Particle Effect', true,
      row('Preset', selectIn(f, 'preset', d, Object.keys(FX_PRESETS).map((k) => [k, k[0].toUpperCase() + k.slice(1)]), applyPreset)),
      row('Playing', checkIn(f, 'on', d)),
      row('Rate /s', numIn(f, 'rate', d, { step: 5, min: 0 })),
      row('Life s', numIn(f, 'life', d, { step: 0.1, min: 0.1 })),
      row('Speed', numIn(f, 'speed', d, { step: 0.1 })),
      row('Spread', ...rangeIn(f, 'spread', d, 0, 1)),
      row('Size', numIn(f, 'size', d, { step: 0.05, min: 0 }), h('span', { class: 'muted' }, '→'), numIn(f, 'endSize', d, { step: 0.05, min: 0 })),
      row('Colors', colorIn(f, 'color', d), h('span', { class: 'muted' }, '→'), colorIn(f, 'color2', d)),
      row('Gravity', numIn(f, 'gravity', d, { step: 0.1 })),
      row('Area', numIn(f, 'area', d, { step: 0.1, min: 0 })),
      row('Opacity', ...rangeIn(f, 'alpha', d, 0, 1)),
      row('Glow (add)', checkIn(f, 'additive', d), h('label', { class: 'muted', style: 'margin-left:12px' }, 'One burst'), checkIn(f, 'burst', d)),
      h('div', { class: 'btns' }, h('button', { class: 'btn small', onclick: () => root?.userData.fx?.burst(Math.max(20, f.rate)) }, '💥 Test burst')),
      h('div', { class: 'muted' }, 'Script se: game.effect(\'explosion\', obj.position)')));
  }
  if (d.type === 'audio') {
    const a = d.audio, list = audioAssets();
    const srcSel = h('select', {},
      h('optgroup', { label: 'Built-in (offline)' }, AMBIENT_LIST.map((k) => h('option', { value: 'b:' + k, selected: !a.asset && a.builtin === k }, k))),
      h('optgroup', { label: 'One-shot' }, SFX_EVENTS.map((k) => h('option', { value: 'b:' + k, selected: !a.asset && a.builtin === k }, k))),
      list.length ? h('optgroup', { label: 'Meri files' }, list.map(([id, as]) => h('option', { value: 'a:' + id, selected: a.asset === id }, as.name))) : null);
    srcSel.addEventListener('change', () => { const [t, v] = [srcSel.value.slice(0, 1), srcSel.value.slice(2)]; if (t === 'a') a.asset = v; else { a.asset = ''; a.builtin = v; } commit(d); });
    p.append(sec('🔊 Sound Source', true,
      row('Sound', srcSel, h('button', { class: 'btn small', onclick: async () => { const id = await pickAudioAsset(); if (id) { a.asset = id; commit(d); rerender(); } } }, '📁')),
      row('Volume', ...rangeIn(a, 'volume', d, 0, 1)),
      row('Range m', numIn(a, 'range', d, { step: 1, min: 1 })),
      row('Loop', checkIn(a, 'loop', d), h('label', { class: 'muted', style: 'margin-left:12px' }, 'Auto start'), checkIn(a, 'auto', d)),
      h('div', { class: 'muted' }, 'Player jitna paas, awaaz utni tez. Script se: game.playSound(\'coin\')')));
  }

  if (d.light) {
    const L = d.light;
    p.append(sec('💡 Light', true,
      row('Color', colorIn(L, 'color', d)),
      row('Intensity', numIn(L, 'intensity', d, { step: 0.1, min: 0 })),
      d.type === 'hemi' ? row('Ground', colorIn(L, 'ground', d)) : null,
      d.type === 'point' || d.type === 'spot' ? row('Range', numIn(L, 'distance', d, { step: 1, min: 0 })) : null,
      d.type === 'spot' ? row('Angle °', numIn(L, 'angle', d, { step: 1, min: 1, max: 89 })) : null,
      d.type === 'spot' ? row('Softness', ...rangeIn(L, 'penumbra', d, 0, 1)) : null,
      d.type !== 'hemi' ? row('Shadow', checkIn(L, 'shadow', d)) : null,
      h('div', { class: 'muted' }, d.type === 'sun' || d.type === 'spot' ? 'Rotate karke direction badlo (arrow dekho).' : '')));
  }
  if (d.type === 'camera') {
    p.append(sec('🎥 Camera', true, row('FOV', numIn(d.cam, 'fov', d, { step: 1, min: 10, max: 120 })),
      h('div', { class: 'muted' }, 'Agar Player nahi hai to game isi camera se dikhega.'),
      h('div', { class: 'btns' }, h('button', { class: 'btn small', onclick: () => { cameraToView(d); } }, '📷 Current view se set karo'))));
  }

  const physical = !LIGHTS.includes(d.type) && !['camera', 'empty', 'particles', 'audio'].includes(d.type);
  if (physical) {
    const ph = d.physics;
    p.append(sec('⚙️ Physics', ph.body !== 'none',
      row('Body', selectIn(ph, 'body', d, [['none', 'None (no collision)'], ['static', 'Static (solid, fixed)'], ['dynamic', 'Dynamic (gravity)'], ['kinematic', 'Kinematic (moved by script)']], rerender)),
      ph.body !== 'none' ? [
        ph.body === 'dynamic' ? row('Mass', numIn(ph, 'mass', d, { step: 0.5, min: 0.01 })) : null,
        row('Friction', ...rangeIn(ph, 'friction', d, 0, 1)),
        row('Bounce', ...rangeIn(ph, 'bounce', d, 0, 1)),
        row('Shape', selectIn(ph, 'shape', d, [['auto', 'Auto'], ['box', 'Box'], ['sphere', 'Sphere'], ['mesh', 'Exact mesh']])),
      ] : h('div', { class: 'muted' }, 'Static = zameen/deewar, Dynamic = girega aur takrayega.')));
  }

  if (d.type !== 'terrain' && (physical || ['empty', 'particles', 'audio'].includes(d.type))) {
    const b = d.beh = d.beh || {};
    const box = sec('🧩 Behaviours', Object.keys(b).length > 0);
    for (const B of BEHAVIOURS) {
      const on = !!b[B.key];
      const cb = h('input', { type: 'checkbox' }); cb.checked = on;
      cb.addEventListener('change', () => {
        if (cb.checked) b[B.key] = clone(B.def); else delete b[B.key];
        if ((B.key === 'player' || B.key === 'vehicle') && cb.checked) for (const e of editor.project.entities) if (e !== d) { if (e.beh?.player) delete e.beh.player; if (e.beh?.vehicle) delete e.beh.vehicle; }
        if (B.key === 'player' && cb.checked) delete b.vehicle; if (B.key === 'vehicle' && cb.checked) delete b.player;
        commit(d); rerender();
      });
      const wrap = h('div', { class: 'beh' }, h('div', { class: 'row' }, cb, h('b', { style: 'flex:1' }, B.title)));
      if (on) {
        wrap.append(h('div', { class: 'muted' }, B.desc));
        if (B.help) wrap.append(h('div', { class: 'muted', style: 'font-size:11px' }, B.help));
        for (const [k, label, kind] of B.fields) {
          if (Array.isArray(kind)) wrap.append(row(label, selectIn(b[B.key], k, d, kind)));
          else if (kind === 'text') wrap.append(row(label, textIn(b[B.key], k, d)));
          else if (kind === 'bool') wrap.append(row(label, checkIn(b[B.key], k, d)));
          else if (kind === 'booltrue') { const o = b[B.key]; const c = h('input', { type: 'checkbox' }); c.checked = o[k] !== false; c.addEventListener('change', () => { o[k] = c.checked; commit(d); }); wrap.append(row(label, c)); }
          else if (kind === 'longtext') { const o = b[B.key]; const t = h('textarea', { class: 'code', rows: 4, style: 'min-height:80px', spellcheck: 'false' }); t.value = o[k] || ''; t.addEventListener('input', () => { o[k] = t.value; }); t.addEventListener('change', () => commit(d)); wrap.append(h('div', { class: 'muted' }, label), t); }
          else wrap.append(row(label, numIn(b[B.key], k, d, { step: kind })));
        }
      }
      box.append(wrap);
    }
    p.append(box);
  }

  // script
  const ta = h('textarea', { class: 'code', spellcheck: 'false', autocapitalize: 'off', autocomplete: 'off', placeholder: '// JavaScript: function update(dt) { ... }' });
  ta.value = d.script || '';
  ta.addEventListener('input', () => { d.script = ta.value; });
  ta.addEventListener('change', () => commit(d));
  ta.addEventListener('keydown', (e) => { if (e.key === 'Tab') { e.preventDefault(); document.execCommand('insertText', false, '  '); } });
  p.append(sec('📜 Script', !!(d.script && d.script.trim()), ta,
    h('div', { class: 'btns' },
      h('button', { class: 'btn small', onclick: () => { if (!ta.value.trim()) { ta.value = SCRIPT_TEMPLATE; d.script = ta.value; commit(d); } } }, '✎ Template'),
      h('button', { class: 'btn small pri', onclick: () => { aiDraft = `"${d.name}" ke liye script likho: `; setTab('ai'); } }, '🤖 AI se likhwao'),
      h('button', { class: 'btn small', onclick: showHelp }, '❓ API help'))));

  p.append(sec('💾 Save / Share', false,
    h('div', { class: 'muted' }, 'Is object (aur iske saare child parts) ko save karo, phir kisi bhi project mein ➕ Add → My Library se daalo.'),
    h('div', { class: 'btns' },
      h('button', { class: 'btn pri', onclick: () => saveToLibrary(d) }, '⭐ Save to My Library'),
      h('button', { class: 'btn', onclick: () => exportGLB(d) }, '⤓ Export as GLB'))));
  p.append(h('div', { class: 'btns' },
    h('button', { class: 'btn', onclick: () => editor.duplicate() }, '⧉ Duplicate'),
    h('button', { class: 'btn danger', onclick: () => editor.remove() }, '🗑 Delete')));
  if (openPart != null) setTimeout(() => $('#partEditor')?.scrollIntoView({ block: 'nearest', behavior: 'smooth' }), 50);
}

// ---------------- terrain ----------------
let terrainGen = { preset: 'hills', height: 6 };
function resampleTerrain(t, newRes) {
  const on = terrainGrid(t), oh = t.heights.slice(), op = t.paint.slice();
  t.res = newRes; t.heights = null; t.paint = null;
  const n = terrainGrid(t);
  for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
    const x = i / (n - 1) * (on - 1), z = j / (n - 1) * (on - 1), x0 = Math.floor(x), z0 = Math.floor(z), x1 = Math.min(on - 1, x0 + 1), z1 = Math.min(on - 1, z0 + 1), fx = x - x0, fz = z - z0;
    const H = (a, b) => oh[b * on + a] || 0;
    t.heights[j * n + i] = Math.round(((H(x0, z0) * (1 - fx) + H(x1, z0) * fx) * (1 - fz) + (H(x0, z1) * (1 - fx) + H(x1, z1) * fx) * fz) * 100) / 100;
    t.paint[j * n + i] = op[Math.round(z) * on + Math.round(x)] || 0;
  }
}
function terrainSection(p, d, rerender) {
  const t = d.terrain; terrainGrid(t);
  const sc = editor.sculpt || { tool: 'raise', size: 4, strength: 0.5, layer: 0 };
  const sculptOn = !!sc.on;
  const tools = [['raise', '⬆ Raise'], ['lower', '⬇ Lower'], ['flatten', '▭ Flatten'], ['smooth', '〰 Smooth'], ['noise', '⛰ Rough'], ['paint', '🖌 Paint']];
  const toolBtns = h('div', { class: 'chips-row' }, tools.map(([k, l]) => h('button', { class: 'chip' + (sc.tool === k ? ' on' : ''), onclick: () => { editor.setSculpt({ tool: k, on: true }); rerender(); } }, l)));
  const layerBtns = h('div', { class: 'chips-row' }, t.colors.map((c, i) => h('button', { class: 'chip' + (sc.layer === i ? ' on' : ''), style: `background:${c};color:#000;min-width:44px`, onclick: () => { editor.setSculpt({ layer: i, tool: 'paint', on: true }); rerender(); } }, ['Grass', 'Dirt', 'Rock', 'Sand'][i])));
  const brushObj = { size: sc.size, strength: sc.strength };
  const sz = numIn(brushObj, 'size', d, { step: 0.5, min: 0.5, onset: (v) => editor.setSculpt({ size: v }) });
  const st = numIn(brushObj, 'strength', d, { step: 0.1, min: 0.05, onset: (v) => editor.setSculpt({ strength: v }) });
  const resSel = h('select', {}, [16, 32, 48, 64, 96, 128].map((r) => h('option', { value: r, selected: t.res === r }, `${r} × ${r}`)));
  resSel.addEventListener('change', () => { resampleTerrain(t, +resSel.value); commit(d); });
  p.append(sec('⛰ Terrain', true,
    h('button', { class: 'btn ' + (sculptOn ? 'danger' : 'pri'), style: 'width:100%', onclick: () => { editor.setSculpt({ on: !sculptOn }); rerender(); toast(sculptOn ? 'Sculpt band' : 'Ungli se terrain par ghisao ✋ (2 ungli = camera)'); } }, sculptOn ? '✋ Sculpt band karo' : '🖌 Sculpt / Paint shuru karo'),
    sculptOn ? [toolBtns, sc.tool === 'paint' ? layerBtns : null, row('Brush size', sz), row('Strength', st)] : null,
    row('Size m', numIn(t, 'size', d, { step: 5, min: 5 })),
    row('Detail', resSel),
    row('Colors', ...t.colors.map((c, i) => { const o = { c }; const ci = colorIn(o, 'c', d); ci.addEventListener('input', () => { t.colors[i] = ci.value; live(d); }); return ci; })),
    row('Rough', ...rangeIn(t, 'rough', d, 0, 1)),
    h('div', { class: 'muted' }, 'Auto generate:'),
    row('Shape', selectIn(terrainGen, 'preset', d, [['hills', '🌄 Hills'], ['mountains', '🏔 Mountains'], ['island', '🏝 Island'], ['valley', '🏞 Valley'], ['crater', '🌋 Crater'], ['flat', '▭ Flat']], () => {})),
    row('Height', numIn(terrainGen, 'height', d, { step: 1, min: 0, onset: () => {} })),
    h('div', { class: 'btns' },
      h('button', { class: 'btn small pri', onclick: () => { generateTerrain(t, terrainGen.preset, terrainGen.height); commit(d); } }, '🎲 Generate'),
      h('button', { class: 'btn small', onclick: () => { autoPaint(t); commit(d); } }, '🎨 Auto paint'),
      h('button', { class: 'btn small', onclick: () => { t.heights = t.heights.map(() => 0); commit(d); } }, '▭ Flatten all'))));
}

// ---------------- model customizer ----------------
let openPart = null, openPartOf = null, partFilter = '';
editor.addEventListener('part', (e) => { openPart = e.detail; openPartOf = editor.selected; setTab('props'); });

function matControls(o, d, key, set) {
  // o: current values; set(key, value, commitNow)
  const c = (k) => { const i = h('input', { type: 'color', value: o[k] }); i.addEventListener('input', () => set(k, i.value)); i.addEventListener('change', () => set(k, i.value, true)); return i; };
  const r = (k, min, max) => {
    const v = h('span', { class: 'val' }, (+o[k]).toFixed(2));
    const i = h('input', { type: 'range', min, max, step: 0.01, value: o[k] });
    i.addEventListener('input', () => { v.textContent = (+i.value).toFixed(2); set(k, +i.value); });
    i.addEventListener('change', () => set(k, +i.value, true));
    return [i, v];
  };
  const texName = typeof o.map === 'string' ? (editor.project.assets[o.map]?.name || 'image') : o.map ? 'original' : 'none';
  const wire = h('input', { type: 'checkbox' }); wire.checked = !!o.wire;
  wire.addEventListener('change', () => set('wire', wire.checked, true));
  return [
    row('Color', c('color'), h('div', { class: 'sp' }), ...['#ffffff', '#ef4444', '#f59e0b', '#22c55e', '#3b82f6', '#111827'].map((col) =>
      h('button', { style: `width:20px;height:20px;border-radius:50%;border:1px solid #fff4;background:${col};padding:0;flex:0 0 20px`, onclick: () => { set('color', col, true); renderInspector(); } }))),
    row('Metal', ...r('metal', 0, 1)),
    row('Rough', ...r('rough', 0, 1)),
    row('Glow', c('emissive'), ...r('emissiveI', 0, 4)),
    row('Opacity', ...r('opacity', 0, 1)),
    row('Texture', h('span', { class: 'muted', style: 'flex:1;overflow:hidden;text-overflow:ellipsis' }, texName),
      h('button', { class: 'btn small', onclick: async () => { const id = await pickImageAsset(); if (id) { set('map', id, true); renderInspector(); } } }, '🖼 Pick'),
      h('button', { class: 'btn small', title: 'Texture hatao', onclick: () => { set('map', null, true); renderInspector(); } }, '✕')),
    typeof o.map === 'string' ? row('Tiling', (() => { const i = h('input', { type: 'number', min: 1, step: 1, value: o.repeat || 1 }); i.addEventListener('change', () => set('repeat', +i.value || 1, true)); return i; })()) : null,
    row('Wireframe', wire),
  ];
}

function modelCustomizer(p, d, root) {
  d.parts = d.parts || {};
  d.mall = d.mall || { on: false, color: '#ffffff', metal: 0, rough: 0.6, emissive: '#000000', emissiveI: 0, opacity: 1, map: null };
  const parts = root?.userData.parts || [];

  // whole-model override
  const onBox = h('input', { type: 'checkbox' }); onBox.checked = !!d.mall.on;
  onBox.addEventListener('change', () => { d.mall.on = onBox.checked; commit(d); renderInspector(); });
  const setAll = (k, v, now) => { d.mall[k] = v; now ? commit(d) : live(d); };
  p.append(sec('🎨 Whole model look', !!d.mall.on,
    row('Override all', onBox, h('span', { class: 'muted' }, 'poore model pe ek hi look')),
    d.mall.on ? matControls(d.mall, d, 'mall', setAll) : null));

  // parts
  const box = sec(`🧩 Parts (${parts.length})`, openPart != null || parts.length <= 12);
  const pick = h('button', { class: 'btn small' + (editor.partPick ? ' pri' : '') , onclick: () => {
    editor.partPick = !editor.partPick; openPartOf = editor.selected;
    toast(editor.partPick ? '👆 Ab model pe tap karo: jo part tap karoge wo khulega' : 'Part pick OFF'); renderInspector();
  } }, editor.partPick ? '👆 Tap-to-pick: ON' : '👆 Tap model to pick part');
  box.append(h('div', { class: 'btns' }, pick,
    h('button', { class: 'btn small', onclick: () => { if (!confirm('Saare parts ka customization reset karein?')) return; d.parts = {}; d.mall.on = false; openPart = null; commit(d); renderInspector(); } }, '↺ Reset all')));
  if (parts.length > 12) {
    const f = h('input', { type: 'text', placeholder: '🔍 part ka naam…', value: partFilter, style: 'width:100%;margin-bottom:6px;background:var(--bg);border:1px solid var(--line);border-radius:8px;padding:7px' });
    f.addEventListener('input', () => { partFilter = f.value; renderList(); });
    box.append(f);
  }
  const list = h('div');
  box.append(list);
  const renderList = () => {
    list.innerHTML = '';
    const q = partFilter.trim().toLowerCase();
    let shown = 0;
    parts.forEach((pt, i) => {
      if (q && !pt.name.toLowerCase().includes(q)) return;
      if (++shown > 150) return;
      const info = partInfo(pt, d);
      const ov = d.parts[i] || {};
      const changed = Object.keys(ov).length > 0;
      const eye = h('button', { class: 'eye', onclick: (e) => {
        e.stopPropagation(); const o = d.parts[i] = d.parts[i] || {};
        if (o.visible === false) delete o.visible; else o.visible = false;
        if (!Object.keys(o).length) delete d.parts[i];
        commit(d); renderInspector();
      } }, ov.visible === false ? '🙈' : '👁');
      const rowEl = h('div', { class: 'node' + (openPart === i ? ' sel' : '') + (ov.visible === false ? ' hidden' : ''), onclick: () => {
        openPart = openPart === i ? null : i; openPartOf = editor.selected;
        if (openPart != null) editor.highlightPart(d.id, i);
        renderInspector();
      } },
        h('span', { style: `width:16px;height:16px;border-radius:4px;flex:0 0 16px;border:1px solid #fff3;background:${info.color}` }),
        h('span', { class: 'nm' }, pt.name, changed ? '  ✎' : ''), eye);
      list.append(rowEl);
      if (openPart === i) list.append(partEditor(d, pt, i));
    });
    if (shown > 150) list.append(h('div', { class: 'muted' }, `+${shown - 150} aur… search se dhoondo`));
    if (!parts.length) list.append(h('div', { class: 'muted' }, 'Model load nahi hua.'));
  };
  renderList();
  p.append(box);
}

function partEditor(d, pt, i) {
  const ov = () => (d.parts[i] = d.parts[i] || {});
  const info = partInfo(pt, d);
  const set = (k, v, now) => { ov()[k] = v; now ? commit(d) : live(d); };
  const vec = (k, step, def) => {
    const cur = (d.parts[i] && d.parts[i][k]) || def;
    return h('div', { class: 'vec' }, [0, 1, 2].map((a) => {
      const inp = h('input', { type: 'number', step, inputmode: 'decimal', value: cur[a] });
      inp.addEventListener('input', () => { const v = parseFloat(inp.value); if (!isFinite(v)) return; const arr = ov()[k] = [...((d.parts[i] && d.parts[i][k]) || def)]; arr[a] = v; live(d); });
      inp.addEventListener('change', () => commit(d));
      return inp;
    }));
  };
  const sc = h('input', { type: 'number', step: 0.1, min: 0.01, inputmode: 'decimal', value: (d.parts[i] && d.parts[i].scale) ?? 1 });
  sc.addEventListener('input', () => { const v = parseFloat(sc.value); if (isFinite(v) && v > 0) set('scale', v); });
  sc.addEventListener('change', () => commit(d));
  return h('div', { id: 'partEditor', class: 'sec', style: 'margin:4px 0 10px;border-color:var(--accent)' },
    h('div', { style: 'font-weight:700;margin-bottom:4px' }, '✎ ' + pt.name),
    matControls(info, d, 'part', set),
    row('Move', vec('pos', 0.05, [0, 0, 0])),
    row('Rotate °', vec('rot', 5, [0, 0, 0])),
    row('Size', sc),
    h('div', { class: 'btns' },
      h('button', { class: 'btn small', onclick: () => { delete d.parts[i]; commit(d); renderInspector(); } }, '↺ Reset part'),
      h('button', { class: 'btn small', onclick: () => {
        const src = d.parts[i] || {}; const { pos, rot, scale, visible, ...look } = src; void pos; void rot; void scale; void visible;
        (editor.map.get(d.id)?.userData.parts || []).forEach((_, j) => { if (j !== i) d.parts[j] = { ...(d.parts[j] || {}), ...look }; });
        commit(d); renderInspector(); toast('Look saare parts pe lag gaya');
      } }, '⇉ Apply look to all parts')));
}

async function saveToLibrary(d) {
  const name = prompt('Library mein kis naam se save karein?', d.name);
  if (!name) return;
  const ids = editor.subtree(d.id);
  const entities = ids.map((id) => clone(editor.entity(id)));
  entities[0].parent = null;
  const used = new Set();
  const scan = (o) => { if (!o || typeof o !== 'object') return; for (const k in o) { const v = o[k]; if ((k === 'asset' || k === 'map') && typeof v === 'string') used.add(v); else scan(v); } };
  entities.forEach(scan);
  const assets = {}; for (const a of used) if (editor.project.assets[a]) assets[a] = editor.project.assets[a];
  const thumb = editor.objectThumbnail(d.id);
  await prefabs.put({ id: uid(), name, entities, assets, thumb });
  toast('⭐ "' + name + '" My Library mein save ho gaya');
}

async function exportGLB(d) {
  try {
    const { GLTFExporter } = await import('engine');
    const root = editor.map.get(d.id);
    const copy = root.clone(true);
    const drop = []; copy.traverse((o) => { if (o.userData.helper) drop.push(o); });
    drop.forEach((o) => o.removeFromParent());
    copy.position.set(0, 0, 0); copy.quaternion.identity();
    const clips = root.userData.clips || [];
    const glb = await new GLTFExporter().parseAsync(copy, { binary: true, animations: clips });
    await saveFile(fileSafe(d.name) + '.glb', 'model/gltf-binary', new Blob([glb], { type: 'model/gltf-binary' }));
    if (!window.AndroidBridge) toast('⤓ ' + d.name + '.glb download ho gaya');
  } catch (e) { console.error(e); toast('GLB export fail: ' + e.message); }
}

function swatches(m, d) {
  return ['#ffffff', '#ef4444', '#f59e0b', '#22c55e', '#3b82f6', '#a855f7', '#111827'].map((c) =>
    h('button', { style: `width:22px;height:22px;border-radius:50%;border:1px solid #fff4;background:${c};padding:0;flex:0 0 22px`, onclick: () => { m.color = c; commit(d); renderInspector(); } }));
}

function parentSelect(d) {
  const banned = new Set(editor.subtree(d.id));
  const opts = [['', '— none (scene) —'], ...editor.project.entities.filter((e) => !banned.has(e.id)).map((e) => [e.id, e.name])];
  const s = h('select', {}, opts.map(([v, l]) => h('option', { value: v, selected: (d.parent || '') === v }, l)));
  s.addEventListener('change', () => { editor.setParent(d.id, s.value || null); renderInspector(); });
  return s;
}

async function dropToGround(d) {
  const { Box3 } = await import('engine');
  const r = editor.map.get(d.id);
  const b = new Box3().setFromObject(r);
  if (b.isEmpty()) return;
  d.pos[1] = +(d.pos[1] - b.min.y).toFixed(3);
  commit(d); syncTransformInputs();
}

async function cameraToView(d) {
  const { Euler } = await import('engine');
  const c = editor.camera;
  d.pos = c.position.toArray().map((n) => +n.toFixed(2));
  const e = new Euler().setFromQuaternion(c.quaternion, 'XYZ');
  d.rot = [e.x, e.y, e.z].map((a) => +(a * 180 / Math.PI).toFixed(1));
  commit(d); syncTransformInputs();
  toast('Camera set ✓');
}

// ---------------- WORLD panel ----------------
function renderWorld() {
  const p = $('#tab-world'); p.innerHTML = '';
  const w = editor.project.world;
  const wl = () => editor.applyWorld();
  const wc = () => { editor.applyWorld(); editor.commit('world'); };
  // world-level widgets (no entity): wrap helpers
  const fake = { id: null };
  const bindW = (el) => { el.addEventListener('input', wl); el.addEventListener('change', wc); return el; };
  const num = (k, step, min) => { const i = h('input', { type: 'number', step, min, value: w[k], inputmode: 'decimal' }); i.addEventListener('input', () => { const v = parseFloat(i.value); if (isFinite(v)) w[k] = v; }); return bindW(i); };
  const col = (k) => { const i = h('input', { type: 'color', value: w[k] }); i.addEventListener('input', () => (w[k] = i.value)); return bindW(i); };
  const chk = (k) => { const i = h('input', { type: 'checkbox' }); i.checked = !!w[k]; i.addEventListener('change', () => { w[k] = i.checked; wc(); renderWorld(); }); return i; };
  const rng = (k, min, max, step) => { const v = h('span', { class: 'val' }, (+w[k]).toFixed(2)); const i = h('input', { type: 'range', min, max, step, value: w[k] }); i.addEventListener('input', () => { w[k] = parseFloat(i.value); v.textContent = (+i.value).toFixed(2); }); return [bindW(i), v]; };
  const txt = (k) => { const i = h('input', { type: 'text', value: w[k] || '' }); i.addEventListener('input', () => (w[k] = i.value)); i.addEventListener('change', wc); return i; };
  const wsel = (k, opts) => { const i = h('select', {}, opts.map(([v, l]) => h('option', { value: v, selected: (w[k] || 'none') === v }, l))); i.addEventListener('change', () => { w[k] = i.value; wc(); }); return i; };
  const bg = h('select', {}, [['sky', 'Sky gradient'], ['color', 'Solid color']].map(([v, l]) => h('option', { value: v, selected: w.background === v }, l)));
  bg.addEventListener('change', () => { w.background = bg.value; wc(); renderWorld(); });
  void fake;
  p.append(
    sec('🌤 Environment', true,
      row('Background', bg),
      w.background === 'sky' ? [row('Sky top', col('skyTop')), row('Horizon', col('skyBottom'))] : row('Color', col('bgColor')),
      row('Ambient', ...rng('ambient', 0, 2, 0.01)),
      row('Exposure', ...rng('exposure', 0.2, 2.5, 0.01)),
      row('Reflections', chk('envLight')),
      row('Shadows', chk('shadows')),
      row('Fog', chk('fog')),
      w.fog ? [row('Fog color', col('fogColor')), row('Fog density', ...rng('fogDensity', 0.001, 0.15, 0.001))] : null),
    sec('🎮 Game rules', true,
      row('Gravity', num('gravity', 1)),
      row('Lives', num('lives', 1, 1)),
      row('Time limit s', num('timeLimit', 5, 0)),
      row('Fall limit Y', num('killY', 1)),
      row('Start text', txt('startText')),
      row('Win text', txt('winText')),
      row('Lose text', txt('loseText')),
      h('div', { class: 'muted' }, 'Time limit 0 = unlimited. Player Fall limit se neeche gira to life jaayegi.')),
    sec('🌦 Weather & Health', true,
      row('Weather', wsel('weather', [['none', '☀️ Clear'], ['rain', '🌧 Rain'], ['snow', '❄️ Snow']])),
      row('Player HP', num('hp', 10, 0)),
      h('div', { class: 'muted' }, 'HP 0 = har chot par 1 life. HP 100 = health bar, chot se HP kam hoga, 0 par 1 life jaayegi.')),
    soundSection(w, wc),
    levelsSection(),
    menuSection(),
  );
  if (w.lives == null) w.lives = 3;
}

function audioOptions(cur, builtins, { none = true, def } = {}) {
  const list = audioAssets();
  return [
    def ? h('option', { value: '', selected: !cur }, def) : null,
    none ? h('option', { value: 'none', selected: cur === 'none' || (!def && !cur) }, '🔇 None') : null,
    h('optgroup', { label: 'Built-in' }, builtins.map(([v, l]) => h('option', { value: v, selected: cur === v }, l))),
    list.length ? h('optgroup', { label: 'Meri files' }, list.map(([id, a]) => h('option', { value: id, selected: cur === id }, a.name))) : null,
    h('option', { value: '__up' }, '📁 Upload sound…'),
  ];
}
function audioSelect(cur, builtins, opts, set) {
  const s = h('select', {}, audioOptions(cur, builtins, opts));
  s.addEventListener('change', async () => {
    if (s.value === '__up') { const id = await pickAudioAsset(); if (id) set(id); renderWorld(); return; }
    set(s.value);
  });
  return s;
}
let previewSound = null;
function previewAudio(src, asMusic) {
  previewSound?.close();
  previewSound = new Sound(editor.project.assets, editor.project.world); previewSound.resume();
  if (asMusic) { previewSound.music(src); const ps = previewSound; setTimeout(() => ps.close(), 8000); }
  else previewSound.play(src, 1);
}
function soundSection(w, wc) {
  w.sounds = w.sounds || {};
  const musicSel = audioSelect(w.music || 'none', MUSIC_LIST.map((m) => ['builtin:' + m, '🎵 ' + m]), {}, (v) => { w.music = v === 'none' ? '' : v; wc(); });
  const vol = (k) => { const v = h('span', { class: 'val' }, (+(w[k] ?? 0.5)).toFixed(2)); const i = h('input', { type: 'range', min: 0, max: 1, step: 0.01, value: w[k] ?? 0.5 }); i.addEventListener('input', () => { w[k] = parseFloat(i.value); v.textContent = (+i.value).toFixed(2); }); i.addEventListener('change', wc); return [i, v]; };
  const evRows = SFX_EVENTS.map((ev) => row(ev, audioSelect(w.sounds[ev] || '', [], { def: '🔊 Default' }, (v) => { if (v) w.sounds[ev] = v; else delete w.sounds[ev]; wc(); }),
    h('button', { class: 'btn small', onclick: () => { const s = w.sounds[ev]; if (s !== 'none') previewAudio(s || ev); } }, '▶')));
  return sec('🎵 Music & Sound', false,
    row('Music', musicSel, h('button', { class: 'btn small', onclick: () => { if (w.music) previewAudio(w.music, true); } }, '▶'), h('button', { class: 'btn small', onclick: () => previewSound?.close?.() }, '■')),
    row('Music vol', ...vol('musicVol')),
    row('Effects vol', ...vol('sfxVol')),
    h('div', { class: 'muted' }, 'Har event ki awaaz badlo (apni MP3/WAV bhi daal sakte ho):'),
    evRows);
}

async function switchLevel(i) {
  const p = editor.project; syncLevels(p);
  if (i === p.level || !p.levels[i]) return;
  p.level = i;
  const l = p.levels[i];
  l.entities = l.entities || []; l.world = { ...defaultWorld(), ...(l.world || {}) };
  p.entities = l.entities; p.world = l.world;
  editor.selected = null;
  await editor.loadLevel();
  scheduleSave(); renderAll();
  toast('📍 ' + l.name);
}
function levelsSection() {
  const p = editor.project;
  const list = h('div', {});
  p.levels.forEach((l, i) => {
    const name = h('input', { type: 'text', value: l.name, style: 'flex:1' });
    name.addEventListener('change', () => { l.name = name.value || `Level ${i + 1}`; scheduleSave(); });
    list.append(h('div', { class: 'row' + (i === p.level ? ' lvl-on' : '') },
      h('button', { class: 'btn small' + (i === p.level ? ' pri' : ''), onclick: () => switchLevel(i) }, i === p.level ? '✎' : `${i + 1}`),
      name,
      h('button', { class: 'btn small', disabled: i === 0, onclick: async () => { syncLevels(p); const [x] = p.levels.splice(i, 1); p.levels.splice(i - 1, 0, x); p.level = p.levels.findIndex((q) => q.entities === p.entities); scheduleSave(); renderWorld(); } }, '↑'),
      h('button', { class: 'btn small danger', disabled: p.levels.length < 2, onclick: async () => {
        if (!confirm(`"${l.name}" delete karein?`)) return;
        syncLevels(p); const cur = p.levels[p.level]; p.levels.splice(i, 1);
        if (cur === l) { p.level = -1; await switchLevel(Math.max(0, i - 1)); } else { p.level = p.levels.indexOf(cur); scheduleSave(); renderWorld(); }
      } }, '🗑')));
  });
  const add = async (copy) => {
    syncLevels(p);
    const l = { id: uid(), name: `Level ${p.levels.length + 1}` };
    if (copy) { l.entities = clone(p.entities); l.world = clone(p.world); l.name = p.levels[p.level].name + ' copy'; }
    else {
      l.world = { ...clone(p.world) };
      l.entities = [defaultEntity('sun'), defaultEntity('hemi'), defaultEntity('plane', { name: 'Ground', scale: [30, 1, 30], physics: { body: 'static' } })];
      const pl = p.entities.find((e) => e.beh?.player || e.beh?.vehicle);
      if (pl) { const c = clone(pl); c.id = uid(); c.parent = null; c.pos = [0, 1, 0]; l.entities.push(c); }
    }
    p.levels.push(l);
    await switchLevel(p.levels.length - 1);
  };
  return sec(`🗺 Levels (${p.levels.length})`, p.levels.length > 1,
    list,
    h('div', { class: 'btns' },
      h('button', { class: 'btn small pri', onclick: () => add(false) }, '＋ New level'),
      h('button', { class: 'btn small', onclick: () => add(true) }, '⧉ Copy this level')),
    h('div', { class: 'muted' }, 'Goal chhoone par agla level khulega. Score aur lives saath jaate hain. Script: game.nextLevel(), game.gotoLevel(2)'));
}
function menuSection() {
  const m = editor.project.menu;
  const t = (k, ph) => { const i = h('input', { type: 'text', value: m[k] || '', placeholder: ph }); i.addEventListener('change', () => { m[k] = i.value; scheduleSave(); }); return i; };
  const c = (k) => { const i = h('input', { type: 'color', value: m[k] }); i.addEventListener('change', () => { m[k] = i.value; scheduleSave(); }); return i; };
  const on = h('input', { type: 'checkbox' }); on.checked = !!m.on; on.addEventListener('change', () => { m.on = on.checked; scheduleSave(); });
  return sec('🏠 Start menu & Game over', false,
    row('Show menu', on),
    row('Title', t('title', editor.project.name)),
    row('Subtitle', t('sub', 'Tap ▶ to play')),
    row('Colors', c('color'), c('accent')),
    h('div', { class: 'muted' }, 'Exported game / APK hamesha menu se shuru hota hai (title + level select). Game over par "Try again" aur "Menu" buttons aate hain.'),
    h('div', { class: 'btns' }, h('button', { class: 'btn pri', onclick: () => play(true) }, '▶ Play with menu')));
}

// ---------------- PLAY ----------------
let playMenu = false;
async function play(withMenu) {
  if (game) return;
  playMenu = !!withMenu;
  const hasLight = editor.project.entities.some((e) => LIGHTS.includes(e.type));
  editor.saveCam();
  editor.select(editor.selected); // keep
  editor.pause(true);
  app.classList.add('playing');
  window.AndroidBridge?.fullscreen?.(true);
  syncLevels(editor.project);
  game = new Game({ container: $('#viewport'), canvas: $('#c'), renderer: editor.renderer, project: editor.project, onExit: stopPlay, level: editor.project.level, menu: playMenu });
  playMenu = false;
  window.gsGame = game;
  try { await game.start(); } catch (e) { console.error(e); toast('Play error: ' + e.message); stopPlay(); return; }
  if (!hasLight) game.message('Tip: scene mein light (☀️ Sun) add karo', 3);
}
function stopPlay() {
  if (!game) return;
  game.dispose(true); game.sound.close(); game = null;
  app.classList.remove('playing');
  window.AndroidBridge?.fullscreen?.(false);
  editor.pause(false);
  scheduleSave();
}

// Android back button
window.appBack = () => {
  if (game) { stopPlay(); return true; }
  if ($('#sheet').classList.contains('on')) { closeSheet(); return true; }
  return false;
};

// ---------------- sheet / menu ----------------
function openSheet(...content) {
  const b = $('#sheetBox'); b.innerHTML = ''; b.append(...content.flat());
  $('#sheet').classList.add('on');
}
function closeSheet() { $('#sheet').classList.remove('on'); }
$('#sheet').addEventListener('click', (e) => { if (e.target.id === 'sheet') closeSheet(); });

const mi = (icon, label, fn) => h('button', { class: 'menu-item', onclick: () => { closeSheet(); fn(); } }, h('i', {}, icon), label);

function openMenu() {
  openSheet(h('h3', {}, '🎮 Game Studio 3D'),
    mi('🆕', 'New project (templates)', newDialog),
    mi('📂', 'My projects', projectsDialog),
    mi('💾', 'Save now', async () => { await saveNow(); toast('Saved ✓'); }),
    mi('📥', 'Import 3D model (GLB/OBJ/FBX/STL)', importModel),
    mi('🚀', 'Export game (playable HTML)', exportGame),
    mi('📤', 'Export project file (.json)', exportProject),
    mi('🗂', 'Open project file', importProject),
    mi('📱', 'Export as Android APK', exportAPK),
    mi('🧪', 'Test my game (AI tester)', openTester),
    mi('🎓', 'Tour / tutorial', () => startTour(true)),
    mi('❓', 'Help & script API', showHelp),
    h('div', { class: 'muted', style: 'text-align:center;margin-top:8px' }, 'Three.js renderer · cannon-es physics · offline'));
}

function newDialog() {
  openSheet(h('h3', {}, 'New project'),
    Object.entries(TEMPLATES).map(([k, t]) => h('button', { class: 'menu-item', onclick: async () => { closeSheet(); await openProject(t.make()); toast(t.label + ' ready'); } },
      h('i', {}, t.label.split(' ')[0]), h('div', {}, h('b', {}, t.label.split(' ').slice(1).join(' ')), h('div', { class: 'muted' }, t.desc)))));
}

async function projectsDialog() {
  await saveNow();
  const list = await store.list();
  const box = h('div');
  const render = (items) => {
    box.innerHTML = '';
    if (!items.length) box.append(h('div', { class: 'empty' }, 'Koi project nahi'));
    for (const it of items) {
      box.append(h('div', { class: 'proj' },
        h('img', { src: it.thumb || '', alt: '' }),
        h('div', { class: 'info' }, h('b', {}, it.name + (it.id === projectId ? '  (open)' : '')), h('span', { class: 'muted' }, new Date(it.updated).toLocaleString())),
        h('button', { class: 'btn small pri', onclick: async () => { closeSheet(); const p = await store.get(it.id); if (p) await openProject(p, it.id); } }, 'Open'),
        h('button', { class: 'btn small danger', onclick: async () => {
          if (!confirm(`"${it.name}" delete karein?`)) return;
          await store.del(it.id);
          if (it.id === projectId) { projectId = null; await openProject(TEMPLATES.empty.make()); }
          render(await store.list());
        } }, '🗑')));
    }
  };
  render(list);
  openSheet(h('h3', {}, '📂 My projects'), box);
}

const fileSafe = (s) => (s || 'game').replace(/[^\w\- ]+/g, '').trim().replace(/\s+/g, '_') || 'game';

async function exportProject() {
  editor.saveCam();
  const ok = await saveFile(fileSafe(editor.project.name) + '.g3d.json', 'application/json', serializeProject(editor.project));
  if (ok && !window.AndroidBridge) toast('Project file download ho gaya');
}

async function importProject() {
  const [f] = await pickFiles('.json,application/json'); if (!f) return;
  try {
    const raw = JSON.parse(await readText(f));
    if (!Array.isArray(raw.entities)) throw new Error('not a Game Studio project');
    const base = newProject(raw.name);
    await openProject(loadProjectJSON({ ...base, ...raw }));
    toast('Project open ho gaya ✓');
  } catch (e) { toast('❌ Galat file: ' + e.message); }
}

async function buildGameHTML() {
    editor.saveCam();
    const enc = async (u) => bufToB64(new TextEncoder().encode(await (await fetch(u)).text()).buffer);
    const [engine, core, runtime] = await Promise.all([enc('js/vendor/engine.js'), enc('js/core.js'), enc('js/runtime.js')]);
    const map = { imports: { engine: 'data:text/javascript;base64,' + engine, core: 'data:text/javascript;base64,' + core, runtime: 'data:text/javascript;base64,' + runtime } };
    const proj = serializeProject(editor.project).replace(/</g, '\\u003c');
    const title = (editor.project.name || 'Game').replace(/[<>&"]/g, '');
    const html = `<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no,viewport-fit=cover">
<title>${title}</title>
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden;overscroll-behavior:none}#wrap{position:fixed;inset:0}#c{width:100%;height:100%;display:block;touch-action:none}
#load{position:fixed;inset:0;display:flex;align-items:center;justify-content:center;color:#fff;font:700 22px system-ui;background:#0f1420;z-index:99}</style>
<script type="importmap">${JSON.stringify(map)}<\/script>
</head><body><div id="wrap"><canvas id="c"></canvas></div><div id="load">${title}</div>
<script id="project" type="application/json">${proj}<\/script>
<script type="module">
import { Game } from 'runtime';
const p = JSON.parse(document.getElementById('project').textContent);
const g = new Game({ container: document.getElementById('wrap'), canvas: document.getElementById('c'), project: p, showExit: false, level: 0, menu: true });
window.game = g;
g.start().then(() => document.getElementById('load').remove());
document.addEventListener('visibilitychange', () => { try { document.hidden ? g.sound.ctx?.suspend() : g.sound.ctx?.resume(); } catch (e) {} });
<\/script></body></html>`;
    return html;
}

async function exportGame() {
  toast('Game build ho raha hai…', 6000);
  try {
    const html = await buildGameHTML();
    const ok = await saveFile(fileSafe(editor.project.name) + '.html', 'text/html', html);
    if (ok && !window.AndroidBridge) toast('✓ Game export ho gaya: kisi bhi browser mein kholke khelo');
  } catch (e) { console.error(e); toast('Export fail: ' + e.message); }
}

// square PNG app icon from the current view (or a coloured letter if rendering fails)
async function iconPNG(size = 192) {
  const c = document.createElement('canvas'); c.width = c.height = size;
  const x = c.getContext('2d');
  try {
    const img = new Image(); img.src = editor.thumbnail(); await img.decode();
    const k = Math.max(size / img.width, size / img.height);
    x.drawImage(img, (size - img.width * k) / 2, (size - img.height * k) / 2, img.width * k, img.height * k);
  } catch (e) { x.fillStyle = '#3b82f6'; x.fillRect(0, 0, size, size); }
  x.fillStyle = 'rgba(0,0,0,.35)'; x.fillRect(0, size * 0.72, size, size * 0.28);
  x.fillStyle = '#fff'; x.font = `800 ${size * 0.17}px system-ui,sans-serif`; x.textAlign = 'center'; x.textBaseline = 'middle';
  x.fillText((editor.project.name || 'Game').slice(0, 10), size / 2, size * 0.86);
  const blob = await new Promise((r) => c.toBlob(r, 'image/png'));
  return new Uint8Array(await blob.arrayBuffer());
}

async function exportAPK() {
  const P = editor.project;
  const name = (P.menu?.title || P.name || 'My Game').trim().slice(0, 30);
  const pkg = packageName(P.name, projectId);
  openSheet(h('h3', {}, '📱 Android APK'),
    h('div', { class: 'muted' }, 'Aapka game ek asli Android app ban jayega jo kisi bhi phone par install ho sakta hai (internet ki zaroorat nahi).'),
    row('App name', h('input', { type: 'text', id: 'apkName', value: name, maxlength: 30 })),
    h('div', { class: 'muted', style: 'font-size:11px' }, `Package: ${pkg}`),
    h('div', { class: 'muted', style: 'font-size:11px' }, 'Icon = abhi ka camera view. Start menu on rahega. Install karte waqt "Unknown apps" ki permission maangega. Dobara export karke install karoge to update ho jayega (isi phone ki key se sign hota hai).'),
    h('div', { class: 'btns' },
      h('button', { class: 'btn pri', onclick: async (ev) => {
        ev.target.disabled = true; ev.target.textContent = '⏳ Ban raha hai…';
        try {
          const label = ($('#apkName').value || name).trim() || 'My Game';
          const html = await buildGameHTML();
          const { apk } = await buildAPK({ html, label, pkg, iconPng: await iconPNG(192) });
          closeSheet();
          const ok = await saveFile(fileSafe(label) + '.apk', 'application/vnd.android.package-archive', apk);
          if (ok) toast(window.AndroidBridge ? '✓ APK ban gaya! Installer khul raha hai…' : `✓ APK download ho gaya (${(apk.length / 1048576).toFixed(1)} MB) — phone par bhejke install karo`, 4500);
        } catch (e) { console.error(e); toast('APK fail: ' + e.message, 5000); ev.target.disabled = false; ev.target.textContent = '📱 APK banao'; }
      } }, '📱 APK banao'),
      h('button', { class: 'btn', onclick: closeSheet }, 'Cancel')));
}

function showHelp() {
  openSheet(h('h3', {}, '❓ Help'),
    h('div', { class: 'muted' }, 'Viewport: 1 ungli = camera ghumao, 2 ungli = zoom + pan, tap = select. Gizmo ke teer/ring ko kheencho = move/rotate/scale. 🧲 snap, 🎯 focus.'),
    h('h4', {}, '3D model customize karna'),
    h('div', { class: 'muted' }, '➕ Add → "Any 3D model" se GLB/GLTF/FBX/OBJ/DAE/STL/PLY/3DS/3MF ya ZIP (jaise Sketchfab download) chuno. GLTF/OBJ ke saath unki .bin/.mtl/texture files bhi ek saath select karo. Phir 🔧 Props → 🧩 Parts mein har part ka color, texture, glow, visibility, position/rotation/size badlo, ya "👆 Tap model to pick part" se seedha model pe tap karo. 📚 Model Library ke models pe pehla tap = poora group, dusra tap = us part ko select. Customize karke "⭐ Save to My Library" ya "⤓ Export as GLB".'),
    h('h4', {}, '🤖 AI assistant'),
    h('div', { class: 'muted' }, '🤖 AI tab mein Hinglish mein bolo, jaise "10 ped aur ek ghar lagao", "raat karo", "enemy ko goli chalane wala banao", "player ko dash do". Photo bhejke "aisa level banao" bhi bol sakte ho. Pura AI ke liye ⚙️ AI settings mein apni Claude API key daalo (platform.claude.com). Bina key ke basic offline commands chalte hain. Har AI change ek hi Undo se wapas hota hai.'),
    h('h4', {}, '🧠 Smart enemy / NPC AI'),
    h('div', { class: 'muted' }, 'Props → Behaviours → 🧠 Smart AI. Modes: enemy (ghoomta hai, player dikhe to peecha karta hai), guard (jagah pe khada, dekhe to goli), wander, npc (paas aao to baat karta hai). Sight, speed, shooting, jump sab set karo. ➕ Add → Game objects mein Smart Enemy, Shooter, Guard, Talking NPC ready milte hain.'),
    h('h4', {}, 'Game banane ka tarika'),
    h('div', { class: 'muted' }, '1) Ground (Static physics) aur ☀️ Sun daalo  2) 🏃 Player add karo  3) Coins, enemies, goal daalo  4) ▶ Play  5) ☰ → 🚀 Export game se HTML game file banao jo kisi bhi phone/PC browser mein chalegi.'),
    h('h4', {}, 'Scripting'),
    h('pre', { class: 'help' }, HELP));
}

// ---------------- 🤖 AI assistant ----------------
let aiChat = [], aiHistory = [], aiBusy = false, aiDraft = '', aiImage = null;
const aiKey = () => localStorage.getItem('gs.aiKey') || '';
const aiModel = () => localStorage.getItem('gs.aiModel') || DEFAULT_MODEL;
const AI_CHIPS = ['Pahadon wala terrain banao aur baarish karo', 'Ek dragon model banao shapes se', 'Player ko gun do aur 5 enemy laga do jinki health ho', 'Ek jungle wala level banao jisme coins aur 3 smart enemy hon', 'Raat ka mahaul karo', 'Player ko double jump do', 'Coins ko ek circle mein lagao', 'Enemies ko goli chalane wala banao', 'Ek chhota shehar banao', 'Selected object ko sone jaisa chamakdar banao', 'Ek obstacle course banao moving platforms ke saath'];

function renderAI() {
  const p = $('#tab-ai'); p.innerHTML = '';
  const log = h('div', { id: 'aiLog' });
  if (!aiChat.length) {
    log.append(h('div', { class: 'ai-msg bot' }, `Namaste Boss! 🤖 Main aapka AI game assistant hoon. Bolo kya banana hai: "10 ped aur ek ghar lagao", "enemy ko smart banao", "player ko dash ability do", ya pura level. Photo bhejke bhi bol sakte ho "aisa level banao".`,
      h('div', { class: 'muted', style: 'margin-top:6px' }, aiKey() ? `Model: ${MODELS.find((m) => m[0] === aiModel())?.[1] || aiModel()}` : '⚠️ Abhi offline mode hai (basic commands). Pura AI ke liye neeche ⚙️ mein Claude API key daalo.')));
  }
  for (const m of aiChat) {
    const el = h('div', { class: 'ai-msg ' + m.who }, m.img ? h('img', { src: m.img, class: 'ai-img' }) : null, m.text);
    if (m.changes && m.changes.length) el.append(h('div', { class: 'ai-changes' }, m.changes.map((c) => h('div', {}, '• ' + c))));
    if (m.undo) el.append(h('div', { class: 'btns' }, h('button', { class: 'btn small', onclick: () => { editor.undo(); m.undo = false; m.text += '  (↶ undo kiya)'; renderAI(); } }, '↶ Undo ye change')));
    log.append(el);
  }
  if (aiBusy) log.append(h('div', { class: 'ai-msg bot' }, h('span', { class: 'ai-dots' }, '🤖 soch raha hoon')));
  const ta = h('textarea', { id: 'aiInput', rows: 2, placeholder: 'Kya banana hai? (Hindi/English/Hinglish)…', enterkeyhint: 'send' });
  ta.value = aiDraft;
  ta.addEventListener('input', () => { aiDraft = ta.value; });
  ta.addEventListener('keydown', (e) => { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); sendAI(); } });
  const imgBtn = h('button', { class: 'btn small', title: 'Reference photo', onclick: async () => {
    const [f] = await pickFiles('image/*'); if (!f) return;
    aiImage = await downscaleImage(f, 1024); renderAI();
  } }, aiImage ? '🖼✓' : '📷');
  p.append(h('div', { class: 'btns', style: 'margin:0 0 6px' }, h('button', { class: 'btn pri', style: 'flex:1', onclick: openTester }, '🧪 Mera game test karo'), h('button', { class: 'btn', onclick: () => startTour(true) }, '🎓 Tour')),
    log,
    h('div', { class: 'ai-chips' }, AI_CHIPS.map((c) => h('button', { class: 'chip', onclick: () => { aiDraft = c; sendAI(); } }, c))),
    aiImage ? h('div', { class: 'muted', style: 'display:flex;gap:8px;align-items:center;margin:4px 0' }, h('img', { src: `data:${aiImage.mime};base64,${aiImage.data}`, style: 'height:40px;border-radius:6px' }), 'photo saath jayegi', h('button', { class: 'btn small', onclick: () => { aiImage = null; renderAI(); } }, '✕')) : '',
    h('div', { class: 'ai-input' }, ta, h('div', { style: 'display:flex;flex-direction:column;gap:6px' }, imgBtn, h('button', { class: 'btn pri', disabled: aiBusy, onclick: sendAI }, '➤'))),
    aiSettings());
  setTimeout(() => { log.scrollTop = log.scrollHeight; }, 0);
}

function aiSettings() {
  const key = h('input', { type: 'password', placeholder: 'sk-ant-…', value: aiKey(), autocomplete: 'off' });
  const model = h('select', {}, MODELS.map(([v, l]) => h('option', { value: v, selected: v === aiModel() }, l)));
  return sec('⚙️ AI settings', !aiKey(),
    row('API key', key),
    row('Model', model),
    h('div', { class: 'btns' },
      h('button', { class: 'btn small pri', onclick: () => { const k = key.value.trim(); if (k) localStorage.setItem('gs.aiKey', k); else localStorage.removeItem('gs.aiKey'); localStorage.setItem('gs.aiModel', model.value); toast(k ? '✓ AI key save ho gayi' : 'Key hata di, offline mode'); renderAI(); } }, '💾 Save'),
      aiKey() ? h('button', { class: 'btn small danger', onclick: () => { localStorage.removeItem('gs.aiKey'); renderAI(); } }, 'Key hatao') : null),
    h('div', { class: 'muted' }, 'Key Claude Console (platform.claude.com) se banti hai. Ye sirf is phone mein save rehti hai aur seedha api.anthropic.com ko jaati hai. Har request ka chhota charge aapke Anthropic account pe lagega. Bina key ke basic offline commands chalte hain.'));
}

async function downscaleImage(f, max) {
  const url = URL.createObjectURL(f);
  const img = await new Promise((res, rej) => { const i = new Image(); i.onload = () => res(i); i.onerror = rej; i.src = url; });
  const k = Math.min(1, max / Math.max(img.width, img.height));
  const c = document.createElement('canvas'); c.width = Math.round(img.width * k); c.height = Math.round(img.height * k);
  c.getContext('2d').drawImage(img, 0, 0, c.width, c.height); URL.revokeObjectURL(url);
  return { mime: 'image/jpeg', data: c.toDataURL('image/jpeg', 0.85).split(',')[1] };
}

// ---------------- AI game tester ----------------
function openTester() {
  const r = testGame(editor);
  const icon = { error: '❌', warn: '⚠️', ok: '✅' };
  const list = h('ul', { class: 'test-list' }, r.issues.map((it) => h('li', {},
    h('b', {}, icon[it.sev]),
    h('span', {}, it.msg),
    it.fix ? h('button', { class: 'btn small pri', onclick: async (ev) => { ev.target.disabled = true; await applyFix(editor, it.fix); toast('🔧 ' + it.fixLabel); openTester(); } }, it.fixLabel || 'Fix') : null)));
  const fixable = r.issues.filter((i) => i.fix);
  const st = r.stats;
  openSheet(h('h3', {}, '🧪 Game Test Report'),
    h('div', { class: 'muted' }, `${st.objects} objects · ${st.goals} goal · ${st.coins} coins · ${st.enemies} enemies · jump ≈ ${st.jumpH} m · pahuch wale platform ${st.reachable}/${st.surfaces}`),
    list,
    h('div', { class: 'btns' },
      fixable.length > 1 ? h('button', { class: 'btn pri', onclick: async () => { for (const it of fixable) it.fix(editor.project); await editor.rebuild(); editor.applyWorld(); editor.commit('fix'); toast(`🔧 ${fixable.length} fix lagaye`); openTester(); } }, `🔧 Sab fix karo (${fixable.length})`) : null,
      h('button', { class: 'btn', onclick: () => { closeSheet(); play(false); } }, '▶ Khel ke dekho'),
      h('button', { class: 'btn', onclick: () => {
        closeSheet();
        aiDraft = `Mere game ko ek game tester ki tarah check karo: kya ye mazedaar hai, mushkil sahi hai, kya cheezein missing hain? Problems theek karo aur 2-3 improvements khud laga do. Local test ne ye mila: ${r.issues.map((i) => i.msg).join(' | ')}`;
        setTab('ai'); if (aiKey()) sendAI(); else toast('Claude review ke liye ⚙️ mein API key daalo');
      } }, '🤖 Claude se review')),
    h('button', { class: 'btn', style: 'width:100%;margin-top:6px', onclick: closeSheet }, 'Close'));
}

async function sendAI() {
  const prompt = (aiDraft || '').trim();
  if (!prompt || aiBusy) return;
  const img = aiImage;
  aiChat.push({ who: 'me', text: prompt, img: img ? `data:${img.mime};base64,${img.data}` : null });
  aiDraft = ''; aiImage = null; aiBusy = true; renderAI();
  try {
    const key = aiKey();
    const res = key
      ? await askClaude({ apiKey: key, model: aiModel(), prompt, project: editor.project, selectedId: editor.selected, image: img, history: aiHistory })
      : localAssistant(prompt, editor.project, editor.selected);
    const changes = res.actions.length ? await applyActions(res.actions) : [];
    aiChat.push({ who: 'bot', text: res.reply, changes, undo: changes.length > 0 });
    if (key) {
      aiHistory.push({ role: 'user', content: prompt + (img ? ' [photo attached]' : '') }, { role: 'assistant', content: res.reply + (changes.length ? '\nChanges applied: ' + changes.join('; ') : '') });
      aiHistory = aiHistory.slice(-8);
    }
  } catch (e) {
    console.error(e);
    aiChat.push({ who: 'bot err', text: describeError(e) });
  } finally {
    aiBusy = false;
    if (tab === 'ai') renderAI();
  }
}

// Apply assistant actions to the project as ONE undoable change.
const AI_KEYS = ['pos', 'rot', 'scale', 'visible', 'tags', 'mat', 'shadow', 'physics', 'light', 'text', 'cam', 'beh', 'script', 'anim', 'fit', 'mall', 'parts', 'terrain', 'fx', 'audio'];
function vec3(v) { return Array.isArray(v) && v.length === 3 && v.every((n) => typeof n === 'number' && isFinite(n)) ? v : null; }
function cleanData(data) {
  const out = {};
  for (const k of AI_KEYS) {
    if (!(k in data)) continue;
    if (['pos', 'rot', 'scale'].includes(k)) { const v = vec3(data[k]); if (v) out[k] = v; }
    else out[k] = data[k];
  }
  return out;
}
function mergeNull(a, b) { // like deepMerge, but null deletes a key; arrays are replaced
  for (const k in b) {
    const v = b[k];
    if (v === null) delete a[k];
    else if (v && typeof v === 'object' && !Array.isArray(v) && a[k] && typeof a[k] === 'object' && !Array.isArray(a[k])) mergeNull(a[k], v);
    else a[k] = v && typeof v === 'object' ? clone(v) : v;
  }
  return a;
}

// AI helpers: expand an fx preset, run terrainGen
function aiExtras(e, data) {
  if (e.type === 'particles' && data.fx && data.fx.preset && FX_PRESETS[data.fx.preset]) e.fx = { ...clone(FX_PRESETS[data.fx.preset]), on: true, ...data.fx };
  if (e.type === 'terrain' && data.terrainGen && typeof data.terrainGen === 'object') {
    const g = data.terrainGen; generateTerrain(e.terrain, ['hills', 'mountains', 'island', 'valley', 'crater', 'flat'].includes(g.preset) ? g.preset : 'hills', Math.max(0, Math.min(40, +g.height || 6)));
  }
}
async function applyActions(actions) {
  const P = editor.project, log = []; let selectId = null, levelChanged = false;
  const byName = (n) => P.entities.find((e) => e.name.toLowerCase() === String(n).toLowerCase());
  const resolve = (target) => {
    if (!target) return [];
    if (target === 'selected') return editor.sel ? [editor.sel] : [];
    if (target === 'all') return P.entities.slice();
    const i = target.indexOf(':'), k = i > 0 ? target.slice(0, i) : '', v = (i > 0 ? target.slice(i + 1) : target).trim().toLowerCase();
    if (k === 'type') return P.entities.filter((e) => e.type === v);
    if (k === 'tag') return P.entities.filter((e) => (e.tags || '').toLowerCase().split(',').map((x) => x.trim()).includes(v) || e.name.toLowerCase().includes(v));
    if (k === 'name') return P.entities.filter((e) => e.name.toLowerCase().includes(v));
    const exact = byName(target); if (exact) return [exact];
    return P.entities.filter((e) => e.name.toLowerCase().includes(v));
  };
  const places = (n, data) => {
    const base = vec3(data.pos) || [Math.round(editor.orbit.target.x), null, Math.round(editor.orbit.target.z)];
    const out = [];
    for (let i = 0; i < n; i++) {
      if (Array.isArray(data.positions) && vec3(data.positions[i])) { out.push(data.positions[i]); continue; }
      let x = base[0], z = base[2];
      if (n > 1 && data.circle) { const a = (i / n) * Math.PI * 2; x += Math.cos(a) * data.circle; z += Math.sin(a) * data.circle; }
      else if (n > 1 && data.line) { x += i * data.line; }
      else if (n > 1) { const r = data.scatter || Math.min(14, 2 + n); const a = Math.random() * Math.PI * 2, d = Math.sqrt(Math.random()) * r; x += Math.cos(a) * d; z += Math.sin(a) * d; }
      out.push([+x.toFixed(2), base[1], +z.toFixed(2)]);
    }
    return out;
  };
  const removeIds = (ids) => { const set = new Set(); for (const id of ids) editor.subtree(id).forEach((x) => set.add(x)); P.entities = P.entities.filter((e) => !set.has(e.id)); return set.size; };
  const validTypes = new Set([...SHAPES, ...LIGHTS, 'camera', 'text', 'empty', 'terrain', 'particles', 'audio']);
  const onePlayer = (e, cd) => { if (cd.beh?.player || cd.beh?.vehicle) for (const o of P.entities) if (o !== e && (o.beh?.player || o.beh?.vehicle)) { delete o.beh.player; delete o.beh.vehicle; } };
  for (const a of actions.slice(0, 60)) {
    let data = {};
    try { data = a.data ? JSON.parse(a.data) : {}; } catch { data = {}; }
    if (!data || typeof data !== 'object' || Array.isArray(data)) data = {};
    const n = Math.max(1, Math.min(120, a.count | 0 || 1));
    try {
      if (a.op === 'add') {
        const type = String(a.kind || '').toLowerCase();
        if (!validTypes.has(type)) { log.push(`⚠ "${a.kind}" type nahi mila`); continue; }
        const cd = cleanData(data);
        const parent = data.parent && byName(data.parent);
        const pl = places(n, data);
        for (let i = 0; i < n; i++) {
          const d = defaultEntity(type, clone(cd));
          if (a.name) d.name = a.name;
          d.name = editor.uniqueName(d.name);
          if (!cd.pos || n > 1) d.pos = [pl[i][0], pl[i][1] ?? d.pos[1], pl[i][2]];
          if (parent) d.parent = parent.id;
          aiExtras(d, data); onePlayer(d, cd);
          P.entities.push(d); selectId = d.id;
        }
        log.push(`➕ ${n} × ${a.name || TYPE_INFO[type]?.label || type}`);
      } else if (a.op === 'add_library') {
        const item = LIBRARY.find((l) => l.label.toLowerCase() === String(a.kind).toLowerCase()) || LIBRARY.find((l) => l.label.toLowerCase().includes(String(a.kind).toLowerCase()));
        if (!item) { log.push(`⚠ library mein "${a.kind}" nahi hai`); continue; }
        const pl = places(n, data);
        for (let i = 0; i < n; i++) {
          const ents = editor.groupEntities(a.name || item.label, item.make(), [pl[i][0], pl[i][1] ?? 0, pl[i][2]]);
          const g = ents[0];
          if (vec3(data.rot)) g.rot = data.rot; else if (n > 1 && data.scatter !== undefined) g.rot = [0, Math.round(Math.random() * 360), 0];
          if (data.beh && typeof data.beh === 'object') { g.beh = clone(data.beh); onePlayer(g, data); if (data.beh.vehicle) for (const k of ents.slice(1)) k.physics = { ...k.physics, body: 'none' }; }
          if (vec3(data.scale)) g.scale = data.scale;
          else if (n > 1 && ['Tree', 'Pine Tree', 'Rock', 'Flower', 'Mushroom', 'Cloud'].includes(item.label)) { const s = +(0.75 + Math.random() * 0.6).toFixed(2); g.scale = [s, s, s]; }
          P.entities.push(...ents); selectId = g.id;
        }
        log.push(`📚 ${n} × ${item.label}`);
      } else if (a.op === 'update') {
        const ts = resolve(a.target);
        if (!ts.length) { log.push(`⚠ "${a.target}" nahi mila`); continue; }
        const cd = cleanData(data);
        for (const e of ts) {
          if (typeof data.scaleBy === 'number' && isFinite(data.scaleBy)) e.scale = e.scale.map((v) => +(v * data.scaleBy).toFixed(3));
          if (data.parent !== undefined) { const p = data.parent ? byName(data.parent) : null; if (!p || !editor.subtree(e.id).includes(p.id)) e.parent = p ? p.id : null; }
          if (e.type === 'model' || !e.mat) delete cd.mat;
          onePlayer(e, cd);
          mergeNull(e, clone(cd));
          e.beh = e.beh || {};
          aiExtras(e, data);
        }
        log.push(`✎ ${ts.length > 1 ? ts.length + ' objects' : ts[0].name} badla`);
        if (ts.length === 1) selectId = ts[0].id;
      } else if (a.op === 'build_model') {
        const parts = Array.isArray(data.parts) ? data.parts.slice(0, 60) : [];
        const kids = [];
        for (const pt of parts) {
          const type = String(pt.kind || pt.type || 'box').toLowerCase();
          if (!SHAPES.includes(type)) continue;
          const c = defaultEntity(type, cleanData(pt)); c.name = String(pt.name || TYPE_INFO[type].label).slice(0, 40); c.physics = { ...c.physics, body: 'none' };
          kids.push(c);
        }
        if (!kids.length) { log.push('⚠ model ke parts nahi mile'); continue; }
        const pl = places(n, data);
        for (let i = 0; i < n; i++) {
          const ents = editor.groupEntities(a.name || 'Model', kids, [pl[i][0], pl[i][1] ?? 0, pl[i][2]]);
          const g = ents[0];
          if (vec3(data.rot)) g.rot = data.rot; if (vec3(data.scale)) g.scale = data.scale;
          if (data.beh && typeof data.beh === 'object') { g.beh = clone(data.beh); onePlayer(g, data); }
          if (data.physics && typeof data.physics === 'object') g.physics = { ...g.physics, ...data.physics };
          else g.physics = { ...g.physics, body: 'static' };
          P.entities.push(...ents); selectId = g.id;
        }
        log.push(`🧩 ${a.name || 'Model'} banaya (${kids.length} parts)`);
      } else if (a.op === 'level') {
        syncLevels(P);
        const act = data.action || 'add';
        if (act === 'switch') {
          const i = Math.max(0, Math.min(P.levels.length - 1, data.index | 0));
          P.level = i;
        } else {
          const l = { id: uid(), name: String(data.name || `Level ${P.levels.length + 1}`) };
          if (act === 'copy') { l.entities = clone(P.entities); l.world = clone(P.world); }
          else {
            l.world = clone(P.world);
            l.entities = [defaultEntity('sun'), defaultEntity('hemi'), defaultEntity('plane', { name: 'Ground', scale: [30, 1, 30], physics: { body: 'static' } })];
            const pl = P.entities.find((e) => e.beh?.player || e.beh?.vehicle);
            if (pl) { const c = clone(pl); c.id = uid(); c.parent = null; c.pos = [0, 1, 0]; l.entities.push(c); }
          }
          P.levels.push(l); P.level = P.levels.length - 1;
        }
        const L = P.levels[P.level]; L.entities = L.entities || []; L.world = { ...defaultWorld(), ...(L.world || {}) };
        P.entities = L.entities; P.world = L.world; levelChanged = true;
        log.push(`🗺 ${L.name}`);
      } else if (a.op === 'menu') {
        const m = P.menu; for (const k of ['on', 'title', 'sub', 'color', 'accent']) if (k in data) m[k] = data[k];
        log.push('🏠 Start menu ' + (m.on ? 'on' : 'off'));
      } else if (a.op === 'delete') {
        const ts = resolve(a.target);
        if (!ts.length) { log.push(`⚠ "${a.target}" nahi mila`); continue; }
        const c = removeIds(ts.map((e) => e.id));
        log.push(`🗑 ${c} object hataye`);
      } else if (a.op === 'world') {
        const allowed = ['weather', 'hp', 'music', 'musicVol', 'sfxVol', 'background', 'bgColor', 'skyTop', 'skyBottom', 'fog', 'fogColor', 'fogDensity', 'ambient', 'exposure', 'envLight', 'shadows', 'gravity', 'lives', 'timeLimit', 'killY', 'startText', 'winText', 'loseText'];
        const w = {}; for (const k of allowed) if (k in data) w[k] = data[k];
        Object.assign(P.world, w);
        log.push('🌍 World: ' + Object.keys(w).join(', '));
      } else if (a.op === 'clear') {
        const c = P.entities.length; P.entities = []; log.push(`🧹 ${c} objects saaf`);
      } else if (a.op === 'select') {
        const ts = resolve(a.target); if (ts[0]) selectId = ts[0].id;
      }
    } catch (err) { console.error(err); log.push('⚠ ' + a.op + ': ' + err.message); }
  }
  if (levelChanged) { syncLevels(P); await editor.loadLevel(); }
  else { await editor.rebuild(); editor.applyWorld(); editor.commit('add'); }
  if (selectId && editor.map.has(selectId)) editor.select(selectId);
  return log;
}


// ---------------- guided tour ----------------
const TOUR = [
  ['#viewport', '👋 Welcome Boss!', 'Ye aapka 3D game editor hai. Ek ungli se ghumao, do ungli se zoom/move. Object par tap = select.'],
  ['#tabs [data-tab="add"]', '➕ Add', 'Yahan se shapes, Player, Enemy, Car, Terrain ⛰, Fire ✨, Sound 🔊 aur 60+ ready models (jaanwar, furniture, hathiyar) daalo.'],
  ['#tools', '🛠 Tools', 'Move / Rotate / Scale. Magnet = grid snap, 🎯 = selected par focus, ⧉ copy, 🗑 delete.'],
  ['#tabs [data-tab="props"]', '🔧 Props', 'Selected object ka color, physics aur Behaviours: Player, Car, Enemy AI, Coin, Pickup, Health… Terrain ho to yahin 🖌 Sculpt.'],
  ['#tabs [data-tab="world"]', '🌍 World', 'Aasmaan, baarish/barf, music, sound effects, player health, Levels 🗺 aur Start menu yahan.'],
  ['#tabs [data-tab="ai"]', '🤖 AI', 'Hinglish mein bolo "jungle level banao" — AI bana dega. 🧪 Test button game ki galtiyan dhoondhta aur theek karta hai.'],
  ['#btnPlay', '▶ Play', 'Kabhi bhi apna game khel ke dekho. Stop dabake wapas editor.'],
  ['#btnMenu', '☰ Menu', 'Naye templates (Racing, Shooter, Maze, Runner…), save, export HTML aur 📱 APK banana yahan se.'],
  [null, '🎉 Ready!', 'Bas! Ab banao apna game. Ye tour dubara AI tab ke 🎓 Tour button se dekh sakte ho.'],
];
function startTour(force) {
  if (!force && localStorage.getItem('gs.tour')) return;
  localStorage.setItem('gs.tour', '1');
  document.querySelector('.tour')?.remove();
  const hole = h('div', { class: 'hole' }), card = h('div', { class: 'card' }), wrap = h('div', { class: 'tour' }, hole, card);
  document.body.append(wrap);
  let i = 0;
  const show = () => {
    const [sel, title, text] = TOUR[i];
    const el = sel && document.querySelector(sel);
    if (el) { const r = el.getBoundingClientRect(); Object.assign(hole.style, { display: '', left: r.left - 4 + 'px', top: r.top - 4 + 'px', width: r.width + 8 + 'px', height: r.height + 8 + 'px' }); }
    else Object.assign(hole.style, { display: '', left: '50%', top: '40%', width: '0px', height: '0px' });
    const r = el ? el.getBoundingClientRect() : { top: innerHeight / 2, bottom: innerHeight / 2 };
    card.style.top = r.top > innerHeight * 0.5 ? Math.max(10, r.top - 190) + 'px' : Math.min(innerHeight - 200, r.bottom + 14) + 'px';
    card.innerHTML = '';
    card.append(h('h3', {}, title), h('p', {}, text), h('div', { class: 'btns' },
      h('span', { class: 'muted', style: 'flex:1;align-self:center' }, `${i + 1}/${TOUR.length}`),
      i < TOUR.length - 1 ? h('button', { class: 'btn small', onclick: () => wrap.remove() }, 'Skip') : null,
      h('button', { class: 'btn small pri', onclick: () => { i++; if (i >= TOUR.length) wrap.remove(); else show(); } }, i < TOUR.length - 1 ? 'Next ›' : 'Shuru karo 🚀')));
  };
  show();
}

// ---------------- boot ----------------
(async () => {
  try {
    const cur = localStorage.getItem('gs.current');
    let p = cur ? await store.get(cur).catch(() => null) : null;
    if (p) await openProject(p, cur);
    else await openProject(TEMPLATES.platformer.make());
    setTab('add');
    $('#boot').remove();
    if (!cur) toast('▶ Play dabake demo game khelo!', 3500);
    setTimeout(() => startTour(false), 900);
  } catch (e) {
    console.error(e);
    const b = $('#boot'); b.classList.add('err');
    b.querySelector('small').textContent = 'Error: ' + (e && e.message);
  }
})();

window.addEventListener('beforeunload', () => { saveNow(); });
document.addEventListener('visibilitychange', () => { if (document.hidden) saveNow(); });
window.gsApp = { applyActions, localAssistant, exportAPK, buildGameHTML, iconPNG, openTester, startTour, openProject, TEMPLATES, play: (m) => play(m), stop: () => stopPlay(), switchLevel, setTab, renderInspector, renderWorld };
