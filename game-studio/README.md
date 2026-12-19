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
./prepare-assets.sh          # web editor ko assets mein copy karta hai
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
- **📚 Model Library:** Tree, Pine, House, Car, Character, Robot, Rock, Barrel, Fence, Street Lamp, Mushroom, Cloud, Tower,
  Bench, Rocket, Flower: sab editable parts se bane (pehla tap = group, dusra tap = part)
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
- Templates: Empty, 3D Platformer, Physics playground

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
android/              # WebView app: file picker, save to Downloads, fullscreen play
```
Engine bundle dobara banana ho: `npm i three cannon-es esbuild && npx esbuild js/vendor/engine.entry.js --bundle --format=esm --minify --outfile=js/vendor/engine.js`
