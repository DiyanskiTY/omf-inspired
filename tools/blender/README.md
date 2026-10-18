# Blender pipeline (Striker model)

Turns the source model (`src.glb`, 2M triangles, no rig) into `assets/models/striker.glb`.
Run with Blender's Python (`pip install bpy`, Blender 5.2) or `blender -b -P <script>`,
in this order, with `MODEL_DIR` set to a working folder that contains `src.glb`:

1. `look.py` (import, print sizes; saves `src.blend`)
2. `shrink.py` (centre on the feet, decimate to ~50k triangles; `shrunk.blend`)
3. `rescale.py` (head height 2.1 m; `sized.blend`)
4. `rig.py` (armature from `bones.py`, weights from vertex positions; `rigged.blend`)
5. `export.py` (2048/1024 textures; `striker.glb`)

`render.py <blend> <out_prefix> front side` renders check images; `posetest.py` poses the rig.
Weights come from distance to each bone (not Blender's heat weights) because the source mesh is split
along its UV seams; the sword, back sword and scabbard are rigid props.
To redo the rig by hand: open `rigged.blend`, keep the bone names, export glTF (+Y up, skins on, no animations).
