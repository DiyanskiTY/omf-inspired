import os
D=os.environ.get('MODEL_DIR','.')  # working folder with src.glb
import bpy
bpy.ops.wm.open_mainfile(filepath=os.path.join(D,'rigged.blend'))
for im in bpy.data.images:
    print(im.name, im.size[:], im.colorspace_settings.name)
bpy.data.images['Image_1'].scale(2048,2048); bpy.data.images['Image_0'].scale(1024,1024)
ob=bpy.data.objects['Striker']
m=ob.data.materials[0]
for n in m.node_tree.nodes:
    if n.type=='TEX_IMAGE': print('tex', n.image.name, [l.to_socket.name for o in n.outputs for l in o.links])
bpy.ops.export_scene.gltf(filepath=os.path.join(D,'striker.glb'), export_format='GLB', export_yup=True,
    export_skins=True, export_animations=False, export_apply=False, export_image_format='AUTO')
