# Asset contract: fighter models

> **Old.** Only for the Bevy client in `crates/game`. How figures are made today: [ART.md](ART.md).

A fighter model is one glTF binary (`.glb`) under `assets/models/`, named in the robot's RON (`model: Some("models/<name>.glb")`). Remove the line (or the file) and the game falls back to the box robot.

## Shape
- Units metres, +Y up, the fighter faces **+Z**, its left is **+X**. Feet at the origin.
- Height about 2.1 m to the top of the head (hit capsule is 2.2 m).
- One skinned mesh, ~20–60k triangles, max 4 bone weights per vertex.
- Textures: base colour ≤ 2048², metallic/roughness ≤ 1024², PNG.

## Skeleton and animation (current: clips)
- The skeleton is the **Universal Animation Library** rig (Quaternius, CC0), which uses Unreal-mannequin bone names: `root`, `pelvis`, `spine_01..03`, `neck_01`, `Head`, `clavicle_l/r`, `upperarm_l/r`, `lowerarm_l/r`, `hand_l/r` (+ fingers), `thigh_l/r`, `calf_l/r`, `foot_l/r`, `ball_l/r`. Rest pose: the library's T-pose.
- The animation clips live inside the model's `.glb` (named as in the library, e.g. `Sword_Regular_A`).
- `assets/robots/striker_anims.ron` (named by `animations:` in the robot RON) says which clip plays for each state and move and how its time maps onto the move's frames (`hit` = the moment of contact, lands on the first active frame). It is presentation only; gameplay timing never depends on it.
- **Swapping the model:** any model rigged to this skeleton (bone names and T-pose rest) works with the same clips: export it with the clips (see `tools/blender/anim/`) and replace the `.glb`. A model on a different rig (e.g. Mixamo) needs retargeting first.
- Weapons are part of the mesh, weighted to `hand_r` (katana: blade pointing forward from the fist in the T-pose).

## Fallback (no animation set)
Without `animations:`, the game poses a model with bones named `hips`, `spine`, `upper_arm.L/R`, `thigh.L/R`, `shin.L/R` from its code poses (the first rig, `tools/blender/`).

## Current model
`striker.glb`: a free model supplied by the user (temporary; to be replaced), shrunk to 50k triangles, re-rigged onto the library skeleton with 30 clips. Check the model's licence before any public build.
