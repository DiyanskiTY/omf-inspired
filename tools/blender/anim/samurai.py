"""Put a model that already has an Unreal-mannequin skeleton (same bone names
as the Universal Animation Library) onto the library skeleton, so every clip
and every custom clip plays on it.

1. Import the glb, drop its own animation and helper objects.
2. Pose its rig into the library T-pose (each bone pointed like the library's),
   bake that pose into the mesh.
3. Fit the library skeleton to its joints (bone directions and rolls kept),
   reuse the model's own skin weights (same bone names).
4. Scale it to game size, add a katana in the right hand, reduce polygons.
5. Load the library clips, drop per-bone translations, scale the hips' motion.

Usage (Blender as a Python module):
    SRC=model.glb OUT=samurai_ual.blend HEIGHT=2.1 python3 samurai.py
"""
import bpy, bmesh, math, os
from mathutils import Vector as V, Matrix
from bpy_extras import anim_utils

SRC = os.environ.get('SRC', '/home/claude/samurai/samurai.glb')
OUT = os.environ.get('OUT', '/home/claude/anim/samurai_ual.blend')
UAL = os.environ.get('UAL_BLEND', '/home/claude/anim/ual_clean.blend')
HEIGHT = float(os.environ.get('HEIGHT', '2.1'))       # top of the model, metres
DECIMATE = float(os.environ.get('DECIMATE', '0.25'))  # keep this share of faces

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
for o in list(bpy.data.objects):
    if o.type not in ('ARMATURE', 'MESH') or (o.type == 'MESH' and not o.vertex_groups):
        bpy.data.objects.remove(o)
src = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
body = [o for o in bpy.data.objects if o.type == 'MESH'][0]
src.animation_data_clear()
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
for pb in src.pose.bones:
    pb.matrix_basis.identity()
bpy.context.view_layer.update()

# ---- library skeleton + clips ----
with bpy.data.libraries.load(UAL) as (s, d):
    d.objects = ['Armature']
    d.actions = list(s.actions)
lib = [o for o in bpy.data.objects if o.type == 'ARMATURE' and o != src][0]
bpy.context.scene.collection.objects.link(lib)
for a in bpy.data.actions:
    a.use_fake_user = True
LW = lib.matrix_world
lrest = {b.name: (LW @ b.head_local, LW @ b.tail_local) for b in lib.data.bones}

def name_in_src(n):
    return 'head' if n == 'Head' else n

def children(arm_bones, n):
    return [c.name for c in arm_bones[n].children]

# Which child a bone points at (same rule for both skeletons).
POINT = {'hand_l': 'middle_01_l', 'hand_r': 'middle_01_r', 'foot_l': 'ball_l', 'foot_r': 'ball_r',
         'pelvis': 'spine_01', 'spine_03': 'neck_01', 'clavicle_l': 'upperarm_l', 'clavicle_r': 'upperarm_r'}
def lib_dir(n):
    h, t = lrest[n]
    c = POINT.get(n) or next((k for k in children(lib.data.bones, n) if 'leaf' not in k), None)
    if c and c in lrest:
        return (lrest[c][0] - h).normalized()
    return (t - h).normalized()

# ---- 2. pose the model into the library T-pose ----
SB = src.data.bones
def src_point(n):
    c = POINT.get(n)
    if c is None:
        kids = children(SB, n)
        c = kids[0] if len(kids) == 1 else None
    return c
order = []
def walk(b):
    order.append(b.name)
    for c in b.children:
        walk(c)
for b in SB:
    if b.parent is None:
        walk(b)
bpy.context.view_layer.objects.active = src
for n in order:
    lname = 'Head' if n == 'head' else n
    c = src_point(n)
    if c is None or lname not in lrest:
        continue
    pb = src.pose.bones[n]
    cur = (src.pose.bones[c].head - pb.head).normalized()
    tgt = lib_dir(lname)
    R = cur.rotation_difference(tgt).to_matrix().to_4x4()
    h = pb.head.copy()
    pb.matrix = Matrix.Translation(h) @ R @ Matrix.Translation(-h) @ pb.matrix
    bpy.context.view_layer.update()
SW = src.matrix_world
J = {pb.name: SW @ pb.head for pb in src.pose.bones}

# Bake the T-pose into the mesh.
bpy.context.view_layer.objects.active = body
for m in list(body.modifiers):
    if m.type == 'ARMATURE':
        bpy.ops.object.modifier_apply(modifier=m.name)
mw = body.matrix_world.copy()
body.parent = None
body.matrix_world = mw
bpy.ops.object.select_all(action='DESELECT')
body.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# ---- 4a. scale to game size: feet on the floor, top at HEIGHT ----
zs = [v.co.z for v in body.data.vertices]
lo, hi = min(zs), max(zs)
k = HEIGHT / (hi - lo)
def S(p):
    return V((p.x * k, p.y * k, (p.z - lo) * k))
for v in body.data.vertices:
    v.co = S(v.co)
J = {n: S(p) for n, p in J.items()}
bpy.data.objects.remove(src)

# ---- 3. fit the library skeleton to the joints ----
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active = lib
bpy.ops.object.mode_set(mode='EDIT')
eb = lib.data.edit_bones
for b in eb:
    b.use_connect = False
