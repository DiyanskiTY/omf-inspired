//! Fighters on screen, posed from sim state. The view never writes back to
//! the sim.
//!
//! Every fighter gets a simple box rig whose joints are posed each frame.
//! If its robot data names a rigged glTF model (`model:` in the robot RON),
//! the boxes are hidden and the box rig's joint rotations are copied onto
//! the model's bones, so every pose works on any model with the same bone
//! names (see docs/asset-contract.md).

use std::f32::consts::{FRAC_PI_2, PI};

use std::collections::HashMap;

use bevy::animation::graph::AnimationNodeIndex;
use bevy::camera::visibility::NoFrustumCulling;
use bevy::gltf::Gltf;
use bevy::prelude::*;
use sim::{Body, Fighter, FighterState, HitLanded, Limb, PlayerSlot, Robot, Swing, Team, Tempo};

use crate::content::Content;

pub struct RobotViewPlugin;

impl Plugin for RobotViewPlugin {
    fn build(&self, app: &mut App) {
        app.add_systems(Startup, make_assets).add_systems(
            Update,
            (
                build_rigs,
                bind_models,
                interpolate,
                pose,
                drive_models,
                animate_models,
                flash_on_hit,
                fade_flash,
            )
                .chain()
                .in_set(ViewSet),
        );
    }
}

/// Everything that positions fighters on screen. The camera runs after it.
#[derive(SystemSet, Debug, Clone, PartialEq, Eq, Hash)]
pub struct ViewSet;

#[derive(Resource)]
struct RobotAssets {
    torso: Handle<Mesh>,
    pelvis: Handle<Mesh>,
    head: Handle<Mesh>,
    visor: Handle<Mesh>,
    upper_limb: Handle<Mesh>,
    fist: Handle<Mesh>,
    leg: Handle<Mesh>,
    foot: Handle<Mesh>,
    shoulder: Handle<Mesh>,
    joint: Handle<Mesh>,
    dark: Handle<StandardMaterial>,
}

fn make_assets(
    mut commands: Commands,
    mut meshes: ResMut<Assets<Mesh>>,
    mut materials: ResMut<Assets<StandardMaterial>>,
) {
    commands.insert_resource(RobotAssets {
        torso: meshes.add(Cuboid::new(0.82, 0.62, 0.48)),
        pelvis: meshes.add(Cuboid::new(0.52, 0.24, 0.34)),
        head: meshes.add(Cuboid::new(0.34, 0.3, 0.34)),
        visor: meshes.add(Cuboid::new(0.28, 0.07, 0.04)),
        upper_limb: meshes.add(Cuboid::new(0.2, 0.62, 0.2)),
        fist: meshes.add(Cuboid::new(0.26, 0.26, 0.26)),
        leg: meshes.add(Cuboid::new(0.24, 0.86, 0.26)),
        foot: meshes.add(Cuboid::new(0.26, 0.12, 0.42)),
        shoulder: meshes.add(Sphere::new(0.17)),
        joint: meshes.add(Sphere::new(0.12)),
        dark: materials.add(StandardMaterial {
            base_color: Color::srgb(0.12, 0.12, 0.14),
            metallic: 0.8,
            perceptual_roughness: 0.45,
            ..default()
        }),
    });
}

/// Team colours: base plate and glowing accent.
fn team_colors(team: Team) -> (Color, LinearRgba) {
    match team.0 % 4 {
        0 => (
            Color::srgb(0.25, 0.42, 0.62),
            LinearRgba::rgb(0.2, 1.6, 4.0),
        ),
        1 => (
            Color::srgb(0.62, 0.22, 0.18),
            LinearRgba::rgb(4.0, 0.9, 0.2),
        ),
        2 => (Color::srgb(0.25, 0.55, 0.3), LinearRgba::rgb(0.4, 4.0, 0.6)),
        _ => (Color::srgb(0.55, 0.5, 0.2), LinearRgba::rgb(3.5, 3.0, 0.3)),
    }
}

/// Handles to the moving parts of one robot.
#[derive(Component)]
pub struct RobotRig {
    pose_root: Entity,
    torso: Entity,
    /// Left, right.
    arms: [Entity; 2],
    legs: [Entity; 2],
    plate: Handle<StandardMaterial>,
    base_emissive: LinearRgba,
    walk_phase: f32,
    flash: f32,
}

