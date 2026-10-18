import bpy, mathutils, math, numpy as np, os, sys
V=mathutils.Vector
D=os.environ.get('MODEL_DIR','/home/claude/model')
UAL=os.environ.get('UAL_BLEND','/home/claude/anim/ual_clean.blend')
bpy.ops.wm.open_mainfile(filepath=os.path.join(D,'rigged.blend'))
ninja=bpy.data.objects['Striker']; old=bpy.data.objects['StrikerRig']

# 1. Bring in the library skeleton and its animations.
with bpy.data.libraries.load(UAL) as (src, dst):
    dst.objects=['Armature']; dst.actions=list(src.actions)
man=bpy.data.objects['Armature']; bpy.context.scene.collection.objects.link(man)
for a in bpy.data.actions: a.use_fake_user=True
MW=man.matrix_world
mrest={b.name:(MW@b.head_local, MW@b.tail_local) for b in man.data.bones}
def mdir(n): h,t=mrest[n]; return (t-h).normalized()

# 1b. Props: whole loose pieces (UV islands) that are mostly prop belong
#     entirely to that prop, so no stray bit follows a hand or a thigh.
import bmesh
gi0={g.name:g.index for g in ninja.vertex_groups}
bm=bmesh.new(); bm.from_mesh(ninja.data); bm.verts.ensure_lookup_table()
seen=set(); comps=[]
for v in bm.verts:
    if v.index in seen: continue
    st=[v]; comp=[]; seen.add(v.index)
    while st:
        x=st.pop(); comp.append(x.index)
        for e in x.link_edges:
            o=e.other_vert(x)
            if o.index not in seen: seen.add(o.index); st.append(o)
    comps.append(comp)
bm.free()
def rigid_in(vi, prop):
    for g in ninja.data.vertices[vi].groups:
        if g.group==gi0[prop] and g.weight>0.99: return True
    return False
fixed=0
for comp in comps:
    for prop in ('sword','back_sword','scabbard'):
        n=sum(1 for vi in comp if rigid_in(vi,prop))
        if n and n>=0.3*len(comp):
            for vi in comp:
                for g in list(ninja.data.vertices[vi].groups):
                    ninja.vertex_groups[g.group].remove([vi])
                ninja.vertex_groups[prop].add([vi],1.0,'REPLACE')
            fixed+=len(comp); break
print('prop pieces fixed', fixed)

# 2. Pose the ninja's own rig into the library T-pose (limb directions).
TARGET={'spine':'spine_02','chest':'spine_03','neck':'neck_01','head':'Head',
 'upper_arm.L':'upperarm_l','forearm.L':'lowerarm_l','hand.L':'hand_l',
 'upper_arm.R':'upperarm_r','forearm.R':'lowerarm_r','hand.R':'hand_r',
 'thigh.L':'thigh_l','shin.L':'calf_l','foot.L':'foot_l',
 'thigh.R':'thigh_r','shin.R':'calf_r','foot.R':'foot_r'}
bpy.context.view_layer.objects.active=old; bpy.ops.object.mode_set(mode='POSE')
order=['spine','chest','neck','head','upper_arm.L','forearm.L','hand.L','upper_arm.R','forearm.R','hand.R','thigh.L','shin.L','foot.L','thigh.R','shin.R','foot.R']
for n in order:
    pb=old.pose.bones[n]
    cur=(pb.tail-pb.head).normalized(); tgt=mdir(TARGET[n])
    R=cur.rotation_difference(tgt).to_matrix().to_4x4()
    h=pb.head.copy()
    pb.matrix=mathutils.Matrix.Translation(h)@R@mathutils.Matrix.Translation(-h)@pb.matrix
    bpy.context.view_layer.update()
J={n:(pb.head.copy(),pb.tail.copy()) for n,pb in [(p.name,p) for p in old.pose.bones]}
bpy.ops.object.mode_set(mode='OBJECT')
# 2a. Cut the webbing: the source mesh fuses the hanging arms to the body
#     where they touched. Faces touching a forearm, hand or the katana that
#     stretch a lot in the T-pose are such links; remove them.
dg=bpy.context.evaluated_depsgraph_get()
ev=ninja.evaluated_get(dg).to_mesh()
tpos=np.array([v.co[:] for v in ev.vertices]); ninja.evaluated_get(dg).to_mesh_clear()
rpos=np.array([v.co[:] for v in ninja.data.vertices])
gname={g.index:g.name for g in ninja.vertex_groups}
HANDS={'forearm.L','hand.L','forearm.R','hand.R','sword'}
dom=[max(((g.weight,gname[g.group]) for g in v.groups), default=(0,None))[1] for v in ninja.data.vertices]
bm=bmesh.new(); bm.from_mesh(ninja.data)
def stretched(f):
    for e in f.edges:
        i,j=e.verts[0].index,e.verts[1].index
        lr=np.linalg.norm(rpos[i]-rpos[j]); lt=np.linalg.norm(tpos[i]-tpos[j])
        if lt>0.05 and lt>2.0*lr: return True
    return False
