"""Vex's look: the UAL mannequin recoloured (pale shell, dark joints).
Usage: IN=vex_mc.blend OUT=vex_base.blend python3 vex.py
Pipeline: mocap.py (KEEP_ALL=1) -> vex.py -> qanim.py (CLIPSET=vex) -> export_anim.py (KEEP=vex)."""
import bpy, os
bpy.ops.wm.open_mainfile(filepath=os.environ.get('IN', '/home/claude/anim/vex_mc.blend'))
LOOK = {'M_Main': ((0.86, 0.86, 0.90, 1), 0.15, 0.35), 'M_Joints': ((0.04, 0.04, 0.06, 1), 0.6, 0.4)}
for name, (col, metal, rough) in LOOK.items():
    bpy.data.materials[name].diffuse_color = col  # viewport / preview renders
    bsdf = bpy.data.materials[name].node_tree.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = col
    bsdf.inputs['Metallic'].default_value = metal
    bsdf.inputs['Roughness'].default_value = rough
bpy.ops.wm.save_as_mainfile(filepath=os.environ.get('OUT', '/home/claude/anim/vex_base.blend'))
