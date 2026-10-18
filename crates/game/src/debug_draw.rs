//! Hitbox overlay (F1): hurt capsules, live hit volumes, facing.

use bevy::prelude::*;
use sim::{Arena, Body, FighterState, Robot, active_hitbox, hurt_capsule};

pub struct DebugDrawPlugin;

impl Plugin for DebugDrawPlugin {
    fn build(&self, app: &mut App) {
        app.init_resource::<DebugDraw>().add_systems(Update, draw);
    }
}

#[derive(Resource, Default)]
pub struct DebugDraw {
    pub hitboxes: bool,
}

fn draw(
    mut gizmos: Gizmos,
    settings: Res<DebugDraw>,
    fighters: Query<(&Body, &FighterState, &Robot, &Transform)>,
    arena: Res<Arena>,
) {
    if !settings.hitboxes {
        return;
    }
    let (hx, hz) = arena.0.half_extents;
    gizmos.rect(
        Isometry3d::new(
            Vec3::Y * 0.02,
            Quat::from_rotation_x(std::f32::consts::FRAC_PI_2),
        ),
        Vec2::new(hx * 2.0, hz * 2.0),
        Color::srgb(1.0, 1.0, 0.0),
    );
    for (body, state, robot, tr) in &fighters {
        let robot = &robot.0;
        // Draw at the interpolated position so the overlay sits on the model.
        let off = tr.translation - body.position;
        let (a, b, r) = hurt_capsule(body, robot);
        let (a, b) = (a + off, b + off);
        let color = if state.is_invulnerable(robot) {
            Color::srgb(0.2, 0.8, 1.0)
        } else {
            Color::srgb(0.2, 1.0, 0.3)
        };
        gizmos.sphere(Isometry3d::from_translation(a), r, color);
        gizmos.sphere(Isometry3d::from_translation(b), r, color);
        for dir in [Vec3::X, Vec3::NEG_X, Vec3::Z, Vec3::NEG_Z] {
            gizmos.line(a + dir * r, b + dir * r, color);
        }
        let chest = tr.translation + Vec3::Y * 1.2;
        gizmos.arrow(chest, chest + body.forward() * 1.0, Color::WHITE);
        if let Some((c, radius)) = active_hitbox(body, state, robot) {
            gizmos.sphere(
                Isometry3d::from_translation(c + off),
                radius,
                Color::srgb(1.0, 0.15, 0.1),
            );
        }
    }
}
