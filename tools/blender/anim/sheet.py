import bpy, sys, os, math, mathutils
args=sys.argv[sys.argv.index('--')+1:]
blend=args[0]; outdir=args[1]; clips=args[2:]
bpy.ops.wm.open_mainfile(filepath=blend)
sc=bpy.context.scene
arm=[o for o in bpy.data.objects if o.type=='ARMATURE'][0]
try:
    sc.render.engine='BLENDER_WORKBENCH'
except Exception as e:
    sc.render.engine='CYCLES'
sc.render.resolution_x=260; sc.render.resolution_y=320
w=bpy.data.worlds.new('w'); sc.world=w; w.color=(0.55,0.55,0.6)
if sc.render.engine=='BLENDER_WORKBENCH':
    sc.display.shading.light='STUDIO'; sc.display.shading.color_type='MATERIAL'
    sc.display.shading.show_shadows=False
cam=bpy.data.objects.new('cam',bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera=cam
cam.data.type='ORTHO'; cam.data.ortho_scale=float(os.environ.get('ORTHO','3.2'))
yaw=math.radians(float(os.environ.get('YAW','35')))
d=mathutils.Vector((math.sin(yaw),-math.cos(yaw),0.25)).normalized()
c=mathutils.Vector((0,0,float(os.environ.get('CZ','1.0'))))
cam.location=c+d*8; cam.rotation_euler=(-d).to_track_quat('-Z','Y').to_euler()
n=int(os.environ.get('N','8'))
for name in clips:
    act=bpy.data.actions[name]; arm.animation_data.action=act
    if act.slots: arm.animation_data.action_slot=act.slots[0]
    f0,f1=act.frame_range
    for i in range(n):
        f=f0+(f1-f0)*i/(n-1)
        sc.frame_set(int(f), subframe=f-int(f))
        sc.render.filepath=f'{outdir}/{name}_{i:02d}.png'
        bpy.ops.render.render(write_still=True)
print('engine', sc.render.engine)
