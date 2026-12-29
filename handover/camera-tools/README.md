# Camera tools

The scripts behind the pictures and the clip in this handover. They draw a fight in perspective with the game's figures. They are test tools: nothing in the game uses them.

`rig.py` here is a copy of `tools/sprites/rig.py` with more detail on Vex (hair in thin locks, armour on her back and legs) and a sheath that rests on the floor when Striker lies down. The game's own sprites do not have these yet.

## Set up (Linux; needs gcc, ffmpeg, and Python with numpy and Pillow)
    gcc -O3 -march=native -ffast-math -fopenmp -shared -fPIC -o painter.so painter.c -lm
    gcc -O3 -march=native -ffast-math -fopenmp -shared -fPIC -o painter2.so painter2.c -lm
    gcc -O3 -march=native -ffast-math -fopenmp -shared -fPIC -o envpaint.so env.c -lm

## Use
- `python3 cams.py` draws the 5v5 camera comparison. The cameras are in the list `V`.
- `python3 measure.py` prints how much each camera shows in 1v1, 3v3 and 5v5.
- `python3 film.py still 108 148` draws single moments of the recorded fight.
- `python3 film.py 0 999 clip.mp4` films all of it (about 2 seconds per frame).

## Record another fight
`rec/fight2.gd` plays a scripted fight in the real rules and writes every tick to a file. Work in a copy of the project: put both `.gd` files in its `godot/` folder. In `godot/rust/src/lib.rs`, skip adding `Bot` to the other fighters when the `SCRIPTED` environment variable is set, or the practice bot overrides the scripted opponent. Build, run `SCRIPTED=1 godot --headless --path . -s res://fight2.gd`, then copy `godot/fight2.json` to `rec/`.
