"""Author custom clips (Q tap Rising Blade, Q hold Rising Spin) on the UAL
skeleton: key poses -> per-frame IK/FK solve -> baked rotation keys.
Reads ninja_ual.blend (README steps 3/4), writes ninja_custom.blend with the new
actions added; export_anim.py exports from that file.
Usage: python3 qanim.py [out.blend]"""
import bpy, math, sys
from mathutils import Vector, Matrix, Quaternion

import os
IN = os.environ.get('IN', '/home/claude/anim/ninja_ual.blend')
OUT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/anim/ninja_custom.blend'
FPS = 24
bpy.ops.wm.open_mainfile(filepath=IN)
sc = bpy.context.scene
arm = bpy.data.objects['Armature']
P = arm.pose.bones
B = arm.data.bones

# ---- base stance: frame 0 of BASE (Sword_Idle for the Striker) ----
CLIPSET = os.environ.get('CLIPSET', 'striker')
a = bpy.data.actions[os.environ.get('BASE', 'Sword_Idle')]
arm.animation_data.action = a; arm.animation_data.action_slot = a.slots[0]
sc.frame_set(0)
base = {pb.name: pb.matrix_basis.copy() for pb in P}
base_world = {pb.name: pb.matrix.copy() for pb in P}
arm.animation_data.action = None
def reset():
    for pb in P:
        pb.matrix_basis = base[pb.name]
reset(); bpy.context.view_layer.update()

def rot_about(pb, R, pivot=None):
    """Rotate a pose bone (and so its children) by world rotation R about pivot."""
    pv = pivot if pivot is not None else pb.head.copy()
    pb.matrix = Matrix.Translation(pv) @ R.to_4x4() @ Matrix.Translation(-pv) @ pb.matrix
    bpy.context.view_layer.update()

def E(x=0, y=0, z=0):
    """World rotation from degrees: z twist (+ = turn left), x lean (+ = forward), y side bend."""
    return (Matrix.Rotation(math.radians(z), 3, 'Z') @ Matrix.Rotation(math.radians(x), 3, 'X')
            @ Matrix.Rotation(math.radians(y), 3, 'Y'))

# ---- IK rig: empties + constraints ----
def empty(name):
    o = bpy.data.objects.new(name, None); sc.collection.objects.link(o); return o
tR, tL, fL, fR = empty('tR'), empty('tL'), empty('fL'), empty('fR')
pR, pL, kL, kR = empty('pR'), empty('pL'), empty('kL'), empty('kR')

def signed_angle(v1, v2, ref):
    a = v1.angle(v2)
    return -a if v1.cross(v2).dot(ref) < 0 else a
def pole_angle(base_b, ik_b, pole):
    pn = (ik_b.tail - base_b.head).cross(pole - base_b.head)
    proj = pn.cross(base_b.tail - base_b.head)
    return signed_angle(base_b.x_axis, proj, base_b.tail - base_b.head)

def bend_pole(upper, lower, out=0.6):
    """Pole point: the joint pushed further out along its current bend."""
    s, j, e = P[upper].head, P[lower].head, P[lower].tail
    mid = (s + e) / 2
    d = (j - mid)
    if d.length < 1e-4:
        d = Vector((0, 0, -1))
    return j + d.normalized() * out

def add_ik(lower, upper, target, pole):
    pole.location = bend_pole(upper, lower)
    c = P[lower].constraints.new('IK'); c.target = target; c.pole_target = pole
    c.chain_count = 2
    c.pole_angle = pole_angle(P[upper], P[lower], pole.location)
    return c

for t, h in ((tR, 'hand_r'), (tL, 'hand_l'), (fL, 'foot_l'), (fR, 'foot_r')):
    t.matrix_world = base_world[h]
bpy.context.view_layer.update()
add_ik('lowerarm_r', 'upperarm_r', tR, pR)
add_ik('lowerarm_l', 'upperarm_l', tL, pL)
add_ik('calf_l', 'thigh_l', fL, kL)
add_ik('calf_r', 'thigh_r', fR, kR)
for bone, tgt in (('hand_r', tR), ('foot_l', fL), ('foot_r', fR)):
    c = P[bone].constraints.new('COPY_ROTATION'); c.target = tgt
base_poles = {n: o.location.copy() for n, o in (('pR', pR), ('pL', pL), ('kL', kL), ('kR', kR))}

