import bpy, sys
bpy.ops.wm.open_mainfile(filepath='/home/claude/anim/ual_clean.blend')
arm=bpy.data.objects['Armature']; sc=bpy.context.scene; fps=24
for n in sys.argv[sys.argv.index('--')+1:]:
    act=bpy.data.actions[n]; arm.animation_data.action=act
    if act.slots: arm.animation_data.action_slot=act.slots[0]
    f0,f1=[int(x) for x in act.frame_range]
    prev=None; sp=[]
    for f in range(f0,f1+1):
        sc.frame_set(f); p=arm.matrix_world@arm.pose.bones['hand_r'].tail
        h=arm.matrix_world@arm.pose.bones['pelvis'].head
        sp.append((f,(p-prev).length*fps if prev else 0, p.copy(), h.copy())); prev=p.copy()
    peaks=[(f,round(s,1),tuple(round(c,2) for c in p),tuple(round(c,2) for c in h)) for i,(f,s,p,h) in enumerate(sp) if 0<i<len(sp)-1 and s>12 and s>=sp[i-1][1] and s>=sp[i+1][1]]
    print(n, 'dur', (f1-f0)/fps, 'peaks (frame, speed, hand pos, pelvis):'); [print('   ',x) for x in peaks]
