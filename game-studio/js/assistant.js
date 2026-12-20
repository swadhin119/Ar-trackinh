// 🤖 AI Assistant: turns a plain-language request (Hindi / Hinglish / English, optionally with a
// reference photo) into scene-editing actions. Uses Claude through the official Anthropic SDK
// with the user's own API key; without a key a small offline command parser handles common asks.
import { Anthropic } from './vendor/anthropic.js';
import { TYPE_INFO, SHAPES, LIGHTS } from 'core';
import { LIBRARY } from './library.js';

export const MODELS = [
  ['claude-opus-5-5', 'Claude Opus 5.5 (best)'],
  ['claude-sonnet-5-5', 'Claude Sonnet 5.5 (fast)'],
  ['claude-haiku-5-5', 'Claude Haiku 5.5 (cheapest)'],
];
export const DEFAULT_MODEL = 'claude-opus-5-5';

// Structured output: one reply plus a list of flat actions. `data` is a JSON string so the
// schema stays strict and simple while still carrying arbitrary entity fields.
const SCHEMA = {
  type: 'object',
  properties: {
    reply: { type: 'string', description: 'Short answer to the user, in the same language/style they used (Hinglish if they wrote Hinglish).' },
    actions: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          op: { type: 'string', enum: ['add', 'add_library', 'build_model', 'update', 'delete', 'world', 'clear', 'select', 'level', 'menu'] },
          target: { type: 'string', description: 'For update/delete/select: exact object name, "selected", "type:<type>", "tag:<tag>", "name:<substring>" or "all". Empty otherwise.' },
          kind: { type: 'string', description: 'For add: entity type. For add_library: library item label. Empty otherwise.' },
          name: { type: 'string', description: 'Name for new objects (empty = default).' },
          count: { type: 'integer', description: 'How many copies to add (1 if not adding).' },
          data: { type: 'string', description: 'JSON object string with fields to set (partial entity for add/update, partial world for world). "{}" if none.' },
        },
        required: ['op', 'target', 'kind', 'name', 'count', 'data'],
        additionalProperties: false,
      },
    },
  },
  required: ['reply', 'actions'],
  additionalProperties: false,
};

