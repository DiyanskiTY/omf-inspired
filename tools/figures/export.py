"""Turns a figure drawn for the sprites into a 3D model with a skeleton and all
its moves: godot/figures/<fighter>.glb, plus <fighter>.json with the colours,
clip lengths and blade trails.

    python tools/figures/export.py striker

The shapes and poses stay in tools/sprites (rig.py, poses.py, bake.py, and for each fighter
<fighter>_look.py, _moves.py and _hurt.py), so a change there shows up in 3D after running this again. Needs numpy and pillow.
"""

import itertools
import json
import os
import struct
import sys
from multiprocessing import Pool

import numpy as np

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(_HERE, "../sprites"))
import hulls  # noqa: E402
import striker_hurt  # noqa: E402
import striker_look  # noqa: E402
import striker_moves  # noqa: E402
import vex_hurt  # noqa: E402
import vex_look  # noqa: E402
import vex_moves  # noqa: E402
from bake import MVS, states  # noqa: E402
from fx import TR, at, joints, streaks  # noqa: E402
from poses import RUN_SPEED, UPRIGHT  # noqa: E402
from rig import HIDDEN, body, hx, nz, ramp, rotv, v, whole  # noqa: E402

import sheets  # noqa: E402
import solids  # noqa: E402

OUT = os.path.join(_HERE, "../../godot/figures")
# Left to itself, Godot keeps every second pose and smooths over them, which puts hands and feet through the floor.
IMPORT = """[remap]

importer="scene"
importer_version=1
type="PackedScene"

[params]

meshes/ensure_tangents=false
meshes/generate_lods=false
animation/fps=60
animation/remove_immutable_tracks=false
_subresources={
"nodes": {
"PATH:AnimationPlayer": {
"optimizer/enabled": false
}
}
}
"""
LOOK = {"striker": striker_look, "vex": vex_look}
HURT = {"striker": striker_hurt, "vex": vex_hurt}  # which ticks of a reaction always play at normal speed
JUMPS = {"striker": striker_moves, "vex": vex_moves}  # the speed and gravity their jump is drawn for
FIG = {"striker": striker_look.striker, "vex": vex_look.vex}
PAL = {**striker_look.COLOURS, **vex_look.COLOURS}
WHO = {"striker": "S", "vex": "V"}
PALETTES = {"striker": ("sA", "sB"), "vex": ("vA", "vB")}
# The figures use x right, y forward, z up. glTF and Godot: x left, y up, z forward.
TO_GLTF = np.array([[-1.0, 0, 0], [0, 0, 1], [0, 1, 0]])
TICK = 1 / 60
SOFT = 0.018  # metres over which shade fades out on a sculpted face
SAME = 1e-4  # metres: a point that moves less than this belongs to the bone
# The drawings had no floor to sink into; here these are lifted until the body rests on it.
ROLLS = ("floor_roll", "floor_roll_front")
ON_THE_FLOOR = ("land", "dodge", "dodge_back", "knockdown", "knocked_out", "get_up", *ROLLS)
# The arm that lights up while a fighter charges, from the hand up: the shaders light these one after the other.
# 1 to 3 is the right arm, 4 to 6 the left one, which only burns together with it.
LIGHTS_UP = {"vex": {bone + side: zone + left for side, left in ((".R", 0), (".L", 3)) for bone, zone in (("tips", 1), ("fingers", 1), ("wrist", 2), ("forearm", 2), ("upper_arm", 3))}}
ZONE = 128  # added to a solid's paint code for each of them; codes themselves stay below it
NOT_BODY = ("sheath", "brass", "wrap", "blade", "cloth", "sash", "hair", "lining", "hat", "hatedge")


