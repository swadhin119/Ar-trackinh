# Open World Game (Godot 4.8)

Built step by step. **Step 1: the main character** – a realistic, rigged, motion-captured
human with a third-person controller, on a small test ground.

## Run

Open this folder (`open-world-game/project.godot`) in Godot 4.8 and press F5.

| Input | Keyboard / mouse | Gamepad |
|---|---|---|
| Move | WASD / arrows | Left stick |
| Look | Mouse | Right stick |
| Sprint / walk | Shift / Ctrl | L3 / tilt the stick less |
| Jump | Space | A |
| Zoom | Wheel (all the way in for the face) | – |
| Free the mouse | Esc, click to capture again | – |

## Layout

- `characters/hero/hero.tscn` – the player: collision, model, camera. Drop it into any scene.
- `characters/hero/hero.gd` – movement, camera, animation blending, blinking. Speeds are in the inspector.
- `characters/hero/hero.glb` – generated model: 36k triangles, 55 bones with Godot humanoid names,
  7 animations, 6 facial expressions. Do not edit by hand.
- `characters/hero/materials/` – edit these to change skin tone, hair, cloth.
- `world/test_ground.tscn` – placeholder world with steps, a ramp and crates.
- `tools/build_hero.py` – rebuilds the model. Body shape, face mix, clothes and hair are at the top of the file.

See [CREDITS.md](CREDITS.md) for asset sources and licences.