const SYSTEM = `You are the built-in AI assistant of "Game Studio 3D", a mobile 3D game editor (three.js renderer, cannon-es physics).
The user describes what they want; you answer with a short reply and a list of actions that the editor applies to the scene.
Users usually write Hinglish (Hindi in Latin script mixed with English). Reply in the same style, briefly (1-3 sentences). Address the user as "Boss".

COORDINATES: Y is up, ground top is usually y=0, units are metres. Rotation is in degrees. A default shape is 1 m in size; set pos so it sits on the ground (box/sphere/etc. centre y = height/2).

ENTITY FIELDS (use in "data" JSON for add/update; only include fields you change):
- pos [x,y,z], rot [x,y,z] degrees, scale [x,y,z], visible bool, tags "comma,list", parent "<name of parent object>"
- mat {color "#rrggbb", metal 0-1, rough 0-1, emissive "#rrggbb", emissiveI 0-4, opacity 0-1, wire bool, flat bool}
- shadow {cast bool, receive bool}
- physics {body "none"|"static"|"dynamic"|"kinematic", mass, friction 0-1, bounce 0-1, shape "auto"|"box"|"sphere"|"mesh"}
  ground/walls/platforms = static, falling/pushable things = dynamic.
- light {color, intensity, distance, angle, penumbra, shadow bool, ground} (for light types)
- text {value, size} (type "text"); cam {fov} (type "camera")
- beh (behaviours, objects; set a key to null to remove it):
  player {speed 6, jump 9, camDist 8, cam "third"|"first", doubleJump bool, gun bool, fireRate 0.25 (seconds per shot), damage 1, ammo 0 (0 = unlimited),
          runner bool (endless runner: always runs forward, joystick steers), runSpeed 9, speedUp 0.15}  (only one player OR vehicle per scene)
  vehicle {speed 18, accel 10, turn 2.2, grip 0.85, camDist 9}: drivable car. Put it on an "empty" group parent (e.g. add_library "Car" with data.beh.vehicle) - the children get no physics.
  rotate {x,y,z deg/s}; move {axis "x"|"y"|"z", dist, speed}; follow {speed, range}
  collect {points}; hazard {damage 25}; goal {text} (goes to next level if there is one); bounce {power}
  pickup {kind "health"|"life"|"ammo"|"speed"|"jump"|"shield"|"points", amount}: power-up that disappears when touched.
  health {hp 3, score 5, bar true}: can be shot by the player's gun; explodes at 0. If there is no goal and no collectibles, killing all enemies wins.
  ai {mode "enemy"|"guard"|"wander"|"npc", speed 2, chase 4, sight 10, radius 6, shoot bool, rate 1.5, bullet 10, damage 10, keep 6, alert 12, path true, jump bool, say "text", talk 3}
     enemy = wanders, chases the player when seen, calls allies within "alert" metres, finds a path around walls (A*); guard = stays home until player seen; wander = roams; npc = talks when the player is near.
     Combine ai enemy with hazard {} so touching hurts. shoot=true fires bullets at the player. Enemies with ai can be shot (hp from health, default 2).
     NPC dialogue tree in "say" (one line per message, \n separated): plain line = text; "? Haan => 3 ; Nahi => end" = choices jumping to line numbers (1-based) or end;
     "! score 10" / "! heal" / "! life" / "! ammo" / "! win" / "! lose" / "! hurt" / "! next" / "! open DoorName" / "! spawn Name" / "! set key value" / "! sound coin" / "! music builtin:calm" = actions.
- terrain (type "terrain"): terrain {size 40, res 64, colors [grass, dirt, rock, sand]}. On add/update, data may include "terrainGen": {"preset": "hills"|"mountains"|"island"|"valley"|"crater"|"flat", "height": 6} to generate the heightmap. Terrain replaces a flat ground; it is static ground already.
- particles (type "particles"): fx {preset "fire"|"smoke"|"sparkle"|"magic"|"fountain"|"explosion"|"rain"|"snow"|"dust", on bool, rate, life, speed, spread, size, endSize, color, color2, gravity, area, alpha, additive, burst}. Setting just {fx:{preset:"smoke"}} loads that preset.
- audio (type "audio"): positional sound loop, audio {builtin "fire"|"water"|"wind"|"birds"|"rain"|"engine", volume 0.8, range 15, loop true, auto true}.
- script: JavaScript string. Functions: start(), update(dt), onCollide(other), onTap(point).
  API: obj.name/position/rotation/object, obj.setPosition(x,y,z), obj.setVelocity(x,y,z), obj.getVelocity(), obj.impulse(x,y,z), obj.setColor(c), obj.show(b), obj.playAnim(n), obj.destroy(), obj.distanceTo(h), obj.vars;
  game.time, game.dt, game.score, game.lives, game.hp, game.ammo, game.level, game.levels, game.vars, game.nextLevel(), game.gotoLevel(i), game.playSound("coin"|"jump"|"explode"|...), game.music("builtin:action"), game.stopMusic(), game.effect("explosion", pos, {burst:60}), game.damage(handle, n), game.say("Name", "line1\nline2"), game.addScore(n), game.setScore(n), game.message(t,secs), game.win(t), game.lose(t), game.hurt(), game.respawn(), game.find(name), game.findAll(tag), game.player, game.spawn(name,{x,y,z}), game.destroy(h), game.sound(freq,dur,type), game.input.axis.x/.y, game.input.jump, game.input.jumpPressed, game.input.action, game.input.actionPressed, game.camera, game.scene, THREE.
  For player abilities (double jump, dash, sprint) write a script on the player object using game.input and obj.setVelocity/getVelocity.

ENTITY TYPES for "add": ${[...SHAPES, ...LIGHTS, 'camera', 'text', 'empty', 'terrain', 'particles', 'audio'].join(', ')}.
  sun = directional light with shadows, hemi = sky light.
LIBRARY items for "add_library" (multi-part editable models): ${LIBRARY.map((l) => l.label).join(', ')}.
  For add_library, data may contain pos/rot/scale for the whole group.

ACTIONS:
- add: kind=type, name, count. If count>1, data may include "positions": [[x,y,z],...] or "scatter": radius (random placement around data.pos or the origin) or "circle": radius, "line": spacing.
- add_library: kind=library label, count, same placement options.
- update: target + data. To change a part of a library group, target the part name (e.g. "Roof") or use name:<substring>.
- delete: target. clear: remove everything (only if the user clearly asks).
- build_model: make a NEW multi-part model out of primitive shapes (e.g. a dragon, a ship, a table) when nothing in the library fits. name = model name, data = {"pos":[x,y,z], "parts":[{"kind":"box","name":"Body","pos":[0,0.5,0],"rot":[0,0,0],"scale":[1,1,2],"mat":{"color":"#..."}} ...]} with part positions relative to the model origin (feet at y=0). Use 4-40 parts, good proportions and colours. Top-level data may also include beh/physics for the whole group.
- level: data {"action":"add"|"copy"|"switch", "index": n, "name": "Level 2"} - add an empty level (gets ground, lights and a copy of the player), copy the current one, or switch to level n (0-based). Later actions apply to the active level.
- menu: data {on bool, title, sub, color, accent} - start menu shown before the game.
- world: data fields among weather "none"|"rain"|"snow", hp (player health; 0 = each hit costs a life, 100 = health bar), music "builtin:calm"|"builtin:adventure"|"builtin:action"|"builtin:spooky"|"builtin:retro"|"" , musicVol, sfxVol, background "sky"|"color", bgColor, skyTop, skyBottom, fog bool, fogColor, fogDensity, ambient 0-2, exposure, envLight, shadows, gravity (negative), lives, timeLimit seconds (0 = none), killY, startText, winText, loseText.
  Night: dark skyTop/skyBottom (e.g. #0b1026/#1d2b53), ambient 0.08, exposure 0.7, and dim the Sun.
- select: target, to highlight an object for the user.

RULES: Build complete, playable results: when making a level include ground (static), a sun light if none exists, a player if none exists, and some goal. Keep total new objects reasonable (< 120). Never invent object names in targets that don't exist in the scene (except ones you add in the same response, by the name you gave them). If the user only asks a question, answer it and return no actions.`;

