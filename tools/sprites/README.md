# Sprite tools

These draw the fighters and the arena for the 2D version. All art is our own; nothing comes from another game or from the old 3D models.

A fighter is a jointed figure built from simple solids (`rig.py`). A pose is a few hand, foot and body targets (`poses.py`), so one pose gives all eight directions. `painter.c` turns a posed figure into pixels with a fixed colour ramp per material. Moves are timed from the startup / active / recovery numbers in `docs/SPEC.md` (`fx.py`), and `bake.py` packs everything into sheets.

```
pip install numpy pillow
gcc -O3 -march=native -ffast-math -fopenmp -shared -fPIC -o painter.so painter.c -lm
OMP_NUM_THREADS=1 python bake.py striker sA
OMP_NUM_THREADS=1 python bake.py vex vA
python arena/bake_arena.py        # needs playwright and Chrome
```

Use Linux or WSL (the painter is built as a `.so`). Each fighter takes several minutes.

- Change a look: `striker()` / `vex()` and the colours in `PAL`, in `rig.py`. Striker's 3D look is a newer one, in `striker_look.py`; his 2D sheets still show the old body.
- Change one of Striker's moves: `striker_moves.py`, a list of poses at ticks after the press. Guard, hits, falling down and getting up: `striker_hurt.py`.
- Change Vex's 3D look: `vex_look.py`, her face `vex_face.py`. How she stands, runs, jumps, dodges and strikes on the ground and in the air: `vex_moves.py`; `strikes` says which limb hits and leaves the streak, `rings` and `burns` add light. Her 2D sheets still show the old body.
- Change one of Vex's skills: `vex_skills.py`, built the same way. `blade` in a pose slides the blade out of her forearm (0 to 1), `edge` lets it leave the streak (1 is as long as the blade), `kindles` says from which tick on her hair glows, `arms` and `fades` say when light runs up both arms and when the glow of Overdrive goes out.
- Change how Vex guards, gets hit, falls and gets up: `vex_hurt.py`. `fan` in a pose (0 to 1) spreads her hair instead of letting it hang; `Ro=_FLAT` bends the fingers back, so that a palm that carries her lies on the floor and not in it.
- For the 3D figure, run `tools/figures/export.py` afterwards.