def bones(kind, q):
    """Every joint of a pose as name -> (parent, 4x4 matrix), parents first."""
    J = body(dict(q, neck=LOOK[kind].NECK))
    out = {"root": (None, _m(np.eye(3), v(0, 0, 0)))}
    out["pelvis"] = ("root", _m(J["Rp"], J["pel"]))
    out["chest"] = ("pelvis", _m(J["Rc"], J["waist"]))
    out["head"] = ("chest", _m(J["Rh"], J["head"]))
    for s in "RL":
        turned = LOOK[kind].limbs(q, J, s)
        out["thigh." + s] = ("pelvis", _m(turned["thigh"], J[s + "P"]))
        out["shin." + s] = ("thigh." + s, _m(turned["shin"], J[s + "K"]))
        yaw, pitch = np.radians(J[s + "T"])
        out["foot." + s] = ("shin." + s, _m(rotv((0, 0, 1), yaw) @ rotv((1, 0, 0), pitch), J[s + "A"]))
        out["hip." + s] = ("pelvis", _m(turned["hip"], J["pel"] + J["Rp"] @ v(0.135 if s == "R" else -0.135, 0.02, 0)))
        out["shoulder." + s] = ("chest", _m(turned["shoulder"], J[s + "S"]))
        out["upper_arm." + s] = ("chest", _m(turned["upper_arm"], J[s + "S"]))
        out["forearm." + s] = ("upper_arm." + s, _m(turned["forearm"], J[s + "E"]))
        if "wrist" in turned:
            out["wrist." + s] = ("forearm." + s, _m(turned["wrist"], J[s + "E"]))
    for name, (parent, R, at_) in LOOK[kind].carried(q, J).items():
        out[name] = (parent, _m(R, at_))
    return out


def _m(R, p):
    m = np.eye(4)
    m[:3, :3], m[:3, 3] = R, p
    return m


def _local(m, p):
    return (np.asarray(p, float) - m[:3, 3]) @ m[:3, :3]


class Rig:
    """Which bone every solid hangs on, found by watching them over many poses."""

    def __init__(self, kind, poses):
        self.kind = kind
        shots = [(bones(kind, q), FIG[kind](q, t, PAL[PALETTES[kind][0]])[0].p) for q, t in poses]
        self.count = len(shots[0][1])
        assert all(len(s[1]) == self.count for s in shots), "a pose adds or drops solids"
        self.holds = []  # per solid: (bone, bone at its other end)
        self.loose = {}  # cloth, hair, sliding plates: bone name -> (parent, solid index, which end)
        last = None
        for i in range(self.count):
            kindof = shots[0][1][i]["type"]
            keys = ("a", "b") if kindof == solids.CAP else ("c",)
            found = [self._steady(shots, i, k) for k in keys]
            if None not in found:
                self.holds.append((found[0], found[-1]))
                continue
            # Its own bone, hanging on the piece before it or on the nearest thing to steady.
            cap = kindof == solids.CAP
            joined = cap and last is not None and all(np.allclose(s[1][last]["b"], s[1][i]["a"], atol=SAME) for s in shots)
            parent = self.holds[last][0] if joined else self._steady(shots, i, keys[0], np.inf)
            name = "loose.%d" % len(self.loose)
            self.loose[name] = (parent, i, keys[0])
            if not cap:
                self.holds.append((name, name))
                continue
            # Cloth stretches: its far end goes with the next piece, the last one gets a tip.
            if joined:
                del self.loose[self.holds[last][1]]
                self.holds[last] = (self.holds[last][0], name)
            self.loose[name + ".tip"] = (name, i, "b")
            self.holds.append((name, name + ".tip"))
            last = i

    def _steady(self, shots, i, key, least=SAME):
        """The bone in whose frame this point (and a box's direction) stays within `least`."""
        best = None
        for name in shots[0][0]:
            at_ = [_local(b[name][1], p[i][key]) for b, p in shots]
            spread = np.ptp(at_, axis=0).max()
            if key == "c" and p_is_box(shots[0][1][i]):
                turn = [b[name][1][:3, :3].T @ p[i]["ax"].reshape(3, 3).T for b, p in shots]
                spread = max(spread, np.ptp(turn, axis=0).max() * 0.05)
            if spread < least:
                best, least = name, spread
        return best

    def pose(self, q, t):
        """All bones of a pose in figure space, loose ones included."""
        out = bones(self.kind, q)
        p = FIG[self.kind](q, t, PAL[PALETTES[self.kind][0]])[0].p
        for name, (parent, i, end) in self.loose.items():
            out[name] = (parent, _m(place(p[i])[0], p[i][end].astype(float)))
        turned = _m(*whole(q))
        return {n: (parent, turned @ m) for n, (parent, m) in out.items()}, np.array(p)


