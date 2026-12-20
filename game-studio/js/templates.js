// Starter projects.
import { defaultEntity as E, newProject, uid } from 'core';
import { LIBRARY } from './library.js';

const lights = () => [
  E('sun', { name: 'Sun' }),
  E('hemi', { name: 'Sky Light' }),
];
// a group (empty parent + children) built from a LIBRARY item
function libGroup(label, extra = {}, stripPhysics = false) {
  const it = LIBRARY.find((x) => x.label === label);
  const g = E('empty', { name: label, ...extra });
  const kids = it.make().map((c) => { c.id = uid(); c.parent = g.id; if (stripPhysics) c.physics = { ...c.physics, body: 'none' }; return c; });
  return [g, ...kids];
}
const deg = (r) => r * 180 / Math.PI;
const box = (name, pos, scale, color, extra = {}) => E('box', { name, pos, scale, mat: { color }, physics: { body: 'static' }, ...extra });

export const TEMPLATES = {
  empty: {
    label: '⬜ Empty scene', desc: 'Ground + lights',
    make() {
      const p = newProject('New Game');
      p.entities.push(...lights(), box('Ground', [0, -0.5, 0], [30, 1, 30], '#6aa86a'));
      return p;
    },
  },
  platformer: {
    label: '🏃 3D Platformer', desc: 'Player, coins, moving platforms, enemy, goal',
    make() {
      const p = newProject('Platformer');
      p.world.startText = 'Coins jama karo aur 💎 tak pahucho!';
      p.editorCam = { pos: [14, 12, 18], target: [0, 1, 0] };
      const coin = (x, y, z) => E('torus', { name: 'Coin', pos: [x, y, z], scale: [0.8, 0.8, 0.8], mat: { color: '#ffcc33', metal: 1, rough: 0.25, emissive: '#ff9900', emissiveI: 0.35 }, beh: { collect: { points: 1 }, rotate: { x: 0, y: 140, z: 0 } }, tags: 'coin' });
      p.entities.push(
        ...lights(),
        box('Ground', [0, -0.5, 0], [30, 1, 30], '#5fa35a'),
        E('capsule', { name: 'Player', pos: [0, 1, 6], mat: { color: '#ff7a59', rough: 0.4 }, beh: { player: { speed: 6, jump: 9, camDist: 8, cam: 'third' } } }),
        box('Step 1', [4, 0.5, 2], [3, 1, 3], '#d8c49a'),
        box('Step 2', [7, 1.5, -1], [3, 1, 3], '#d8c49a'),
        box('Moving Platform', [3, 2.6, -5], [3, 0.4, 3], '#8ecae6', { beh: { move: { axis: 'x', dist: 3, speed: 2 } } }),
        box('High Ground', [-4, 3, -9], [6, 1, 6], '#d8c49a'),
        E('ramp', { name: 'Ramp', pos: [-9, 0.5, 2], rot: [0, 90, 0], scale: [3, 1, 3], mat: { color: '#c9a37a' }, physics: { body: 'static' } }),
        E('cylinder', { name: 'Bounce Pad', pos: [-9, 0.1, -4], scale: [2, 0.2, 2], mat: { color: '#22d3ee', emissive: '#0891b2', emissiveI: 0.6 }, physics: { body: 'static' }, beh: { bounce: { power: 16 } } }),
        E('box', { name: 'Spinner', pos: [0, 0.4, -1], scale: [7, 0.4, 0.4], mat: { color: '#ef4444', emissive: '#7f1d1d', emissiveI: 0.4 }, physics: { body: 'static' }, beh: { rotate: { x: 0, y: 70, z: 0 }, hazard: {} } }),
        E('sphere', { name: 'Enemy', pos: [9, 0.5, -9], scale: [0.9, 0.9, 0.9], mat: { color: '#7c3aed', rough: 0.3 }, beh: { ai: { mode: 'enemy', speed: 1.8, chase: 3.5, sight: 8, radius: 5 }, hazard: {} } }),
        E('capsule', { name: 'Shooter', pos: [-6, 4.25, -10.5], mat: { color: '#dc2626' }, beh: { ai: { mode: 'guard', speed: 1.5, chase: 2, sight: 12, radius: 2, shoot: true, rate: 2, bullet: 8, keep: 7 }, hazard: {} } }),
        E('capsule', { name: 'Villager', pos: [-3, 0.75, 7], mat: { color: '#eab308' }, beh: { ai: { mode: 'npc', speed: 1, radius: 3, say: 'Namaste! Coins jama karo, purple enemy se bacho!', talk: 3 } } }),
        E('icosa', { name: 'Goal Gem', pos: [-4, 4.4, -9], scale: [1.2, 1.2, 1.2], mat: { color: '#38bdf8', metal: 0.3, rough: 0.1, emissive: '#0ea5e9', emissiveI: 0.8 }, beh: { goal: { text: 'Level Complete! 🏆' }, rotate: { x: 0, y: 90, z: 0 } } }),
        E('text', { name: 'Title', pos: [3, 5, -13], text: { value: 'My First Game', size: 1.4 }, mat: { color: '#ffd166' } }),
        coin(4, 1.8, 2), coin(7, 2.8, -1), coin(3, 3.6, -5), coin(-2, 1, 3), coin(2, 1, 6), coin(-9, 6, -4), coin(-6, 4.2, -9),
      );
      return p;
    },
  },
  physics: {
    label: '🧱 Physics playground', desc: 'Stacked boxes, balls, ramp; tap the red button',
    make() {
      const p = newProject('Physics Fun');
      p.editorCam = { pos: [12, 9, 14], target: [0, 1.5, 0] };
      p.entities.push(...lights(), box('Ground', [0, -0.5, 0], [40, 1, 40], '#8d99ae'));
      const colors = ['#ef476f', '#ffd166', '#06d6a0', '#118ab2', '#f78c6b'];
      for (let y = 0; y < 5; y++) for (let x = 0; x < 5 - y; x++) {
        p.entities.push(E('box', { name: 'Crate', pos: [x - (4 - y) / 2, 0.5 + y, 0], mat: { color: colors[(x + y) % 5] }, physics: { body: 'dynamic', mass: 1 } }));
      }
      p.entities.push(
        E('sphere', { name: 'Ball', pos: [-6, 6, 0], mat: { color: '#f8fafc', metal: 0.6, rough: 0.2 }, physics: { body: 'dynamic', mass: 3, bounce: 0.6 } }),
        E('ramp', { name: 'Ramp', pos: [-6, 1, 0], rot: [0, 180, 0], scale: [4, 2, 3], mat: { color: '#b08968' }, physics: { body: 'static' } }),
        E('cylinder', { name: 'Button', pos: [6, 0.25, 4], scale: [1.4, 0.5, 1.4], mat: { color: '#ef4444', emissive: '#991b1b', emissiveI: 0.5 }, physics: { body: 'static' },
          script: `// Tap the red button to drop a new ball\nfunction onTap(point) {\n  game.spawn('Ball', { x: (Math.random() - 0.5) * 4, y: 10, z: (Math.random() - 0.5) * 4 });\n  game.addScore(1);\n  game.sound(500, 0.1);\n}` }),
        E('text', { name: 'Hint', pos: [6, 1.6, 4], text: { value: 'Tap me!', size: 0.9 }, mat: { color: '#ffffff' } }),
      );
      return p;
    },
  },
  racing: {
    label: '🏎 Racing', desc: 'Car, oval track, checkpoints, time limit',
    make() {
      const p = newProject('Racing');
      p.world.startText = '🏁 Saare rings se guzro! Joystick = gas/steer, ⛔ = drift, 🔥 = boost';
      p.world.timeLimit = 90; p.world.music = 'builtin:action'; p.world.winText = '🏆 Race jeet gaye!'; p.world.loseText = '⏰ Time khatam!';
      p.editorCam = { pos: [0, 45, 55], target: [0, 0, 0] };
      p.entities.push(...lights(), box('Ground', [0, -0.5, 0], [140, 1, 140], '#5c8a4e'));
      p.entities.push(E('cylinder', { name: 'Track', pos: [0, 0.01, 0], scale: [58, 0.02, 38], mat: { color: '#3b3f46', rough: 0.95 }, physics: { body: 'none' }, shadow: { cast: false, receive: true } }));
      p.entities.push(E('cylinder', { name: 'Infield', pos: [0, 0.02, 0], scale: [42, 0.02, 22], mat: { color: '#6aa84f' }, physics: { body: 'none' }, shadow: { cast: false, receive: true } }));
      const ring = (a, b, n, color, name) => {
        for (let i = 0; i < n; i++) {
          const t0 = (i / n) * Math.PI * 2, t1 = ((i + 1) / n) * Math.PI * 2;
          const x0 = a * Math.cos(t0), z0 = b * Math.sin(t0), x1 = a * Math.cos(t1), z1 = b * Math.sin(t1);
          const len = Math.hypot(x1 - x0, z1 - z0);
          p.entities.push(box(name, [(x0 + x1) / 2, 0.5, (z0 + z1) / 2], [0.6, 1, len + 0.3], i % 2 ? '#f8fafc' : color, { rot: [0, deg(Math.atan2(x1 - x0, z1 - z0)), 0] }));
        }
      };
      ring(20, 10, 28, '#ef4444', 'Inner Wall'); ring(30, 20, 40, '#ef4444', 'Outer Wall');
      for (let i = 0; i < 8; i++) {
        const t = (i / 8) * Math.PI * 2 + Math.PI / 8, x = 25 * Math.cos(t), z = 15 * Math.sin(t);
        p.entities.push(E('torus', { name: 'Checkpoint', pos: [x, 2.9, z], rot: [0, deg(Math.atan2(-25 * Math.sin(t), 15 * Math.cos(t))), 0], scale: [5, 5, 5], tags: 'checkpoint', mat: { color: '#facc15', emissive: '#f59e0b', emissiveI: 0.8 }, beh: { collect: { points: 10 } } }));
      }
      p.entities.push(E('icosa', { name: 'Boost', pos: [-25, 0.8, 0], scale: [0.8, 0.8, 0.8], mat: { color: '#22d3ee', emissive: '#06b6d4', emissiveI: 1 }, beh: { pickup: { kind: 'speed', amount: 4 }, rotate: { x: 0, y: 120, z: 0 } } }));
      for (let i = 0; i < 5; i++) p.entities.push(E('cone', { name: 'Cone', pos: [22 + (i % 2) * 4, 0.4, -4 + i * 2], scale: [0.5, 0.8, 0.5], mat: { color: '#f97316' }, physics: { body: 'dynamic', mass: 0.3 } }));
      p.entities.push(...libGroup('Car', { pos: [25, 0.2, -3], beh: { vehicle: { speed: 22, accel: 12, turn: 2.2, grip: 0.85, camDist: 9 } } }, true));
      return p;
    },
  },
  shooter: {
    label: '🔫 Shooter arena', desc: 'Gun player, HP bar, enemies with health, pickups',
    make() {
      const p = newProject('Shooter');
      p.world.startText = '🔫 B dabao goli chalane ko. Saare enemies khatam karo!';
      p.world.hp = 100; p.world.lives = 3; p.world.music = 'builtin:action'; p.world.winText = '🏆 Arena saaf!';
      p.editorCam = { pos: [0, 30, 32], target: [0, 0, 0] };
      p.entities.push(...lights(), box('Floor', [0, -0.5, 0], [40, 1, 40], '#7c8591'));
      for (const [x, z, sx, sz] of [[0, 20, 40, 1], [0, -20, 40, 1], [20, 0, 1, 40], [-20, 0, 1, 40]]) p.entities.push(box('Wall', [x, 1.5, z], [sx, 3, sz], '#4b5563'));
      for (const [x, z, s] of [[-8, -6, 3], [8, -6, 3], [0, 4, 4], [-12, 10, 2], [12, 10, 2], [-5, -13, 2], [6, 13, 2]]) p.entities.push(box('Cover', [x, s / 2, z], [s, s, s], '#a16207'));
      p.entities.push(E('capsule', { name: 'Player', pos: [0, 1, 16], mat: { color: '#0ea5e9' }, beh: { player: { speed: 6.5, jump: 8, camDist: 7, cam: 'third', gun: true, fireRate: 0.22, damage: 1, ammo: 60 } } }));
      const shooter = (x, z) => E('capsule', { name: 'Soldier', pos: [x, 0.8, z], mat: { color: '#dc2626' }, beh: { ai: { mode: 'guard', speed: 1.8, chase: 2.5, sight: 16, radius: 4, shoot: true, rate: 1.6, bullet: 12, damage: 10, keep: 8, alert: 14 }, health: { hp: 3, score: 20, bar: true } } });
      const chaser = (x, z) => E('sphere', { name: 'Drone', pos: [x, 0.6, z], scale: [1.1, 1.1, 1.1], mat: { color: '#7c3aed', emissive: '#4c1d95', emissiveI: 0.5 }, beh: { ai: { mode: 'enemy', speed: 2, chase: 4.2, sight: 12, radius: 6, alert: 12 }, hazard: { damage: 15 }, health: { hp: 2, score: 10, bar: true } } });
      p.entities.push(shooter(-10, -14), shooter(10, -14), shooter(0, -4), chaser(-14, 0), chaser(14, 0), chaser(0, -16));
      p.entities.push(E('box', { name: 'Health Pack', pos: [-16, 0.5, 16], scale: [0.6, 0.6, 0.6], mat: { color: '#ef4444', emissive: '#b91c1c', emissiveI: 0.5 }, beh: { pickup: { kind: 'health', amount: 40 }, rotate: { x: 0, y: 90, z: 0 } } }));
      p.entities.push(E('box', { name: 'Health Pack', pos: [16, 0.5, -2], scale: [0.6, 0.6, 0.6], mat: { color: '#ef4444', emissive: '#b91c1c', emissiveI: 0.5 }, beh: { pickup: { kind: 'health', amount: 40 }, rotate: { x: 0, y: 90, z: 0 } } }));
      p.entities.push(E('box', { name: 'Ammo', pos: [16, 0.4, 16], scale: [0.7, 0.45, 0.45], mat: { color: '#65a30d' }, beh: { pickup: { kind: 'ammo', amount: 30 }, rotate: { x: 0, y: 90, z: 0 } } }));
      p.entities.push(E('box', { name: 'Ammo', pos: [-16, 0.4, -2], scale: [0.7, 0.45, 0.45], mat: { color: '#65a30d' }, beh: { pickup: { kind: 'ammo', amount: 30 }, rotate: { x: 0, y: 90, z: 0 } } }));
      p.entities.push(E('sphere', { name: 'Shield', pos: [0, 0.8, 10], scale: [0.6, 0.6, 0.6], mat: { color: '#38bdf8', emissive: '#0284c7', emissiveI: 0.8, opacity: 0.8 }, beh: { pickup: { kind: 'shield', amount: 6 } } }));
      return p;
    },
  },
  maze: {
    label: '🌀 Maze', desc: 'Random maze, coins, smart enemies, exit',
    make() {
      const p = newProject('Maze');
      const N = 7, C = 4, H = 2.6, off = (N - 1) / 2;
      p.world.startText = '🌀 Maze se bahar niklo (💎)! Enemies rasta dhoondh ke aayenge.';
      p.world.music = 'builtin:spooky'; p.world.fog = true; p.world.fogDensity = 0.03; p.world.fogColor = '#1f2937'; p.world.skyTop = '#111827'; p.world.skyBottom = '#374151';
      p.editorCam = { pos: [0, 34, 22], target: [0, 0, 0] };
      p.entities.push(...lights(), box('Floor', [0, -0.5, 0], [N * C + 2, 1, N * C + 2], '#556b2f'));
      // walls[i][j] = { e, s } : east / south wall present
      const W = [...Array(N)].map(() => [...Array(N)].map(() => ({ e: true, s: true })));
      const seen = new Set(['0,0']), stack = [[0, 0]];
      while (stack.length) {
        const [i, j] = stack[stack.length - 1];
        const nb = [[1, 0], [-1, 0], [0, 1], [0, -1]].map(([a, b]) => [i + a, j + b]).filter(([a, b]) => a >= 0 && b >= 0 && a < N && b < N && !seen.has(a + ',' + b));
        if (!nb.length) { stack.pop(); continue; }
        const [a, b] = nb[Math.floor(Math.random() * nb.length)];
        if (a > i) W[i][j].e = false; if (a < i) W[a][b].e = false; if (b > j) W[i][j].s = false; if (b < j) W[a][b].s = false;
        seen.add(a + ',' + b); stack.push([a, b]);
      }
      const cx = (i) => (i - off) * C;
      const wall = (x, z, sx, sz) => p.entities.push(box('Maze Wall', [x, H / 2, z], [sx, H, sz], '#9ca3af'));
      for (let i = 0; i < N; i++) { wall(cx(i), cx(0) - C / 2, C + 0.4, 0.4); wall(cx(0) - C / 2, cx(i), 0.4, C + 0.4); }
      for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) {
        if (W[i][j].e && !(i === N - 1 && j === N - 1)) wall(cx(i) + C / 2, cx(j), 0.4, C + 0.4);
        if (W[i][j].s) wall(cx(i), cx(j) + C / 2, C + 0.4, 0.4);
      }
      p.entities.push(E('capsule', { name: 'Player', pos: [cx(0), 1, cx(0)], rot: [0, 180, 0], mat: { color: '#ff7a59' }, beh: { player: { speed: 5, jump: 6, camDist: 5, cam: 'third' } } }));
      p.entities.push(E('icosa', { name: 'Exit', pos: [cx(N - 1) + C / 2 + 1.2, 1, cx(N - 1)], scale: [1.2, 1.2, 1.2], mat: { color: '#38bdf8', emissive: '#0ea5e9', emissiveI: 1 }, beh: { goal: { text: '🏆 Maze se nikal gaye!' }, rotate: { x: 0, y: 90, z: 0 } } }));
      p.entities.push(E('point', { name: 'Exit Light', pos: [cx(N - 1) + C / 2 + 1.2, 2.5, cx(N - 1)], light: { color: '#38bdf8', intensity: 10, distance: 10 } }));
      // coins in dead ends
      const walls = (i, j) => (W[i][j].e ? 1 : 0) + (W[i][j].s ? 1 : 0) + (i === 0 || W[i - 1][j].e ? 1 : 0) + (j === 0 || W[i][j - 1].s ? 1 : 0);
      for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) if ((i || j) && walls(i, j) >= 3) p.entities.push(E('torus', { name: 'Coin', pos: [cx(i), 1, cx(j)], scale: [0.7, 0.7, 0.7], mat: { color: '#ffcc33', metal: 1, rough: 0.25, emissive: '#ff9900', emissiveI: 0.4 }, beh: { pickup: { kind: 'points', amount: 5 }, rotate: { x: 0, y: 140, z: 0 } } }));
      const enemy = (i, j) => E('sphere', { name: 'Ghost', pos: [cx(i), 0.6, cx(j)], mat: { color: '#a855f7', emissive: '#7e22ce', emissiveI: 0.6, opacity: 0.85 }, beh: { ai: { mode: 'enemy', speed: 1.4, chase: 2.6, sight: 9, radius: 6, alert: 10 }, hazard: { damage: 25 } } });
      p.entities.push(enemy(N - 1, 0), enemy(0, N - 1), enemy(off | 0, off | 0));
      return p;
    },
  },
  runner: {
    label: '🏃 Endless runner', desc: 'Runs forward forever, dodge blocks, collect coins',
    make() {
      const p = newProject('Runner');
      p.world.startText = '🏃 Joystick se left/right, ⤒ jump. Blocks se bacho!'; p.world.music = 'builtin:retro'; p.world.lives = 3;
      p.editorCam = { pos: [10, 8, 10], target: [0, 0, -10] };
      p.entities.push(...lights(), box('Ground', [0, -0.5, -60], [10, 1, 300], '#64748b'));
      p.entities.push(E('capsule', { name: 'Player', pos: [0, 1, 0], mat: { color: '#f97316' }, beh: { player: { speed: 6, jump: 8, camDist: 7, cam: 'third', runner: true, runSpeed: 9, speedUp: 0.15 } } }));
      // templates the spawner copies (kept far behind the start)
      p.entities.push(box('Block', [0, 0.75, 400], [2.4, 1.5, 1], '#ef4444', { beh: { hazard: { damage: 25 } } }));
      p.entities.push(E('torus', { name: 'Coin', pos: [0, 1, 404], scale: [0.7, 0.7, 0.7], mat: { color: '#ffcc33', metal: 1, rough: 0.25, emissive: '#ff9900', emissiveI: 0.4 }, beh: { pickup: { kind: 'points', amount: 1 }, rotate: { x: 0, y: 160, z: 0 } } }));
      p.entities.push(E('empty', { name: 'Spawner', pos: [0, 0, 0], script: `// Endless runner: ground follows the player, obstacles + coins spawn ahead
let nextZ = -25; const live = [];
function update(dt) {
  const pl = game.player; if (!pl) return;
  const pz = pl.position.z;
  if (pz > nextZ + 130) nextZ = pz - 25; // after a respawn
  const g = game.find('Ground'); if (g) g.setPosition(0, -0.5, pz - 60);
  while (nextZ > pz - 110) {
    const z = nextZ, lane = [-3, 0, 3][Math.floor(Math.random() * 3)], r = Math.random();
    if (r < 0.6) game.spawn('Block', { x: lane, y: 0.75, z }).then((h) => h && live.push([h, z]));
    else for (let i = 0; i < 4; i++) game.spawn('Coin', { x: lane, y: 1, z: z - i * 2 }).then((h) => h && live.push([h, z]));
    nextZ -= 9 + Math.random() * 7;
  }
  for (let i = live.length - 1; i >= 0; i--) if (live[i][1] > pz + 15 || live[i][1] < pz - 160) { game.destroy(live[i][0]); live.splice(i, 1); }
  const d = Math.floor(-pz / 10);
  if (d > (game.vars.d || 0)) { game.vars.d = d; game.addScore(1); }
}` }));
      return p;
    },
  },
};
