# Jiriotier: New World

Action RPG in Godot 4 (GDScript, Compatibility renderer so it runs on PC, mobile and the web).
Started from the ideas of the *Verdant Vale* browser prototype.

## Status: look test 0.1

A small vale to walk around in, built to settle the art direction: the whole world is 3D, rendered at about
300 lines and shown with hard pixels, with a picked sun/shade palette, inked outlines, wind and drifting cloud shadows.

Open the folder in **Godot 4.4** and press Play.

| Input | Action |
| --- | --- |
| WASD / arrows | move |
| Shift | run |
| Q / E, or right mouse drag | turn the camera |
| mouse wheel | zoom |
| 1-7 | take an outfit piece off / put it on (hair, scarf, chest, arms, waist, legs, boots) |
| touch | left thumb moves, drag the right side to turn, pinch to zoom |

## Layout

- `scripts/main.gd` - low-res viewport, texel-snapped orthographic camera, input
- `scripts/world.gd` - builds terrain, water, ruin, trees, grass, flowers from one seed
- `scripts/player.gd` - the hero (mannequin with outfit slots, greatsword), walk/run
- `scripts/hud.gd` - touch stick and labels
- `shaders/` - `common.gdshaderinc` holds the shared sun/shade light and ground palette
- `assets/` - models converted from the prototype by `tools/convert.py`

## Next

Combat (4-hit combo, dash/parry, launcher), enemies, free equipment of weapons and armour, RPG systems.