def p_is_box(p):
    # Round ones may turn in place without anyone seeing it.
    return p["type"] == solids.BOX or np.ptp(p["h"]) > 1e-6


def place(p):
    """Directions and origin of a solid's own frame."""
    if p["type"] == solids.CAP:
        return _cap_frame(p), p["a"].astype(float)
    return p["ax"].reshape(3, 3).T.astype(float), p["c"].astype(float)


def _cap_frame(p):
    """Columns x, flat direction, length direction."""
    d = nz(p["b"].astype(float) - p["a"])
    n = p["n"].astype(float)
    n = n - d * (n @ d)
    n = nz(n) if np.linalg.norm(n) > 1e-3 else nz(np.cross(d, v(0.3, 1, 0.2)))
    return np.stack([np.cross(n, d), n, d], 1)


def mesh(rig, q, t):
    """One mesh of all solids in the rest pose, with bone weights and paint data."""
    pose, parts = rig.pose({**q, **UPRIGHT}, t)
    names = list(pose)
    mats = [m[0] for m in PAL[PALETTES[rig.kind][0]]]
    mids = [_linear(hx(m[2])) for m in PAL[PALETTES[rig.kind][0]]]
    P, N, UV, UV2, C, Jn, I = [], [], [], [], [], [], []
    count = 0
    drawn = [i for i, s in enumerate(parts) if s["det"] != HIDDEN]
    lit = LIGHTS_UP.get(rig.kind, {})
    for i in drawn:
        s = parts[i]
        if s["type"] == hulls.HULL:
            p, n, tri = hulls.SHAPES[int(s["r"])][:3]
            uv, end = (p / s["h"])[:, [0, 2]], None
        elif s["type"] == solids.CAP:
            length = np.linalg.norm(s["b"].astype(float) - s["a"])
            p, n, uv, tri, end = solids.capsule(length, s["r1"], s["r2"], max(s["fl"], 1))
        else:
            p, n, uv, tri, end = solids.box(s["h"], s["r"], s["tp"]) if s["type"] == solids.BOX else solids.ellipsoid(s["h"])
        R, c = place(s)
        P.append(p @ R.T + c)
        N.append(n @ R.T)
        UV.append(uv)
        UV2.append(np.tile([s["mat"] * 8 + s["det"] + ZONE * lit.get(rig.holds[i][0], 0), s["dv"]], (len(p), 1)))
        C.append(np.tile(mids[s["mat"]], (len(p), 1)))
        first, second = (names.index(b) for b in rig.holds[i])
        Jn.append(np.full(len(p), first) if end is None else np.where(end == 0, first, second))
        I.append(tri + count)
        count += len(p)
    parts = [parts[i] for i in drawn]
    grp = np.array([s["grp"] for s in parts])
    groups = [[parts[i] for i in np.flatnonzero(grp == g)] for g in np.unique(grp)]
    of_point = np.repeat(grp, [len(p) for p in P])
    P, N = np.concatenate(P), np.concatenate(N)
    for g, group in zip(np.unique(grp), groups):
        mine = of_point == g
        P[mine], N[mine] = solids.melt(group, P[mine], N[mine])
    # Creases are darker: how much room a point has in front of it.
    room = np.array([solids.melted(group, P + N * 0.07) for group in groups])
    free = [i for i, group in enumerate(groups) if any(s["type"] == hulls.HULL and int(s["r"]) in hulls.SCULPTED for s in group)]
    skin = np.isin(of_point, np.unique(grp)[free])
    if free:  # how far away a free mesh is, is only known roughly: it gets no creases from itself
        room[np.ix_(free, skin)] = np.inf
    room = room.min(0)
    if free:  # and only soft ones from the rest
        near = np.exp(-(((P[skin][:, None] - P[skin][None]) / SOFT) ** 2).sum(-1) / 2)
        room[skin] = near @ np.clip(room[skin], 0, 0.07) / near.sum(1)
    C = np.concatenate([np.concatenate(C), np.clip(room / 0.07, 0, 1)[:, None]], 1)
    assert len(mats) <= 16  # as many as the shader knows
    Jn = np.concatenate(Jn)
    out = [P, N, np.concatenate(UV), np.concatenate(UV2), C, np.stack([Jn, Jn * 0, Jn * 0, Jn * 0], 1), np.tile([1.0, 0, 0, 0], (len(P), 1)), np.concatenate(I)]
    figure, _ = FIG[rig.kind]({**q, **UPRIGHT}, t, PAL[PALETTES[rig.kind][0]])
    for s in figure.sheets:
        more = sheets.sheet(s, figure.p, lambda i, far: names.index(rig.holds[i][far]), mats, mids)
        more[-1] = more[-1] + len(out[0])
        out = [np.concatenate(pair) for pair in zip(out, more)]
    return pose, out[0] @ TO_GLTF.T, out[1] @ TO_GLTF.T, *out[2:]


