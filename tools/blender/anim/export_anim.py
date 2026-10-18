import bpy, os
KEEP=['Sword_Idle','Idle_Loop','Walk_Loop','Jog_Fwd_Loop','Sprint_Loop','Jump_Start','Jump_Loop','Jump_Land',
 'NinjaJump_Start','NinjaJump_Idle_Loop','NinjaJump_Land','Roll','Hit_Chest','Hit_Head','Hit_Knockback','Death01',
 'LayToIdle','Idle_Shield_Break','Sword_Block','Sword_Regular_A','Sword_Regular_B','Sword_Regular_C',
 'Sword_Attack','Sword_Dash','Sword_Heavy_Combo','Sword_Regular_Combo','OverhandThrow','Shield_OneShot','Melee_Hook','Spell_Simple_Shoot']
bpy.ops.wm.open_mainfile(filepath='/home/claude/anim/ninja_ual.blend')
for a in list(bpy.data.actions):
    if a.name not in KEEP: bpy.data.actions.remove(a)
missing=[k for k in KEEP if k not in bpy.data.actions]; print('missing',missing)
for im in bpy.data.images:
    if im.size[0]>2048: im.scale(2048,2048) if 'Image_1' in im.name else im.scale(1024,1024)
arm=bpy.data.objects['Armature']
arm.animation_data.action=bpy.data.actions['Sword_Idle']
if bpy.data.actions['Sword_Idle'].slots: arm.animation_data.action_slot=bpy.data.actions['Sword_Idle'].slots[0]
bpy.ops.export_scene.gltf(filepath='/home/claude/anim/striker.glb', export_format='GLB', export_yup=True,
    export_skins=True, export_animations=True, export_animation_mode='ACTIONS', export_apply=False,
    export_force_sampling=True, export_optimize_animation_size=True, export_image_format='AUTO')
