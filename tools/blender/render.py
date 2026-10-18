import os
D=os.environ.get('MODEL_DIR','.')  # working folder with src.glb
import bpy, sys, math, mathutils
blend, out = sys.argv[sys.argv.index('--')+1:][:2]
bpy.ops.wm.open_mainfile(filepath=blend)
sc=bpy.context.scene
for o in list(sc.objects):
    if o.type in ('CAMERA','LIGHT'): bpy.data.objects.remove(o)
mesh=[o for o in sc.objects if o.type=='MESH' and o.visible_get()]
ws=[o.matrix_world @ mathutils.Vector(c) for o in mesh for c in o.bound_box]
lo=mathutils.Vector([min(w[i] for w in ws) for i in range(3)]); hi=mathutils.Vector([max(w[i] for w in ws) for i in range(3)])
c=(lo+hi)/2; size=max(hi-lo)
sc.render.engine='CYCLES'; sc.cycles.samples=8; sc.cycles.device='CPU'
R=int(__import__('os').environ.get('RES','600')); sc.render.resolution_x=R; sc.render.resolution_y=R
w=bpy.data.worlds.new('w'); w.color=(0.4,0.4,0.45); sc.world=w
w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(0.6,0.6,0.65,1); w.node_tree.nodes['Background'].inputs[1].default_value=1.2
cam=bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera=cam
cam.data.type='ORTHO'; cam.data.ortho_scale=size*1.1
views=sys.argv[sys.argv.index('--')+3:] or ['front','side']
for v in views:
    d={'front':(0,-1,0),'side':(1,0,0),'back':(0,1,0),'top':(0,0,1)}[v]
    dv=mathutils.Vector(d)
    cam.location=c+dv*size*3
    cam.rotation_euler=(-dv).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath=f'{out}_{v}.png'
    bpy.ops.render.render(write_still=True)
print('done', lo, hi)
