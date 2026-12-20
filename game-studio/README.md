# Game Studio 3D 🎮

Phone aur tablet pe chalne wala **3D game editor + game engine**. Touch se 3D objects add karo, unhe
move / rotate / scale karo, physics aur behaviours lagao, ▶ Play dabake turant khelo, aur game ko ek
HTML file mein export karo jo kisi bhi phone/PC browser mein chalti hai. Sab offline chalta hai.

## APK
`GameStudio3D.apk` install karo (Settings → "Unknown apps / is source se install" allow karna padega).
Android 8.0+ aur updated "Android System WebView"/Chrome chahiye.

Khud build karna ho (Android SDK + JDK 17+):
```bash
cd game-studio/android
./gradlew :player:assembleRelease   # game-export template (player/player.apk)
./prepare-assets.sh          # web editor (+ player.apk) ko assets mein copy karta hai
./gradlew assembleRelease    # app/build/outputs/apk/release/app-release.apk
```
Browser mein chalane ke liye: `cd game-studio && python3 -m http.server 8000` → http://localhost:8000

## Features
- **3D shapes:** cube, sphere, cylinder, cone, capsule, torus, plane, pyramid, ramp, gem, 3D text
- **Koi bhi 3D model import:** GLB, GLTF (+ .bin + textures), FBX, OBJ (+ MTL + textures), DAE (Collada), STL, PLY, 3DS, 3MF,
  ya pura **.zip** (jaise Sketchfab download). Draco/Meshopt compressed GLB bhi. Import ke waqt sab ek self-contained GLB mein
  convert hota hai, isliye exported game mein bhi chalta hai. Animations bhi aati hain (idle/run/jump apne aap)
- **Model customization:** har part (mesh) ka color, metal, roughness, glow, opacity, texture, wireframe, hide/show,
  aur part ko move/rotate/resize karna. "Tap model to pick part" se model pe tap karke part chuno. "Whole model look"
  se poore model pe ek look. Auto-size ya original size
- **📚 Model Library:** 60+ models categories mein (Nature, Buildings, Vehicles, Characters, Animals, Weapons, Furniture,
  Props): sab editable parts se bane (pehla tap = group, dusra tap = part)
- **⭐ My Library:** customize kiya hua object save karo aur kisi bhi project mein dubara use karo · **⤓ Export as GLB**
- **Lights:** Sun (shadows ke saath), Point, Spot, Sky light · sky gradient, fog, reflections, exposure
- **Editor:** tap se select, gizmo se move/rotate/scale, snap, local/world axes, focus, duplicate, delete,
  undo/redo, parent-child hierarchy, materials (color, metal, rough, glow, opacity, texture image, wireframe)
- **Physics (cannon-es):** static / dynamic / kinematic bodies, mass, friction, bounce, auto/box/sphere/exact-mesh shapes
- **Ready behaviours (bina code):** 🏃 Player controller (joystick + jump, 3rd/1st person camera), 🔄 Rotate,
  ↔️ Move back & forth (moving platforms jo player ko saath le jaate hain), 👾 Chase player, ⭐ Collectible,
  ☠️ Hazard, 🏁 Goal, 🦘 Bounce pad
- **🤖 AI assistant (Claude):** AI tab mein Hindi/English/Hinglish mein bolo, AI scene banata/badalta hai: objects, levels,
  colors, behaviours, scripts, world (raat/fog/sky). Reference photo bhi bhej sakte ho. Ek hi Undo se poora AI change wapas.
  Script editor mein "🤖 AI se likhwao". Apni Claude API key chahiye (⚙️ AI settings, platform.claude.com se). Key sirf
  device pe save hoti hai aur seedha api.anthropic.com ko jaati hai. Bina key ke basic offline commands chalte hain
- **🧠 Smart game AI:** enemies/NPCs ke liye modes enemy / guard / wander / npc: ghoomna, dekhna (line of sight), peecha karna,
  wapas jaana, goli chalana, deewar se bachna, koodna, baat karna. Ready objects: Smart Enemy, Shooter, Guard, Talking NPC
- **Scripting:** har object pe JavaScript: `start()`, `update(dt)`, `onCollide(other)`, `onTap(point)`
  (API ☰ → Help mein)