function sceneSummary(project, selectedId) {
  const byId = new Map(project.entities.map((e) => [e.id, e]));
  const ents = project.entities.slice(0, 250).map((e) => {
    const o = { name: e.name, type: e.type, pos: e.pos, scale: e.scale };
    if (e.rot.some((r) => r)) o.rot = e.rot;
    if (e.parent && byId.has(e.parent)) o.parent = byId.get(e.parent).name;
    if (e.mat?.color) o.color = e.mat.color;
    if (e.physics && e.physics.body !== 'none') o.physics = e.physics.body;
    const b = Object.keys(e.beh || {}); if (b.length) o.beh = b;
    if (e.tags) o.tags = e.tags;
    if (e.script && e.script.trim()) o.script = e.script.length > 400 ? e.script.slice(0, 400) + '…' : e.script;
    if (e.id === selectedId) o.selected = true;
    return o;
  });
  const { name, world } = project;
  return JSON.stringify({ project: name, world, objects: ents, more: Math.max(0, project.entities.length - 250) });
}

export async function askClaude({ apiKey, model, prompt, project, selectedId, image, history }) {
  const client = new Anthropic({ apiKey, dangerouslyAllowBrowser: true });
  const content = [];
  if (image) content.push({ type: 'image', source: { type: 'base64', media_type: image.mime, data: image.data } });
  content.push({ type: 'text', text: `CURRENT SCENE (JSON):\n${sceneSummary(project, selectedId)}\n\nUSER REQUEST:\n${prompt}` });
  const messages = [...history, { role: 'user', content }];
  const params = {
    model: model || DEFAULT_MODEL,
    max_tokens: 16000,
    system: SYSTEM,
    messages,
    output_config: { format: { type: 'json_schema', schema: SCHEMA } },
  };
  let res;
  if (params.model === 'claude-haiku-5-5') {
    res = await client.messages.create(params);
  } else {
    // server-side fallback: if a request is declined, the API retries on a suitable model
    res = await client.beta.messages.create({ ...params, betas: ['server-side-fallback-2026-07-01'], fallbacks: 'default' });
  }
  if (res.stop_reason === 'refusal') throw new Error('AI ne ye request mana kar di. Kuch aur try karo.');
  if (res.stop_reason === 'max_tokens') throw new Error('Jawab bahut lamba ho gaya. Chhota request bhejo.');
  const text = res.content.filter((b) => b.type === 'text').map((b) => b.text).join('');
  let out;
  try { out = JSON.parse(text); } catch { throw new Error('AI ka jawab samajh nahi aaya, dobara try karo.'); }
  if (!out || typeof out.reply !== 'string' || !Array.isArray(out.actions)) throw new Error('AI ka jawab galat format mein aaya.');
  return { reply: out.reply, actions: out.actions, usage: res.usage };
}