# Blade direction in the hand's frame (rest: blade points world -Y).
Rr = B['hand_r'].matrix_local.to_3x3()
blade_local = (Rr.transposed() @ Vector((0, -1, 0))).normalized()
up_local = (Rr.transposed() @ Vector((0, 0, 1))).normalized()
def hand_rot(blade, edge):
    b = blade.normalized(); u = (edge - b * edge.dot(b)).normalized()
    W = Matrix((b, u, b.cross(u))).transposed()
    bl = blade_local; ul = (up_local - bl * up_local.dot(bl)).normalized()
    L = Matrix((bl, ul, bl.cross(ul))).transposed()
    return W @ L.transposed()

# Base stance values.
H0 = base_world['hand_r'].to_translation()
blade0 = (base_world['hand_r'].to_3x3() @ blade_local).normalized()
edge0 = (base_world['hand_r'].to_3x3() @ up_local).normalized()
L0 = base_world['hand_l'].to_translation()
FL0 = base_world['foot_l'].to_translation(); FR0 = base_world['foot_r'].to_translation()
V = Vector
PIV = V((base_world['pelvis'].to_translation().x, base_world['pelvis'].to_translation().y, 0))

# ---- key poses (character faces -Y; its right is -X; the game camera is behind) ----
# Channels: pel = hip offset (m); ptw = hip twist, tw = chest twist (deg, + = turn
# left); lean (+ = forward); side (+ = lean left); spin = whole-body turn (deg).
# hr / hl: hand position relative to that side's shoulder, in the body frame (they
# turn with spin), for a 0.549 m arm (scaled to the rig). blade: where the blade
# points; edge: which way its edge faces (the direction it is cutting). fl / fr:
# feet (world, at spin 0); krp / klp: offsets for the knees' pole points (where a
# knee points). A key only lists what changes; the rest carries over.
# Motion between keys is a smooth spline (no stops at keys unless values repeat).
SR0 = base_world['upperarm_r'].to_translation(); SL0 = base_world['upperarm_l'].to_translation()
HR0, HL0 = H0 - SR0, L0 - SL0
ARM = B['upperarm_r'].length + B['lowerarm_r'].length
REACH = ARM / 0.549
TUCK = V((0, 0.10, 0.40))  # feet drawn up under the body while airborne
STANCE = dict(pel=V((0, 0, 0)), ptw=0.0, tw=0.0, lean=0.0, side=0.0, spin=0.0,
              hr=None, blade=blade0, edge=edge0, hl=None, fl=FL0, fr=FR0,
              krp=V((0, 0, 0)), klp=V((0, 0, 0)))

def keys(*ks):
    out, cur = [], dict(STANCE)
    for k in ks:
        cur = dict(cur); cur.update(k)
        out.append(cur)
    for k in out:
        k['hr'] = HR0 if k['hr'] is None else V(k['hr']) * REACH
        k['hl'] = HL0 if k['hl'] is None else V(k['hl']) * REACH
        for c in ('pel', 'blade', 'edge', 'fl', 'fr', 'krp', 'klp'):
            k[c] = V(k[c])
        k['blade'] = k['blade'].normalized(); k['edge'] = k['edge'].normalized()
    return out

def stance(t, spin=0.0):
    k = dict(STANCE); k.update(t=t, spin=spin); return k

# Q tap, Rising Blade: one big diagonal cut from low right to high left (it
# crosses the screen from the camera behind), the body twisting through it and
# rising onto the toes. Hit on 0.25 s.
Q_TAP = keys(
    stance(0.00),
    dict(t=0.15, pel=(0.02, 0.04, -0.17), ptw=-22, tw=-42, lean=16, side=-8,
         hr=(-0.20, 0.22, -0.42), blade=(-0.45, 0.45, -0.77), edge=(0.2, -1, 0.3),
         hl=(0.10, -0.40, -0.20), fl=FL0 + V((0, -0.05, 0))),
    dict(t=0.21, pel=(0, -0.05, -0.12), ptw=-8, tw=-14, lean=10, side=-4,
         hr=(-0.14, -0.40, -0.28), blade=(-0.45, -0.80, -0.10), edge=(0.3, -0.2, 1),
         hl=(0.12, -0.25, -0.30), fl=FL0 + V((0, -0.14, 0))),
    dict(t=0.25, pel=(0, -0.12, -0.02), ptw=8, tw=12, lean=-2, side=4,
         hr=(0.05, -0.48, 0.08), blade=(0.20, -0.70, 0.68), edge=(0.6, 0.1, 0.8),
         hl=(0.15, 0.05, -0.40), fl=FL0 + V((0, -0.22, 0)), fr=FR0 + V((0, -0.08, 0))),
    dict(t=0.31, pel=(0, -0.14, 0.10), ptw=20, tw=38, lean=-12, side=10,
         hr=(0.20, -0.12, 0.45), blade=(0.55, 0.15, 0.82), edge=(0.7, 0.5, -0.4),
         hl=(0.25, 0.15, -0.35), fl=FL0 + V((0, -0.24, 0.05)), fr=FR0 + V((0, -0.10, 0.07))),
    dict(t=0.46, pel=(0, -0.14, 0.08), ptw=18, tw=34, lean=-10, side=8,
         hr=(0.18, -0.10, 0.44), blade=(0.50, 0.20, 0.84),
         hl=(0.24, 0.14, -0.36), fl=FL0 + V((0, -0.24, 0.02)), fr=FR0 + V((0, -0.10, 0.03))),
    stance(0.85),
)

