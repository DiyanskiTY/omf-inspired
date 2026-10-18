import bpy, mathutils
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath='/home/claude/anim/ual1.glb')
arm=[o for o in bpy.context.scene.objects if o.type=='ARMATURE'][0]
mesh=[o for o in bpy.context.scene.objects if o.type=='MESH'][0]
print('armature', arm.name, arm.matrix_world.to_scale(), 'mesh dims', mesh.dimensions)
for b in ['pelvis','spine_01','spine_03','neck_01','Head','clavicle_l','upperarm_l','lowerarm_l','hand_l','thigh_l','calf_l','foot_l','ball_l','upperarm_r','hand_r']:
    bb=arm.data.bones[b]
    h=arm.matrix_world@bb.head_local; t=arm.matrix_world@bb.tail_local
    print(f'{b:12s} head {tuple(round(x,3) for x in h)} tail {tuple(round(x,3) for x in t)}')
# import UAL2 actions
before=set(a.name for a in bpy.data.actions)
bpy.ops.import_scene.gltf(filepath='/home/claude/anim/ual2.glb')
print('actions', len(bpy.data.actions))
print(sorted(a.name for a in bpy.data.actions)[:100])
bpy.ops.wm.save_as_mainfile(filepath='/home/claude/anim/ual.blend')
