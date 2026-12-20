// 🧪 AI Game Tester: checks the current level for problems a player would hit (can't reach the
// goal, nothing to stand on, no way to win, broken scripts...) and offers one-tap fixes.
// Runs fully offline on the editor's scene; Claude can add a design review on top.
import * as THREE from 'engine';
import { LIGHTS, defaultEntity } from 'core';

const box3 = new THREE.Box3();
function bounds(editor, e) {
  const r = editor.map.get(e.id); if (!r) return null;
  r.updateWorldMatrix(true, true);
  box3.makeEmpty();
  r.traverse((o) => { if (o.isMesh && !o.userData.helper && o.name !== '__helper' && o.visible !== false && !(o.parent && o.parent.userData && o.parent.userData.helper)) box3.expandByObject(o); });
  return box3.isEmpty() ? null : box3.clone();
}

// surfaces you can stand on: top face rectangles of solid things (+ terrain as a big area)
function surfaces(editor, P) {
  const out = [];
  const solid = (e) => e.physics && (e.physics.body === 'static' || e.physics.body === 'kinematic') && !e.beh?.hazard && !e.beh?.collect && !e.beh?.goal && !e.beh?.pickup;
  const byId = new Map(P.entities.map((e) => [e.id, e]));
  const anc = (e, f) => { let p = e; while (p) { if (f(p)) return true; p = byId.get(p.parent); } return false; };
  for (const e of P.entities) {
    if (!solid(e) || e.visible === false) continue;
    if (anc(e, (x) => x.beh?.player || x.beh?.vehicle || x.beh?.ai)) continue;
    const b = bounds(editor, e); if (!b) continue;
    const mv = e.beh?.move; let ext = 0, up = 0;
    if (mv) { if (mv.axis === 'y') up = mv.dist || 0; else ext = mv.dist || 0; }
    out.push({ e, min: b.min, max: b.max, top: b.max.y + up, ext, bounce: e.beh?.bounce ? (e.beh.bounce.power ?? 16) : 0, terrain: e.type === 'terrain' });
  }
  return out;
}
const rectDist = (s, x, z) => Math.hypot(Math.max(s.min.x - s.ext - x, 0, x - s.max.x - s.ext), Math.max(s.min.z - s.ext - z, 0, z - s.max.z - s.ext));
const rectGap = (a, b) => Math.hypot(Math.max(a.min.x - a.ext - b.max.x - b.ext, 0, b.min.x - b.ext - a.max.x - a.ext), Math.max(a.min.z - a.ext - b.max.z - b.ext, 0, b.min.z - b.ext - a.max.z - a.ext));