# Q hold, Rising Spin: coil, then a flat whirl with the arm and blade straight out
# at shoulder height (a clean circle from behind) for the 3 hits while rising,
# blade up overhead, diagonal smash down (the finisher), crouched landing.
# Hit on 0.27 s.
SPIN_POSE = dict(pel=(0, 0, 0.03), ptw=0, tw=0, lean=6, side=0,
                 hr=(-0.48, -0.12, 0.05), blade=(-0.95, -0.30, 0.05), edge=(0, -1, 0),
                 hl=(0.12, -0.15, -0.30), fl=FL0 + TUCK, fr=FR0 + TUCK)
def spin_at(t):  # steady turn rate from 60 deg at 0.27 s to 720 deg at 0.80 s
    return 60 + 660 * (t - 0.27) / 0.53
Q_HOLD = keys(
    stance(0.00),
    dict(t=0.22, pel=(0.02, 0.06, -0.30), ptw=-30, tw=-60, lean=22, side=-8,
         hr=(-0.15, 0.30, -0.30), blade=(-0.35, 0.90, -0.25), edge=(-1, 0, 0.2),
         hl=(0.10, -0.40, -0.20), fl=FL0 + V((0, -0.05, 0))),
    dict(SPIN_POSE, t=0.27, spin=spin_at(0.27), fl=FL0 + TUCK * 0.6, fr=FR0 + TUCK * 0.6),
    *[dict(SPIN_POSE, t=t, spin=spin_at(t)) for t in (0.37, 0.48, 0.59, 0.70, 0.80)],
    dict(t=0.87, spin=728, pel=(0, 0.02, 0.04), ptw=-5, tw=-15, lean=-12, side=-6,
         hr=(-0.18, 0.05, 0.48), blade=(-0.20, 0.45, 0.87), edge=(0, -1, 0.45),
         hl=(0.15, -0.30, -0.05)),
    dict(t=0.94, spin=730, pel=(0, -0.06, -0.04), ptw=15, tw=30, lean=25, side=8,
         hr=(0.15, -0.42, -0.28), blade=(0.40, -0.55, -0.73), edge=(0.2, -0.6, 0.4),
         hl=(0.25, 0.15, -0.25), fl=FL0 + TUCK * 0.5, fr=FR0 + TUCK * 0.5),
    dict(t=1.10, spin=725, pel=(0, -0.02, -0.22), ptw=12, tw=18, lean=18, side=4,
         hr=(0.10, -0.38, -0.32), blade=(0.30, -0.75, -0.60),
         hl=(0.20, 0.05, -0.30), fl=FL0, fr=FR0),
    stance(1.45, spin=720),
)
CLIPS = {'Q_RisingBlade': Q_TAP, 'Q_RisingSpin': Q_HOLD}

