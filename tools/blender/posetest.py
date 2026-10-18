import os
D=os.environ.get('MODEL_DIR','.')  # working folder with src.glb
import bpy, math, mathutils
bpy.ops.wm.open_mainfile(filepath=os.path.join(D,'rigged.blend'))
arm=bpy.data.objects['StrikerRig']
bpy.context.view_layer.objects.active=arm
bpy.ops.object.mode_set(mode='POSE')
def rot(name, axis, deg):
    pb=arm.pose.bones[name]
    # rotation in armature space about the bone head
    R=mathutils.Matrix.Rotation(math.radians(deg),4,axis)
    h=pb.head.copy()
    pb.matrix = mathutils.Matrix.Translation(h) @ R @ mathutils.Matrix.Translation(-h) @ pb.matrix
    bpy.context.view_layer.update()
rot('upper_arm.R','X',-90)   # sword arm forward

rot('upper_arm.L','X',40)
rot('thigh.L','X',-30); rot('shin.L','X',40)
rot('thigh.R','X',20)
rot('spine','Z',15)
rot('head','X',-15)
bpy.ops.object.mode_set(mode='OBJECT')
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(D,'posed.blend'))
