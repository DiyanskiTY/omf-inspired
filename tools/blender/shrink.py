import os
D=os.environ.get('MODEL_DIR','.')  # working folder with src.glb
import bpy, bmesh, mathutils, time
bpy.ops.wm.open_mainfile(filepath=os.path.join(D,'src.blend'))
sc=bpy.context.scene
ob=[o for o in sc.objects if o.type=='MESH'][0]
# Unparent, keep world transform, apply it.
mw=ob.matrix_world.copy(); ob.parent=None; ob.matrix_world=mw
for o in list(sc.objects):
    if o.type=='EMPTY': bpy.data.objects.remove(o)
bpy.context.view_layer.objects.active=ob; ob.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me=ob.data
co=[v.co for v in me.vertices]
zmin=min(c.z for c in co)
# Head top: highest vertex near the body's centre line (the sword hilt sits off to the side).
xs=sorted(c.x for c in co); xmid=(xs[0]+xs[-1])/2
cand=[c for c in co if abs(c.x-xmid)<0.06 and abs(c.y)<0.12]
head=max(c.z for c in cand)
print('zmin',zmin,'head',head,'xmid',xmid)
s=2.1/(head-zmin)
# Feet centre at the origin.
feet=[c for c in co if c.z<zmin+0.03]
fx=sum(c.x for c in feet)/len(feet); fy=sum(c.y for c in feet)/len(feet)
ob.location=(-fx*s, -fy*s, -zmin*s); ob.scale=(s,s,s)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
print('scale',s,'tris before',sum(len(p.vertices)-2 for p in me.polygons))
t=time.time()
# Merge duplicate verts first (AI exports often split every UV seam).
m=ob.modifiers.new('dec','DECIMATE'); m.ratio=0.025; m.use_collapse_triangulate=True
bpy.ops.object.modifier_apply(modifier='dec')
print('tris after',sum(len(p.vertices)-2 for p in me.polygons),'in',round(time.time()-t),'s')
bpy.ops.object.shade_smooth()
for im in bpy.data.images:
    if im.size[0]>2048: im.scale(2048,2048)
    print(im.name,im.size[:])
ob.name='Striker'; me.name='Striker'
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(D,'shrunk.blend'))
ws=[ob.matrix_world @ mathutils.Vector(c) for c in ob.bound_box]
print('bbox', [round(min(w[i] for w in ws),3) for i in range(3)], [round(max(w[i] for w in ws),3) for i in range(3)])
