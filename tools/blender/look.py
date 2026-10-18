import os
D=os.environ.get('MODEL_DIR','.')  # working folder with src.glb
import bpy, sys, mathutils
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(D,'src.glb'))
for o in bpy.context.scene.objects:
    print(o.name, o.type, tuple(round(v,3) for v in o.dimensions), o.matrix_world.to_translation())
    if o.type=='MESH':
        ws=[o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
        print(' world min', [round(min(w[i] for w in ws),3) for i in range(3)], 'max',[round(max(w[i] for w in ws),3) for i in range(3)])
for im in bpy.data.images: print(im.name, im.size[:])
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(D,'src.blend'))
