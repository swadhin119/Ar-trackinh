// Starter projects.
import { defaultEntity as E, newProject } from 'core';

const lights = () => [
  E('sun', { name: 'Sun' }),
  E('hemi', { name: 'Sky Light' }),
];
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
};
