import bpy, os
from bpy_extras import anim_utils
bpy.ops.wm.open_mainfile(filepath='/home/claude/anim/ninja_ual.blend')
arm=bpy.data.objects['Armature']
pel=arm.data.bones['pelvis'].head_local.z
ratio=float(os.environ.get('RATIO','1.07'))
n=0
for act in bpy.data.actions:
    for slot in act.slots:
        cb=anim_utils.action_get_channelbag_for_slot(act, slot)
        if cb is None: continue
        for fc in list(cb.fcurves):
            dp=fc.data_path
            if not dp.endswith('.location'): continue
            bone=dp.split('"')[1]
            if bone=='pelvis':
                for k in fc.keyframe_points:
                    k.co.y*=ratio; k.handle_left.y*=ratio; k.handle_right.y*=ratio
            elif bone!='root':
                cb.fcurves.remove(fc); n+=1
print('removed loc curves', n)
bpy.ops.wm.save_as_mainfile(filepath='/home/claude/anim/ninja_ual.blend')