# ---- Vex (CLIPSET=vex, BASE=MC_FightIdle): unarmed clips, fists keep their
# stance orientation (blade / edge unchanged). ----
GRIP = dict(hr=(0.10, -0.40, -0.08), hl=(-0.10, -0.40, -0.08), pel=(0, -0.03, -0.06), lean=10)
VEX_KNEE = keys(  # L L R rising knee: grab, drive the right knee up. Hit 0.15 s.
    stance(0.00),
    dict(GRIP, t=0.08),
    dict(t=0.15, pel=(0, -0.10, 0.10), lean=-6, tw=8, ptw=4,
         hr=(0.10, -0.30, -0.32), hl=(-0.10, -0.30, -0.32),
         fr=V((FR0.x, PIV.y - 0.04, 0.66)), krp=(0.15, -0.6, 0.5)),  # foot tucked under: knee high, forward
    dict(t=0.30, pel=(0, -0.10, 0.08), lean=-4, tw=6, ptw=3,
         hr=(0.08, -0.28, -0.30), hl=(-0.08, -0.28, -0.30),
         fr=V((FR0.x, PIV.y - 0.04, 0.56)), krp=(0.15, -0.6, 0.4)),
    dict(t=0.45, pel=(0, -0.08, 0), lean=4, tw=0, ptw=0, fr=FR0 + V((0, -0.10, 0.10)), krp=(0, 0, 0)),
    stance(0.65),
)
VEX_PALMS = keys(  # R R double palm: chamber at the hips, both palms drive forward. Hit 0.27 s.
    stance(0.00),
    dict(t=0.18, pel=(0, 0.06, -0.14), lean=-4, tw=-10, ptw=-6,
         hr=(0.04, 0.12, -0.38), hl=(-0.04, 0.12, -0.38)),
    dict(t=0.27, pel=(0, -0.18, -0.10), lean=14, tw=4, ptw=2,
         hr=(0.14, -0.56, -0.12), hl=(-0.14, -0.56, -0.12),
         fl=FL0 + V((0, -0.30, 0))),
    dict(t=0.42, pel=(0, -0.18, -0.10), lean=12,
         hr=(0.14, -0.52, -0.12), hl=(-0.14, -0.52, -0.12)),
    stance(0.80),
)
VEX_PALM = keys(  # E Pulse Palm: short step, right palm driven into the chest. Hit 0.12 s.
    stance(0.00),
    dict(t=0.07, pel=(0, 0.04, -0.10), tw=-18, ptw=-8, lean=-2, hr=(0.0, 0.10, -0.30)),
    dict(t=0.12, pel=(0, -0.16, -0.12), tw=14, ptw=6, lean=10, hr=(0.10, -0.58, -0.08),
         hl=(-0.02, 0.05, -0.30), fl=FL0 + V((0, -0.22, 0))),
    dict(t=0.28, pel=(0, -0.16, -0.12), tw=12, ptw=5, lean=9, hr=(0.10, -0.55, -0.08),
         hl=(-0.02, 0.05, -0.30)),
    stance(0.60),
)
VEX_DASH = keys(  # Q Phase Step: dropped low, leaning into the dash, arms trailing.
    stance(0.00),
    dict(t=0.06, pel=(0, -0.18, -0.26), lean=18, hr=(-0.05, 0.30, -0.42), hl=(0.05, 0.30, -0.42),
         fl=FL0 + V((0, -0.30, 0.04)), fr=FR0 + V((0, 0.40, 0.14))),
    dict(t=0.28, pel=(0, -0.20, -0.26), lean=16, hr=(-0.05, 0.32, -0.40), hl=(0.05, 0.32, -0.40),
         fl=FL0 + V((0, -0.32, 0)), fr=FR0 + V((0, 0.36, 0.10))),
    stance(0.50),
)
VEX_GUARD = keys(  # forearms up in front of the face (held at 0.3 s).
    stance(0.00),
    dict(t=0.12, pel=(0, 0, -0.08), lean=8, hr=(0.14, -0.24, 0.12), hl=(-0.14, -0.24, 0.12)),
    dict(t=0.40, pel=(0, 0, -0.08), lean=8, hr=(0.14, -0.24, 0.12), hl=(-0.14, -0.24, 0.12)),
)
if CLIPSET == 'vex':
    CLIPS = {'Vex_Knee': VEX_KNEE, 'Vex_DoublePalm': VEX_PALMS, 'Vex_Palm': VEX_PALM, 'Vex_Dash': VEX_DASH, 'Vex_Guard': VEX_GUARD}

# ---- smooth interpolation: clamped Catmull-Rom (Hermite) per channel ----
CHANNELS = ('pel', 'ptw', 'tw', 'lean', 'side', 'spin', 'hr', 'blade', 'edge', 'hl', 'fl', 'fr', 'krp', 'klp')

def _tangent(KEYS, i, c):
    if i == 0 or i == len(KEYS) - 1:
        return KEYS[i][c] * 0
    a, b, n = KEYS[i - 1][c], KEYS[i][c], KEYS[i + 1][c]
    dt = KEYS[i + 1]['t'] - KEYS[i - 1]['t']
    if isinstance(b, float) or isinstance(b, int):
        return 0.0 if (b - a) * (n - b) <= 0 else (n - a) / dt
    m = (n - a) / dt
    return V([0.0 if (b[j] - a[j]) * (n[j] - b[j]) <= 0 else m[j] for j in range(3)])

