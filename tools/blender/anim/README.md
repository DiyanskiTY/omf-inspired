# Animation pipeline (Striker on the Universal Animation Library)

Clips: Quaternius' Universal Animation Library 1 + 2, Standard (CC0). The
ninja model is re-rigged onto that library's skeleton (Unreal-mannequin bone
names), then the clips are baked into `assets/models/striker.glb`.

Scripts (Blender 5.2 as a Python module, `pip install bpy`; paths at the top
of each script point at a working folder, edit them to yours):

1. `survey.py` imports `ual1.glb` + `ual2.glb` (the libraries' Unreal-Godot glb files), saves `ual.blend`; `clean.py` keeps one armature and all clips (`ual_clean.blend`).
2. `clips.py` / `peaks.py` measure each clip and find the swing peaks (hand speed); `addsword.py` + `sheet.py` render contact sheets with a stand-in sword.
3. `retarget.py` takes `rigged.blend` (the ninja on its first 20-bone rig, from `tools/blender/`), poses it into the library T-pose, keeps prop pieces (katana, back sword, scabbard) rigid, cuts arm-to-body webbing, fits the library skeleton to the ninja's joints (bone directions and rolls kept, so the clips still fit), and weights by vertex position. Output `ninja_ual.blend`.
4. `fixanims.py` drops per-bone translation keys (the clips were made for the mannequin's proportions) and scales the hips' movement to the ninja's size.
5. `export_anim.py` exports the model with the clips the game uses.
6. `closeup.py` renders textured check frames.

The game picks clips per state and move from `assets/robots/striker_anims.ron`.
