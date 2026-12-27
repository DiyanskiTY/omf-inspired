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

- Change a look: `striker()` / `vex()` and the colours in `PAL`, in `rig.py`.
- Change a move: its entry in `MV` in `poses.py` (`w` wind-up, `m` middle, `c` contact, `f` follow-through).
- Moves without a drawing of their own yet are listed in `MVS` in `bake.py` with the move they borrow from.
