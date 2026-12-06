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

## State (0.3)

The vale is the browser prototype's own world, converted by `tools/world_convert.py` into `world/` (height field, splat map,
built meshes, plants, fires, creature spawns) and assembled by `scripts/world.gd`. Shaders follow the prototype's light and
ground rules, so the colours match it. On top: Neil with the greatsword, a four-stroke combo, dash, launch, ember wave,
ultimate, potions, experience and levels; mosslings, sporecaps, thornboars, training dummies and the Briarwarden; HUD,
minimap and touch buttons.

Controls: WASD move, J / click attack, K launch, L ember wave, Space dash, Q ultimate, F potion, Shift run, Z / X turn, wheel zoom.
Touch: left thumb moves, buttons on the right, drag elsewhere on the right half to turn, pinch to zoom.

![village](docs/look_03_village.png)
