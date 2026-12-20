import { serializeProject, loadProjectJSON } from 'core';
// Project storage (IndexedDB), file import and file export (browser download or Android bridge).
const DB = 'game-studio', STORE = 'projects', PREFABS = 'prefabs';

function db() {
  return new Promise((res, rej) => {
    const r = indexedDB.open(DB, 2);
    r.onupgradeneeded = () => {
      const d = r.result;
      if (!d.objectStoreNames.contains(STORE)) d.createObjectStore(STORE, { keyPath: 'id' });
      if (!d.objectStoreNames.contains(PREFABS)) d.createObjectStore(PREFABS, { keyPath: 'id' });
    };
    r.onsuccess = () => res(r.result);
    r.onerror = () => rej(r.error);
  });
}
async function tx(mode, fn, name = STORE) {
  const d = await db();
  return new Promise((res, rej) => {
    const t = d.transaction(name, mode); const st = t.objectStore(name);
    const out = fn(st);
    t.oncomplete = () => res(out && 'result' in out ? out.result : out);
    t.onerror = () => rej(t.error);
  });
}

export const store = {
  list: () => tx('readonly', (s) => s.getAll()).then((a) => (a || []).map(({ id, name, updated, thumb }) => ({ id, name, updated, thumb })).sort((a, b) => b.updated - a.updated)),
  get: (id) => tx('readonly', (s) => s.get(id)).then((r) => (r ? loadProjectJSON(r.data) : null)),
  put: (id, project, thumb) => tx('readwrite', (s) => s.put({ id, name: project.name, updated: Date.now(), thumb, data: serializeProject(project) })),
  del: (id) => tx('readwrite', (s) => s.delete(id)),
};

// User's own reusable models ("My Library"), shared by all projects.
export const prefabs = {
  list: () => tx('readonly', (s) => s.getAll(), PREFABS).then((a) => (a || []).map(({ id, name, thumb, created }) => ({ id, name, thumb, created })).sort((a, b) => b.created - a.created)),
  get: (id) => tx('readonly', (s) => s.get(id), PREFABS),
  put: (pf) => tx('readwrite', (s) => s.put({ created: Date.now(), ...pf }), PREFABS),
  del: (id) => tx('readwrite', (s) => s.delete(id), PREFABS),
};

export function pickFiles(accept, multiple = false) {
  return new Promise((res) => {
    const i = document.createElement('input');
    i.type = 'file'; i.accept = accept; i.multiple = multiple;
    i.style.display = 'none';
    i.onchange = () => { res([...i.files]); i.remove(); };
    document.body.appendChild(i);
    i.click();
  });
}

export const readBuffer = (f) => new Promise((res, rej) => { const r = new FileReader(); r.onload = () => res(r.result); r.onerror = rej; r.readAsArrayBuffer(f); });
export const readText = (f) => new Promise((res, rej) => { const r = new FileReader(); r.onload = () => res(r.result); r.onerror = rej; r.readAsText(f); });

// Save a text/binary file. In the Android app blob downloads don't work, so we stream
// base64 chunks to the native bridge which writes into Downloads/GameStudio.
export async function saveFile(name, mime, content) {
  const blob = content instanceof Blob ? content : new Blob([content], { type: mime });
  const bridge = window.AndroidBridge;
  if (bridge && bridge.beginFile) {
    if (!bridge.beginFile(name, mime)) return false;
    const buf = new Uint8Array(await blob.arrayBuffer());
    const CH = 192 * 1024;
    for (let i = 0; i < buf.length; i += CH) {
      let s = ''; const part = buf.subarray(i, i + CH);
      for (let j = 0; j < part.length; j += 0x8000) s += String.fromCharCode.apply(null, part.subarray(j, j + 0x8000));
      if (!bridge.append(btoa(s))) return false;
    }
    return bridge.finishFile();
  }
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob); a.download = name;
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 4000);
  return true;
}
