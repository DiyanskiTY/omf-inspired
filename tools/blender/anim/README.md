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
5. `qanim.py` authors custom clips (so far Q tap `Q_RisingBlade` and Q hold `Q_RisingSpin`; a key may also `spin` the whole body): key poses (hips, spine, hand positions relative to the shoulders, blade direction, feet) are solved per frame with IK and baked to rotation keys. Writes `ninja_custom.blend`.
6. `export_anim.py` exports the model with the clips the game uses.
7. `closeup.py` renders textured check frames.

The game picks clips per state and move from `assets/robots/striker_anims.ron`.

Models that already use the Unreal-mannequin skeleton (same bone names, e.g. the samurai):
`samurai.py` imports the glb, poses it into the library T-pose, fits the library skeleton to
its joints and keeps its own skin weights, scales it (`HEIGHT`), adds a katana in the right
hand, reduces polygons (`DECIMATE`) and loads the library clips with the hips scaled. Then
`IN=samurai_ual.blend python3 qanim.py samurai_custom.blend` adds the custom clips (hand
reach scales to the rig's arm length) and `IN=samurai_custom.blend OUT=samurai.glb
python3 export_anim.py` exports it.


Vex (second character, `assets/models/vex.glb`) is the library mannequin itself plus
motion capture:

1. `KEEP_ALL=1 OUT=vex_mc.blend python3 mocap.py` retargets cuts of the Rokoko free mocap
   takes (Mixamo or Unreal skeleton FBX, `SRC_DIR`) onto the library skeleton as `MC_*`
   actions: front kick, jumping spin kick, a looping fighting idle (cut where two poses
   match; `turn` re-aims an actor who faces off-axis). Each bone's world rotation change
   from the T-pose is copied; hip drift is removed, up-down kept.
2. `IN=vex_mc.blend OUT=vex_base.blend python3 vex.py` recolours the mannequin.
3. `IN=vex_base.blend CLIPSET=vex BASE=MC_FightIdle python3 qanim.py vex_custom.blend`
   adds `Vex_Knee`, `Vex_DoublePalm`, `Vex_Palm`, `Vex_Dash`, `Vex_Guard` (keys may move
   the knees' pole points with `krp` / `klp`).
4. `KEEPSET=vex IN=vex_custom.blend OUT=vex.glb python3 export_anim.py`.

Clip choices: `assets/robots/vex_anims.ron`. Rokoko's boxing punches were too slow for
the game (3-5 m/s hands), so punches use the library's.