def _linear(rgb):
    c = np.asarray(rgb) / 255
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def drift(rig, rest, frames):
    """Largest distance, in metres, between a part held by its bone and where the drawing puts it."""
    names = list(rest[0])
    grid = lambda poses: np.array([[p[n][1] for n in names] for p in poses])
    points = lambda parts, key: np.array([p[key] for p in parts], float)
    now, then = grid([f[0] for f in frames]), np.linalg.inv(grid([rest[0]])[0])
    cap = np.array([p["type"] == solids.CAP for p in rest[1]])
    worst = 0
    for end in (0, 1):
        bone = np.array([names.index(h[end]) for h in rig.holds])
        key = ("a", "b")[end]
        at_rest = np.where(cap[:, None], points([rest[1]], key)[0], points([rest[1]], "c")[0])
        drawn = np.where(cap[None, :, None], points([f[1] for f in frames], key), points([f[1] for f in frames], "c"))
        ones = lambda x: np.concatenate([x, np.ones((*x.shape[:-1], 1))], -1)
        held = np.einsum("fsij,sjk,sk->fsi", now[:, bone], then[bone], ones(at_rest))
        drawn = np.einsum("fij,fsj->fsi", now[:, names.index("root")], ones(drawn))
        worst = max(worst, np.linalg.norm(held - drawn, axis=-1).max())
    return worst


def lifted(kind, q, t):
    """The pose, raised if part of the body is below the floor."""
    names = [m[0] for m in PAL[PALETTES[kind][0]]]
    parts = [s for s in FIG[kind](q, t, PAL[PALETTES[kind][0]])[0].p if names[s["mat"]] not in NOT_BODY]
    if q.get("flip", 0) % 360 or q.get("tip", 0) % 360:
        parts = [_turned(s, *whole(dict(q, z=0))) for s in parts]
    low = min(map(solids.lowest, parts))
    return dict(q, z=q.get("z", 0) + max(0.0, -low - q.get("z", 0)))


def _turned(s, R, shift):
    """A solid of a figure that is turned over."""
    s = s.copy()
    for key in "abc":
        s[key] = R @ s[key] + shift
    s["ax"] = (R @ s["ax"].reshape(3, 3).T).T.reshape(s["ax"].shape)
    return s


def clips(kind):
    """name -> (loop, [(tick, pose, cloth time)])"""
    out = {}
    for name, c in states(WHO[kind]).items():
        f = [(i * c["step"], lifted(kind, q, t) if name in ON_THE_FLOOR else q, t) for i, (q, t) in enumerate(c["f"])]
        if c["loop"]:
            f.append((len(f) * c["step"], *c["f"][0]))
        out[name] = (bool(c["loop"]), f)
    for name, m in MVS[kind].items():
        out["move_" + name] = (False, [(t, at(m, t), t / 60) for t in range(sum(m["n"]) + 1)])
    return out


