import bpy, mathutils
bpy.ops.wm.open_mainfile(filepath='/home/claude/anim/ual_clean.blend')
arm=bpy.data.objects['Armature']
bpy.ops.mesh.primitive_cube_add(size=1)
sw=bpy.context.object; sw.name='Sword'
sw.scale=(0.03,0.9,0.012)   # long along local Y
bpy.ops.object.transform_apply(scale=True)
# shift so the grip is at the origin and the blade extends +Y
for v in sw.data.vertices: v.co.y+=0.45
mat=bpy.data.materials.new('blade'); mat.diffuse_color=(0.9,0.2,0.2,1); sw.data.materials.append(mat)
# Parent to hand_r with the blade pointing world -Y (forward) at rest.
pb=arm.data.bones['hand_r']
rest=arm.matrix_world@pb.matrix_local
q=mathutils.Vector((0,1,0)).rotation_difference(mathutils.Vector((0,-1,0)))
sw.matrix_world=mathutils.Matrix.Translation(rest.to_translation())@q.to_matrix().to_4x4()
mw=sw.matrix_world.copy()
sw.parent=arm; sw.parent_type='BONE'; sw.parent_bone='hand_r'
sw.matrix_world=mw
bpy.ops.wm.save_as_mainfile(filepath='/home/claude/anim/ual_sword.blend')