- **Game rules:** lives, time limit, gravity, win/lose text, score HUD
- **Projects:** auto-save (IndexedDB), multiple projects with thumbnails, project file export/import (.g3d.json)
- **🚀 Export game:** ek single `.html` file (engine + game andar) → Download/GameStudio3D mein save hoti hai
- **⛰ Terrain editor:** pahad / island / valley / crater generate karo, ungli se 🖌 sculpt (raise, lower, flatten, smooth,
  rough) aur 4 rang (grass, dirt, rock, sand) se paint. Player aur car terrain par chalte hain (heightfield physics)
- **✨ Particle effects:** fire, smoke, sparkle, magic, fountain, explosion, rain, snow, dust. Coin uthane, enemy marne,
  goli lagne par apne aap effects · 🌧 baarish / ❄️ barf weather
- **🎵 Sound & music:** 5 built-in music tracks (offline synth), har event (jump, coin, hurt, win, shoot…) ki awaaz,
  apni MP3/WAV upload, 🔊 Sound Source (aag, paani, hawa, chidiya, baarish, engine) jo paas jaane par tez hoti hai
- **🗺 Levels + 🏠 Start menu:** ek project mein kai levels, goal par agla level, score/lives saath jaate hain.
  Title screen, level select, game over par "Try again / Menu / Next level"
- **🚗 Car controller:** gas, brake/reverse, steering, ⛔ handbrake drift, 🔥 boost, chase camera
- **🔫 Weapons & health:** player gun (auto-aim, ammo), player HP bar, enemies ke health bars, destructible targets,
  pickups: ❤️ health, 💗 life, 🔫 ammo, ⚡ speed, 🦘 super jump, 🛡 shield
- **🧠 Smarter AI:** enemies doston ko bulate hain (group attack), deewar ke peeche ho to A* pathfinding se rasta dhoondhte
  hain, NPC dialogue tree (choices + actions jaise score, heal, door kholna, agla level)
- **🤖 AI se 3D model:** "ek dragon banao" → AI shapes se multi-part model bana deta hai (build_model)
- **🧪 AI Game Tester:** game check karta hai (light, zameen, goal tak pahuch sakte ho ya nahi — jump height se,
  enemies spawn ke paas, ammo kam, script errors, slow cheezein) aur ek tap mein fix karta hai. Claude review bhi
- **📱 Export as Android APK:** editor ke andar hi game ka asli installable APK banta hai (package name, app name,
  icon apne aap, APK Signature Scheme v2 se isi device ki key se sign). Install karte hi game chalta hai, offline
- **🎓 Tutorial:** pehli baar khulne par guided tour (AI tab → 🎓 Tour se dubara)
- **📚 60+ ready models:** jaanwar (dog, cat, cow, horse, bird, fish…), hathiyar (sword, pistol, bow, shield…),
  furniture (table, chair, bed, sofa, TV…), vehicles (truck, boat, plane), nature, campfire, portal, treasure chest…
- Templates: Empty, 3D Platformer, Physics playground, 🏎 Racing, 🔫 Shooter arena, 🌀 Maze (random), 🏃 Endless runner

## Controls
- Viewport: 1 ungli = camera ghumao, 2 ungli = zoom + pan, tap = select
- Game: left joystick = chalo, ⤒ = jump, B = action, screen drag = camera ghumao, pinch = zoom
- PC: WASD/Arrows, Space, E · editor me W/E/R (move/rotate/scale), F focus, Ctrl+Z/Y/D/S

## Tech
```
index.html, css/studio.css
js/vendor/engine.js   # three.js r187 + addons + cannon-es (esbuild bundle, see engine.entry.js)
js/importer.js        # any-format model import -> GLB (zip, multi-file, draco)
js/library.js         # built-in model library
js/core.js            # entity model, geometry, materials, lights, model loading (editor + runtime)
js/runtime.js         # game runtime: physics, behaviours, scripts, input, HUD
js/editor.js          # viewport, selection, gizmo, undo/redo
js/app.js             # UI panels, inspector, menus, save/export
js/templates.js       # starter projects
js/tester.js          # AI game tester (reachability, win condition, perf…) + fixes
js/apk.js             # on-device APK builder: binary manifest patch, zip, APK Signature Scheme v2
player/player.apk     # template APK for game export (built from android/player)
android/app           # editor WebView app: file picker, save to Downloads, installer, fullscreen play
android/player        # tiny WebView shell that plays one exported game
```
Engine bundle dobara banana ho: `npm i three cannon-es esbuild && npx esbuild js/vendor/engine.entry.js --bundle --format=esm --minify --outfile=js/vendor/engine.js`