def trails(kind):
    """Where the blade or the limb that strikes passes in each cut of a move: [tick, tip xyz, inner xyz].
    Also where a ring of light opens (`rings`, a number behind the place makes it larger or smaller), the ticks in which the lights
    burn (`burns`), until when the arm that was charged stays lit (`arm`), from when to when light runs up both arms and until
    when it stays (`arms`), the ticks in which the glow of Overdrive goes out (`fades`), and
    from which tick on her hair glows (`kindles`). `by_turns`: each limb leaves one of the cuts, not all of them. `blunt`: a limb strikes, not a blade. `apart`: metres between two blades that
    strike together."""
    out = {}
    for name, m in MVS[kind].items():
        if kind != "striker" and not m.get("trail") and not m.get("strikes"):
            continue
        found, span = streaks(m)
        cuts = []
        thin = m.get("thin", 0)
        for limb, (start, end, *stays) in (zip if m.get("by_turns") else itertools.product)(m.get("strikes", (None,)), found):
            rows = []
            for t in np.arange(start, end + 0.01, 0.2):
                q = at(m, t)
                J = joints(kind, q, dict(m, strikes=(limb,)))[1]
                R, shift = whole(q)
                ends = [TO_GLTF @ (R @ J[k] + shift) for k in ("tip", "mid")]
                rows.append([round(float(x), 3) for x in (t, *ends[0], *ends[1])])
            for side in (-thin, thin) if thin else ():  # straight at them: two flat halves, bright where they meet
                cuts.append({"points": [[*r[:4], round(r[1] + side, 3), *r[2:4]] for r in rows], "stays": 0.0})
            if not thin:
                cuts.append({"points": rows, "stays": stays[0] if stays else 0.0})
        out["move_" + name] = {"span": span, "cuts": cuts}
        if kind != "striker" and at(m, found[0][0] if found else 0.0).get("blade", 0) < 0.5:
            out["move_" + name]["blunt"] = True
        if "edge" in m and len(m["strikes"]) == 2:
            q = at(m, m["n"][0] + 1)
            out["move_" + name]["apart"] = round(float(np.linalg.norm(np.subtract(q["RH"], q["LH"]))), 3)
        if "rings" in m:
            out["move_" + name]["rings"] = [[tick, *(round(float(x), 3) for x in TO_GLTF @ v(*place)), *size] for tick, place, *size in m["rings"]]
        if "burns" in m:
            out["move_" + name]["burns"] = m["burns"]
        for key in ("arm", "arms", "fades", "kindles"):
            if key in m:
                out["move_" + name][key] = m[key]
    return out


def cloth(rig):
    """The strips of cloth, each as its first bone and its tip, by the bone they hang on. The game lets them swing."""
    out = {}
    for name, (parent, *_) in rig.loose.items():
        if parent in rig.loose:
            continue
        end = name
        while end is not None:
            last, end = end, next((n for n, (p, *_) in rig.loose.items() if p == end), None)
        if last.endswith(".tip"):
            out.setdefault(parent, []).append([name, last])
    return out