fn build_rigs(
    mut commands: Commands,
    new: Query<(Entity, &Team, &Body, &Robot), Added<Fighter>>,
    assets: Res<RobotAssets>,
    content: Res<Content>,
    asset_server: Res<AssetServer>,
    mut materials: ResMut<Assets<StandardMaterial>>,
) {
    for (e, team, body, robot) in &new {
        let (base, glow) = team_colors(*team);
        // Each robot gets its own plate material so it can flash on hit.
        let plate = materials.add(StandardMaterial {
            base_color: base,
            metallic: 0.6,
            perceptual_roughness: 0.35,
            ..default()
        });
        let accent = materials.add(StandardMaterial {
            base_color: Color::BLACK,
            emissive: glow,
            ..default()
        });

        let part = |mesh: &Handle<Mesh>, mat: &Handle<StandardMaterial>, at: Vec3| {
            (
                Mesh3d(mesh.clone()),
                MeshMaterial3d(mat.clone()),
                Transform::from_translation(at),
            )
        };

        let pose_root = commands
            .spawn((Transform::default(), Visibility::default()))
            .id();
        let torso = commands
            .spawn((Transform::from_xyz(0.0, 1.1, 0.0), Visibility::default()))
            .id();
        commands.entity(torso).with_children(|t| {
            t.spawn(part(&assets.torso, &plate, Vec3::new(0.0, 0.42, 0.0)));
            t.spawn(part(&assets.head, &plate, Vec3::new(0.0, 0.92, 0.02)));
            t.spawn(part(&assets.visor, &accent, Vec3::new(0.0, 0.95, 0.2)));
            // Chest light.
            t.spawn(part(&assets.visor, &accent, Vec3::new(0.0, 0.5, 0.245)));
        });

        let mut limb = |parent: Entity,
                        at: Vec3,
                        upper: &Handle<Mesh>,
                        len: f32,
                        end: Option<(&Handle<Mesh>, Vec3)>| {
            let pivot = commands
                .spawn((Transform::from_translation(at), Visibility::default()))
                .id();
            commands.entity(pivot).with_children(|p| {
                p.spawn(part(&assets.joint, &assets.dark, Vec3::ZERO));
                p.spawn(part(upper, &plate, Vec3::new(0.0, -len * 0.5, 0.0)));
                if let Some((mesh, offset)) = end {
                    p.spawn(part(mesh, &assets.dark, offset));
                }
            });
            commands.entity(parent).add_child(pivot);
            pivot
        };
        // The robot faces +Z, so its left side is +X.
        let arms = [
            limb(
                torso,
                Vec3::new(0.56, 0.62, 0.0),
                &assets.upper_limb,
                0.62,
                Some((&assets.fist, Vec3::new(0.0, -0.74, 0.0))),
            ),
            limb(
                torso,
                Vec3::new(-0.56, 0.62, 0.0),
                &assets.upper_limb,
                0.62,
                Some((&assets.fist, Vec3::new(0.0, -0.74, 0.0))),
            ),
        ];
        let legs = [
            limb(
                pose_root,
                Vec3::new(0.2, 1.0, 0.0),
                &assets.leg,
                0.86,
                Some((&assets.foot, Vec3::new(0.0, -0.94, 0.07))),
            ),
            limb(
                pose_root,
                Vec3::new(-0.2, 1.0, 0.0),
                &assets.leg,
                0.86,
                Some((&assets.foot, Vec3::new(0.0, -0.94, 0.07))),
            ),
        ];
        commands.entity(torso).with_children(|t| {
            t.spawn(part(
                &assets.shoulder,
                &assets.dark,
                Vec3::new(0.56, 0.62, 0.0),
            ));
            t.spawn(part(
                &assets.shoulder,
                &assets.dark,
                Vec3::new(-0.56, 0.62, 0.0),
            ));
        });
        commands.entity(pose_root).with_children(|r| {
            r.spawn(part(
                &assets.pelvis,
                &assets.dark,
                Vec3::new(0.0, 1.02, 0.0),
            ));
        });
        commands.entity(pose_root).add_child(torso);
        // A rigged model replaces the boxes; the box rig stays as the
        // (hidden) pose source.
        let model = robot
            .0
            .model
            .as_ref()
            .filter(|m| content.assets_dir.join(m).is_file());
        if let Some(path) = model {
            let root = commands
                .spawn((
                    WorldAssetRoot(
                        asset_server.load(GltfAssetLabel::Scene(0).from_asset(path.clone())),
                    ),
                    Transform::default(),
                    Visibility::default(),
                ))
                .id();
            commands.entity(e).add_child(root);
            commands.entity(pose_root).insert(Visibility::Hidden);
            // With an animation set, the model's own clips are played.
            let gltf = content
                .character(&robot.0.id)
                .anims
                .as_ref()
                .map(|_| asset_server.load::<Gltf>(path.clone()));
            commands.entity(e).insert(ModelPending {
                root,
                tint: model_tint(*team),
                gltf,
            });
        }
        commands.entity(e).add_child(pose_root).insert((
            Transform::from_translation(body.position)
                .with_rotation(Quat::from_rotation_y(body.facing)),
            Visibility::default(),
            RobotRig {
                pose_root,
                torso,
                arms,
                legs,
                plate,
                base_emissive: LinearRgba::BLACK,
                walk_phase: 0.0,
                flash: 0.0,
            },
        ));
    }
}

/// Light team tint multiplied over the model's own colours.
fn model_tint(team: Team) -> Color {
    match team.0 % 4 {
        0 => Color::srgb(0.85, 0.92, 1.0),
        1 => Color::srgb(1.0, 0.72, 0.68),
        2 => Color::srgb(0.75, 1.0, 0.8),
        _ => Color::srgb(1.0, 0.95, 0.7),
    }
}

