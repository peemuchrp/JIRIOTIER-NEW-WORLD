# Hero from the owner's sculpt

The owner supplied a grey sculpt of the hero (one lump, 1.9 million triangles, no colours, no joints; not kept in the repo, 55 MB).
These steps turn it into something the game can carry. Run in this order, `<w>` is any work folder:

1. `python3 -I extract.py <sculpt.glb> <w>/sculpt.npz` - points and triangles, feet on the floor, height 1, front towards -Y
2. `python3 -I <w>/lm.py`-style normals: `sculpt_vn.npy` (point normals, written by the landmark helper; any normal calculation will do)
3. `python3 -I seg.py <w>/sculpt.npz <w>/seg_e 0.00005 3 100` - cuts the lump into pieces along its grooves (252 pieces)
4. `python3 -I paint.py <w>/sculpt.npz <w>/seg_e.npz <w>/p3 rules.json` - a material for every piece: first guess from the three drawn views
   (`../ref/full_turnaround.jpg`), then the hand corrections in `rules.json` (a point on a view -> the piece under it -> material)
5. `python3 lowpoly.py <w>/sculpt.npz <w>/p4_vc.npy <w>/seg_e.npz <out.glb> 24000` - smooth game model: fringe trimmed so the face shows, colours baked into a 1024 picture wrapped round it
   then `python3 ../pixel_look.py <out.glb> <picture.png>` draws it the way the target picture is drawn (big pixels, three tones, outline)
6. `python3 rig.py <out.glb> <out>_src.npz ../../../assets/rigs/hero.glb ../../../assets/rigs/hero2.glb` - joints with the names the game turns
   (one skin walked through a grid of cubes; scarf tails on two chains; sword and gauntlet coal taken from the old hero)
7. `python3 ../cast.py <w>/sculpt.npz <w>/sculpt_vn.npy <w>/p3_vc.npy <w>/seg_e.npz <w> 96` - the same as a figure of cubes

Results kept: `assets/hero_wip/hero_sculpt_low.glb` (24,000 triangles, 0.5 MB) and `assets/hero_wip/hero_cast_96.npz` (cube grid).
Pictures: `docs/hero_from_sculpt.png` (top: smooth, bottom: cubes), `docs/hero_pixel_look_v1.png` (top: the target, bottom: ours).

In the game: `assets/rigs/hero2.glb`, chosen by `HERO_RIG` in `scripts/sys/player_sys.gd`; `G.load_rig` copies the joints onto the skin's bones every frame.
Picture from the running web build: `docs/hero_in_game_v1.png`.

Notes on the look in the game (second pass):
- `rig.py` evens out the shading normals (the fine surface stays in the picture), leans the hair's on a ball round the head, and gives the face one flat tone.
- The face is a plate with a hand-drawn picture (eyes, fringe locks, jaw) in the bottom-left 256 x 128 texels of the texture; `lowpoly.py` draws it.
- `rules.json` also takes `pieces` (a piece by its number) and `zone` (one material inside a box becomes another: the gold pendant, a stray patch).
- In the game the hero throws no shadow on itself: a flat copy on the ground throws the shadow (`shaders/hero_shadow.gdshader`), and the head lifts a little
  towards the camera when the hero faces it (`lookUp` in `scripts/sys/player_sys.gd`). The camera now zooms in to 3.8 m of view height.
Picture from the running web build: `docs/hero_in_game_v2.png`.

The hero in the game now is the cube figure, `assets/rigs/hero3.glb`: `python3 rig.py <out.glb> <out>_src.npz <old hero.glb> hero3.glb - 64`
casts the same model into cubes (64 to its height; every cube one colour and one joint, eyes set by hand). `HERO_RIG` in
`scripts/sys/player_sys.gd` picks between `hero` (first), `hero2` (smooth) and `hero3` (cubes). Picture: `docs/hero_cubes_in_game.png`.