export function describeError(e) {
  if (e instanceof Anthropic.AuthenticationError) return '🔑 API key galat hai. ⚙️ AI settings mein sahi key daalo.';
  if (e instanceof Anthropic.PermissionDeniedError) return '🔒 Is key ko is model ki permission nahi hai. Dusra model chuno.';
  if (e instanceof Anthropic.RateLimitError) return '⏳ Limit cross ho gayi. Thodi der baad try karo.';
  if (e instanceof Anthropic.BadRequestError) return '⚠️ Request reject hui: ' + (e.message || '').slice(0, 160);
  if (e instanceof Anthropic.APIConnectionError) return '📶 Internet / connection problem. Net check karo.';
  if (e instanceof Anthropic.APIError) return '⚠️ API error ' + (e.status || '') + ': ' + (e.message || '').slice(0, 160);
  return '⚠️ ' + (e.message || e);
}

// ---------------- offline helper (no API key) ----------------
const P_NAME = (project) => (project.entities.find((e) => e.beh?.player) || {}).name || 'Player';
const NUMS = { ek: 1, one: 1, do: 2, two: 2, teen: 3, three: 3, char: 4, chaar: 4, four: 4, paanch: 5, panch: 5, five: 5, chhe: 6, six: 6, saat: 7, seven: 7, aath: 8, eight: 8, nau: 9, nine: 9, das: 10, ten: 10, bees: 20, twenty: 20 };
const COLORS = { red: '#ef4444', laal: '#ef4444', lal: '#ef4444', green: '#22c55e', hara: '#22c55e', hari: '#22c55e', blue: '#3b82f6', neela: '#3b82f6', nila: '#3b82f6', yellow: '#facc15', peela: '#facc15', pila: '#facc15', black: '#111827', kaala: '#111827', kala: '#111827', white: '#ffffff', safed: '#ffffff', orange: '#f97316', narangi: '#f97316', purple: '#a855f7', baingani: '#a855f7', pink: '#ec4899', gulabi: '#ec4899', gold: '#ffcc33', sona: '#ffcc33', golden: '#ffcc33', brown: '#8b5a2b', bhura: '#8b5a2b', grey: '#9ca3af', gray: '#9ca3af' };
const LIB_WORDS = { tree: 'Tree', ped: 'Tree', pedh: 'Tree', pine: 'Pine Tree', house: 'House', ghar: 'House', makan: 'House', car: 'Car', gaadi: 'Car', gadi: 'Car', character: 'Character', insaan: 'Character', aadmi: 'Character', robot: 'Robot', rock: 'Rock', pathar: 'Rock', patthar: 'Rock', barrel: 'Barrel', fence: 'Fence', baad: 'Fence', lamp: 'Street Lamp', mushroom: 'Mushroom', cloud: 'Cloud', badal: 'Cloud', tower: 'Tower', castle: 'Tower', kila: 'Tower', bench: 'Bench', rocket: 'Rocket', flower: 'Flower', phool: 'Flower', kutta: 'Dog', dog: 'Dog', billi: 'Cat', cat: 'Cat', gaay: 'Cow', cow: 'Cow', ghoda: 'Horse', horse: 'Horse', murgi: 'Chicken', chidiya: 'Bird', bird: 'Bird', machli: 'Fish', fish: 'Fish', zombie: 'Zombie', knight: 'Knight', talwar: 'Sword', sword: 'Sword', table: 'Table', mez: 'Table', kursi: 'Chair', chair: 'Chair', palang: 'Bed', bed: 'Bed', sofa: 'Sofa', khazana: 'Treasure Chest', treasure: 'Treasure Chest', chaabi: 'Key', key: 'Key', tent: 'Tent', boat: 'Boat', naav: 'Boat', aeroplane: 'Plane', airplane: 'Plane', jahaz: 'Plane', truck: 'Truck', palm: 'Palm Tree', cactus: 'Cactus', bridge: 'Bridge', pul: 'Bridge', windmill: 'Windmill', campfire: 'Campfire', portal: 'Portal', trophy: 'Trophy', crate: 'Wooden Crate' };
const SHAPE_WORDS = { cube: 'box', box: 'box', dabba: 'box', sphere: 'sphere', ball: 'sphere', gola: 'sphere', cylinder: 'cylinder', cone: 'cone', capsule: 'capsule', torus: 'torus', ring: 'torus', plane: 'plane', pyramid: 'pyramid', ramp: 'ramp', gem: 'icosa', heera: 'icosa' };

