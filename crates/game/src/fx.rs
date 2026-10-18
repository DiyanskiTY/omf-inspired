//! Hit sparks and flashes. Purely cosmetic, driven by `HitLanded`.

use bevy::light::NotShadowCaster;
use bevy::prelude::*;
use sim::{CombatNote, HitLanded, NoteKind, Projectile};

pub struct FxPlugin;

impl Plugin for FxPlugin {
    fn build(&self, app: &mut App) {
        app.add_systems(Startup, make_assets)
            .add_systems(Update, (spawn_sparks, note_flashes, animate_sparks).chain())
            .add_systems(Update, (dress_projectiles, place_projectiles).chain());
    }
}

#[derive(Resource)]
struct FxAssets {
    burst: Handle<Mesh>,
    shard: Handle<Mesh>,
    wave: Handle<Mesh>,
    wave_material: Handle<StandardMaterial>,
}

#[derive(Component)]
struct Spark {
    age: f32,
    life: f32,
    velocity: Vec3,
    grow: f32,
    material: Handle<StandardMaterial>,
    color: LinearRgba,
}

#[derive(Component)]
struct FlashLight {
    age: f32,
}

fn make_assets(
    mut commands: Commands,
    mut meshes: ResMut<Assets<Mesh>>,
    mut materials: ResMut<Assets<StandardMaterial>>,
) {
    commands.insert_resource(FxAssets {
        burst: meshes.add(Sphere::new(0.25).mesh().ico(2).unwrap()),
        shard: meshes.add(Cuboid::new(0.06, 0.06, 0.18)),
        // Sonic Blade: a thin, wide blade of light.
        wave: meshes.add(Cuboid::new(1.0, 0.08, 0.3)),
        wave_material: materials.add(StandardMaterial {
            base_color: Color::srgba(0.55, 0.95, 1.0, 0.95),
            emissive: LinearRgba::rgb(2.0, 7.0, 14.0),
            alpha_mode: AlphaMode::Add,
            unlit: true,
            ..default()
        }),
    });
}

/// Give new sim projectiles something to look at.
fn dress_projectiles(
    mut commands: Commands,
    new: Query<(Entity, &Projectile), Added<Projectile>>,
    assets: Res<FxAssets>,
) {
    for (e, p) in &new {
        commands.entity(e).insert((
            Mesh3d(assets.wave.clone()),
            MeshMaterial3d(assets.wave_material.clone()),
            NotShadowCaster,
            projectile_transform(p),
        ));
    }
}

fn place_projectiles(mut q: Query<(&Projectile, &mut Transform)>) {
    for (p, mut t) in &mut q {
        *t = projectile_transform(p);
    }
}

fn projectile_transform(p: &Projectile) -> Transform {
    let width = p.radius * 2.6;
    let mut t = Transform::from_translation(p.position).with_scale(Vec3::new(width, 1.0, 1.0));
    if p.velocity.length_squared() > 1e-4 {
        // Local +Z along the flight path, the blade lying flat across it.
        t.look_to(-p.velocity.normalize(), Vec3::Y);
    }
    t
}

/// A coloured shock sphere for parries, perfect dodges, bursts and bounces.
fn note_flashes(
    mut commands: Commands,
    mut notes: MessageReader<CombatNote>,
    assets: Res<FxAssets>,
    mut materials: ResMut<Assets<StandardMaterial>>,
) {
    for n in notes.read() {
        let (color, grow, life) = match n.kind {
            NoteKind::Parry => (LinearRgba::rgb(10.0, 12.0, 16.0), 6.0, 0.25),
            NoteKind::PerfectDodge => (LinearRgba::rgb(3.0, 10.0, 16.0), 9.0, 0.4),
            NoteKind::Burst => (LinearRgba::rgb(16.0, 12.0, 3.0), 18.0, 0.35),
            NoteKind::Tech => (LinearRgba::rgb(4.0, 4.0, 6.0), 4.0, 0.2),
            NoteKind::WallBounce | NoteKind::GroundBounce => {
                (LinearRgba::rgb(14.0, 5.0, 2.0), 7.0, 0.3)
            }
        };
        let material = materials.add(StandardMaterial {
            base_color: Color::BLACK.with_alpha(1.0),
            emissive: color,
            alpha_mode: AlphaMode::Add,
            unlit: true,
            ..default()
        });
        commands.spawn((
            Mesh3d(assets.burst.clone()),
            MeshMaterial3d(material.clone()),
            Transform::from_translation(n.position + Vec3::Y * 1.1),
            NotShadowCaster,
            Spark {
                age: 0.0,
                life,
                // Cancels the spark gravity so the flash stays put on average.
                velocity: Vec3::Y * 6.0 * life,
                grow,
                material,
                color,
            },
        ));
    }
}