def _quat(R):
    """Rotation matrix -> x, y, z, w"""
    m = R
    t = np.trace(m)
    if t > 0:
        s = np.sqrt(t + 1) * 2
        q = [(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s, s / 4]
    else:
        i = int(np.argmax(np.diag(m)))
        j, k = (i + 1) % 3, (i + 2) % 3
        s = np.sqrt(1 + m[i, i] - m[j, j] - m[k, k]) * 2
        q = [0.0] * 4
        q[i], q[j], q[k], q[3] = s / 4, (m[j, i] + m[i, j]) / s, (m[k, i] + m[i, k]) / s, (m[k, j] - m[j, k]) / s
    return np.array(q) / np.linalg.norm(q)


class Glb:
    def __init__(self):
        self.bin, self.views, self.accessors = b"", [], []

    def add(self, data, kind, dtype="f4", target=None, bounds=False):
        data = np.asarray(data, dtype)
        view = {"buffer": 0, "byteOffset": len(self.bin), "byteLength": data.nbytes}
        if target:
            view["target"] = target
        self.views.append(view)
        self.bin += data.tobytes() + b"\0" * (-data.nbytes % 4)
        a = {"bufferView": len(self.views) - 1, "componentType": {"f4": 5126, "u4": 5125, "u1": 5121}[dtype], "count": len(data), "type": kind}
        if bounds:
            a["min"], a["max"] = np.atleast_1d(data.min(0)).tolist(), np.atleast_1d(data.max(0)).tolist()
        self.accessors.append(a)
        return len(self.accessors) - 1

    def save(self, path, doc):
        doc.update(asset={"version": "2.0", "generator": "tools/figures/export.py"}, buffers=[{"byteLength": len(self.bin)}], bufferViews=self.views, accessors=self.accessors)
        text = json.dumps(doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(self.bin)))
            f.write(struct.pack("<I4s", len(text), b"JSON") + text)
            f.write(struct.pack("<I4s", len(self.bin), b"BIN\0") + self.bin)


def to_locals(pose):
    """Figure-space bones -> glTF translation and rotation relative to the parent."""
    turn = np.eye(4)
    turn[:3, :3] = TO_GLTF
    world = {n: turn @ m for n, (_, m) in pose.items()}
    out = {}
    for n, (parent, _) in pose.items():
        m = world[n] if parent is None else np.linalg.inv(world[parent]) @ world[n]
        out[n] = (m[:3, 3], _quat(m[:3, :3]))
    return out, world