export function testGame(editor) {
  const P = editor.project, W = P.world, ents = P.entities, issues = [];
  const add = (sev, msg, fix, fixLabel) => issues.push({ sev, msg, fix, fixLabel });
  const g = Math.abs(W.gravity ?? -20) || 20;
  const player = ents.find((e) => e.beh?.player) || ents.find((e) => e.beh?.vehicle);
  const cfg = player ? (player.beh.player || player.beh.vehicle) : null;
  const isCar = !!(player && player.beh.vehicle && !player.beh.player);

  // ---- lights ----
  if (!ents.some((e) => LIGHTS.includes(e.type))) add('error', 'Scene mein koi light nahi hai — game andhera dikhega.', (Pp) => { Pp.entities.push(defaultEntity('sun'), defaultEntity('hemi')); }, '☀️ Sun + Sky light lagao');

  // ---- player ----
  if (!player) {
    const cam = ents.some((e) => e.type === 'camera');
    add('warn', cam ? 'Player nahi hai — game sirf camera se dikhega (koi control nahi).' : 'Player nahi hai — game ek fixed view se dikhega, chalane ko kuch nahi (sirf tap/scripts).',
      (Pp) => { Pp.entities.push(defaultEntity('capsule', { name: 'Player', pos: [0, 1, 0], mat: { color: '#ff7a59' }, beh: { player: { speed: 6, jump: 9, camDist: 8, cam: 'third' } } })); }, '🏃 Player add karo');
  }

  const surf = surfaces(editor, P);
  const pb = player ? bounds(editor, player) : null;
  const ppos = player ? new THREE.Vector3(...player.pos) : new THREE.Vector3();
  const footY = pb ? pb.min.y : ppos.y;

  // ---- ground under the player ----
  let start = null;
  if (player) {
    let best = null;
    for (const s of surf) if (rectDist(s, ppos.x, ppos.z) < 0.3 && s.max.y <= footY + 0.6 && (!best || s.max.y > best.max.y)) best = s;
    start = best;
    if (!best) add('error', `"${player.name}" ke neeche zameen nahi hai — game shuru hote hi gir jayega.`,
      (Pp) => { Pp.entities.push(defaultEntity('box', { name: 'Ground', pos: [ppos.x, -0.5, ppos.z], scale: [30, 1, 30], mat: { color: '#6aa86a' }, physics: { body: 'static' } })); }, '🟩 Neeche ground daalo');
    // stuck inside something?
    if (pb) for (const s of surf) {
      if (s.terrain) continue;
      const inside = pb.min.x < s.max.x - 0.05 && pb.max.x > s.min.x + 0.05 && pb.min.z < s.max.z - 0.05 && pb.max.z > s.min.z + 0.05 && pb.min.y < s.max.y - 0.15 && pb.max.y > s.min.y + 0.15;
      if (inside) { const dy = s.max.y - pb.min.y + 0.05; add('warn', `"${player.name}" "${s.e.name}" ke andar phansa hai.`, (Pp) => { const p = Pp.entities.find((x) => x.id === player.id); p.pos[1] = +(p.pos[1] + dy).toFixed(2); }, '⬆ Upar uthao'); break; }
    }
    const killY = W.killY ?? -30;
    if (start && start.max.y < killY + 1) add('warn', `Fall limit (${killY}) zameen se upar hai — player turant life khoyega.`, (Pp) => { Pp.world.killY = Math.floor(start.max.y - 20); }, '🔧 Fall limit theek karo');
    for (const h of ents) {
      if (!h.beh?.hazard) continue; const b = bounds(editor, h); if (!b) continue;
      if (Math.hypot((b.min.x + b.max.x) / 2 - ppos.x, (b.min.z + b.max.z) / 2 - ppos.z) < 2.2 && !h.beh.ai) add('warn', `Hazard "${h.name}" player ke spawn ke bilkul paas hai.`);
    }
  }

  // ---- reachability (platform graph) ----
  let jumpH = 0, reach = 0;
  const reachable = new Set();
  if (player && !isCar && start) {
    const v = cfg.jump ?? 9; jumpH = (v * v) / (2 * g) * (cfg.doubleJump ? 1.8 : 1);
    const air = 2 * v / g * (cfg.doubleJump ? 1.6 : 1); reach = Math.max(1.5, (cfg.speed ?? 6) * air * 0.8);
    const q = [start]; reachable.add(start);
    while (q.length) {
      const a = q.shift();
      const up = a.bounce ? (a.bounce * a.bounce) / (2 * g) : jumpH;
      for (const b of surf) {
        if (reachable.has(b)) continue;
        const gap = rectGap(a, b), dh = b.top - a.top;
        const ok = dh <= up * 0.92 && gap <= reach * (dh > 0 ? 0.75 : 1) + Math.max(0, -dh) * 0.6;
        if (ok) { reachable.add(b); q.push(b); }
      }
    }
  }
  const canReach = (e) => {
    if (!player || isCar || !start) return true;
    const b = bounds(editor, e); if (!b) return true;
    const cx = (b.min.x + b.max.x) / 2, cz = (b.min.z + b.max.z) / 2;
    for (const s of reachable) { const up = s.bounce ? (s.bounce * s.bounce) / (2 * g) : jumpH; if (rectDist(s, cx, cz) <= reach * 0.5 + 0.6 && b.min.y - s.top <= up + 1.4) return true; }
    return false;
  };
  const stairsTo = (e) => (Pp) => {
    // build steps from the closest reachable surface up to the target
    const b = bounds(editor, e), cx = (b.min.x + b.max.x) / 2, cz = (b.min.z + b.max.z) / 2;
    let best = null, bd = 1e9; for (const s of reachable) { const d = rectDist(s, cx, cz); if (d < bd) { bd = d; best = s; } }
    if (!best) return;
    const sx = THREE.MathUtils.clamp(cx, best.min.x, best.max.x), sz = THREE.MathUtils.clamp(cz, best.min.z, best.max.z);
    const dy = b.min.y - best.top, steps = Math.max(1, Math.ceil(dy / Math.max(0.5, jumpH * 0.55))), stepH = dy / steps;
    for (let i = 1; i <= steps; i++) {
      const t = i / (steps + 1), y = best.top + stepH * i - 0.25;
      Pp.entities.push(defaultEntity('box', { name: 'Step', pos: [+(sx + (cx - sx) * t).toFixed(2), +y.toFixed(2), +(sz + (cz - sz) * t).toFixed(2)], scale: [2.2, 0.5, 2.2], mat: { color: '#d8c49a' }, physics: { body: 'static' } }));
    }
  };

  // ---- win condition ----
  const goals = ents.filter((e) => e.beh?.goal), coins = ents.filter((e) => e.beh?.collect);
  const scripted = ents.some((e) => /game\.(win|nextLevel|gotoLevel)\s*\(/.test(e.script || '') || /!\s*(win|next)/.test(e.beh?.ai?.say || ''));
  const killables = ents.filter((e) => (e.beh?.health || (e.beh?.ai && e.beh.ai.mode !== 'npc' && e.beh.ai.mode !== 'wander')) && !e.beh.player && !e.beh.vehicle);
  const gun = !!cfg?.gun;
  if (player && !goals.length && !coins.length && !scripted && !(gun && killables.length) && !cfg?.runner && !(W.timeLimit > 0)) {
    add('warn', 'Jeetne ka koi tareeka nahi hai (goal, coins ya enemies ko maarna).', (Pp) => {
      const f = player.rot ? player.rot[1] * Math.PI / 180 : 0;
      Pp.entities.push(defaultEntity('icosa', { name: 'Goal', pos: [+(ppos.x - Math.sin(f) * 10).toFixed(1), 1, +(ppos.z - Math.cos(f) * 10).toFixed(1)], scale: [1.2, 1.2, 1.2], mat: { color: '#38bdf8', emissive: '#0ea5e9', emissiveI: 0.8 }, beh: { goal: { text: 'Level Complete! 🏆' }, rotate: { x: 0, y: 90, z: 0 } } }));
    }, '🏁 Goal add karo');
  }
  if (killables.length && !gun && !goals.length && !coins.length && player && !isCar && !scripted && killables.every((e) => e.beh.health)) add('warn', 'Health wale targets hain par player ke paas gun nahi.', (Pp) => { const p = Pp.entities.find((x) => x.id === player.id); p.beh.player.gun = true; }, '🔫 Player ko gun do');
  for (const e of goals) if (!canReach(e)) add('error', `Goal "${e.name}" tak player pahuch nahi sakta (bahut upar/door hai). Jump height ≈ ${jumpH.toFixed(1)} m.`, stairsTo(e), '🪜 Seedhiyan banao');
  const far = coins.filter((e) => !canReach(e));
  if (far.length) add('warn', `${far.length} collectible(s) pahuch se bahar: ${far.slice(0, 4).map((e) => e.name).join(', ')}${far.length > 4 ? '…' : ''}.`, (Pp) => {
    for (const c of far) { const x = Pp.entities.find((q) => q.id === c.id); const s = [...reachable].sort((a, b) => rectDist(a, x.pos[0], x.pos[2]) - rectDist(b, x.pos[0], x.pos[2]))[0]; if (s) x.pos[1] = +(s.top + 1).toFixed(2); }
  }, '⬇ Neeche le aao');

  // ---- time limit ----
  if (W.timeLimit > 0 && player && goals.length) {
    const d = Math.min(...goals.map((e) => Math.hypot(e.pos[0] - ppos.x, e.pos[2] - ppos.z)));
    const need = d / (isCar ? (cfg.speed ?? 18) * 0.5 : (cfg.speed ?? 6) * 0.6) * 2;
    if (need > W.timeLimit) add('warn', `Time limit (${W.timeLimit}s) shayad kam hai — goal ${d.toFixed(0)} m door hai.`, (Pp) => { Pp.world.timeLimit = Math.ceil(need / 10) * 10 + 10; }, '⏱ Time badhao');
  }
  if (W.timeLimit > 0 && !goals.length && coins.length > 0) { /* collect-all under a timer: fine */ }

  // ---- enemies ----
  if (player) for (const e of ents) {
    if (!(e.beh?.ai && e.beh.ai.mode !== 'npc') && !e.beh?.follow) continue;
    const d = Math.hypot(e.pos[0] - ppos.x, e.pos[2] - ppos.z);
    if (d < 4) add('warn', `Enemy "${e.name}" spawn ke bahut paas (${d.toFixed(1)} m) — player ko turant chot lagegi.`, (Pp) => { const x = Pp.entities.find((q) => q.id === e.id); const a = Math.atan2(x.pos[2] - ppos.z, x.pos[0] - ppos.x) || 0; x.pos[0] = +(ppos.x + Math.cos(a) * 8).toFixed(2); x.pos[2] = +(ppos.z + Math.sin(a) * 8).toFixed(2); }, '↔ Door karo');
    if (e.beh?.ai?.shoot && (e.beh.ai.rate ?? 1.5) < 0.5) add('warn', `"${e.name}" bahut tez goli chala raha hai (har ${e.beh.ai.rate}s).`, (Pp) => { Pp.entities.find((q) => q.id === e.id).beh.ai.rate = 1.2; }, '🐢 Dheema karo');
  }
  if (gun && cfg.ammo) {
    const hp = killables.reduce((s, e) => s + (e.beh.health?.hp ?? 2), 0) / Math.max(1, cfg.damage ?? 1);
    const ammoPk = ents.filter((e) => e.beh?.pickup?.kind === 'ammo').reduce((s, e) => s + (e.beh.pickup.amount || 15), 0);
    if (cfg.ammo + ammoPk < hp * 1.8) add('warn', `Ammo (${cfg.ammo + ammoPk}) enemies ke liye kam pad sakta hai (zaroorat ≈ ${Math.ceil(hp * 1.8)}).`, (Pp) => { Pp.entities.find((q) => q.id === player.id).beh.player.ammo = Math.ceil(hp * 2.5); }, '🔫 Ammo badhao');
  }

  // ---- scripts ----
  for (const e of ents) {
    if (!e.script || !e.script.trim()) continue;
    try { new Function('obj', 'game', 'THREE', e.script); } catch (err) { add('error', `"${e.name}" ki script mein galti: ${err.message}`); }
  }

  // ---- performance ----
  const shadowLights = ents.filter((e) => e.light && e.light.shadow && (e.type === 'point' || e.type === 'spot'));
  if (shadowLights.length > 3) add('warn', `${shadowLights.length} point/spot lights shadow daal rahi hain — phone par game slow hoga.`, (Pp) => { for (const l of shadowLights) Pp.entities.find((q) => q.id === l.id).light.shadow = false; }, '⚡ Unki shadow band karo');
  const meshDyn = ents.filter((e) => e.physics?.body === 'dynamic' && e.physics.shape === 'mesh');
  if (meshDyn.length > 5) add('warn', `${meshDyn.length} dynamic objects "Exact mesh" shape use kar rahe hain — slow physics.`, (Pp) => { for (const m of meshDyn) Pp.entities.find((q) => q.id === m.id).physics.shape = 'auto'; }, '⚡ Auto shape karo');
  if (ents.length > 500) add('warn', `${ents.length} objects — purane phone par game slow ho sakta hai.`);

  // ---- levels ----
  if (P.levels && P.levels.length > 1 && P.level < P.levels.length - 1 && !goals.length && !scripted && !coins.length && !(gun && killables.length)) add('warn', 'Is level ke baad aur levels hain par yahan jeetne (aage jaane) ka tareeka nahi.');

  // ---- summary ----
  const errors = issues.filter((i) => i.sev === 'error').length;
  const stats = { objects: ents.length, jumpH: +jumpH.toFixed(1), reach: +reach.toFixed(1), surfaces: surf.length, reachable: reachable.size, goals: goals.length, coins: coins.length, enemies: killables.length };
  if (!issues.length) issues.push({ sev: 'ok', msg: 'Sab theek lag raha hai! Koi badi problem nahi mili. ✅' });
  return { issues, errors, stats };
}

export async function applyFix(editor, fix) {
  fix(editor.project);
  await editor.rebuild(); editor.applyWorld(); editor.commit('fix');
}
