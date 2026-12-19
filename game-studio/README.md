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
- **Model import:** GLB / GLTF (embedded), OBJ, FBX, STL. GLB/FBX ki animations bhi chalti hain (idle/run/jump apne aap)
- **Lights:** Sun (shadows ke saath), Point, Spot, Sky light · sky gradient, fog, reflections, exposure
- **Editor:** tap se select, gizmo se move/rotate/scale, snap, local/world axes, focus, duplicate, delete,
  undo/redo, parent-child hierarchy, materials (color, metal, rough, glow, opacity, texture image, wireframe)
- **Physics (cannon-es):** static / dynamic / kinematic bodies, mass, friction, bounce, auto/box/sphere/exact-mesh shapes
- **Ready behaviours (bina code):** 🏃 Player controller (joystick + jump, 3rd/1st person camera), 🔄 Rotate,
  ↔️ Move back & forth (moving platforms jo player ko saath le jaate hain), 👾 Chase player, ⭐ Collectible,
  ☠️ Hazard, 🏁 Goal, 🦘 Bounce pad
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
js/core.js            # entity model, geometry, materials, lights, model loading (editor + runtime)
js/runtime.js         # game runtime: physics, behaviours, scripts, input, HUD
js/editor.js          # viewport, selection, gizmo, undo/redo
js/app.js             # UI panels, inspector, menus, save/export
js/templates.js       # starter projects
android/              # WebView app: file picker, save to Downloads, fullscreen play
```
Engine bundle dobara banana ho: `npm i three cannon-es esbuild && npx esbuild js/vendor/engine.entry.js --bundle --format=esm --minify --outfile=js/vendor/engine.js`