/// A model that is still loading; bound to its bones once it has spawned.
#[derive(Component)]
struct ModelPending {
    root: Entity,
    tint: Color,
    /// Set when the model's animation clips are used (animation set given).
    gltf: Option<Handle<Gltf>>,
}

/// A model animated by its own clips, chosen from sim state each frame.
#[derive(Component)]
struct Animated {
    root: Entity,
    player: Entity,
    nodes: HashMap<String, (AnimationNodeIndex, Handle<AnimationClip>)>,
    /// What is playing: a key (state or move), its graph node and time.
    key: String,
    node: Option<AnimationNodeIndex>,
    time: f32,
    /// Seconds since `key` started.
    elapsed: f32,
    /// The previous clip fading out: node, its frozen time, fade left (s).
    fading: Option<(AnimationNodeIndex, f32, f32)>,
}

/// A spawned rigged model and the bones the pose drives.
#[derive(Component)]
struct SkinnedModel {
    root: Entity,
    bones: Vec<DrivenBone>,
}

struct DrivenBone {
    entity: Entity,
    role: BoneRole,
    /// Rest rotation relative to the parent bone.
    rest_local: Quat,
    rest_translation: Vec3,
    /// Parent's rest rotation in model space.
    parent_rest: Quat,
}

#[derive(Clone, Copy)]
enum BoneRole {
    Hips,
    Spine,
    UpperArm(usize),
    Thigh(usize),
    Shin(usize),
}

/// Bone names the pose drives: [left, right] where it applies.
const BONES: [(&str, BoneRole); 8] = [
    ("hips", BoneRole::Hips),
    ("spine", BoneRole::Spine),
    ("upper_arm.L", BoneRole::UpperArm(0)),
    ("upper_arm.R", BoneRole::UpperArm(1)),
    ("thigh.L", BoneRole::Thigh(0)),
    ("thigh.R", BoneRole::Thigh(1)),
    ("shin.L", BoneRole::Shin(0)),
    ("shin.R", BoneRole::Shin(1)),
];

/// Once a model has spawned: find its bones, record their rest pose and
/// give the fighter its own (tinted, flashable) copy of the material.
#[allow(clippy::too_many_arguments)] // Bevy system parameters
fn bind_models(
    mut commands: Commands,
    mut pending: Query<(Entity, &ModelPending, &mut RobotRig)>,
    (children, names, transforms, parents): (
        Query<&Children>,
        Query<&Name>,
        Query<&Transform>,
        Query<&ChildOf>,
    ),
    mesh_materials: Query<&MeshMaterial3d<StandardMaterial>>,
    mut materials: ResMut<Assets<StandardMaterial>>,
    players: Query<(), With<AnimationPlayer>>,
    gltfs: Res<Assets<Gltf>>,
    mut graphs: ResMut<Assets<AnimationGraph>>,
) {
    for (e, p, mut rig) in &mut pending {
        let mut all = Vec::new();
        let mut stack = vec![p.root];
        while let Some(x) = stack.pop() {
            if let Ok(c) = children.get(x) {
                all.extend(c.iter());
                stack.extend(c.iter());
            }
        }
        let find = |n: &str| {
            all.iter()
                .copied()
                .find(|x| names.get(*x).is_ok_and(|nm| nm.as_str() == n))
        };
        let meshes: Vec<Entity> = all
            .iter()
            .copied()
            .filter(|x| mesh_materials.contains(*x))
            .collect();
        if meshes.is_empty() {
            continue; // not spawned yet
        }
        // Clip-animated model: build its animation graph.
        let mut animated = None;
        if let Some(handle) = &p.gltf {
            let (Some(gltf), Some(player)) = (
                gltfs.get(handle),
                all.iter().copied().find(|x| players.contains(*x)),
            ) else {
                continue; // still loading
            };
            let mut graph = AnimationGraph::new();
            let mut nodes = HashMap::new();
            for (name, clip) in &gltf.named_animations {
                let node = graph.add_clip(clip.clone(), 1.0, graph.root);
                nodes.insert(name.to_string(), (node, clip.clone()));
            }
            commands
                .entity(player)
                .insert(AnimationGraphHandle(graphs.add(graph)));
            animated = Some(Animated {
                root: p.root,
                player,
                nodes,
                key: String::new(),
                node: None,
                time: 0.0,
                elapsed: 0.0,
                fading: None,
            });
        } else if find("hips").is_none() {
            continue; // not spawned yet
        }
        // Rotation of `x` in the model root's space.
        let model_rot = |x: Entity| {
            let mut q = Quat::IDENTITY;
            let mut cur = x;
            while cur != p.root {
                q = transforms.get(cur).map_or(Quat::IDENTITY, |t| t.rotation) * q;
                cur = parents.get(cur).map_or(p.root, |c| c.parent());
            }
            q
        };
        let mut bones = Vec::new();
        for (name, role) in BONES.into_iter().filter(|_| p.gltf.is_none()) {
            let Some(entity) = find(name) else {
                warn!("model is missing bone {name}");
                continue;
            };
            let rest = transforms.get(entity).copied().unwrap_or_default();
            let parent = parents.get(entity).map_or(p.root, |c| c.parent());
            bones.push(DrivenBone {
                entity,
                role,
                rest_local: rest.rotation,
                rest_translation: rest.translation,
                parent_rest: model_rot(parent),
            });
        }
        // One material copy per fighter, so hit flashes stay on that fighter.
        let mut flash_material = None;
        for m in meshes {
            let Ok(handle) = mesh_materials.get(m) else {
                continue;
            };
            let Some(mut mat) = materials.get(&handle.0).cloned() else {
                continue;
            };
            mat.base_color = p.tint;
            let base_emissive = mat.emissive;
            let copy = materials.add(mat);
            commands
                .entity(m)
                .insert((MeshMaterial3d(copy.clone()), NoFrustumCulling));
            flash_material.get_or_insert((copy, base_emissive));
        }
        if let Some((copy, base)) = flash_material {
            rig.plate = copy;
            rig.base_emissive = base;
        }
        let mut ec = commands.entity(e);
        ec.remove::<ModelPending>();
        match animated {
            Some(a) => {
                ec.insert(a);
            }
            None => {
                ec.insert(SkinnedModel {
                    root: p.root,
                    bones,
                });
            }
        }
    }
}