def pose_at(t, KEYS):
    for i in range(len(KEYS) - 1):
        if KEYS[i]['t'] <= t <= KEYS[i + 1]['t']:
            break
    k0, k1 = KEYS[i], KEYS[i + 1]
    h = k1['t'] - k0['t']
    u = (t - k0['t']) / h
    h00, h10 = 2 * u**3 - 3 * u**2 + 1, u**3 - 2 * u**2 + u
    h01, h11 = -2 * u**3 + 3 * u**2, u**3 - u**2
    out = {}
    for c in CHANNELS:
        m0, m1 = _tangent(KEYS, i, c), _tangent(KEYS, i + 1, c)
        out[c] = k0[c] * h00 + m0 * (h * h10) + k1[c] * h01 + m1 * (h * h11)
    out['blade'] = out['blade'].normalized(); out['edge'] = out['edge'].normalized()
    return out

FOOT_ROT = {'foot_l': base_world['foot_l'].to_3x3(), 'foot_r': base_world['foot_r'].to_3x3()}

def apply(p):
    reset(); bpy.context.view_layer.update()
    # Whole-body spin about the hips' vertical axis (+ = turning left).
    Rs = Matrix.Rotation(math.radians(p['spin']), 3, 'Z')
    around = lambda v: PIV + Rs @ (v - PIV)
    # Hips: move + twist (+ spin).
    pel = P['pelvis']
    pel.matrix = Matrix.Translation(p['pel']) @ pel.matrix
    bpy.context.view_layer.update()
    rot_about(pel, E(z=p['ptw'] + p['spin']))
    # Spine: spread twist / lean / side bend over three bones (in the body frame).
    for n in ('spine_01', 'spine_02', 'spine_03'):
        rot_about(P[n], Rs @ E(x=p['lean'] / 3, y=p['side'] / 3, z=(p['tw'] - p['ptw']) / 3) @ Rs.transposed())
    # Head keeps looking roughly forward.
    rot_about(P['Head'], Rs @ E(x=-p['lean'] * 0.5, z=-p['tw'] * 0.6) @ Rs.transposed())
    # IK targets: hands relative to the shoulders, in the body frame.
    tR.matrix_world = (Matrix.Translation(P['upperarm_r'].head + Rs @ p['hr'])
                       @ hand_rot(Rs @ p['blade'], Rs @ p['edge']).to_4x4())
    tL.location = P['upperarm_l'].head + Rs @ p['hl']
    for f, pos, bone in ((fL, p['fl'], 'foot_l'), (fR, p['fr'], 'foot_r')):
        f.matrix_world = Matrix.Translation(around(pos)) @ (Rs @ FOOT_ROT[bone]).to_4x4()
    # Poles follow the body.
    pR.location = around(base_poles['pR'] + p['pel'] + V((0, 0.2, -0.1)))
    pL.location = around(base_poles['pL'] + p['pel'])
    kL.location = around(base_poles['kL'] + p['pel'] * 0.5 + p['klp'])
    kR.location = around(base_poles['kR'] + p['pel'] * 0.5 + p['krp'])
    bpy.context.view_layer.update()

# ---- solve every frame of each clip, store local transforms ----
def solve(KEYS):
    end = KEYS[-1]['t']
    out = []
    for f in range(int(round(end * FPS)) + 1):
        apply(pose_at(f / FPS, KEYS))
        out.append({pb.name: arm.convert_space(pose_bone=pb, matrix=pb.matrix, from_space='POSE', to_space='LOCAL')
                    for pb in P})
    return out

baked = {name: solve(keys) for name, keys in CLIPS.items()}

# ---- remove the rig, write keys into new actions ----
for pb in P:
    for c in list(pb.constraints):
        pb.constraints.remove(c)
for o in (tR, tL, fL, fR, pR, pL, kL, kR):
    bpy.data.objects.remove(o)
for name, frames in baked.items():
    old = bpy.data.actions.get(name)
    if old:
        bpy.data.actions.remove(old)
    act = bpy.data.actions.new(name)
    arm.animation_data.action = act
    prev = {}
    for f, mats in enumerate(frames):
        for pb in P:
            loc, q, _ = mats[pb.name].decompose()
            if pb.name in prev and q.dot(prev[pb.name]) < 0:
                q = -q
            prev[pb.name] = q
            pb.rotation_mode = 'QUATERNION'
            pb.rotation_quaternion = q
            pb.keyframe_insert('rotation_quaternion', frame=f)
            if pb.name == 'pelvis':
                pb.location = loc
                pb.keyframe_insert('location', frame=f)
    act.use_fake_user = True
    print(name, 'frames', len(frames))
arm.animation_data.action = None
bpy.ops.wm.save_as_mainfile(filepath=OUT)
