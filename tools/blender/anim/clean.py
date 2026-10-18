import bpy
bpy.ops.wm.open_mainfile(filepath='/home/claude/anim/ual.blend')
for a in bpy.data.actions: a.use_fake_user=True
arms=[o for o in bpy.data.objects if o.type=='ARMATURE']
keep=arms[0]
for o in list(bpy.data.objects):
    if o is keep or o.parent is keep: continue
    bpy.data.objects.remove(o)
if not keep.animation_data: keep.animation_data_create()
print([o.name for o in bpy.data.objects], len(bpy.data.actions))
bpy.ops.wm.save_as_mainfile(filepath='/home/claude/anim/ual_clean.blend')