cut=[f for f in bm.faces if any(dom[v.index] in HANDS for v in f.verts) and stretched(f)]
bmesh.ops.delete(bm, geom=cut, context='FACES_ONLY')
bm.to_mesh(ninja.data); bm.free()
print('webbing faces cut', len(cut))
# Bake the T-pose into the mesh.
bpy.context.view_layer.objects.active=ninja
for m in ninja.modifiers:
    if m.type=='ARMATURE': bpy.ops.object.modifier_apply(modifier=m.name)
ninja.parent=None
# Props: remember rigid prop vertices from the old groups.
gi={g.name:g.index for g in ninja.vertex_groups}
def members(name):
    idx=gi[name]; out=[]
    for v in ninja.data.vertices:
        for g in v.groups:
            if g.group==idx and g.weight>0.99: out.append(v.index)
    return out
props={'sword':members('sword'),'back_sword':members('back_sword'),'scabbard':members('scabbard')}
print({k:len(v) for k,v in props.items()})

# 2b. Hold the katana like the library expects: blade straight forward
# (-Y) from the right fist in the T-pose.
co=np.array([v.co[:] for v in ninja.data.vertices])
grip=np.array(J['hand.R'][0][:])+ (np.array(J['hand.R'][1][:])-np.array(J['hand.R'][0][:]))*0.6
sv=co[props['sword']]
tip=sv[np.argmax(np.linalg.norm(sv-grip,axis=1))]
R=V((tip-grip).tolist()).normalized().rotation_difference(V((0,-1,0))).to_matrix()
Rn=np.array(R)
co[props['sword']]=(sv-grip)@Rn.T+grip
for i in props['sword']: ninja.data.vertices[i].co=co[i].tolist()

# 3. Fit the library skeleton to the ninja's joints (keep bone directions
#    and rolls, so the animations still fit).
def lerp(a,b,t): return a+(b-a)*t
mz0,mz1=mrest['pelvis'][0].z,mrest['neck_01'][0].z
nz0,nz1=J['hips'][0].z,J['neck'][0].z
def torso(p):   # map a library torso point onto the ninja torso
    t=(p.z-mz0)/(mz1-mz0)
    return V((p.x*1.15, J['spine'][0].y+(p.y-mrest['spine_01'][0].y), nz0+t*(nz1-nz0)))
NEW={}
NEW['pelvis']=(J['hips'][0], None)
for b in ['spine_01','spine_02','spine_03','neck_01']:
    NEW[b]=(torso(mrest[b][0]), None)
NEW['Head']=(J['head'][0], J['head'][1])
for s,S in (('l','L'),('r','R')):
    NEW[f'clavicle_{s}']=(torso(mrest[f'clavicle_{s}'][0]), J[f'upper_arm.{S}'][0])
    NEW[f'upperarm_{s}']=(J[f'upper_arm.{S}'][0], J[f'forearm.{S}'][0])
    NEW[f'lowerarm_{s}']=(J[f'forearm.{S}'][0], J[f'hand.{S}'][0])
    NEW[f'hand_{s}']=(J[f'hand.{S}'][0], J[f'hand.{S}'][1])
    NEW[f'thigh_{s}']=(J[f'thigh.{S}'][0], J[f'shin.{S}'][0])
    NEW[f'calf_{s}']=(J[f'shin.{S}'][0], J[f'foot.{S}'][0])
    ankle,toe=J[f'foot.{S}'][0], J[f'foot.{S}'][1]
    ball=V((toe.x, lerp(ankle.y,toe.y,0.7), 0.02))
    NEW[f'foot_{s}']=(ankle, ball)
    NEW[f'ball_{s}']=(ball, V((toe.x,toe.y-0.04,0.02)))