/// How a clip's time follows the sim.
enum Timing {
    /// An attack: frames elapsed (fractional), startup, total frames.
    Move(f32, f32, f32),
    /// 0..1 through the used part.
    Progress(f32),
    /// Plays from the start at its speed, then stops on the last frame.
    Once,
    /// Repeats at this rate (negative = backwards).
    Loop(f32),
}

/// Picks the clip for what the fighter is doing.
fn pick_clip<'a>(
    state: &FighterState,
    body: &Body,
    robot: &sim::RobotDef,
    set: &'a sim::AnimSetDef,
    rules: &sim::MatchRules,
    sub: f32,
) -> Option<(String, &'a sim::ClipDef, Timing)> {
    let st = |k: &str, t: Timing| set.states.get(k).map(|d| (k.to_string(), d, t));
    let frac = |n: u16, of: u16| (n as f32 + sub) / of.max(1) as f32;
    match *state {
        FighterState::Attack { .. } => {
            let (mv, frame) = state.current_move(robot)?;
            let def = set.moves.get(&mv.id)?;
            let done = (frame - 1) as f32 + sub;
            Some((
                format!("move:{}", mv.id),
                def,
                Timing::Move(done, mv.startup as f32, mv.total_ticks() as f32),
            ))
        }
        FighterState::Free if !body.grounded => st("air", Timing::Loop(1.0)),
        FighterState::Free => {
            let v = Vec2::new(body.velocity.x, body.velocity.z);
            let speed = v.length();
            if speed < 0.3 {
                return st("idle", Timing::Loop(1.0));
            }
            let f = body.forward();
            let back = v.dot(Vec2::new(f.x, f.z)) < -0.3 * speed;
            let sign = if back { -1.0 } else { 1.0 };
            if speed < (set.walk_speed + set.run_speed) * 0.5 {
                st("walk", Timing::Loop(sign * speed / set.walk_speed.max(0.1)))
            } else {
                st("run", Timing::Loop(sign * speed / set.run_speed.max(0.1)))
            }
        }
        FighterState::Guard => st("guard", Timing::Once),
        FighterState::BlockStun { .. } => st("block_stun", Timing::Once),
        FighterState::GuardBroken { remaining } => st(
            "guard_broken",
            Timing::Progress(1.0 - frac(remaining, robot.guard.broken_ticks)),
        ),
        FighterState::Charging { .. } => st("charging", Timing::Once),
        FighterState::SkillCharging { .. } => st("skill_charging", Timing::Once),
        FighterState::Pursuit { frame, .. } => st(
            "pursuit",
            Timing::Progress(frac(frame, robot.pursuit.map_or(20, |p| p.max_ticks))),
        ),
        FighterState::Dodge { frame, .. } => st(
            "dodge",
            Timing::Progress(frac(frame, robot.dodge.ticks + robot.dodge.recovery)),
        ),
        FighterState::FloorRoll { frame, .. } => st(
            "dodge",
            Timing::Progress(frac(
                frame,
                robot.floor_roll.ticks + robot.floor_roll.recovery,
            )),
        ),
        FighterState::HitStun { .. } => st("hit_stun", Timing::Once),
        FighterState::Launched { .. } => st("launched", Timing::Once),
        FighterState::Knockdown { .. } => st("knockdown", Timing::Once),
        FighterState::GetUp { remaining } => st(
            "get_up",
            Timing::Progress(1.0 - frac(remaining, robot.getup_ticks)),
        ),
        FighterState::KnockedOut { .. } => st("knocked_out", Timing::Once),
        FighterState::Burst { frame } => {
            st("burst", Timing::Progress(frac(frame, rules.burst_ticks)))
        }
    }
}

