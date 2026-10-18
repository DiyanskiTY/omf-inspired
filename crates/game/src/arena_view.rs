//! Visuals for the arena: floor, walls, lights and a backdrop. Placeholder
//! primitives; the walkable bounds come from the same `ArenaDef` the sim uses.

use bevy::light::{CascadeShadowConfigBuilder, NotShadowCaster};
use bevy::prelude::*;

use crate::content::Content;

pub struct ArenaViewPlugin;

impl Plugin for ArenaViewPlugin {
    fn build(&self, app: &mut App) {
        app.insert_resource(ClearColor(Color::srgb(0.05, 0.06, 0.09)))
            .insert_resource(GlobalAmbientLight {
                color: Color::srgb(0.6, 0.65, 0.8),
                brightness: 250.0,
                ..default()
            })
            .add_systems(Startup, spawn_arena)
            .add_systems(Update, pulse_lights);
    }
}

#[derive(Component)]
struct Pulse {
    base: f32,
    phase: f32,
}

fn spawn_arena(
    mut commands: Commands,
    content: Res<Content>,
    mut meshes: ResMut<Assets<Mesh>>,
    mut materials: ResMut<Assets<StandardMaterial>>,
) {
    let (hx, hz) = content.arena.half_extents;
    let metal = |c: Color, rough: f32| StandardMaterial {
        base_color: c,
        metallic: 0.7,
        perceptual_roughness: rough,
        ..default()
    };
    let tile_a = materials.add(metal(Color::srgb(0.17, 0.18, 0.2), 0.55));
    let tile_b = materials.add(metal(Color::srgb(0.13, 0.135, 0.15), 0.7));
    let wall = materials.add(metal(Color::srgb(0.22, 0.22, 0.24), 0.5));
    let ground = materials.add(metal(Color::srgb(0.06, 0.065, 0.075), 0.9));
    let glow_orange = materials.add(StandardMaterial {
        base_color: Color::BLACK,
        emissive: LinearRgba::rgb(6.0, 2.2, 0.3),
        ..default()
    });
    let glow_blue = materials.add(StandardMaterial {
        base_color: Color::BLACK,
        emissive: LinearRgba::rgb(0.3, 1.2, 3.0),
        ..default()
    });
    let tower = materials.add(metal(Color::srgb(0.09, 0.095, 0.11), 0.8));

    // Outer ground so the arena doesn't float in a void.
    commands.spawn((
        Mesh3d(meshes.add(Plane3d::default().mesh().size(220.0, 220.0))),
        MeshMaterial3d(ground),
        Transform::from_xyz(0.0, -0.3, 0.0),
    ));
    // Raised platform.
    commands.spawn((
        Mesh3d(meshes.add(Cuboid::new(hx * 2.0 + 2.0, 0.3, hz * 2.0 + 2.0))),
        MeshMaterial3d(wall.clone()),
        Transform::from_xyz(0.0, -0.17, 0.0),
    ));

    // Floor tiles, 2 m, checkered.
    let tile = 2.0;
    let tile_mesh = meshes.add(Cuboid::new(tile - 0.05, 0.04, tile - 0.05));
    let nx = (hx * 2.0 / tile).round() as i32;
    let nz = (hz * 2.0 / tile).round() as i32;
    for ix in 0..nx {
        for iz in 0..nz {
            let x = -hx + tile * (ix as f32 + 0.5);
            let z = -hz + tile * (iz as f32 + 0.5);
            let m = if (ix + iz) % 2 == 0 { &tile_a } else { &tile_b };
            commands.spawn((
                Mesh3d(tile_mesh.clone()),
                MeshMaterial3d(m.clone()),
                Transform::from_xyz(x, -0.02, z),
            ));
        }
    }
    // Centre ring marking.
    commands.spawn((
        Mesh3d(meshes.add(Annulus::new(2.9, 3.0).mesh().resolution(64))),
        MeshMaterial3d(glow_blue.clone()),
        Transform::from_xyz(0.0, 0.005, 0.0)
            .with_rotation(Quat::from_rotation_x(-std::f32::consts::FRAC_PI_2)),
        NotShadowCaster,
    ));

    // Low walls with a glowing top strip, just outside the walkable bounds.
    let (wall_h, wall_t) = (0.9, 0.4);
    for (size, pos) in [
        (
            Vec3::new(hx * 2.0 + wall_t * 2.0, wall_h, wall_t),
            Vec3::new(0.0, wall_h / 2.0, hz + wall_t / 2.0),
        ),
        (
            Vec3::new(hx * 2.0 + wall_t * 2.0, wall_h, wall_t),
            Vec3::new(0.0, wall_h / 2.0, -hz - wall_t / 2.0),
        ),
        (
            Vec3::new(wall_t, wall_h, hz * 2.0),
            Vec3::new(hx + wall_t / 2.0, wall_h / 2.0, 0.0),
        ),
        (
            Vec3::new(wall_t, wall_h, hz * 2.0),
            Vec3::new(-hx - wall_t / 2.0, wall_h / 2.0, 0.0),
        ),
    ] {
        commands.spawn((
            Mesh3d(meshes.add(Cuboid::from_size(size))),
            MeshMaterial3d(wall.clone()),
            Transform::from_translation(pos),
        ));
        commands.spawn((
            Mesh3d(meshes.add(Cuboid::from_size(
                Vec3::new(size.x, 0.06, size.z) * Vec3::new(1.0, 1.0, 1.0),
            ))),
            MeshMaterial3d(glow_orange.clone()),
            Transform::from_translation(pos + Vec3::Y * (wall_h / 2.0 + 0.03)),
            NotShadowCaster,
        ));
    }

    // Corner pylons with lights.
    let pylon = meshes.add(Cylinder::new(0.45, 7.0));
    let ring = meshes.add(Cylinder::new(0.5, 0.25));
    for (i, (sx, sz)) in [(1.0, 1.0), (-1.0, 1.0), (1.0, -1.0), (-1.0, -1.0)]
        .into_iter()
        .enumerate()
    {
        let p = Vec3::new(sx * (hx + 1.2), 0.0, sz * (hz + 1.2));
        commands.spawn((
            Mesh3d(pylon.clone()),
            MeshMaterial3d(wall.clone()),
            Transform::from_translation(p + Vec3::Y * 3.5),
        ));
        commands.spawn((
            Mesh3d(ring.clone()),
            MeshMaterial3d(glow_orange.clone()),
            Transform::from_translation(p + Vec3::Y * 6.2),
            NotShadowCaster,
        ));
        commands.spawn((
            PointLight {
                color: Color::srgb(1.0, 0.6, 0.3),
                intensity: 600_000.0,
                range: 30.0,
                ..default()
            },
            Pulse {
                base: 600_000.0,
                phase: i as f32 * 1.7,
            },
            Transform::from_translation(p + Vec3::Y * 5.8 - Vec3::new(sx, 0.0, sz) * 1.0),
        ));
    }

    // Backdrop: a ring of tall structures with lit window strips.
    let mut seed = 0x9E37_79B9u32;
    let mut rand = move || {
        seed ^= seed << 13;
        seed ^= seed >> 17;
        seed ^= seed << 5;
        (seed % 10_000) as f32 / 10_000.0
    };
    for i in 0..28 {
        let a = i as f32 / 28.0 * std::f32::consts::TAU + rand() * 0.1;
        let r = 42.0 + rand() * 25.0;
        let h = 10.0 + rand() * 30.0;
        let w = 5.0 + rand() * 7.0;
        let pos = Vec3::new(a.sin() * r, h / 2.0 - 0.3, a.cos() * r);
        let rot = Quat::from_rotation_y(a);
        commands.spawn((
            Mesh3d(meshes.add(Cuboid::new(w, h, w))),
            MeshMaterial3d(tower.clone()),
            Transform::from_translation(pos).with_rotation(rot),
            NotShadowCaster,
        ));
        let strips = (h / 4.0) as i32;
        for s in 0..strips {
            if rand() < 0.45 {
                continue;
            }
            let y = 2.0 + s as f32 * 4.0 - h / 2.0;
            let inward = -Vec3::new(a.sin(), 0.0, a.cos()) * (w / 2.0 + 0.02);
            commands.spawn((
                Mesh3d(meshes.add(Cuboid::new(w * 0.8, 0.25, 0.05))),
                MeshMaterial3d(if rand() < 0.7 {
                    glow_blue.clone()
                } else {
                    glow_orange.clone()
                }),
                Transform::from_translation(pos + inward + Vec3::Y * y).with_rotation(rot),
                NotShadowCaster,
            ));
        }
    }

    // Key light.
    commands.spawn((
        DirectionalLight {
            illuminance: 9_000.0,
            shadow_maps_enabled: true,
            color: Color::srgb(0.85, 0.9, 1.0),
            ..default()
        },
        Transform::from_xyz(12.0, 25.0, -8.0).looking_at(Vec3::ZERO, Vec3::Y),
        CascadeShadowConfigBuilder {
            maximum_distance: 60.0,
            first_cascade_far_bound: 12.0,
            ..default()
        }
        .build(),
    ));
}

fn pulse_lights(mut q: Query<(&Pulse, &mut PointLight)>, time: Res<Time>) {
    let t = time.elapsed_secs();
    for (p, mut light) in &mut q {
        light.intensity = p.base * (0.85 + 0.15 * (t * 1.3 + p.phase).sin());
    }
}