info = {b.name: (b.head.copy(), b.tail.copy(), b.z_axis.copy(), b.parent.name if b.parent else None) for b in eb}
inv = LW.inverted()
done = {}
def place(n):
    if n in done:
        return
    oh, ot, oz, par = info[n]
    if par:
        place(par)
    b = eb[n]
    sn = name_in_src(n)
    if sn in J:
        h = inv @ J[sn]
        c = POINT.get(n) or next((x for x in children(lib.data.bones, n) if 'leaf' not in x), None)
        if c and name_in_src(c) in J:
            length = (J[name_in_src(c)] - J[sn]).length
        else:
            ph, pt, _, _ = info[par]
            s = (done[par][1] - done[par][0]).length / max((pt - ph).length, 1e-6)
            length = (ot - oh).length * s
        t = h + (ot - oh).normalized() * max(length, 0.01)
    elif par:
        ph, pt, _, _ = info[par]
        nph, npt = done[par]
        s = (npt - nph).length / max((pt - ph).length, 1e-6)
        h = nph + (oh - ph) * s
        t = h + (ot - oh) * s
    else:  # root: stays at the origin
        h, t = oh * 0, (ot - oh) * k
    b.head, b.tail = h, t
    b.align_roll(oz)
    done[n] = (h.copy(), t.copy())
for n in list(info):
    place(n)
bpy.ops.object.mode_set(mode='OBJECT')
lib.name = 'Armature'

# ---- 4b. katana in the right hand (blade straight forward, -Y, in the T-pose) ----
bm = bmesh.new()
def box(x0, x1, y0, y1, z0, z1, mi, curve=0.0):
    vs = [bm.verts.new((x, y, z + curve * (y / 1.0) ** 2)) for (x, y, z) in
          [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]]
    for f in [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]:
        bm.faces.new([vs[i] for i in f]).material_index = mi
BL = 0.95
for i in range(12):   # blade, built along +Y in segments with a slight curve
    y0, y1 = 0.06 + BL * i / 12, 0.06 + BL * (i + 1) / 12
    w = 0.05 * (0.45 if i == 11 else 1.0)
    box(-0.008, 0.008, y0, y1, -w / 2, w / 2, 0, curve=0.04)
box(-0.06, 0.06, 0.035, 0.065, -0.06, 0.06, 1)         # guard (tsuba)
box(-0.022, 0.022, -0.25, 0.035, -0.022, 0.022, 2)      # grip
box(-0.02, 0.02, -0.27, -0.25, -0.02, 0.02, 1)          # pommel
km = bpy.data.meshes.new('katana'); bm.to_mesh(km); bm.free()
def mat(name, color, metal, rough):
    m = bpy.data.materials.new(name); m.use_nodes = True
    p = m.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value = color
    p.inputs['Metallic'].default_value = metal
    p.inputs['Roughness'].default_value = rough
    return m
km.materials.append(mat('blade', (0.9, 0.92, 0.95, 1), 0.6, 0.18))
km.materials.append(mat('gold', (0.85, 0.62, 0.2, 1), 1.0, 0.35))
km.materials.append(mat('grip', (0.03, 0.03, 0.035, 1), 0.0, 0.7))
kat = bpy.data.objects.new('katana', km)
bpy.context.scene.collection.objects.link(kat)
# Grip in the fist: between the wrist and the knuckles, blade forward (-Y).
wrist, knuck = J['hand_r'], J['middle_01_r']
grip = wrist + (knuck - wrist) * 0.75 + V((0, 0, -0.02))
kat.matrix_world = Matrix.Translation(grip) @ Matrix.Rotation(math.pi, 4, 'Z')
bpy.ops.object.select_all(action='DESELECT')
kat.select_set(True); bpy.context.view_layer.objects.active = kat
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
g = kat.vertex_groups.new(name='hand_r'); g.add(list(range(len(km.vertices))), 1.0, 'REPLACE')

# ---- 4c. reduce polygons, join the katana, bind to the library skeleton ----
bpy.ops.object.select_all(action='DESELECT')
body.select_set(True); bpy.context.view_layer.objects.active = body
if DECIMATE < 1.0:
    dm = body.modifiers.new('decimate', 'DECIMATE'); dm.ratio = DECIMATE
    bpy.ops.object.modifier_apply(modifier=dm.name)
if 'head' in body.vertex_groups:
    body.vertex_groups['head'].name = 'Head'
kat.select_set(True)
bpy.ops.object.join()
body.name = 'Samurai'
mod = body.modifiers.new('Armature', 'ARMATURE'); mod.object = lib
body.parent = lib
print('faces', len(body.data.polygons), 'verts', len(body.data.vertices))

# ---- 5. clips: drop per-bone translations, scale the hips' movement ----
ratio = lib.data.bones['pelvis'].head_local.z / lrest['pelvis'][0].z
removed = 0
for act in bpy.data.actions:
    for slot in act.slots:
        cb = anim_utils.action_get_channelbag_for_slot(act, slot)
        if cb is None:
            continue
        for fc in list(cb.fcurves):
            if not fc.data_path.endswith('.location'):
                continue
            bone = fc.data_path.split('"')[1]
            if bone == 'pelvis':
                for kp in fc.keyframe_points:
                    kp.co.y *= ratio; kp.handle_left.y *= ratio; kp.handle_right.y *= ratio
            elif bone != 'root':
                cb.fcurves.remove(fc); removed += 1
print('hip ratio', round(ratio, 3), 'removed loc curves', removed)
lib.animation_data_create()
for im in bpy.data.images:
    if im.size[0] > 2048:
        im.scale(2048, 2048)
bpy.ops.wm.save_as_mainfile(filepath=OUT)
print('saved', OUT, 'actions', len(bpy.data.actions))