/// Plays the clip for each fighter's state, timed from the sim.
#[allow(clippy::too_many_arguments)] // Bevy system parameters
fn animate_models(
    mut models: Query<(&Body, &FighterState, &Robot, &mut Animated)>,
    mut players: Query<&mut AnimationPlayer>,
    mut roots: Query<&mut Transform, Without<RobotRig>>,
    clips: Res<Assets<AnimationClip>>,
    content: Res<Content>,
    rules: Res<sim::MatchRules>,
    time: Res<Time>,
    fixed: Res<Time<Fixed>>,
) {
    let dt = time.delta_secs();
    let sub = fixed.overstep_fraction().clamp(0.0, 1.0);
    for (body, state, robot, mut anim) in &mut models {
        let Some(set) = content.character(&robot.0.id).anims.as_deref() else {
            continue;
        };
        let Some((key, def, timing)) =
            pick_clip(state, body, &robot.0, set, &rules, sub).or_else(|| {
                set.states
                    .get("idle")
                    .map(|d| ("idle".into(), d, Timing::Loop(1.0)))
            })
        else {
            continue;
        };
        let Some((node, clip)) = anim.nodes.get(&def.clip).cloned() else {
            continue;
        };
        let duration = clips.get(&clip).map_or(1.0, |c| c.duration());
        let start = def.start;
        let end = def.end.unwrap_or(duration).max(start + 0.01);
        let speed = def.speed.unwrap_or(1.0);

        if key != anim.key {
            // Crossfade from whatever was playing.
            if let Some(old) = anim.node
                && old != node
            {
                anim.fading = Some((old, anim.time, set.blend));
            }
            anim.key = key;
            anim.elapsed = 0.0;
            if let Timing::Loop(_) = timing {
                // Loops keep their phase when re-entered from the same clip.
                if anim.node != Some(node) {
                    anim.time = start;
                }
            }
        } else {
            anim.elapsed += dt;
        }

        let t = if let Some(h) = def.hold {
            h
        } else {
            match timing {
                Timing::Move(done, startup, total) => {
                    let hit = def.hit.unwrap_or((start + end) * 0.5);
                    if done <= startup {
                        start + (hit - start) * (done / startup.max(1.0))
                    } else {
                        hit + (end - hit) * ((done - startup) / (total - startup).max(1.0)).min(1.0)
                    }
                }
                Timing::Progress(p) => start + (end - start) * p.clamp(0.0, 1.0),
                Timing::Once => (start + anim.elapsed * speed).min(end),
                Timing::Loop(rate) => {
                    let len = end - start;
                    start + (anim.time - start + dt * rate * speed).rem_euclid(len)
                }
            }
        };
        anim.node = Some(node);
        anim.time = t;

        let Ok(mut player) = players.get_mut(anim.player) else {
            continue;
        };
        let mut w = 1.0;
        if let Some((old, old_t, left)) = anim.fading {
            let left = left - dt;
            if left <= 0.0 || set.blend <= 0.0 {
                player.stop(old);
                anim.fading = None;
            } else {
                w = 1.0 - left / set.blend;
                player.play(old).pause().seek_to(old_t).set_weight(1.0 - w);
                anim.fading = Some((old, old_t, left));
            }
        }
        player.play(node).pause().seek_to(t).set_weight(w);

        // The roll clip rolls forward: face the dodge direction while rolling.
        if let Ok(mut tr) = roots.get_mut(anim.root) {
            tr.rotation = match *state {
                FighterState::Dodge { direction, .. }
                | FighterState::FloorRoll { direction, .. }
                    if direction.length_squared() > 0.01 =>
                {
                    // Yaw of the roll direction, relative to the fighter.
                    Quat::from_rotation_y(direction.x.atan2(direction.y) - body.facing)
                }
                _ => Quat::IDENTITY,
            };
            tr.translation = Vec3::ZERO;
        }
    }
}

/// Copies the box rig's joint rotations onto the model's bones.
fn drive_models(
    models: Query<(&RobotRig, &SkinnedModel)>,
    mut tf: Query<&mut Transform, Without<RobotRig>>,
) {
    for (rig, model) in &models {
        let get = |e: Entity| tf.get(e).copied().unwrap_or_default();
        let root = get(rig.pose_root);
        let torso = get(rig.torso);
        let arms = rig.arms.map(get);
        let legs = rig.legs.map(get);
        if let Ok(mut t) = tf.get_mut(model.root) {
            // Whole-body tilt, spin and lift.
            *t = root;
        }
        // The box torso dips for crouches; the model drops its hips and
        // bends its knees so the feet stay on the floor.
        let drop = (torso.translation.y - TORSO_HEIGHT).min(0.0);
        let crouch = (1.0 - (-drop / LEG_LENGTH).min(1.0)).acos();
        for b in &model.bones {
            let (d, offset) = match b.role {
                BoneRole::Hips => (Quat::IDENTITY, Vec3::Y * drop),
                BoneRole::Spine => (torso.rotation, Vec3::ZERO),
                BoneRole::UpperArm(i) => (arms[i].rotation, Vec3::ZERO),
                BoneRole::Thigh(i) => (
                    legs[i].rotation * Quat::from_rotation_x(-crouch),
                    Vec3::ZERO,
                ),
                BoneRole::Shin(i) => {
                    // Bend the knee when the thigh swings forward.
                    let dir = legs[i].rotation * Vec3::NEG_Y;
                    let swing = dir.z.atan2(-dir.y).max(0.0);
                    (
                        Quat::from_rotation_x(2.0 * crouch + swing * 0.7),
                        Vec3::ZERO,
                    )
                }
            };
            if let Ok(mut t) = tf.get_mut(b.entity) {
                let p = b.parent_rest;
                t.rotation = p.inverse() * d * p * b.rest_local;
                t.translation = b.rest_translation + p.inverse() * offset;
            }
        }
    }
}

