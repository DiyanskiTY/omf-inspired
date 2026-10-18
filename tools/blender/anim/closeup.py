import bpy, sys, math, mathutils, os
args=sys.argv[sys.argv.index('--')+1:]
bpy.ops.wm.open_mainfile(filepath='/home/claude/anim/ninja_ual.blend')
sc=bpy.context.scene; arm=bpy.data.objects['Armature']
sc.render.engine='CYCLES'; sc.cycles.samples=8; sc.cycles.device='CPU'
sc.render.resolution_x=420; sc.render.resolution_y=520
w=bpy.data.worlds.new('w'); w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(0.6,0.6,0.65,1); w.node_tree.nodes['Background'].inputs[1].default_value=1.3; sc.world=w
cam=bpy.data.objects.new('cam',bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera=cam
cam.data.type='ORTHO'; cam.data.ortho_scale=2.9
for spec in args:
    name,t,yaw=spec.split(':'); t=float(t); yaw=math.radians(float(yaw))
    d=mathutils.Vector((math.sin(yaw),-math.cos(yaw),0.15)).normalized()
    cam.location=mathutils.Vector((0,0,1.05))+d*8; cam.rotation_euler=(-d).to_track_quat('-Z','Y').to_euler()
    act=bpy.data.actions[name]; arm.animation_data.action=act
    if act.slots: arm.animation_data.action_slot=act.slots[0]
    f=act.frame_range[0]+t*24
    sc.frame_set(int(f),subframe=f-int(f))
    sc.render.filepath=f'/home/claude/anim/cu_{name}_{t}.png'; bpy.ops.render.render(write_still=True)
