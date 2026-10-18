import os
D=os.environ.get('MODEL_DIR','.')  # working folder with src.glb
import bpy, sys, mathutils, numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from bones import BONES
bpy.ops.wm.open_mainfile(filepath=os.path.join(D,'sized.blend'))
ob=bpy.data.objects['Striker']
arm_data=bpy.data.armatures.new('StrikerRig'); arm=bpy.data.objects.new('StrikerRig',arm_data)
bpy.context.scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active=arm; arm.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
for n,(h,t,p,r) in BONES.items():
    b=arm_data.edit_bones.new(n); b.head=h; b.tail=t
for n,(h,t,p,r) in BONES.items():
    if p: 
        b=arm_data.edit_bones[n]; b.parent=arm_data.edit_bones[p]
        b.use_connect=False
bpy.ops.object.mode_set(mode='OBJECT')

# Positional weights: distance to each bone segment scaled by the bone's
# radius; inverse 4th power, top 3, normalised. Seam vertices share
# positions, so they get identical weights and never tear.
co=np.array([v.co[:] for v in ob.data.vertices])
names=list(BONES); S=[]
for n in names:
    h,t,p,r=BONES[n]; h=np.array(h); t=np.array(t); d=t-h
    u=np.clip(((co-h)@d)/(d@d),0,1)
    dist=np.linalg.norm(co-(h+u[:,None]*d),axis=1)
    S.append(dist/r)
S=np.array(S).T  # verts x bones
W=1.0/(S**5+1e-6)
# Props (blades, sheaths) move rigidly: anything close to one belongs to it.
for prop,limit in (('sword',2.2),('back_sword',2.0),('scabbard',1.6)):
    j=names.index(prop); near=S[:,j]<limit
    if prop=='sword':
        # The katana curves away from its straight bone: everything out past
        # the right arm, above the foot, is blade.
        x,y,z=co[:,0],co[:,1],co[:,2]
        near |= ((x<-0.5)&(z>0.3)) | ((x<-0.44)&(z>0.3)&(z<0.93)&(y<-0.05))
    W[near]=0.0; W[near,j]=1.0
top=np.argsort(-W,axis=1)[:,:3]
groups={n:ob.vertex_groups.new(name=n) for n in names}
rows=np.arange(len(co))[:,None]
tw=W[rows,top]; tw=tw/tw.sum(axis=1,keepdims=True)
for vi in range(len(co)):
    for k in range(3):
        w=float(tw[vi,k])
        if w>0.01: groups[names[top[vi,k]]].add([vi],w,'REPLACE')
mod=ob.modifiers.new('Armature','ARMATURE'); mod.object=arm
ob.parent=arm
# Dominant bone stats for a sanity check.
dom=np.argmax(W,axis=1)
print({names[i]:int((dom==i).sum()) for i in range(len(names))})
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(D,'rigged.blend'))