/// Box rig torso pivot height and the model's hip-to-ankle length (metres).
const TORSO_HEIGHT: f32 = 1.1;
const LEG_LENGTH: f32 = 0.9;

/// Places each fighter between its previous and current sim positions.
fn interpolate(
    mut q: Query<(&Body, &FighterState, Option<&Tempo>, &mut Transform)>,
    fixed: Res<Time<Fixed>>,
    time: Res<Time>,
) {
    let a = fixed.overstep_fraction().clamp(0.0, 1.0);
    for (body, state, tempo, mut t) in &mut q {
        t.translation = body.prev_position.lerp(body.position, a);
        // Shake whoever is frozen by a hit they took.
        if tempo.is_some_and(|tp| tp.hitstop > 0) && state.is_reeling() {
            let s = (time.elapsed_secs() * 90.0).sin() * 0.05;
            t.translation += Vec3::new(s, 0.0, -s * 0.5);
        }
        let from = Quat::from_rotation_y(body.prev_facing);
        let to = Quat::from_rotation_y(body.facing);
        t.rotation = from.slerp(to, a);
    }
}

#[derive(Clone, Copy)]
struct Pose {
    root_tilt: f32,
    /// Whole-body spin about Y (applied directly, not smoothed).
    root_spin: f32,
    root_lift: f32,
    torso_pitch: f32,
    torso_yaw: f32,
    torso_drop: f32,
    /// Rotation about X for [left arm, right arm, left leg, right leg].
    /// Negative swings the limb forward.
    limbs: [f32; 4],
    /// Rotation about Z (sideways spread) for the same limbs.
    spread: [f32; 4],
}

impl Default for Pose {
    fn default() -> Self {
        Self {
            root_tilt: 0.0,
            root_spin: 0.0,
            root_lift: 0.0,
            torso_pitch: 0.0,
            torso_yaw: 0.0,
            torso_drop: 0.0,
            limbs: [-0.35, -0.35, 0.0, 0.0],
            spread: [0.12, -0.12, 0.0, 0.0],
        }
    }
}

fn limb_index(l: Limb) -> usize {
    match l {
        Limb::LeftArm => 0,
        Limb::RightArm => 1,
        Limb::LeftLeg => 2,
        Limb::RightLeg => 3,
    }
}

