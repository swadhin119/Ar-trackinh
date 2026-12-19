// Built-in model library: ready-made models assembled from editable parts.
// Each item is an Empty group with child entities, so every part can be customised
// (colour, size, position, physics, behaviours...) like any other object.
import { defaultEntity as E } from 'core';

const P = (type, name, pos, scale, color, extra = {}) => E(type, { ...extra, name, pos, scale, mat: { color, ...(extra.mat || {}) } });
const solid = { physics: { body: 'static' } };

export const LIBRARY = [
  { icon: '🌳', label: 'Tree', make: () => [
    P('cylinder', 'Trunk', [0, 0.75, 0], [0.35, 1.5, 0.35], '#8b5a2b', { ...solid, mat: { rough: 0.9 } }),
    P('sphere', 'Leaves', [0, 2.1, 0], [1.8, 1.6, 1.8], '#3f9d4b', { mat: { rough: 0.8, flat: true } }),
    P('sphere', 'Leaves top', [0.2, 2.9, 0.1], [1.1, 1, 1.1], '#4fb35a', { mat: { rough: 0.8, flat: true } }),
  ] },
  { icon: '🌲', label: 'Pine Tree', make: () => [
    P('cylinder', 'Trunk', [0, 0.5, 0], [0.3, 1, 0.3], '#7a4a24', solid),
    P('cone', 'Layer 1', [0, 1.4, 0], [1.8, 1.4, 1.8], '#2e7d4f', { mat: { flat: true } }),
    P('cone', 'Layer 2', [0, 2.2, 0], [1.4, 1.2, 1.4], '#358f5b', { mat: { flat: true } }),
    P('cone', 'Layer 3', [0, 2.9, 0], [0.9, 1, 0.9], '#3fa368', { mat: { flat: true } }),
  ] },
  { icon: '🏠', label: 'House', make: () => [
    P('box', 'Walls', [0, 1.25, 0], [4, 2.5, 3.5], '#f1e3c6', solid),
    P('pyramid', 'Roof', [0, 3.3, 0], [5, 1.6, 4.4], '#b4443a', { ...solid, mat: { rough: 0.7 } }),
    P('box', 'Door', [0, 0.8, 1.76], [0.9, 1.6, 0.06], '#7b4b2a'),
    P('box', 'Window L', [-1.3, 1.5, 1.76], [0.8, 0.7, 0.05], '#9fd3ff', { mat: { metal: 0.2, rough: 0.1, emissive: '#3b82f6', emissiveI: 0.15 } }),
    P('box', 'Window R', [1.3, 1.5, 1.76], [0.8, 0.7, 0.05], '#9fd3ff', { mat: { metal: 0.2, rough: 0.1, emissive: '#3b82f6', emissiveI: 0.15 } }),
    P('box', 'Chimney', [1.2, 3.8, -0.6], [0.5, 1.2, 0.5], '#8d5b4c', solid),
  ] },
  { icon: '🚗', label: 'Car', make: () => {
    const wheel = (n, x, z) => P('cylinder', n, [x, 0.38, z], [0.76, 0.3, 0.76], '#1f2937', { rot: [0, 0, 90], mat: { rough: 0.9 } });
    return [
      P('box', 'Body', [0, 0.7, 0], [1.8, 0.6, 3.8], '#e63946', { ...solid, mat: { metal: 0.6, rough: 0.3 } }),
      P('box', 'Cabin', [0, 1.25, -0.2], [1.6, 0.55, 2], '#a8dadc', { mat: { metal: 0.4, rough: 0.1 } }),
      wheel('Wheel FL', -0.9, 1.2), wheel('Wheel FR', 0.9, 1.2), wheel('Wheel BL', -0.9, -1.2), wheel('Wheel BR', 0.9, -1.2),
      P('box', 'Light L', [-0.6, 0.75, 1.91], [0.35, 0.18, 0.04], '#fff7c2', { mat: { emissive: '#fff3a0', emissiveI: 1.5 } }),
      P('box', 'Light R', [0.6, 0.75, 1.91], [0.35, 0.18, 0.04], '#fff7c2', { mat: { emissive: '#fff3a0', emissiveI: 1.5 } }),
    ];
  } },
  { icon: '🧍', label: 'Character', make: () => [
    P('box', 'Body', [0, 1.15, 0], [0.8, 0.9, 0.45], '#3b82f6'),
    P('box', 'Head', [0, 1.9, 0], [0.6, 0.6, 0.6], '#f2c79b'),
    P('box', 'Hair', [0, 2.23, -0.03], [0.64, 0.14, 0.66], '#3b2416'),
    P('box', 'Eye L', [-0.13, 1.95, 0.301], [0.09, 0.09, 0.02], '#111827'),
    P('box', 'Eye R', [0.13, 1.95, 0.301], [0.09, 0.09, 0.02], '#111827'),
    P('box', 'Arm L', [-0.55, 1.15, 0], [0.26, 0.85, 0.3], '#f2c79b'),
    P('box', 'Arm R', [0.55, 1.15, 0], [0.26, 0.85, 0.3], '#f2c79b'),
    P('box', 'Leg L', [-0.2, 0.35, 0], [0.32, 0.7, 0.36], '#1e3a8a'),
    P('box', 'Leg R', [0.2, 0.35, 0], [0.32, 0.7, 0.36], '#1e3a8a'),
  ] },
  { icon: '🤖', label: 'Robot', make: () => [
    P('box', 'Body', [0, 1.1, 0], [1, 1, 0.7], '#94a3b8', { mat: { metal: 0.9, rough: 0.3 } }),
    P('box', 'Head', [0, 1.95, 0], [0.7, 0.55, 0.6], '#cbd5e1', { mat: { metal: 0.9, rough: 0.25 } }),
    P('box', 'Visor', [0, 1.97, 0.31], [0.55, 0.16, 0.02], '#22d3ee', { mat: { emissive: '#06b6d4', emissiveI: 2 } }),
    P('cylinder', 'Antenna', [0, 2.4, 0], [0.05, 0.35, 0.05], '#64748b'),
    P('sphere', 'Antenna tip', [0, 2.6, 0], [0.14, 0.14, 0.14], '#ef4444', { mat: { emissive: '#ef4444', emissiveI: 1.5 } }),
    P('cylinder', 'Arm L', [-0.65, 1.1, 0], [0.22, 0.9, 0.22], '#64748b', { mat: { metal: 0.8 } }),
    P('cylinder', 'Arm R', [0.65, 1.1, 0], [0.22, 0.9, 0.22], '#64748b', { mat: { metal: 0.8 } }),
    P('cylinder', 'Leg L', [-0.25, 0.3, 0], [0.28, 0.6, 0.28], '#475569', { mat: { metal: 0.8 } }),
    P('cylinder', 'Leg R', [0.25, 0.3, 0], [0.28, 0.6, 0.28], '#475569', { mat: { metal: 0.8 } }),
  ] },
  { icon: '🪨', label: 'Rock', make: () => [
    P('icosa', 'Rock', [0, 0.45, 0], [1.6, 1, 1.3], '#8a8f98', { ...solid, rot: [10, 25, 5], mat: { flat: true, rough: 0.95 } }),
    P('icosa', 'Pebble', [0.9, 0.2, 0.4], [0.5, 0.4, 0.5], '#7a7f88', { rot: [0, 40, 15], mat: { flat: true, rough: 0.95 } }),
  ] },
  { icon: '🛢', label: 'Barrel', make: () => [
    P('cylinder', 'Barrel', [0, 0.6, 0], [0.9, 1.2, 0.9], '#9c6b3c', { ...solid, mat: { rough: 0.8 } }),
    P('torus', 'Ring top', [0, 0.95, 0], [1.14, 1.14, 0.5], '#4b5563', { rot: [90, 0, 0], mat: { metal: 0.8, rough: 0.4 } }),
    P('torus', 'Ring bottom', [0, 0.25, 0], [1.14, 1.14, 0.5], '#4b5563', { rot: [90, 0, 0], mat: { metal: 0.8, rough: 0.4 } }),
  ] },
  { icon: '🚧', label: 'Fence', make: () => [
    P('box', 'Post L', [-1.4, 0.6, 0], [0.18, 1.2, 0.18], '#a0703f', solid),
    P('box', 'Post R', [1.4, 0.6, 0], [0.18, 1.2, 0.18], '#a0703f', solid),
    P('box', 'Rail top', [0, 0.9, 0], [3, 0.14, 0.08], '#c08a52', solid),
    P('box', 'Rail bottom', [0, 0.45, 0], [3, 0.14, 0.08], '#c08a52', solid),
  ] },
  { icon: '💡', label: 'Street Lamp', make: () => [
    P('cylinder', 'Pole', [0, 1.6, 0], [0.14, 3.2, 0.14], '#334155', { ...solid, mat: { metal: 0.8, rough: 0.4 } }),
    P('sphere', 'Lamp', [0, 3.3, 0], [0.45, 0.45, 0.45], '#fff7d6', { mat: { emissive: '#ffd27a', emissiveI: 2.5 } }),
    E('point', { name: 'Glow', pos: [0, 3.1, 0], light: { color: '#ffd9a0', intensity: 10, distance: 12 } }),
  ] },
  { icon: '🍄', label: 'Mushroom', make: () => [
    P('cylinder', 'Stem', [0, 0.45, 0], [0.45, 0.9, 0.45], '#f5ecd7'),
    P('sphere', 'Cap', [0, 0.95, 0], [1.3, 0.75, 1.3], '#e23d3d', { mat: { rough: 0.5 } }),
    P('sphere', 'Spot 1', [0.3, 1.25, 0.3], [0.2, 0.08, 0.2], '#ffffff'),
    P('sphere', 'Spot 2', [-0.35, 1.2, 0.15], [0.18, 0.08, 0.18], '#ffffff'),
    P('sphere', 'Spot 3', [0, 1.3, -0.3], [0.2, 0.08, 0.2], '#ffffff'),
  ] },
  { icon: '☁️', label: 'Cloud', make: () => [
    P('sphere', 'Puff 1', [0, 6, 0], [1.8, 1.4, 1.4], '#ffffff', { mat: { rough: 1 }, shadow: { cast: false, receive: false } }),
    P('sphere', 'Puff 2', [1.1, 5.9, 0.1], [1.4, 1.1, 1.2], '#ffffff', { mat: { rough: 1 }, shadow: { cast: false, receive: false } }),
    P('sphere', 'Puff 3', [-1.1, 5.85, 0], [1.3, 1, 1.1], '#ffffff', { mat: { rough: 1 }, shadow: { cast: false, receive: false } }),
    P('sphere', 'Puff 4', [0.3, 6.6, 0], [1.2, 1, 1], '#ffffff', { mat: { rough: 1 }, shadow: { cast: false, receive: false } }),
  ] },
  { icon: '🏰', label: 'Tower', make: () => [
    P('cylinder', 'Tower', [0, 2.5, 0], [2.4, 5, 2.4], '#b8b2a7', { ...solid, mat: { rough: 0.9 } }),
    P('cone', 'Roof', [0, 6, 0], [3, 2, 3], '#4f46e5', solid),
    P('box', 'Door', [0, 0.8, 1.17], [0.8, 1.6, 0.1], '#5b3a1e'),
    P('box', 'Window', [0, 3.5, 1.18], [0.5, 0.8, 0.06], '#1f2937'),
  ] },
  { icon: '🪑', label: 'Bench', make: () => [
    P('box', 'Seat', [0, 0.5, 0], [2, 0.12, 0.6], '#b5793f', solid),
    P('box', 'Back', [0, 0.85, -0.27], [2, 0.5, 0.08], '#b5793f', solid),
    P('box', 'Leg L', [-0.85, 0.22, 0], [0.1, 0.45, 0.5], '#374151'),
    P('box', 'Leg R', [0.85, 0.22, 0], [0.1, 0.45, 0.5], '#374151'),
  ] },
  { icon: '🚀', label: 'Rocket', make: () => [
    P('cylinder', 'Body', [0, 1.6, 0], [0.9, 2.2, 0.9], '#f1f5f9', { mat: { metal: 0.5, rough: 0.3 } }),
    P('cone', 'Nose', [0, 3.2, 0], [0.9, 1, 0.9], '#ef4444'),
    P('sphere', 'Window', [0, 2.1, 0.42], [0.35, 0.35, 0.1], '#60a5fa', { mat: { metal: 0.6, rough: 0.1 } }),
    P('ramp', 'Fin L', [-0.6, 0.65, 0], [0.4, 0.8, 0.08], '#ef4444', { rot: [0, 180, 0] }),
    P('ramp', 'Fin R', [0.6, 0.65, 0], [0.4, 0.8, 0.08], '#ef4444'),
    P('cone', 'Flame', [0, 0.25, 0], [0.6, 0.6, 0.6], '#fb923c', { rot: [180, 0, 0], mat: { emissive: '#f97316', emissiveI: 2 } }),
  ] },
  { icon: '🌸', label: 'Flower', make: () => [
    P('cylinder', 'Stem', [0, 0.35, 0], [0.06, 0.7, 0.06], '#3f9d4b'),
    P('sphere', 'Center', [0, 0.75, 0], [0.18, 0.18, 0.18], '#facc15'),
    ...[0, 72, 144, 216, 288].map((a, i) => P('sphere', `Petal ${i + 1}`, [Math.sin(a * Math.PI / 180) * 0.17, 0.75, Math.cos(a * Math.PI / 180) * 0.17], [0.2, 0.08, 0.2], '#f472b6')),
  ] },
];
