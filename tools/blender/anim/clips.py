import bpy, mathutils, json, sys
bpy.ops.wm.open_mainfile(filepath='/home/claude/anim/ual.blend')
arms=[o for o in bpy.data.objects if o.type=='ARMATURE']
arm=arms[0]
for o in list(bpy.data.objects):
    if o not in (arm,) and not (o.type=='MESH' and o.parent==arm):
        if o.type in ('ARMATURE','MESH','EMPTY'): bpy.data.objects.remove(o)
sc=bpy.context.scene; fps=sc.render.fps
print('fps',fps, 'objects', [o.name for o in bpy.data.objects])
if not arm.animation_data: arm.animation_data_create()
names=sys.argv[sys.argv.index('--')+1:]
out={}
for n in names:
    act=bpy.data.actions[n]
    arm.animation_data.action=act
    if hasattr(arm.animation_data,'action_slot') and act.slots:
        arm.animation_data.action_slot=act.slots[0]
    f0,f1=[int(x) for x in act.frame_range]
    prev=None; speeds=[]
    for f in range(f0,f1+1):
        sc.frame_set(f)
        pb=arm.pose.bones['hand_r']
        p=arm.matrix_world@pb.tail
        if prev is not None: speeds.append(((p-prev).length*fps, f))
        prev=p.copy()
    peak=max(speeds) if speeds else (0,f0)
    out[n]=dict(frames=[f0,f1], dur=(f1-f0)/fps, peak_t=(peak[1]-f0)/fps, peak_speed=round(peak[0],2))
    print(n, out[n])
json.dump(out,open('/home/claude/anim/clips.json','w'),indent=1)
bpy.ops.wm.save_as_mainfile(filepath='/home/claude/anim/ual_clean.blend')