fn target_pose(
    body: &Body,
    state: &FighterState,
    robot: &sim::RobotDef,
    phase: f32,
    t: f32,
) -> (Pose, f32) {
    let mut p = Pose::default();
    let mut speed = 14.0;
    match *state {
        FighterState::Free if !body.grounded => {
            p.limbs = [-1.1, -1.1, -0.9, -0.3];
            p.torso_pitch = 0.1;
        }
        FighterState::Free => {
            let moving = Vec2::new(body.velocity.x, body.velocity.z).length() > 0.3;
            if moving {
                let s = phase.sin();
                p.limbs = [-0.35 + s * 0.5, -0.35 - s * 0.5, -s * 0.65, s * 0.65];
                p.torso_pitch = 0.12;
                p.torso_drop = phase.cos().abs() * -0.05;
            } else {
                p.torso_drop = (t * 2.0).sin() * 0.015;
                p.limbs = [-0.55, -0.45, -0.1, 0.12];
            }
        }
        FighterState::Attack { .. } => {
            let (mv, frame) = state.current_move(robot).expect("attack has a move");
            let i = limb_index(mv.limb);
            let is_arm = i < 2;
            // (wind-up angle, strike angle) about X; negative = forward/up.
            let (windup, strike) = match (mv.swing, is_arm) {
                (Swing::Thrust, true) => (0.5, -FRAC_PI_2 - 0.05),
                (Swing::Thrust, false) => (0.3, -1.3),
                (Swing::Rising, _) => (0.5, -2.7),
                (Swing::Slam, true) => (-2.9, -0.9),
                (Swing::Slam, false) => (-1.9, -0.6),
                (Swing::Sweep, _) => (0.4, -1.35),
                (Swing::Spiral, _) => (0.6, -2.9),
            };
            let f = frame as f32;
            let s = (mv.startup as f32).max(1.0);
            let act = (mv.startup + mv.active) as f32;
            let rest = p.limbs[i];
            p.limbs = [-0.6, -0.6, -0.1, 0.1];
            p.limbs[i] = if f <= s {
                rest + (windup - rest) * (f / s)
            } else if f <= act {
                strike
            } else {
                let k = (f - act) / mv.recovery.max(1) as f32;
                strike + (rest - strike) * k
            };
            let power = if f <= s {
                0.0
            } else if f <= act {
                1.0
            } else {
                1.0 - (f - act) / mv.recovery.max(1) as f32
            };
            let side = if i.is_multiple_of(2) { 1.0 } else { -1.0 };
            match mv.swing {
                Swing::Thrust if is_arm => {
                    p.torso_yaw = -side * 0.4 * power;
                    p.torso_pitch = 0.15 * power;
                }
                Swing::Thrust => p.torso_pitch = -0.25 * power,
                Swing::Rising => {
                    p.torso_pitch = -0.3 * power;
                    p.torso_drop = -0.2 * (1.0 - power);
                }
                Swing::Slam => {
                    p.torso_pitch = if f <= s { -0.25 } else { 0.4 * power };
                    if is_arm {
                        // Two-handed overhead.
                        p.limbs[1 - i] = p.limbs[i];
                    }
                }
                Swing::Sweep => {
                    p.torso_drop = -0.35;
                    p.torso_yaw = side * 0.9 * power;
                    p.spread[i] = side * 0.6 * power;
                }
                Swing::Spiral => {
                    // Crouch on startup, then spin upward with the fist raised.
                    if f <= s {
                        p.torso_drop = -0.3 * (f / s);
                    } else if f <= act {
                        let k = (f - s) / (act - s).max(1.0);
                        p.root_spin = k * std::f32::consts::TAU * mv.hits.min(3) as f32 * 0.67;
                        if is_arm {
                            p.limbs[1 - i] = -1.2;
                            p.limbs[2] = -0.6;
                            p.limbs[3] = 0.4;
                        } else {
                            // Spinning kick: arms out for balance.
                            p.spread[0] = 0.9;
                            p.spread[1] = -0.9;
                        }
                        p.torso_pitch = -0.2;
                    }
                }
            }
            if mv.armor && f <= act {
                p.torso_drop -= 0.08;
            }
            speed = 30.0;
        }
        FighterState::Guard | FighterState::BlockStun { .. } => {
            p.limbs = [-1.9, -1.9, -0.25, 0.2];
            p.spread = [-0.55, 0.55, 0.05, -0.05];
            p.torso_pitch = if matches!(state, FighterState::BlockStun { .. }) {
                -0.2
            } else {
                0.12
            };
            p.torso_drop = -0.08;
            speed = 28.0;
        }
        FighterState::GuardBroken { .. } => {
            p.limbs = [0.9, 0.8, 0.2, -0.3];
            p.spread = [0.7, -0.7, 0.1, -0.1];
            p.torso_pitch = -0.55;
            speed = 25.0;
        }
        FighterState::Charging { ticks } => {
            let k = (ticks as f32 / robot.charge_ticks.max(1) as f32).min(1.0);
            p.limbs = [-0.9, 0.6 + 0.6 * k, -0.4, 0.3];
            p.torso_yaw = 0.5 * k;
            p.torso_drop = -0.15 * k;
            p.torso_pitch = 0.1;
            speed = 18.0;
        }
        FighterState::SkillCharging { ticks, .. } => {
            // Iai stance: low, blade arm drawn back, building up.
            let k = (ticks as f32 / robot.skill_hold_ticks.max(1) as f32).min(1.0);
            p.limbs = [-1.0, 0.7 + 0.5 * k, -0.5, 0.35];
            p.torso_yaw = 0.6 * k;
            p.torso_drop = -0.12 - 0.12 * k;
            p.torso_pitch = 0.2;
            speed = 22.0;
        }
        FighterState::Burst { frame } => {
            // Break-out: flare arms and legs outwards.
            let k = (frame as f32 / 6.0).min(1.0);
            p.limbs = [-1.6 * k, -1.6 * k, -0.3, 0.3];
            p.spread = [1.3 * k, -1.3 * k, 0.35, -0.35];
            p.torso_pitch = -0.35 * k;
            speed = 30.0;
        }
        FighterState::Pursuit { .. } => {
            // Combat dash after a launched target: lean in, blade forward.
            p.limbs = [0.4, -1.4, -0.8, 0.5];
            p.torso_pitch = 0.5;
            p.torso_drop = -0.1;
            speed = 30.0;
        }
        FighterState::Dodge { frame, .. } | FighterState::FloorRoll { frame, .. } => {
            let moving = frame <= robot.dodge.ticks;
            p.torso_drop = if moving { -0.35 } else { -0.1 };
            p.torso_pitch = if moving { 0.6 } else { 0.15 };
            p.limbs = [0.3, 0.3, -0.9, 0.4];
            speed = 24.0;
        }
        FighterState::HitStun { .. } => {
            p.torso_pitch = -0.4;
            p.limbs = [0.5, 0.4, 0.15, -0.1];
            speed = 30.0;
        }
        FighterState::Launched { .. } => {
            p.root_tilt = -1.0;
            p.root_lift = 0.4;
            p.limbs = [-2.4, -2.2, -0.4, -0.7];
            speed = 10.0;
        }
        FighterState::Knockdown { .. } | FighterState::KnockedOut { .. } => {
            p.root_tilt = -FRAC_PI_2;
            p.root_lift = 0.28;
            p.limbs = [-2.8, -2.9, 0.1, -0.2];
            p.spread = [0.5, -0.5, 0.15, -0.15];
            speed = 12.0;
        }
        FighterState::GetUp { remaining } => {
            let left = remaining as f32 / robot.getup_ticks.max(1) as f32;
            p.root_tilt = -FRAC_PI_2 * left;
            p.root_lift = 0.28 * left;
            p.torso_pitch = 0.5 * left;
            p.limbs = [0.5, 0.5, -1.2 * left, -left];
            speed = 20.0;
        }
    }
    (p, speed)
}

