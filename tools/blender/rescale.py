import os
D=os.environ.get('MODEL_DIR','.')  # working folder with src.glb
import bpy
bpy.ops.wm.open_mainfile(filepath=os.path.join(D,'shrunk.blend'))
ob=bpy.data.objects['Striker']
s=2.1/2.37
ob.scale=(s,s,s)
bpy.context.view_layer.objects.active=ob; ob.select_set(True)
bpy.ops.object.transform_apply(scale=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(D,'sized.blend'))