export function localAssistant(prompt, project, selectedId) {
  const t = ' ' + prompt.toLowerCase().replace(/[.,!?]/g, ' ') + ' ';
  const words = t.split(/\s+/).filter(Boolean);
  const has = (...w) => w.some((x) => t.includes(' ' + x));
  let n = 1;
  for (const w of words) { if (/^\d+$/.test(w)) { n = Math.min(60, +w); break; } if (NUMS[w]) { n = NUMS[w]; break; } }
  const color = Object.entries(COLORS).find(([w]) => words.includes(w))?.[1];
  const actions = []; const A = (op, o = {}) => actions.push({ op, target: '', kind: '', name: '', count: 1, data: '{}', ...o, data: JSON.stringify(o.data || {}) });
  const names = project.entities.map((e) => e.name.toLowerCase());
  const findTarget = () => {
    if (has('selected', 'ise', 'isko', 'is object', 'this')) return 'selected';
    if (has('sab', 'all', 'saare', 'sare')) {
      for (const [w, ty] of Object.entries(SHAPE_WORDS)) if (has(w)) return 'type:' + ty;
      if (has('coin', 'sikk')) return 'tag:coin';
      if (has('enemy', 'dushman')) return 'name:enemy';
    }
    const nm = names.filter((x) => x.length > 2 && t.includes(' ' + x)).sort((a, b) => b.length - a.length)[0];
    if (nm) return project.entities.find((e) => e.name.toLowerCase() === nm).name;
    if (has('coin', 'sikk')) return 'tag:coin';
    if (has('enemy', 'dushman')) return 'name:enemy';
    return selectedId ? 'selected' : '';
  };
  const isChange = has('karo', 'kar do', 'make', 'change', 'badlo', 'bana do') && !has('add', 'daalo', 'dalo', 'lagao', 'banao ');
  let reply = '';

  if (has('pahad', 'pahaad', 'parvat', 'mountain', 'terrain', 'hills', 'dweep', 'island', 'zameen ko')) {
    const preset = has('dweep', 'island') ? 'island' : has('mountain', 'parvat', 'pahad', 'pahaad') ? 'mountains' : has('ghati', 'valley') ? 'valley' : 'hills';
    A('delete', { target: 'Ground' });
    A('add', { kind: 'terrain', name: 'Terrain', data: { pos: [0, 0, 0], terrainGen: { preset, height: preset === 'mountains' ? 7 : 5 } } });
    reply = `Boss, ${preset} wala terrain bana diya ⛰ Props mein 🖌 Sculpt se khud bhi shape do.`;
  } else if (has('baarish', 'barish', 'rain', 'barf', 'snow', 'baraf', 'mausam saaf', 'clear weather')) {
    const w = has('barf', 'snow', 'baraf') ? 'snow' : has('saaf', 'clear', 'band', 'off', 'hatao') ? 'none' : 'rain';
    A('world', { data: { weather: w, ...(w === 'none' ? {} : { skyTop: '#5b6b80', skyBottom: '#c7d0db', ambient: 0.3 }) } });
    reply = w === 'none' ? 'Mausam saaf ☀️' : w === 'snow' ? 'Barf gir rahi hai ❄️' : 'Baarish shuru 🌧';
  } else if (has('aag', 'fire', 'dhuan', 'dhuaan', 'smoke', 'jaadu', 'magic', 'fountain', 'fawwara', 'chingari', 'sparkle')) {
    const preset = has('dhuan', 'dhuaan', 'smoke') ? 'smoke' : has('jaadu', 'magic') ? 'magic' : has('fountain', 'fawwara') ? 'fountain' : has('chingari', 'sparkle') ? 'sparkle' : 'fire';
    A('add', { kind: 'particles', name: preset[0].toUpperCase() + preset.slice(1), count: n, data: { pos: [0, 0.3, 0], fx: { preset }, ...(n > 1 ? { scatter: 8 } : {}) } });
    if (preset === 'fire') A('add', { kind: 'audio', name: 'Fire Sound', data: { pos: [0, 0.5, 0], audio: { builtin: 'fire', volume: 0.7, range: 10 } } });
    reply = `${preset} effect laga diya ✨`;
  } else if (has('music', 'gaana', 'gana', 'sangeet', 'song')) {
    const st = has('dar', 'spooky', 'horror', 'bhoot') ? 'spooky' : has('action', 'fight', 'ladai', 'tez') ? 'action' : has('retro', 'arcade', 'purana') ? 'retro' : has('shant', 'calm', 'relax') ? 'calm' : 'adventure';
    A('world', { data: { music: has('band', 'off', 'hatao', 'stop') ? '' : 'builtin:' + st } });
    reply = has('band', 'off', 'hatao', 'stop') ? 'Music band 🔇' : `🎵 ${st} music laga diya. Play dabake suno!`;
  } else if (has('bandook', 'banduk', 'gun', 'goli chala') && has('player', 'mujhe', 'hero', 'de do', 'do ')) {
    A('update', { target: P_NAME(project), data: { beh: { player: { gun: true, fireRate: 0.25, damage: 1, ammo: 0 } } } });
    A('world', { data: { hp: 100 } });
    reply = 'Player ke haath mein ab 🔫 hai (B button). Health bar bhi on kar diya ❤️';
  } else if (has('double jump')) {
    A('update', { target: P_NAME(project), data: { beh: { player: { doubleJump: true } } } });
    reply = 'Double jump on 🦘🦘';
  } else if (has('naya level', 'new level', 'level 2', 'agla level', 'next level')) {
    A('level', { data: { action: 'add' } });
    reply = 'Naya level ban gaya 🗺 Goal chhoone par wahan jaayenge.';
  } else if (has('menu', 'title screen')) {
    A('menu', { data: { on: true, title: project.name } });
    reply = 'Start menu on 🏠';
  } else if (has('jungle', 'forest', 'van ')) {
    A('add_library', { kind: 'Tree', count: Math.max(n, 8), data: { scatter: 14 } });
    A('add_library', { kind: 'Pine Tree', count: Math.max(n, 6), data: { scatter: 14 } });
    A('add_library', { kind: 'Rock', count: 4, data: { scatter: 12 } });
    reply = 'Boss, jungle tayyar! 🌳';
  } else if (has('city', 'shehar', 'shahar', 'gaon', 'village')) {
    A('add_library', { kind: 'House', count: Math.max(n, 5), data: { line: 7, pos: [-14, 0, -8] } });
    A('add_library', { kind: 'Street Lamp', count: 4, data: { line: 8, pos: [-12, 0, -3] } });
    A('add_library', { kind: 'Car', count: 2, data: { scatter: 8 } });
    reply = 'Boss, chhota sa shehar bana diya 🏘';
  } else if (has('raat', 'night', 'andhera')) {
    A('world', { data: { background: 'sky', skyTop: '#0b1026', skyBottom: '#1d2b53', ambient: 0.08, exposure: 0.7 } });
    A('update', { target: 'type:sun', data: { light: { intensity: 0.4, color: '#9db4ff' } } });
    reply = 'Raat ho gayi Boss 🌙';
  } else if (has('din', 'day', 'subah', 'morning')) {
    A('world', { data: { background: 'sky', skyTop: '#4d8fd6', skyBottom: '#dfe9f5', ambient: 0.2, exposure: 1 } });
    A('update', { target: 'type:sun', data: { light: { intensity: 2.2, color: '#ffffff' } } });
    reply = 'Din nikal aaya ☀️';
  } else if (has('fog', 'kohra', 'dhundh')) {
    A('world', { data: { fog: !has('hatao', 'band', 'off', 'remove') } }); reply = 'Kohra set ho gaya 🌫';
  } else if (has('delete', 'hatao', 'hata do', 'mita', 'remove')) {
    const tg = findTarget(); if (tg) { A('delete', { target: tg }); reply = `${tg} hata diya 🗑`; }
  } else if (has('smart', 'dimaag', 'ai ') && has('enemy', 'dushman')) {
    const shoot = has('goli', 'shoot', 'fire', 'gun');
    A('update', { target: 'name:enemy', data: { beh: { ai: { mode: 'enemy', speed: 2, chase: 4, sight: 10, radius: 6, shoot }, hazard: {}, follow: null } } });
    reply = `Enemies ab smart hain 🧠${shoot ? ' aur goli bhi chalayenge 🔫' : ''}`;
  } else if (color && isChange) {
    const tg = findTarget(); if (tg) { A('update', { target: tg, data: { mat: { color } } }); reply = 'Color badal diya 🎨'; }
  } else if (has('bada', 'badi', 'bigger', 'big') && isChange) {
    const tg = findTarget(); if (tg) { A('update', { target: tg, data: { scaleBy: 2 } }); reply = 'Bada kar diya ⤢'; }
  } else if (has('chhota', 'chota', 'smaller', 'small') && isChange) {
    const tg = findTarget(); if (tg) { A('update', { target: tg, data: { scaleBy: 0.5 } }); reply = 'Chhota kar diya'; }
  } else {
    const data = color ? { mat: { color } } : {};
    if (n > 1) data.scatter = Math.min(14, 3 + n);
    const lib = Object.entries(LIB_WORDS).find(([w]) => has(w));
    const shp = Object.entries(SHAPE_WORDS).find(([w]) => has(w));
    if (has('coin', 'sikk')) { A('add', { kind: 'torus', name: 'Coin', count: n, data: { ...data, scale: [0.8, 0.8, 0.8], pos: [0, 1, 0], tags: 'coin', mat: { color: '#ffcc33', metal: 1, rough: 0.25, emissive: '#ff9900', emissiveI: 0.35 }, beh: { collect: { points: 1 }, rotate: { x: 0, y: 140, z: 0 } } } }); reply = `${n} coin add kiye 🪙`; }
    else if (has('enemy', 'dushman')) { A('add', { kind: 'sphere', name: 'Enemy', count: n, data: { ...data, pos: [0, 0.5, 0], mat: { color: color || '#7c3aed' }, beh: { ai: { mode: 'enemy', speed: 2, chase: 4, sight: 10, radius: 6, shoot: has('goli', 'shoot', 'gun') }, hazard: {} } } }); reply = `${n} smart enemy add kiye 👾`; }
    else if (has('player', 'hero')) { A('add', { kind: 'capsule', name: 'Player', data: { pos: [0, 1, 0], mat: { color: color || '#ff7a59' }, beh: { player: { speed: 6, jump: 9, camDist: 8, cam: 'third' } } } }); reply = 'Player add ho gaya 🏃'; }
    else if (lib) { A('add_library', { kind: lib[1], count: n, data }); reply = `${n} ${lib[1]} add kiye`; }
    else if (shp) { A('add', { kind: shp[1], count: n, data }); reply = `${n} ${TYPE_INFO[shp[1]].label} add kiye`; }
  }
  if (!actions.length) {
    return { reply: 'Offline mode mein ye samajh nahi aaya 😅. Try karo: "10 ped lagao", "jungle banao", "raat karo", "sab coin red karo", "enemy ko smart AI do". Pura AI chahiye to ⚙️ mein Claude API key daalo.', actions: [] };
  }
  return { reply: reply || 'Ho gaya Boss ✓', actions };
}