fn pose(
    mut rigs: Query<(&mut RobotRig, &Body, &FighterState, &Robot)>,
    mut parts: Query<&mut Transform, Without<RobotRig>>,
    time: Res<Time>,
) {
    let dt = time.delta_secs();
    let t = time.elapsed_secs();
    for (mut rig, body, state, robot) in &mut rigs {
        let ground_speed = Vec2::new(body.velocity.x, body.velocity.z).length();
        rig.walk_phase = (rig.walk_phase + ground_speed * dt * 2.2) % (2.0 * PI);
        let (p, speed) = target_pose(body, state, &robot.0, rig.walk_phase, t);
        let k = 1.0 - (-speed * dt).exp();

        let spinning = p.root_spin != 0.0;
        if spinning && let Ok(mut tr) = parts.get_mut(rig.pose_root) {
            // Spins are too fast to smooth; set them directly.
            tr.rotation = Quat::from_rotation_y(p.root_spin) * Quat::from_rotation_x(p.root_tilt);
        }
        let mut set = |e: Entity, rot: Quat, pos: Option<Vec3>| {
            if let Ok(mut tr) = parts.get_mut(e) {
                tr.rotation = tr.rotation.slerp(rot, k);
                if let Some(pos) = pos {
                    tr.translation = tr.translation.lerp(pos, k);
                }
            }
        };
        if !spinning {
            set(
                rig.pose_root,
                Quat::from_rotation_x(p.root_tilt),
                Some(Vec3::Y * p.root_lift),
            );
        }
        set(
            rig.torso,
            Quat::from_rotation_y(p.torso_yaw) * Quat::from_rotation_x(p.torso_pitch),
            Some(Vec3::new(0.0, 1.1 + p.torso_drop, 0.0)),
        );
        let ids = [rig.arms[0], rig.arms[1], rig.legs[0], rig.legs[1]];
        for (i, e) in ids.into_iter().enumerate() {
            set(
                e,
                Quat::from_rotation_z(p.spread[i]) * Quat::from_rotation_x(p.limbs[i]),
                None,
            );
        }
    }
}

fn flash_on_hit(mut hits: MessageReader<HitLanded>, mut rigs: Query<(&PlayerSlot, &mut RobotRig)>) {
    for hit in hits.read() {
        for (slot, mut rig) in &mut rigs {
            if *slot == hit.defender && !hit.blocked {
                rig.flash = if hit.armored { 0.5 } else { 1.0 };
            }
        }
    }
}

fn fade_flash(
    mut rigs: Query<&mut RobotRig>,
    mut materials: ResMut<Assets<StandardMaterial>>,
    time: Res<Time>,
) {
    for mut rig in &mut rigs {
        if rig.flash <= 0.0 {
            continue;
        }
        rig.flash = (rig.flash - time.delta_secs() * 6.0).max(0.0);
        if let Some(mut m) = materials.get_mut(&rig.plate) {
            let f = rig.flash * rig.flash;
            m.emissive = rig.base_emissive + LinearRgba::rgb(6.0, 6.0, 6.0) * f;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The fallback pose code handles every move of every roster character on
    /// every frame (it once indexed out of range for spinning leg moves).
    #[test]
    fn every_move_poses_on_every_frame() {
        let content = crate::content::Content::load().expect("content loads");
        for c in &content.roster {
            let robot = &c.robot;
            for (n, mv) in robot.moves.iter().enumerate() {
                for frame in 1..=mv.total_ticks() + 1 {
                    let state = FighterState::Attack {
                        move_index: n as u8,
                        frame,
                        hit_mask: 0,
                        connected: false,
                        chained: false,
                        suspended: false,
                        hit_frame: 0,
                        struck: 0,
                    };
                    let (pose, _) =
                        target_pose(&Body::at(Vec3::ZERO, 0.0), &state, robot, 0.0, 0.0);
                    assert!(
                        pose.limbs.iter().all(|a| a.is_finite()),
                        "{} {}",
                        robot.id,
                        mv.id
                    );
                }
            }
        }
    }
}