bpy.context.view_layer.objects.active=man
bpy.ops.object.mode_set(mode='EDIT')
eb=man.data.edit_bones
for b in eb: b.use_connect=False
info={b.name:(b.head.copy(),b.tail.copy(),b.z_axis.copy(),b.parent.name if b.parent else None) for b in eb}
inv=MW.inverted()
done={}
def place(name):
    if name in done: return
    oh,ot,oz,par=info[name]
    if par: place(par)
    b=eb[name]
    if name in NEW:
        h,t=NEW[name]
        h=inv@h
        if t is None:
            t=h+(ot-oh)*((J['neck'][0].z-J['hips'][0].z)/(mz1-mz0))
        else:
            t=inv@t
    elif par:
        ph,pt,_,_=info[par]; nph,npt=done[par]
        s=(npt-nph).length/max((pt-ph).length,1e-6)
        h=nph+(oh-ph)*s; t=h+(ot-oh)*s
    else:
        h,t=oh,ot
    b.head=h; b.tail=t; b.align_roll(oz)
    done[name]=(h.copy(),t.copy())
for n in list(info): place(n)
bpy.ops.object.mode_set(mode='OBJECT')

# 4. Weights from vertex positions (same scheme as the first rig).
RAD={'pelvis':0.2,'spine_01':0.2,'spine_02':0.22,'spine_03':0.25,'neck_01':0.08,'Head':0.12,
 'clavicle_l':0.08,'clavicle_r':0.08,'upperarm_l':0.12,'upperarm_r':0.12,'lowerarm_l':0.11,'lowerarm_r':0.11,
 'hand_l':0.08,'hand_r':0.08,'thigh_l':0.16,'thigh_r':0.16,'calf_l':0.14,'calf_r':0.14,'foot_l':0.09,'foot_r':0.09,'ball_l':0.06,'ball_r':0.06}
for g in list(ninja.vertex_groups): ninja.vertex_groups.remove(g)
co=np.array([v.co[:] for v in ninja.data.vertices])
names=list(RAD); S=[]
for n in names:
    b=man.data.bones[n]; h=np.array((MW@b.head_local)[:]); t=np.array((MW@b.tail_local)[:]); d=t-h
    u=np.clip(((co-h)@d)/(d@d),0,1); S.append(np.linalg.norm(co-(h+u[:,None]*d),axis=1)/RAD[n])
S=np.array(S).T; W=1.0/(S**5+1e-6)
for prop,bone in (('sword','hand_r'),('back_sword','spine_03'),('scabbard','pelvis')):
    idx=props[prop]; W[idx]=0; W[idx,names.index(bone)]=1
top=np.argsort(-W,axis=1)[:,:4]; rows=np.arange(len(co))[:,None]
tw=W[rows,top]; tw=tw/tw.sum(axis=1,keepdims=True)
groups={n:ninja.vertex_groups.new(name=n) for n in names}
for vi in range(len(co)):
    for k in range(4):
        w=float(tw[vi,k])
        if w>0.01: groups[names[top[vi,k]]].add([vi],w,'REPLACE')
# 4b. Last webbing pass on the T-pose mesh: long edges joining a forearm or
#     hand to the hips / thighs / lower spine.
newdom=[names[i] for i in np.argmax(W,axis=1)]
ARMS={'lowerarm_l','hand_l','lowerarm_r','hand_r','upperarm_l','upperarm_r'}
BODY={'pelvis','thigh_l','thigh_r','calf_l','calf_r','spine_01'}
bm=bmesh.new(); bm.from_mesh(ninja.data); bm.verts.ensure_lookup_table()
def bad(f):
    if sum(1 for e in f.edges if e.calc_length()>0.25)>=2:
        return True   # a sliver stretched across the body
    for e in f.edges:
        a,b=e.verts
        da,db=newdom[a.index],newdom[b.index]
        if (e.calc_length()>0.06) and ((da in ARMS and db in BODY) or (db in ARMS and da in BODY)):
            return True
    return False
cut=[f for f in bm.faces if bad(f)]
bmesh.ops.delete(bm, geom=cut, context='FACES_ONLY')
bm.to_mesh(ninja.data); bm.free()
print('final webbing faces cut', len(cut))
mod=ninja.modifiers.new('Armature','ARMATURE'); mod.object=man
ninja.parent=man
bpy.data.objects.remove(old)
man.name='Armature'
bpy.ops.wm.save_as_mainfile(filepath='/home/claude/anim/ninja_ual.blend')
print('ok', len(bpy.data.actions))
