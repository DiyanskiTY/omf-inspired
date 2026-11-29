import bpy, os
IN = os.environ.get('IN', '/home/claude/anim/ninja_custom.blend')   # from qanim.py
OUT = os.environ.get('OUT', '/home/claude/anim/striker.glb')
KEEP=['Sword_Idle','Idle_Loop','Walk_Loop','Jog_Fwd_Loop','Sprint_Loop','Jump_Start','Jump_Loop','Jump_Land',
 'NinjaJump_Start','NinjaJump_Idle_Loop','NinjaJump_Land','Roll','Hit_Chest','Hit_Head','Hit_Knockback','Death01',
 'LayToIdle','Idle_Shield_Break','Sword_Block','Sword_Regular_A','Sword_Regular_B','Sword_Regular_C',
 'Sword_Attack','Sword_Dash','Sword_Heavy_Combo','Sword_Regular_Combo','OverhandThrow','Shield_OneShot','Melee_Hook','Spell_Simple_Shoot',
 'Q_RisingBlade','Q_RisingSpin']  # custom clips (qanim.py)
IDLE = 'Sword_Idle'
if os.environ.get('KEEPSET') == 'vex':  # Vex: vex.py -> qanim.py CLIPSET=vex
    KEEP = ['MC_FightIdle', 'Walk_Loop', 'Jog_Fwd_Loop', 'Jump_Loop', 'NinjaJump_Start', 'Roll',
            'Hit_Chest', 'Hit_Knockback', 'Death01', 'LayToIdle', 'Idle_Shield_Break', 'Shield_OneShot',
            'Punch_Jab', 'Punch_Cross', 'Melee_Hook', 'Sword_Regular_A', 'Sword_Regular_B', 'Sword_Attack',
            'Sword_Dash', 'Shield_Dash', 'MC_FrontKick', 'MC_Roundhouse',
            'Vex_Knee', 'Vex_DoublePalm', 'Vex_Palm', 'Vex_Dash', 'Vex_Guard']
    IDLE = 'MC_FightIdle'
bpy.ops.wm.open_mainfile(filepath=IN)
for a in list(bpy.data.actions):
    if a.name not in KEEP: bpy.data.actions.remove(a)
missing=[k for k in KEEP if k not in bpy.data.actions]; print('missing',missing)
for im in bpy.data.images:
    if im.size[0]>2048: im.scale(2048,2048) if 'Image_1' in im.name else im.scale(1024,1024)
# The game's Bevy build reads PNG, not JPEG: swap every JPEG texture for a PNG copy.
import tempfile
tmp = tempfile.mkdtemp()
for im in list(bpy.data.images):
    if im.size[0] == 0 or im.file_format == 'PNG':
        continue
    if im.colorspace_settings.name != 'sRGB' and im.size[0] > 1024:
        im.scale(1024, 1024)   # normal / metal-rough maps: half size is plenty
    w, h = im.size
    png = bpy.data.images.new(im.name + '_png', w, h, alpha=False)
    png.colorspace_settings.name = im.colorspace_settings.name
    png.pixels.foreach_set(__import__('numpy').array(im.pixels[:], dtype='float32'))
    png.filepath_raw = os.path.join(tmp, im.name + '.png'); png.file_format = 'PNG'
    png.save(); png.pack()
    im.user_remap(png)
arm=bpy.data.objects['Armature']
arm.animation_data.action=bpy.data.actions[IDLE]
if bpy.data.actions[IDLE].slots: arm.animation_data.action_slot=bpy.data.actions[IDLE].slots[0]
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_yup=True,
    export_skins=True, export_animations=True, export_animation_mode='ACTIONS', export_apply=False,
    export_force_sampling=True, export_optimize_animation_size=True, export_image_format='AUTO')