fn spawn_sparks(
    mut commands: Commands,
    mut hits: MessageReader<HitLanded>,
    assets: Res<FxAssets>,
    mut materials: ResMut<Assets<StandardMaterial>>,
    mut seed: Local<u32>,
) {
    let mut rand = || {
        *seed = seed.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
        (*seed >> 8) as f32 / (1u32 << 24) as f32
    };
    for hit in hits.read() {
        let heavy = (hit.heavy || hit.guard_broken) && !hit.blocked;
        let color = if hit.guard_broken {
            LinearRgba::rgb(14.0, 11.0, 1.0)
        } else if hit.blocked {
            LinearRgba::rgb(1.5, 5.0, 14.0)
        } else if heavy {
            LinearRgba::rgb(14.0, 6.0, 1.5)
        } else {
            LinearRgba::rgb(8.0, 8.0, 10.0)
        };
        let mut spawn = |commands: &mut Commands,
                         mesh: Handle<Mesh>,
                         velocity: Vec3,
                         life: f32,
                         grow: f32,
                         rot: Quat| {
            let material = materials.add(StandardMaterial {
                base_color: Color::BLACK.with_alpha(1.0),
                emissive: color,
                alpha_mode: AlphaMode::Add,
                unlit: true,
                ..default()
            });
            commands.spawn((
                Mesh3d(mesh),
                MeshMaterial3d(material.clone()),
                Transform::from_translation(hit.position).with_rotation(rot),
                NotShadowCaster,
                Spark {
                    age: 0.0,
                    life,
                    velocity,
                    grow,
                    material,
                    color,
                },
            ));
        };
        spawn(
            &mut commands,
            assets.burst.clone(),
            Vec3::ZERO,
            0.16,
            if heavy { 9.0 } else { 5.0 },
            Quat::IDENTITY,
        );
        let shards = if heavy { 14 } else { 8 };
        for _ in 0..shards {
            let dir = Vec3::new(rand() * 2.0 - 1.0, rand() * 1.4 - 0.2, rand() * 2.0 - 1.0)
                .normalize_or_zero();
            let speed = 4.0 + rand() * 6.0;
            let rot = Transform::IDENTITY.looking_to(dir, Vec3::Y).rotation;
            spawn(
                &mut commands,
                assets.shard.clone(),
                dir * speed,
                0.25 + rand() * 0.25,
                0.0,
                rot,
            );
        }
        commands.spawn((
            PointLight {
                color: Color::srgb(1.0, 0.8, 0.5),
                intensity: if heavy { 400_000.0 } else { 150_000.0 },
                range: 8.0,
                ..default()
            },
            Transform::from_translation(hit.position),
            FlashLight { age: 0.0 },
        ));
    }
}

fn animate_sparks(
    mut commands: Commands,
    mut sparks: Query<(Entity, &mut Spark, &mut Transform)>,
    mut lights: Query<(Entity, &mut FlashLight, &mut PointLight)>,
    mut materials: ResMut<Assets<StandardMaterial>>,
    time: Res<Time>,
) {
    let dt = time.delta_secs();
    for (e, mut s, mut t) in &mut sparks {
        s.age += dt;
        if s.age >= s.life {
            materials.remove(&s.material);
            commands.entity(e).despawn();
            continue;
        }
        let k = s.age / s.life;
        s.velocity.y -= 12.0 * dt;
        t.translation += s.velocity * dt;
        if s.grow > 0.0 {
            t.scale = Vec3::splat(0.3 + s.grow * k * 0.25);
        }
        if let Some(mut m) = materials.get_mut(&s.material) {
            m.emissive = s.color * (1.0 - k) * (1.0 - k);
        }
    }
    for (e, mut f, mut light) in &mut lights {
        f.age += dt;
        light.intensity *= (-18.0 * dt).exp();
        if f.age > 0.25 {
            commands.entity(e).despawn();
        }
    }
}
