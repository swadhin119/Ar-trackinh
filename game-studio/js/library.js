// Built-in model library: ready-made models assembled from editable parts.
// Each item is an Empty group with child entities, so every part can be customised
// (colour, size, position, physics, behaviours...) like any other object.
import { defaultEntity as E, FX_PRESETS } from 'core';

const P = (type, name, pos, scale, color, extra = {}) => E(type, { ...extra, name, pos, scale, mat: { color, ...(extra.mat || {}) } });
const solid = { physics: { body: 'static' } };

export const LIBRARY = [
  { icon: '🌳', label: 'Tree', cat: 'Nature', make: () => [
    P('cylinder', 'Trunk', [0, 0.75, 0], [0.35, 1.5, 0.35], '#8b5a2b', { ...solid, mat: { rough: 0.9 } }),
    P('sphere', 'Leaves', [0, 2.1, 0], [1.8, 1.6, 1.8], '#3f9d4b', { mat: { rough: 0.8, flat: true } }),
    P('sphere', 'Leaves top', [0.2, 2.9, 0.1], [1.1, 1, 1.1], '#4fb35a', { mat: { rough: 0.8, flat: true } }),
  ] },
  { icon: '🌲', label: 'Pine Tree', cat: 'Nature', make: () => [
    P('cylinder', 'Trunk', [0, 0.5, 0], [0.3, 1, 0.3], '#7a4a24', solid),
    P('cone', 'Layer 1', [0, 1.4, 0], [1.8, 1.4, 1.8], '#2e7d4f', { mat: { flat: true } }),
    P('cone', 'Layer 2', [0, 2.2, 0], [1.4, 1.2, 1.4], '#358f5b', { mat: { flat: true } }),
    P('cone', 'Layer 3', [0, 2.9, 0], [0.9, 1, 0.9], '#3fa368', { mat: { flat: true } }),
  ] },
  { icon: '🏠', label: 'House', cat: 'Buildings', make: () => [
    P('box', 'Walls', [0, 1.25, 0], [4, 2.5, 3.5], '#f1e3c6', solid),
    P('pyramid', 'Roof', [0, 3.3, 0], [5, 1.6, 4.4], '#b4443a', { ...solid, mat: { rough: 0.7 } }),
    P('box', 'Door', [0, 0.8, 1.76], [0.9, 1.6, 0.06], '#7b4b2a'),
    P('box', 'Window L', [-1.3, 1.5, 1.76], [0.8, 0.7, 0.05], '#9fd3ff', { mat: { metal: 0.2, rough: 0.1, emissive: '#3b82f6', emissiveI: 0.15 } }),
    P('box', 'Window R', [1.3, 1.5, 1.76], [0.8, 0.7, 0.05], '#9fd3ff', { mat: { metal: 0.2, rough: 0.1, emissive: '#3b82f6', emissiveI: 0.15 } }),
    P('box', 'Chimney', [1.2, 3.8, -0.6], [0.5, 1.2, 0.5], '#8d5b4c', solid),
  ] },
  { icon: '🚗', label: 'Car', cat: 'Vehicles', make: () => {
    const wheel = (n, x, z) => P('cylinder', n, [x, 0.38, z], [0.76, 0.3, 0.76], '#1f2937', { rot: [0, 0, 90], mat: { rough: 0.9 } });
    return [
      P('box', 'Body', [0, 0.7, 0], [1.8, 0.6, 3.8], '#e63946', { ...solid, mat: { metal: 0.6, rough: 0.3 } }),
      P('box', 'Cabin', [0, 1.25, -0.2], [1.6, 0.55, 2], '#a8dadc', { mat: { metal: 0.4, rough: 0.1 } }),
      wheel('Wheel FL', -0.9, 1.2), wheel('Wheel FR', 0.9, 1.2), wheel('Wheel BL', -0.9, -1.2), wheel('Wheel BR', 0.9, -1.2),
      P('box', 'Light L', [-0.6, 0.75, 1.91], [0.35, 0.18, 0.04], '#fff7c2', { mat: { emissive: '#fff3a0', emissiveI: 1.5 } }),
      P('box', 'Light R', [0.6, 0.75, 1.91], [0.35, 0.18, 0.04], '#fff7c2', { mat: { emissive: '#fff3a0', emissiveI: 1.5 } }),
    ];
  } },
  { icon: '🧍', label: 'Character', cat: 'Characters', make: () => [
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
  { icon: '🤖', label: 'Robot', cat: 'Characters', make: () => [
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
  { icon: '🪨', label: 'Rock', cat: 'Nature', make: () => [
    P('icosa', 'Rock', [0, 0.45, 0], [1.6, 1, 1.3], '#8a8f98', { ...solid, rot: [10, 25, 5], mat: { flat: true, rough: 0.95 } }),
    P('icosa', 'Pebble', [0.9, 0.2, 0.4], [0.5, 0.4, 0.5], '#7a7f88', { rot: [0, 40, 15], mat: { flat: true, rough: 0.95 } }),
  ] },
  { icon: '🛢', label: 'Barrel', cat: 'Props', make: () => [
    P('cylinder', 'Barrel', [0, 0.6, 0], [0.9, 1.2, 0.9], '#9c6b3c', { ...solid, mat: { rough: 0.8 } }),
    P('torus', 'Ring top', [0, 0.95, 0], [1.14, 1.14, 0.5], '#4b5563', { rot: [90, 0, 0], mat: { metal: 0.8, rough: 0.4 } }),
    P('torus', 'Ring bottom', [0, 0.25, 0], [1.14, 1.14, 0.5], '#4b5563', { rot: [90, 0, 0], mat: { metal: 0.8, rough: 0.4 } }),
  ] },
  { icon: '🚧', label: 'Fence', cat: 'Props', make: () => [
    P('box', 'Post L', [-1.4, 0.6, 0], [0.18, 1.2, 0.18], '#a0703f', solid),
    P('box', 'Post R', [1.4, 0.6, 0], [0.18, 1.2, 0.18], '#a0703f', solid),
    P('box', 'Rail top', [0, 0.9, 0], [3, 0.14, 0.08], '#c08a52', solid),
    P('box', 'Rail bottom', [0, 0.45, 0], [3, 0.14, 0.08], '#c08a52', solid),
  ] },
  { icon: '💡', label: 'Street Lamp', cat: 'Props', make: () => [
    P('cylinder', 'Pole', [0, 1.6, 0], [0.14, 3.2, 0.14], '#334155', { ...solid, mat: { metal: 0.8, rough: 0.4 } }),
    P('sphere', 'Lamp', [0, 3.3, 0], [0.45, 0.45, 0.45], '#fff7d6', { mat: { emissive: '#ffd27a', emissiveI: 2.5 } }),
    E('point', { name: 'Glow', pos: [0, 3.1, 0], light: { color: '#ffd9a0', intensity: 10, distance: 12 } }),
  ] },
  { icon: '🍄', label: 'Mushroom', cat: 'Nature', make: () => [
    P('cylinder', 'Stem', [0, 0.45, 0], [0.45, 0.9, 0.45], '#f5ecd7'),
    P('sphere', 'Cap', [0, 0.95, 0], [1.3, 0.75, 1.3], '#e23d3d', { mat: { rough: 0.5 } }),
    P('sphere', 'Spot 1', [0.3, 1.25, 0.3], [0.2, 0.08, 0.2], '#ffffff'),
    P('sphere', 'Spot 2', [-0.35, 1.2, 0.15], [0.18, 0.08, 0.18], '#ffffff'),
    P('sphere', 'Spot 3', [0, 1.3, -0.3], [0.2, 0.08, 0.2], '#ffffff'),
  ] },
  { icon: '☁️', label: 'Cloud', cat: 'Nature', make: () => [
    P('sphere', 'Puff 1', [0, 6, 0], [1.8, 1.4, 1.4], '#ffffff', { mat: { rough: 1 }, shadow: { cast: false, receive: false } }),
    P('sphere', 'Puff 2', [1.1, 5.9, 0.1], [1.4, 1.1, 1.2], '#ffffff', { mat: { rough: 1 }, shadow: { cast: false, receive: false } }),
    P('sphere', 'Puff 3', [-1.1, 5.85, 0], [1.3, 1, 1.1], '#ffffff', { mat: { rough: 1 }, shadow: { cast: false, receive: false } }),
    P('sphere', 'Puff 4', [0.3, 6.6, 0], [1.2, 1, 1], '#ffffff', { mat: { rough: 1 }, shadow: { cast: false, receive: false } }),
  ] },
  { icon: '🏰', label: 'Tower', cat: 'Buildings', make: () => [
    P('cylinder', 'Tower', [0, 2.5, 0], [2.4, 5, 2.4], '#b8b2a7', { ...solid, mat: { rough: 0.9 } }),
    P('cone', 'Roof', [0, 6, 0], [3, 2, 3], '#4f46e5', solid),
    P('box', 'Door', [0, 0.8, 1.17], [0.8, 1.6, 0.1], '#5b3a1e'),
    P('box', 'Window', [0, 3.5, 1.18], [0.5, 0.8, 0.06], '#1f2937'),
  ] },
  { icon: '🪑', label: 'Bench', cat: 'Furniture', make: () => [
    P('box', 'Seat', [0, 0.5, 0], [2, 0.12, 0.6], '#b5793f', solid),
    P('box', 'Back', [0, 0.85, -0.27], [2, 0.5, 0.08], '#b5793f', solid),
    P('box', 'Leg L', [-0.85, 0.22, 0], [0.1, 0.45, 0.5], '#374151'),
    P('box', 'Leg R', [0.85, 0.22, 0], [0.1, 0.45, 0.5], '#374151'),
  ] },
  { icon: '🚀', label: 'Rocket', cat: 'Vehicles', make: () => [
    P('cylinder', 'Body', [0, 1.6, 0], [0.9, 2.2, 0.9], '#f1f5f9', { mat: { metal: 0.5, rough: 0.3 } }),
    P('cone', 'Nose', [0, 3.2, 0], [0.9, 1, 0.9], '#ef4444'),
    P('sphere', 'Window', [0, 2.1, 0.42], [0.35, 0.35, 0.1], '#60a5fa', { mat: { metal: 0.6, rough: 0.1 } }),
    P('ramp', 'Fin L', [-0.6, 0.65, 0], [0.4, 0.8, 0.08], '#ef4444', { rot: [0, 180, 0] }),
    P('ramp', 'Fin R', [0.6, 0.65, 0], [0.4, 0.8, 0.08], '#ef4444'),
    P('cone', 'Flame', [0, 0.25, 0], [0.6, 0.6, 0.6], '#fb923c', { rot: [180, 0, 0], mat: { emissive: '#f97316', emissiveI: 2 } }),
  ] },
  { icon: '🌸', label: 'Flower', cat: 'Nature', make: () => [
    P('cylinder', 'Stem', [0, 0.35, 0], [0.06, 0.7, 0.06], '#3f9d4b'),
    P('sphere', 'Center', [0, 0.75, 0], [0.18, 0.18, 0.18], '#facc15'),
    ...[0, 72, 144, 216, 288].map((a, i) => P('sphere', `Petal ${i + 1}`, [Math.sin(a * Math.PI / 180) * 0.17, 0.75, Math.cos(a * Math.PI / 180) * 0.17], [0.2, 0.08, 0.2], '#f472b6')),
  ] },
  // ---- more nature ----
  { icon: '🌴', label: 'Palm Tree', cat: 'Nature', make: () => [
    P('cylinder', 'Trunk 1', [0, 0.8, 0], [0.32, 1.6, 0.32], '#9a6b3f', { ...solid, mat: { rough: 0.9 } }),
    P('cylinder', 'Trunk 2', [0.12, 2.3, 0], [0.26, 1.5, 0.26], '#a87947', { rot: [0, 0, -8] }),
    ...[0, 72, 144, 216, 288].map((a, i) => P('box', `Leaf ${i + 1}`, [Math.sin(a * Math.PI / 180) * 0.8 + 0.2, 3, Math.cos(a * Math.PI / 180) * 0.8], [0.45, 0.05, 1.7], '#2f9e44', { rot: [-25 * Math.cos(a * Math.PI / 180), a, 25 * Math.sin(a * Math.PI / 180)], mat: { rough: 0.8 } })),
    P('sphere', 'Coconut', [0.25, 2.9, 0.15], [0.22, 0.22, 0.22], '#6b4423'),
  ] },
  { icon: '🌿', label: 'Bush', cat: 'Nature', make: () => [
    P('sphere', 'Bush 1', [0, 0.45, 0], [1.2, 0.9, 1.1], '#3a8f45', { mat: { flat: true, rough: 0.9 } }),
    P('sphere', 'Bush 2', [0.6, 0.35, 0.2], [0.8, 0.7, 0.8], '#46a352', { mat: { flat: true, rough: 0.9 } }),
    P('sphere', 'Bush 3', [-0.55, 0.35, -0.1], [0.8, 0.65, 0.8], '#357f3f', { mat: { flat: true, rough: 0.9 } }),
  ] },
  { icon: '🌾', label: 'Grass', cat: 'Nature', make: () => [0, 1, 2, 3, 4, 5, 6].map((i) => P('cone', `Blade ${i + 1}`, [Math.cos(i * 2.4) * 0.25, 0.25, Math.sin(i * 2.4) * 0.25], [0.08, 0.5 + (i % 3) * 0.12, 0.08], i % 2 ? '#5cb85c' : '#4caf50', { rot: [Math.cos(i) * 12, 0, Math.sin(i) * 12], shadow: { cast: false, receive: true } })) },
  { icon: '🌵', label: 'Cactus', cat: 'Nature', make: () => [
    P('capsule', 'Body', [0, 1, 0], [1, 1.6, 1], '#3f9d4b', solid),
    P('capsule', 'Arm L', [-0.5, 1.2, 0], [0.6, 0.7, 0.6], '#46a352', { rot: [0, 0, 0] }),
    P('box', 'Arm L link', [-0.3, 0.95, 0], [0.4, 0.2, 0.2], '#46a352'),
    P('capsule', 'Arm R', [0.5, 1.5, 0], [0.6, 0.6, 0.6], '#46a352'),
    P('box', 'Arm R link', [0.3, 1.3, 0], [0.4, 0.2, 0.2], '#46a352'),
  ] },
  // ---- more buildings ----
  { icon: '⛺', label: 'Tent', cat: 'Buildings', make: () => [
    P('pyramid', 'Tent', [0, 1, 0], [3, 2, 3], '#f59e0b', { ...solid, mat: { rough: 0.8 } }),
    P('box', 'Door', [0, 0.5, 1.07], [0.7, 1, 0.04], '#7c2d12', { rot: [-27, 0, 0] }),
  ] },
  { icon: '🪣', label: 'Well', cat: 'Buildings', make: () => [
    P('cylinder', 'Wall', [0, 0.5, 0], [1.6, 1, 1.6], '#9ca3af', { ...solid, mat: { rough: 0.95 } }),
    P('cylinder', 'Water', [0, 0.9, 0], [1.35, 0.05, 1.35], '#2563eb', { mat: { metal: 0.3, rough: 0.1 } }),
    P('box', 'Post L', [-0.75, 1.5, 0], [0.12, 1.4, 0.12], '#7c4a24'),
    P('box', 'Post R', [0.75, 1.5, 0], [0.12, 1.4, 0.12], '#7c4a24'),
    P('pyramid', 'Roof', [0, 2.45, 0], [2.2, 0.7, 1.6], '#991b1b'),
    P('cylinder', 'Bucket', [0, 1.35, 0], [0.3, 0.3, 0.3], '#a16207'),
  ] },
  { icon: '🌉', label: 'Bridge', cat: 'Buildings', make: () => [
    P('box', 'Deck', [0, 0.6, 0], [2.4, 0.2, 8], '#a0703f', solid),
    P('box', 'Rail L', [-1.15, 1.15, 0], [0.1, 0.1, 8], '#7c4a24', solid),
    P('box', 'Rail R', [1.15, 1.15, 0], [0.1, 0.1, 8], '#7c4a24', solid),
    ...[-3.6, -1.2, 1.2, 3.6].flatMap((z, i) => [P('box', `Post L${i + 1}`, [-1.15, 0.9, z], [0.12, 0.6, 0.12], '#7c4a24'), P('box', `Post R${i + 1}`, [1.15, 0.9, z], [0.12, 0.6, 0.12], '#7c4a24')]),
  ] },
  { icon: '🛖', label: 'Hut', cat: 'Buildings', make: () => [
    P('cylinder', 'Walls', [0, 1, 0], [3, 2, 3], '#d6b48a', { ...solid, mat: { rough: 0.95 } }),
    P('cone', 'Roof', [0, 2.75, 0], [3.8, 1.6, 3.8], '#a16207', { ...solid, mat: { rough: 1 } }),
    P('box', 'Door', [0, 0.75, 1.48], [0.8, 1.5, 0.06], '#5b3a1e'),
  ] },
  { icon: '🌬', label: 'Windmill', cat: 'Buildings', make: () => {
    const hub = E('empty', { name: 'Blades', pos: [0, 4.6, 1.2], beh: { rotate: { x: 0, y: 0, z: 60 } } });
    return [
      P('cylinder', 'Tower', [0, 2.5, 0], [2, 5, 2], '#f1e3c6', solid),
      P('cone', 'Cap', [0, 5.6, 0], [2.3, 1.2, 2.3], '#7f1d1d', solid),
      P('cylinder', 'Hub', [0, 4.6, 1.05], [0.4, 0.3, 0.4], '#374151', { rot: [90, 0, 0] }),
      hub,
      ...[0, 90, 180, 270].map((a, i) => P('box', `Blade ${i + 1}`, [Math.sin(a * Math.PI / 180) * 1.3, Math.cos(a * Math.PI / 180) * 1.3, 0], [0.35, 2.4, 0.05], '#e5e7eb', { rot: [0, 0, -a], parent: hub.id })),
    ];
  } },
  // ---- vehicles ----
  { icon: '🚚', label: 'Truck', cat: 'Vehicles', make: () => {
    const wheel = (n, x, z) => P('cylinder', n, [x, 0.5, z], [1, 0.4, 1], '#111827', { rot: [0, 0, 90], mat: { rough: 0.9 } });
    return [
      P('box', 'Cargo', [0, 1.5, -0.9], [2.2, 1.8, 3.6], '#e5e7eb', solid),
      P('box', 'Cab', [0, 1.25, 1.7], [2.1, 1.3, 1.4], '#2563eb', { ...solid, mat: { metal: 0.5, rough: 0.35 } }),
      P('box', 'Windshield', [0, 1.55, 2.41], [1.8, 0.55, 0.04], '#a8dadc', { mat: { metal: 0.4, rough: 0.1 } }),
      wheel('Wheel FL', -1.05, 1.7), wheel('Wheel FR', 1.05, 1.7), wheel('Wheel BL', -1.05, -1.6), wheel('Wheel BR', 1.05, -1.6),
    ];
  } },
  { icon: '⛵', label: 'Boat', cat: 'Vehicles', make: () => [
    P('box', 'Hull', [0, 0.35, 0], [1.6, 0.6, 3.6], '#7c4a24', solid),
    P('pyramid', 'Bow', [0, 0.35, 2.1], [1.6, 0.6, 0.8], '#7c4a24', { rot: [90, 0, 0] }),
    P('cylinder', 'Mast', [0, 2.2, 0.2], [0.12, 3.4, 0.12], '#a16207'),
    P('ramp', 'Sail', [0, 2.3, -0.4], [0.05, 2.8, 1.6], '#f8fafc', { rot: [0, 90, 0] }),
  ] },
  { icon: '✈️', label: 'Plane', cat: 'Vehicles', make: () => [
    P('capsule', 'Body', [0, 1.5, 0], [1.1, 3.4, 1.1], '#f8fafc', { rot: [90, 0, 0], mat: { metal: 0.6, rough: 0.3 } }),
    P('box', 'Wings', [0, 1.45, 0.2], [6, 0.1, 1.1], '#3b82f6', { mat: { metal: 0.5 } }),
    P('box', 'Tail wing', [0, 1.6, -1.9], [2, 0.08, 0.6], '#3b82f6'),
    P('box', 'Fin', [0, 2.1, -1.9], [0.08, 1, 0.7], '#ef4444'),
    P('cylinder', 'Propeller', [0, 1.5, 2.05], [1.6, 0.05, 0.15], '#374151', { rot: [90, 0, 0], beh: { rotate: { x: 0, y: 900, z: 0 } } }),
    P('sphere', 'Cockpit', [0, 1.95, 0.8], [0.6, 0.4, 0.9], '#60a5fa', { mat: { metal: 0.6, rough: 0.1 } }),
  ] },
  // ---- characters ----
  { icon: '🧟', label: 'Zombie', cat: 'Characters', make: () => [
    P('box', 'Body', [0, 1.15, 0], [0.8, 0.9, 0.45], '#4d7c0f'),
    P('box', 'Head', [0, 1.9, 0.05], [0.6, 0.6, 0.6], '#84cc16'),
    P('box', 'Eye L', [-0.13, 1.95, 0.351], [0.1, 0.08, 0.02], '#ef4444', { mat: { emissive: '#ef4444', emissiveI: 1.5 } }),
    P('box', 'Eye R', [0.13, 1.95, 0.351], [0.1, 0.08, 0.02], '#ef4444', { mat: { emissive: '#ef4444', emissiveI: 1.5 } }),
    P('box', 'Arm L', [-0.55, 1.45, 0.35], [0.26, 0.26, 0.85], '#84cc16'),
    P('box', 'Arm R', [0.55, 1.45, 0.35], [0.26, 0.26, 0.85], '#84cc16'),
    P('box', 'Leg L', [-0.2, 0.35, 0], [0.32, 0.7, 0.36], '#1e3a8a'),
    P('box', 'Leg R', [0.2, 0.35, 0], [0.32, 0.7, 0.36], '#1e3a8a'),
  ] },
  { icon: '🛡', label: 'Knight', cat: 'Characters', make: () => [
    P('box', 'Armor', [0, 1.15, 0], [0.85, 0.95, 0.5], '#9ca3af', { mat: { metal: 0.9, rough: 0.3 } }),
    P('box', 'Helmet', [0, 1.92, 0], [0.62, 0.62, 0.62], '#cbd5e1', { mat: { metal: 0.9, rough: 0.25 } }),
    P('box', 'Visor', [0, 1.95, 0.315], [0.45, 0.08, 0.02], '#111827'),
    P('cone', 'Plume', [0, 2.4, 0], [0.2, 0.4, 0.2], '#dc2626'),
    P('box', 'Arm L', [-0.57, 1.15, 0], [0.26, 0.85, 0.3], '#94a3b8', { mat: { metal: 0.8 } }),
    P('box', 'Arm R', [0.57, 1.15, 0], [0.26, 0.85, 0.3], '#94a3b8', { mat: { metal: 0.8 } }),
    P('box', 'Leg L', [-0.2, 0.35, 0], [0.32, 0.7, 0.36], '#64748b', { mat: { metal: 0.7 } }),
    P('box', 'Leg R', [0.2, 0.35, 0], [0.32, 0.7, 0.36], '#64748b', { mat: { metal: 0.7 } }),
    P('box', 'Sword', [0.72, 1.1, 0.45], [0.07, 1.2, 0.03], '#e5e7eb', { rot: [70, 0, 0], mat: { metal: 1, rough: 0.2 } }),
  ] },
  // ---- animals (face +Z) ----
  { icon: '🐕', label: 'Dog', cat: 'Animals', make: () => [
    P('box', 'Body', [0, 0.55, 0], [0.45, 0.4, 0.9], '#b07a43'),
    P('box', 'Head', [0, 0.82, 0.5], [0.36, 0.34, 0.36], '#b07a43'),
    P('box', 'Snout', [0, 0.75, 0.73], [0.2, 0.15, 0.18], '#d8a56d'),
    P('sphere', 'Nose', [0, 0.8, 0.83], [0.08, 0.07, 0.06], '#111827'),
    P('box', 'Ear L', [-0.15, 1, 0.45], [0.08, 0.16, 0.12], '#6b4423'),
    P('box', 'Ear R', [0.15, 1, 0.45], [0.08, 0.16, 0.12], '#6b4423'),
    P('box', 'Eye L', [-0.09, 0.88, 0.681], [0.05, 0.05, 0.02], '#111827'),
    P('box', 'Eye R', [0.09, 0.88, 0.681], [0.05, 0.05, 0.02], '#111827'),
    ...[[-0.15, 0.3], [0.15, 0.3], [-0.15, -0.3], [0.15, -0.3]].map(([x, z], i) => P('cylinder', `Leg ${i + 1}`, [x, 0.18, z], [0.12, 0.38, 0.12], '#9a6a39')),
    P('cylinder', 'Tail', [0, 0.75, -0.55], [0.07, 0.35, 0.07], '#9a6a39', { rot: [-40, 0, 0] }),
  ] },
  { icon: '🐈', label: 'Cat', cat: 'Animals', make: () => [
    P('box', 'Body', [0, 0.38, 0], [0.32, 0.28, 0.7], '#9ca3af'),
    P('box', 'Head', [0, 0.58, 0.4], [0.3, 0.26, 0.26], '#9ca3af'),
    P('cone', 'Ear L', [-0.09, 0.77, 0.4], [0.09, 0.14, 0.06], '#6b7280'),
    P('cone', 'Ear R', [0.09, 0.77, 0.4], [0.09, 0.14, 0.06], '#6b7280'),
    P('box', 'Eye L', [-0.07, 0.6, 0.531], [0.05, 0.04, 0.02], '#22c55e', { mat: { emissive: '#16a34a', emissiveI: 0.6 } }),
    P('box', 'Eye R', [0.07, 0.6, 0.531], [0.05, 0.04, 0.02], '#22c55e', { mat: { emissive: '#16a34a', emissiveI: 0.6 } }),
    ...[[-0.1, 0.22], [0.1, 0.22], [-0.1, -0.22], [0.1, -0.22]].map(([x, z], i) => P('cylinder', `Leg ${i + 1}`, [x, 0.12, z], [0.08, 0.25, 0.08], '#6b7280')),
    P('cylinder', 'Tail', [0, 0.6, -0.45], [0.05, 0.5, 0.05], '#6b7280', { rot: [-20, 0, 0] }),
  ] },
  { icon: '🐄', label: 'Cow', cat: 'Animals', make: () => [
    P('box', 'Body', [0, 0.95, 0], [0.8, 0.7, 1.5], '#f8fafc'),
    P('box', 'Spot 1', [0.405, 1.05, 0.2], [0.02, 0.35, 0.45], '#111827'),
    P('box', 'Spot 2', [-0.405, 0.9, -0.35], [0.02, 0.3, 0.4], '#111827'),
    P('box', 'Head', [0, 1.2, 0.95], [0.5, 0.48, 0.5], '#f8fafc'),
    P('box', 'Muzzle', [0, 1.08, 1.22], [0.42, 0.24, 0.1], '#f9a8d4'),
    P('cone', 'Horn L', [-0.2, 1.52, 0.95], [0.08, 0.22, 0.08], '#fef3c7'),
    P('cone', 'Horn R', [0.2, 1.52, 0.95], [0.08, 0.22, 0.08], '#fef3c7'),
    ...[[-0.28, 0.55], [0.28, 0.55], [-0.28, -0.55], [0.28, -0.55]].map(([x, z], i) => P('cylinder', `Leg ${i + 1}`, [x, 0.3, z], [0.16, 0.62, 0.16], '#f1f5f9')),
    P('sphere', 'Udder', [0, 0.58, -0.3], [0.3, 0.18, 0.3], '#f9a8d4'),
  ] },
  { icon: '🐖', label: 'Pig', cat: 'Animals', make: () => [
    P('sphere', 'Body', [0, 0.5, 0], [0.75, 0.62, 1.05], '#f9a8d4'),
    P('sphere', 'Head', [0, 0.62, 0.55], [0.48, 0.45, 0.45], '#f9a8d4'),
    P('cylinder', 'Snout', [0, 0.58, 0.8], [0.22, 0.1, 0.18], '#f472b6', { rot: [90, 0, 0] }),
    P('cone', 'Ear L', [-0.15, 0.85, 0.52], [0.12, 0.15, 0.06], '#f472b6'),
    P('cone', 'Ear R', [0.15, 0.85, 0.52], [0.12, 0.15, 0.06], '#f472b6'),
    ...[[-0.2, 0.3], [0.2, 0.3], [-0.2, -0.3], [0.2, -0.3]].map(([x, z], i) => P('cylinder', `Leg ${i + 1}`, [x, 0.12, z], [0.13, 0.25, 0.13], '#f472b6')),
  ] },
  { icon: '🐔', label: 'Chicken', cat: 'Animals', make: () => [
    P('sphere', 'Body', [0, 0.42, 0], [0.42, 0.42, 0.55], '#ffffff'),
    P('sphere', 'Head', [0, 0.74, 0.2], [0.24, 0.26, 0.24], '#ffffff'),
    P('cone', 'Beak', [0, 0.72, 0.36], [0.08, 0.12, 0.08], '#f59e0b', { rot: [90, 0, 0] }),
    P('box', 'Comb', [0, 0.9, 0.2], [0.04, 0.1, 0.14], '#ef4444'),
    P('box', 'Tail', [0, 0.6, -0.27], [0.25, 0.25, 0.06], '#f1f5f9', { rot: [-30, 0, 0] }),
    P('cylinder', 'Leg L', [-0.08, 0.1, 0], [0.04, 0.22, 0.04], '#f59e0b'),
    P('cylinder', 'Leg R', [0.08, 0.1, 0], [0.04, 0.22, 0.04], '#f59e0b'),
  ] },
  { icon: '🐦', label: 'Bird', cat: 'Animals', make: () => [
    P('sphere', 'Body', [0, 3, 0], [0.3, 0.28, 0.5], '#3b82f6', { beh: {} }),
    P('sphere', 'Head', [0, 3.12, 0.25], [0.2, 0.2, 0.2], '#3b82f6'),
    P('cone', 'Beak', [0, 3.1, 0.39], [0.06, 0.12, 0.06], '#f59e0b', { rot: [90, 0, 0] }),
    P('box', 'Wing L', [-0.3, 3.05, 0], [0.4, 0.03, 0.25], '#2563eb', { rot: [0, 0, 15] }),
    P('box', 'Wing R', [0.3, 3.05, 0], [0.4, 0.03, 0.25], '#2563eb', { rot: [0, 0, -15] }),
    P('box', 'Tail', [0, 3.02, -0.3], [0.15, 0.03, 0.2], '#1d4ed8'),
  ] },
  { icon: '🐟', label: 'Fish', cat: 'Animals', make: () => [
    P('sphere', 'Body', [0, 0.5, 0], [0.25, 0.45, 0.8], '#fb923c', { mat: { metal: 0.3, rough: 0.3 } }),
    P('cone', 'Tail', [0, 0.5, -0.5], [0.05, 0.3, 0.35], '#f97316', { rot: [-90, 0, 0] }),
    P('sphere', 'Eye L', [-0.1, 0.57, 0.25], [0.06, 0.06, 0.06], '#111827'),
    P('sphere', 'Eye R', [0.1, 0.57, 0.25], [0.06, 0.06, 0.06], '#111827'),
  ] },
  { icon: '🐎', label: 'Horse', cat: 'Animals', make: () => [
    P('box', 'Body', [0, 1.3, 0], [0.6, 0.65, 1.5], '#8b5a2b'),
    P('box', 'Neck', [0, 1.75, 0.7], [0.3, 0.75, 0.35], '#8b5a2b', { rot: [30, 0, 0] }),
    P('box', 'Head', [0, 2.05, 1.05], [0.3, 0.3, 0.6], '#8b5a2b'),
    P('box', 'Mane', [0, 1.95, 0.6], [0.08, 0.6, 0.3], '#3b2416', { rot: [30, 0, 0] }),
    ...[[-0.2, 0.55], [0.2, 0.55], [-0.2, -0.55], [0.2, -0.55]].map(([x, z], i) => P('cylinder', `Leg ${i + 1}`, [x, 0.5, z], [0.15, 1, 0.15], '#7a4a24')),
    P('cylinder', 'Tail', [0, 1.2, -0.85], [0.1, 0.7, 0.1], '#3b2416', { rot: [-25, 0, 0] }),
  ] },
  // ---- weapons ----
  { icon: '🗡', label: 'Sword', cat: 'Weapons', make: () => [
    P('box', 'Blade', [0, 0.9, 0], [0.09, 1.2, 0.025], '#e5e7eb', { mat: { metal: 1, rough: 0.15 } }),
    P('pyramid', 'Tip', [0, 1.6, 0], [0.09, 0.2, 0.025], '#e5e7eb', { mat: { metal: 1, rough: 0.15 } }),
    P('box', 'Guard', [0, 0.28, 0], [0.42, 0.07, 0.09], '#ca8a04', { mat: { metal: 1, rough: 0.3 } }),
    P('cylinder', 'Grip', [0, 0.12, 0], [0.06, 0.26, 0.06], '#5b3a1e'),
    P('sphere', 'Pommel', [0, -0.03, 0], [0.09, 0.09, 0.09], '#ca8a04', { mat: { metal: 1 } }),
  ] },
  { icon: '🔫', label: 'Pistol', cat: 'Weapons', make: () => [
    P('box', 'Slide', [0, 0.3, 0.05], [0.09, 0.12, 0.45], '#1f2937', { mat: { metal: 0.8, rough: 0.35 } }),
    P('box', 'Grip', [0, 0.15, -0.12], [0.08, 0.24, 0.11], '#111827', { rot: [-15, 0, 0] }),
    P('cylinder', 'Barrel', [0, 0.3, 0.3], [0.045, 0.1, 0.045], '#374151', { rot: [90, 0, 0], mat: { metal: 0.9 } }),
    P('box', 'Trigger guard', [0, 0.2, 0.03], [0.02, 0.06, 0.1], '#111827'),
  ] },
  { icon: '🛡', label: 'Shield', cat: 'Weapons', make: () => [
    P('cylinder', 'Shield', [0, 0.7, 0], [1, 0.08, 1], '#1d4ed8', { rot: [90, 0, 0], mat: { metal: 0.6, rough: 0.4 } }),
    P('torus', 'Rim', [0, 0.7, 0], [1.05, 1.05, 0.5], '#ca8a04', { mat: { metal: 1, rough: 0.3 } }),
    P('icosa', 'Boss', [0, 0.7, 0.05], [0.25, 0.25, 0.15], '#facc15', { mat: { metal: 1, rough: 0.2 } }),
  ] },
  { icon: '🏹', label: 'Bow', cat: 'Weapons', make: () => [
    P('box', 'Upper limb', [0, 1.05, 0.08], [0.05, 0.6, 0.05], '#7c4a24', { rot: [-15, 0, 0] }),
    P('box', 'Grip', [0, 0.7, 0], [0.06, 0.2, 0.06], '#3b2416'),
    P('box', 'Lower limb', [0, 0.35, 0.08], [0.05, 0.6, 0.05], '#7c4a24', { rot: [15, 0, 0] }),
    P('box', 'String', [0, 0.7, 0.17], [0.01, 1.3, 0.01], '#f8fafc'),
  ] },
  { icon: '🪓', label: 'Axe', cat: 'Weapons', make: () => [
    P('cylinder', 'Handle', [0, 0.5, 0], [0.07, 1, 0.07], '#7c4a24'),
    P('box', 'Head', [0.14, 0.92, 0], [0.3, 0.22, 0.05], '#9ca3af', { mat: { metal: 1, rough: 0.3 } }),
  ] },
  // ---- furniture ----
  { icon: '🪵', label: 'Table', cat: 'Furniture', make: () => [
    P('box', 'Top', [0, 0.76, 0], [1.6, 0.08, 0.9], '#b5793f', solid),
    ...[[-0.7, -0.37], [0.7, -0.37], [-0.7, 0.37], [0.7, 0.37]].map(([x, z], i) => P('box', `Leg ${i + 1}`, [x, 0.36, z], [0.08, 0.72, 0.08], '#8b5a2b')),
  ] },
  { icon: '🪑', label: 'Chair', cat: 'Furniture', make: () => [
    P('box', 'Seat', [0, 0.46, 0], [0.5, 0.06, 0.5], '#b5793f', solid),
    P('box', 'Back', [0, 0.76, -0.22], [0.5, 0.55, 0.06], '#b5793f'),
    ...[[-0.21, -0.21], [0.21, -0.21], [-0.21, 0.21], [0.21, 0.21]].map(([x, z], i) => P('box', `Leg ${i + 1}`, [x, 0.22, z], [0.05, 0.44, 0.05], '#8b5a2b')),
  ] },
  { icon: '🛏', label: 'Bed', cat: 'Furniture', make: () => [
    P('box', 'Frame', [0, 0.22, 0], [1.4, 0.3, 2.1], '#8b5a2b', solid),
    P('box', 'Mattress', [0, 0.45, 0.02], [1.3, 0.18, 2], '#f8fafc'),
    P('box', 'Blanket', [0, 0.56, 0.3], [1.32, 0.06, 1.4], '#3b82f6'),
    P('box', 'Pillow', [0, 0.6, -0.75], [0.9, 0.12, 0.35], '#ffffff'),
    P('box', 'Headboard', [0, 0.7, -1.02], [1.4, 0.95, 0.08], '#7c4a24'),
  ] },
  { icon: '🛋', label: 'Sofa', cat: 'Furniture', make: () => [
    P('box', 'Base', [0, 0.25, 0], [2, 0.4, 0.9], '#475569', solid),
    P('box', 'Back', [0, 0.68, -0.35], [2, 0.55, 0.2], '#475569'),
    P('box', 'Arm L', [-0.92, 0.5, 0], [0.18, 0.4, 0.9], '#334155'),
    P('box', 'Arm R', [0.92, 0.5, 0], [0.18, 0.4, 0.9], '#334155'),
    P('box', 'Cushion L', [-0.42, 0.5, 0.05], [0.8, 0.14, 0.7], '#64748b'),
    P('box', 'Cushion R', [0.42, 0.5, 0.05], [0.8, 0.14, 0.7], '#64748b'),
  ] },
  { icon: '📚', label: 'Bookshelf', cat: 'Furniture', make: () => {
    const out = [P('box', 'Back', [0, 1, -0.17], [1.2, 2, 0.04], '#7c4a24', solid), P('box', 'Side L', [-0.58, 1, 0], [0.04, 2, 0.36], '#8b5a2b'), P('box', 'Side R', [0.58, 1, 0], [0.04, 2, 0.36], '#8b5a2b')];
    const cols = ['#ef4444', '#3b82f6', '#22c55e', '#f59e0b', '#a855f7', '#14b8a6'];
    [0.02, 0.66, 1.32, 1.98].forEach((y, i) => out.push(P('box', `Shelf ${i + 1}`, [0, y, 0], [1.16, 0.04, 0.34], '#8b5a2b')));
    [0.04, 0.68, 1.34].forEach((y, r) => { for (let b = 0; b < 6; b++) out.push(P('box', `Book ${r * 6 + b + 1}`, [-0.42 + b * 0.16, y + 0.24, 0], [0.12, 0.42 + ((b + r) % 3) * 0.05, 0.26], cols[(b + r) % 6])); });
    return out;
  } },
  { icon: '🪔', label: 'Table Lamp', cat: 'Furniture', make: () => [
    P('cylinder', 'Base', [0, 0.04, 0], [0.3, 0.08, 0.3], '#374151'),
    P('cylinder', 'Pole', [0, 0.3, 0], [0.04, 0.5, 0.04], '#9ca3af', { mat: { metal: 0.8 } }),
    P('cone', 'Shade', [0, 0.62, 0], [0.5, 0.35, 0.5], '#fef3c7', { mat: { emissive: '#fde68a', emissiveI: 0.8 } }),
    E('point', { name: 'Light', pos: [0, 0.55, 0], light: { color: '#ffd9a0', intensity: 3, distance: 6, shadow: false } }),
  ] },
  { icon: '📺', label: 'TV', cat: 'Furniture', make: () => [
    P('box', 'Screen', [0, 1, 0], [1.6, 0.92, 0.06], '#0b1020', { mat: { emissive: '#1e3a8a', emissiveI: 0.6, rough: 0.2 } }),
    P('box', 'Frame', [0, 1, -0.04], [1.66, 0.98, 0.04], '#111827'),
    P('box', 'Stand', [0, 0.45, -0.04], [0.1, 0.3, 0.06], '#111827'),
    P('box', 'Foot', [0, 0.3, -0.04], [0.6, 0.04, 0.3], '#111827'),
    P('box', 'Cabinet', [0, 0.14, -0.04], [1.8, 0.28, 0.45], '#8b5a2b', solid),
  ] },
  // ---- props ----
  { icon: '💰', label: 'Treasure Chest', cat: 'Props', make: () => [
    P('box', 'Base', [0, 0.3, 0], [1, 0.6, 0.62], '#8b5a2b', solid),
    P('cylinder', 'Lid', [0, 0.6, 0], [0.62, 1.02, 0.62], '#7c4a24', { rot: [0, 0, 90] }),
    P('box', 'Band L', [-0.32, 0.45, 0], [0.08, 0.92, 0.66], '#ca8a04', { mat: { metal: 1, rough: 0.3 } }),
    P('box', 'Band R', [0.32, 0.45, 0], [0.08, 0.92, 0.66], '#ca8a04', { mat: { metal: 1, rough: 0.3 } }),
    P('box', 'Lock', [0, 0.55, 0.33], [0.14, 0.16, 0.04], '#facc15', { mat: { metal: 1, emissive: '#a16207', emissiveI: 0.3 } }),
  ] },
  { icon: '🔑', label: 'Key', cat: 'Props', make: () => [
    P('torus', 'Ring', [0, 1.25, 0], [0.55, 0.55, 0.55], '#facc15', { mat: { metal: 1, rough: 0.2, emissive: '#a16207', emissiveI: 0.4 }, beh: {} }),
    P('box', 'Shaft', [0, 0.8, 0], [0.08, 0.62, 0.06], '#facc15', { mat: { metal: 1, rough: 0.2 } }),
    P('box', 'Tooth 1', [0.08, 0.6, 0], [0.12, 0.06, 0.06], '#facc15', { mat: { metal: 1 } }),
    P('box', 'Tooth 2', [0.08, 0.72, 0], [0.1, 0.06, 0.06], '#facc15', { mat: { metal: 1 } }),
  ] },
  { icon: '❤️', label: 'Heart', cat: 'Props', make: () => [
    P('sphere', 'Lobe L', [-0.17, 1.15, 0], [0.42, 0.42, 0.3], '#ef4444', { mat: { emissive: '#b91c1c', emissiveI: 0.5, rough: 0.3 } }),
    P('sphere', 'Lobe R', [0.17, 1.15, 0], [0.42, 0.42, 0.3], '#ef4444', { mat: { emissive: '#b91c1c', emissiveI: 0.5, rough: 0.3 } }),
    P('cone', 'Point', [0, 0.85, 0], [0.66, 0.5, 0.3], '#ef4444', { rot: [180, 0, 0], mat: { emissive: '#b91c1c', emissiveI: 0.5, rough: 0.3 } }),
  ] },
  { icon: '🔥', label: 'Campfire', cat: 'Props', make: () => [
    P('cylinder', 'Log 1', [0, 0.12, 0], [0.18, 1.1, 0.18], '#5b3a1e', { rot: [90, 30, 0] }),
    P('cylinder', 'Log 2', [0, 0.12, 0], [0.18, 1.1, 0.18], '#6b4423', { rot: [90, -30, 0] }),
    P('cylinder', 'Log 3', [0, 0.2, 0], [0.16, 1, 0.16], '#5b3a1e', { rot: [90, 90, 0] }),
    ...[0, 1, 2, 3, 4, 5, 6, 7].map((i) => P('icosa', `Stone ${i + 1}`, [Math.cos(i * Math.PI / 4) * 0.75, 0.1, Math.sin(i * Math.PI / 4) * 0.75], [0.28, 0.2, 0.28], '#6b7280', { mat: { flat: true, rough: 0.95 } })),
    E('particles', { name: 'Fire', pos: [0, 0.25, 0], fx: { ...FX_PRESETS.fire, preset: 'fire', on: true } }),
    E('particles', { name: 'Smoke', pos: [0, 1.2, 0], fx: { ...FX_PRESETS.smoke, preset: 'smoke', on: true, rate: 6 } }),
    E('point', { name: 'Fire Light', pos: [0, 0.8, 0], light: { color: '#ff9a3c', intensity: 9, distance: 9, shadow: false } }),
    E('audio', { name: 'Crackle', pos: [0, 0.5, 0], audio: { asset: '', builtin: 'fire', volume: 0.7, range: 10, loop: true, auto: true } }),
  ] },
  { icon: '🔦', label: 'Torch', cat: 'Props', make: () => [
    P('cylinder', 'Stick', [0, 0.75, 0], [0.08, 1.5, 0.08], '#5b3a1e', solid),
    P('cylinder', 'Head', [0, 1.55, 0], [0.16, 0.2, 0.16], '#374151'),
    E('particles', { name: 'Flame', pos: [0, 1.65, 0], fx: { ...FX_PRESETS.fire, preset: 'fire', on: true, rate: 30, size: 0.35, area: 0.08, speed: 1 } }),
    E('point', { name: 'Glow', pos: [0, 1.9, 0], light: { color: '#ffa94d', intensity: 5, distance: 7, shadow: false } }),
  ] },
  { icon: '🪧', label: 'Signpost', cat: 'Props', make: () => [
    P('box', 'Post', [0, 0.9, 0], [0.12, 1.8, 0.12], '#7c4a24', solid),
    P('box', 'Board', [0, 1.55, 0.08], [1.2, 0.5, 0.06], '#b5793f'),
    E('text', { name: 'Sign text', pos: [0, 1.55, 0.115], text: { value: 'Welcome!', size: 0.5 }, mat: { color: '#ffffff' } }),
  ] },
  { icon: '🚧', label: 'Traffic Cone', cat: 'Props', make: () => [
    P('box', 'Base', [0, 0.03, 0], [0.5, 0.06, 0.5], '#ea580c', solid),
    P('cone', 'Cone', [0, 0.38, 0], [0.38, 0.7, 0.38], '#f97316'),
    P('cylinder', 'Stripe', [0, 0.42, 0], [0.24, 0.1, 0.24], '#ffffff'),
  ] },
  { icon: '📦', label: 'Wooden Crate', cat: 'Props', make: () => [
    P('box', 'Crate', [0, 0.5, 0], [1, 1, 1], '#b08968', { physics: { body: 'dynamic', mass: 2 } }),
  ] },
  { icon: '🌀', label: 'Portal', cat: 'Props', make: () => [
    P('torus', 'Ring', [0, 1.6, 0], [3, 3, 1.4], '#7c3aed', { mat: { emissive: '#8b5cf6', emissiveI: 1.6, metal: 0.4, rough: 0.3 }, beh: { rotate: { x: 0, y: 0, z: 40 } } }),
    P('cylinder', 'Field', [0, 1.6, 0], [2.3, 0.02, 2.3], '#a78bfa', { rot: [90, 0, 0], mat: { emissive: '#7c3aed', emissiveI: 0.8, opacity: 0.5 } }),
    E('particles', { name: 'Magic', pos: [0, 0.4, 0], fx: { ...FX_PRESETS.magic, preset: 'magic', on: true, area: 1 } }),
  ] },
  { icon: '🏆', label: 'Trophy', cat: 'Props', make: () => [
    P('box', 'Base', [0, 0.12, 0], [0.5, 0.24, 0.5], '#1f2937'),
    P('cylinder', 'Stem', [0, 0.38, 0], [0.1, 0.3, 0.1], '#facc15', { mat: { metal: 1, rough: 0.2 } }),
    P('cone', 'Cup', [0, 0.75, 0], [0.6, 0.5, 0.6], '#facc15', { rot: [180, 0, 0], mat: { metal: 1, rough: 0.15, emissive: '#a16207', emissiveI: 0.3 } }),
    P('torus', 'Handle L', [-0.3, 0.78, 0], [0.25, 0.25, 0.25], '#facc15', { rot: [0, 90, 0], mat: { metal: 1 } }),
    P('torus', 'Handle R', [0.3, 0.78, 0], [0.25, 0.25, 0.25], '#facc15', { rot: [0, 90, 0], mat: { metal: 1 } }),
  ] },
];