def export(kind):
    all_clips = clips(kind)
    # A ball in a joint could hang on either bone. Without the rolls it stays on the one it always had, and so do the lights.
    everything = [(q, t) for name, (_, f) in all_clips.items() if name not in ROLLS for _, q, t in f]
    turned = [(q, t) for q, t in everything if abs(q.get("Rw", 0)) > 60][::6]  # what turns with a wrist only shows there
    rig = Rig(kind, everything[:: max(1, len(everything) // 60)] + turned)
    rest_q, rest_t = all_clips["idle"][1][0][1:]
    pose, P, N, UV, UV2, C, holds, weights, I = mesh(rig, rest_q, rest_t)
    names = list(pose)
    rest, world = to_locals(pose)

    g = Glb()
    attributes = {
        "POSITION": g.add(P, "VEC3", target=34962, bounds=True),
        "NORMAL": g.add(N, "VEC3", target=34962),
        "TEXCOORD_0": g.add(UV, "VEC2", target=34962),
        "TEXCOORD_1": g.add(UV2, "VEC2", target=34962),
        "COLOR_0": g.add(C, "VEC4", target=34962),
        "JOINTS_0": g.add(holds, "VEC4", "u1", 34962),
        "WEIGHTS_0": g.add(weights, "VEC4", target=34962),
    }
    indices = g.add(I.reshape(-1), "SCALAR", "u4", 34963)
    binds = g.add([np.linalg.inv(world[n]).T.reshape(-1) for n in names], "MAT4")

    nodes = []
    for n in names:
        p, r = rest[n]
        node = {"name": n, "translation": p.tolist(), "rotation": r.tolist()}
        kids = [names.index(c) for c in names if pose[c][0] == n]
        if kids:
            node["children"] = kids
        nodes.append(node)
    nodes.append({"name": "Figure", "mesh": 0, "skin": 0})

    with Pool(min(8, os.cpu_count())) as pool:  # more take longer to start than they save
        drawn = iter(pool.starmap(rig.pose, [(q, t) for _, f in all_clips.values() for _, q, t in f], chunksize=16))
    posed = {name: [(t, *next(drawn)) for t, _, _ in f] for name, (_, f) in all_clips.items()}
    strays = drift(rig, rig.pose({**rest_q, **UPRIGHT}, rest_t), [(b, p) for f in posed.values() for _, b, p in f])
    keys = {name: [(t, to_locals(b)[0]) for t, b, _ in f] for name, f in posed.items()}
    # A bone that never shifts in any clip needs turning only.
    shifts = [n for n in names if max(np.abs(k[n][0] - rest[n][0]).max() for f in keys.values() for _, k in f) > SAME]
    animations = []
    for name, f in keys.items():
        times = g.add([t * TICK for t, _ in f], "SCALAR", bounds=True)
        samplers, channels = [], []
        for i, n in enumerate(names):
            r = np.array([k[n][1] for _, k in f])
            for j in range(1, len(r)):  # shortest way round
                if r[j] @ r[j - 1] < 0:
                    r[j] = -r[j]
            tracks = [("rotation", "VEC4", r)]
            if n in shifts:
                tracks.append(("translation", "VEC3", [k[n][0] for _, k in f]))
            for path, shape, data in tracks:
                samplers.append({"input": times, "output": g.add(data, shape), "interpolation": "LINEAR"})
                channels.append({"sampler": len(samplers) - 1, "target": {"node": i, "path": path}})
        animations.append({"name": name, "samplers": samplers, "channels": channels})

    os.makedirs(OUT, exist_ok=True)
    g.save(
        os.path.join(OUT, kind + ".glb"),
        {
            "scene": 0,
            "scenes": [{"nodes": [0, len(names)]}],
            "nodes": nodes,
            "skins": [{"joints": list(range(len(names))), "inverseBindMatrices": binds, "skeleton": 0}],
            "materials": [{"name": "figure", "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 1}}],
            "meshes": [{"name": kind, "primitives": [{"attributes": attributes, "indices": indices, "material": 0}]}],
            "animations": animations,
        },
    )
    info = {
        "materials": [m[0] for m in PAL[PALETTES[kind][0]]],
        # Per palette and material: eight tones dark to light, shine, glow.
        "palettes": {
            p: [{"tones": ["%02x%02x%02x" % tuple(c) for c in ramp(d, m, h)], "shine": me, "glow": em} for _, d, m, h, me, em in PAL[p]]
            for p in PALETTES[kind]
        },
        "trail_colors": {p: list(TR[p]) for p in PALETTES[kind]},
        "clips": {n: {"ticks": f[-1][0], "loop": loop} for n, (loop, f) in all_clips.items()},
        "trails": trails(kind),
        "cloth": cloth(rig),
    }
    if hasattr(LOOK[kind], "SWING"):
        info["swing"] = LOOK[kind].SWING
    info["clips"]["charging"]["lights"] = kind in LIGHTS_UP
    info["clips"]["run"]["speed"] = RUN_SPEED[WHO[kind]]
    if "land" in info["clips"]:  # drawn from leaving the floor to touching it again
        info["clips"]["jump"].update(speed=JUMPS[kind].JUMP_SPEED, gravity=JUMPS[kind].GRAVITY)
    for name, clip in info["clips"].items():
        if name.removesuffix("_2").removesuffix("_back") in HURT[kind].FIT:
            clip["fit"] = HURT[kind].FIT[name.removesuffix("_2").removesuffix("_back")]
    with open(os.path.join(OUT, kind + ".json"), "w", newline="\n") as f:
        json.dump(info, f, separators=(",", ":"))
    settings = os.path.join(OUT, kind + ".glb.import")
    if not os.path.exists(settings):  # Godot adds the rest
        with open(settings, "w", newline="\n") as f:
            f.write(IMPORT)
    two = sum(a != b for a, b in rig.holds)
    print(f"{kind}: {rig.count} solids ({two} across a joint, {len(rig.loose)} loose), {len(names)} bones ({len(shifts)} also shift), {len(I)} triangles, {len(animations)} clips, {len(g.bin) / 1e6:.1f} MB")
    print(f"parts stray from the drawing by at most {strays * 1000:.1f} mm")


if __name__ == "__main__":
    for fighter in sys.argv[1:] or ["striker"]:
        export(fighter)
