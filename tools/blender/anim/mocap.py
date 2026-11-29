"""Retarget motion-capture takes (Rokoko free library, Mixamo or Unreal skeleton
FBX) onto the Universal Animation Library skeleton, as new actions.

Both skeletons rest in a T-pose facing -Y, so each bone's world rotation change
from rest is copied over: target_world = (source_world * source_rest^-1) * target_rest.
The hips' movement is scaled to the target's size; sideways / forward drift over
the cut is removed (the game moves the fighter itself), up-down is kept.

Usage (Blender as a Python module):
    TARGET=ual_clean.blend OUT=mocap_clips.blend python3 mocap.py
Clips to cut are listed in CUTS below: (action name, fbx, first frame, last frame).
The FBX takes are 24 fps, the same as the target scene, so clip seconds match.
"""
import bpy, os
from mathutils import Matrix, Vector

SRC_DIR = os.environ.get('SRC_DIR', '/mnt/user-data/uploads/Rokoko Studio (Mocap)')
TARGET = os.environ.get('TARGET', '/home/claude/anim/ual_clean.blend')
OUT = os.environ.get('OUT', '/home/claude/anim/mocap_clips.blend')

# (action, file relative to SRC_DIR, first frame, last frame, mirror[, turn]);
# turn (degrees, + = to the left) re-aims a take whose actor faces off-axis.
CUTS = [
    ('MC_FrontKick', 'Combat/BigFrontKick_mixamo.fbx', 72, 126, False),
    ('MC_Roundhouse', 'Combat/RoundHouseKick_mixamo.fbx', 166, 214, False),
    # 973-1029: guard up, and the two closest-matching poses there (clean loop).
    ('MC_FightIdle', 'Combat/FightingIdle_mixamo.fbx', 973, 1029, False, -25),
]
if os.environ.get('CUTS'):
    CUTS = eval(os.environ['CUTS'])

MIXAMO = {
    'Hips': 'pelvis', 'Spine': 'spine_01', 'Spine1': 'spine_02', 'Spine2': 'spine_03',
    'Neck': 'neck_01', 'Head': 'Head',
    'LeftShoulder': 'clavicle_l', 'LeftArm': 'upperarm_l', 'LeftForeArm': 'lowerarm_l', 'LeftHand': 'hand_l',
    'RightShoulder': 'clavicle_r', 'RightArm': 'upperarm_r', 'RightForeArm': 'lowerarm_r', 'RightHand': 'hand_r',
    'LeftUpLeg': 'thigh_l', 'LeftLeg': 'calf_l', 'LeftFoot': 'foot_l', 'LeftToeBase': 'ball_l',
    'RightUpLeg': 'thigh_r', 'RightLeg': 'calf_r', 'RightFoot': 'foot_r', 'RightToeBase': 'ball_r',
}
UE = {n: n for n in MIXAMO.values()}
UE['head'] = 'Head'
del UE['Head']

def rot(m):
    return m.to_3x3().normalized()

bpy.ops.wm.open_mainfile(filepath=TARGET)
tgt = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
TB = tgt.data.bones
T_REST = {b.name: rot(tgt.matrix_world @ b.matrix_local) for b in TB}
T_REST_LOC = {b.name: b.matrix_local for b in TB}
t_pelvis = (tgt.matrix_world @ TB['pelvis'].head_local)

made = []
import math
for name, rel, f0, f1, mirror, *rest in CUTS:
    TURN = Matrix.Rotation(math.radians(rest[0] if rest else 0.0), 3, 'Z')
    before = set(bpy.data.objects)
    acts_before = set(bpy.data.actions)
    bpy.ops.import_scene.fbx(filepath=os.path.join(SRC_DIR, rel), automatic_bone_orientation=False)
    new = [o for o in bpy.data.objects if o not in before]
    src = [o for o in new if o.type == 'ARMATURE'][0]
    prefix = 'mixamorig:' if 'mixamorig:Hips' in src.data.bones else ''
    MAP = {prefix + k: v for k, v in (MIXAMO if prefix else UE).items()}
    SB = src.data.bones
    S_REST = {n: rot(src.matrix_world @ SB[n].matrix_local) for n in MAP if n in SB}
    hips = prefix + ('Hips' if prefix else 'pelvis')
    s_hips_rest = src.matrix_world @ SB[hips].head_local
    scale = t_pelvis.z / s_hips_rest.z
    sc = bpy.context.scene
    # Sample the source.
    samples = []
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        W = {n: rot(src.matrix_world @ src.pose.bones[n].matrix) for n in S_REST}
        h = src.matrix_world @ src.pose.bones[hips].head
        samples.append((W, h))
    # Hips drift: keep up-down, remove the straight-line horizontal drift.
    h0, h1 = samples[0][1], samples[-1][1]
    n = len(samples)

    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    tgt.animation_data_create()
    tgt.animation_data.action = act
    prev = {}
    for i, (W, h) in enumerate(samples):
        u = i / max(n - 1, 1)
        drift = h0.lerp(h1, u)
        off = TURN @ Vector(((h.x - drift.x) * scale, (h.y - drift.y) * scale, (h.z - s_hips_rest.z) * scale))
        # Desired world rotation of every target bone.
        world = {}
        for b in TB:  # parents come before children
            sname = next((s for s, t in MAP.items() if t == b.name and s in S_REST), None)
            if sname is not None:
                delta = TURN @ W[sname] @ S_REST[sname].inverted()
                world[b.name] = delta @ T_REST[b.name]
            elif b.parent:
                world[b.name] = world[b.parent.name] @ (T_REST[b.parent.name].inverted() @ T_REST[b.name])
            else:
                world[b.name] = T_REST[b.name]
        for b in TB:
            pb = tgt.pose.bones[b.name]
            if b.parent:
                local = rot(b.parent.matrix_local).inverted() @ rot(b.matrix_local)
                basis = local.inverted() @ world[b.parent.name].inverted() @ world[b.name]
            else:
                basis = T_REST[b.name].inverted() @ world[b.name]
            q = basis.to_quaternion()
            if b.name in prev and q.dot(prev[b.name]) < 0:
                q = -q
            prev[b.name] = q
            pb.rotation_mode = 'QUATERNION'
            pb.rotation_quaternion = q
            pb.keyframe_insert('rotation_quaternion', frame=i)
            if b.name == 'pelvis':
                # Offset in the pelvis' parent (root) space -> bone-local.
                pb.location = rot(b.matrix_local).inverted() @ off
                pb.keyframe_insert('location', frame=i)
    made.append((name, n))
    for o in new:
        bpy.data.objects.remove(o)
    for a in list(bpy.data.actions):  # the FBX's own takes
        if a not in acts_before and a is not act:
            bpy.data.actions.remove(a)
tgt.animation_data.action = None
# KEEP_ALL=1 keeps the target's own actions (to build a model file from it).
if not os.environ.get('KEEP_ALL'):
    for a in list(bpy.data.actions):
        if not a.name.startswith('MC_'):
            bpy.data.actions.remove(a)
for o in list(bpy.data.objects):
    if o.type == 'MESH' and o.name != 'Mannequin':
        bpy.data.objects.remove(o)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print('made', made)
