//! Third-person orbit camera that follows the local fighter.

use bevy::input::mouse::{AccumulatedMouseMotion, AccumulatedMouseScroll};
use bevy::pbr::{DistanceFog, FogFalloff};
use bevy::prelude::*;
use bevy::window::{CursorGrabMode, CursorOptions, MonitorSelection, PrimaryWindow, WindowMode};
use sim::{Body, HitLanded, PlayerSlot};

use crate::controls::{LocalPlayer, MouseCaptured};
use crate::robot_view::ViewSet;

pub struct CameraPlugin;

impl Plugin for CameraPlugin {
    fn build(&self, app: &mut App) {
        app.insert_resource(CameraRig::default())
            .init_resource::<MouseCaptured>()
            .add_systems(Startup, spawn_camera)
            .add_systems(
                Update,
                (capture_mouse, orbit_input, add_trauma, follow)
                    .chain()
                    .after(ViewSet),
            );
    }
}

#[derive(Resource, Debug)]
pub struct CameraRig {
    /// Direction the camera looks along, as a yaw (same convention as the
    /// sim: forward = (sin yaw, 0, cos yaw)).
    pub yaw: f32,
    pub pitch: f32,
    pub distance: f32,
    pub target: Vec3,
    pub trauma: f32,
    pub time: f32,
}

impl Default for CameraRig {
    fn default() -> Self {
        Self {
            yaw: 0.0,
            pitch: 0.2,
            distance: 6.5,
            target: Vec3::new(0.0, 1.4, 0.0),
            trauma: 0.0,
            time: 0.0,
        }
    }
}

#[derive(Component)]
pub struct MainCamera;

fn spawn_camera(mut commands: Commands) {
    commands.spawn((
        MainCamera,
        Camera3d::default(),
        Transform::from_xyz(0.0, 4.0, -10.0).looking_at(Vec3::Y, Vec3::Y),
        DistanceFog {
            color: Color::srgb(0.05, 0.06, 0.09),
            falloff: FogFalloff::Linear {
                start: 35.0,
                end: 110.0,
            },
            ..default()
        },
    ));
}

/// Mouse capture: the cursor is hidden and held inside the window while
/// playing. Captured automatically when the window gets focus; Esc releases,
/// a click captures again. F11 toggles fullscreen.
fn capture_mouse(
    mouse: Res<ButtonInput<MouseButton>>,
    keys: Res<ButtonInput<KeyCode>>,
    mut windows: Query<(&mut Window, &mut CursorOptions), With<PrimaryWindow>>,
    mut captured: ResMut<MouseCaptured>,
    mut was_focused: Local<bool>,
) {
    let Ok((mut window, mut cursor)) = windows.single_mut() else {
        return;
    };
    if keys.just_pressed(KeyCode::F11) {
        window.mode = match window.mode {
            WindowMode::Windowed => WindowMode::BorderlessFullscreen(MonitorSelection::Current),
            _ => WindowMode::Windowed,
        };
    }
    let gained_focus = window.focused && !*was_focused;
    *was_focused = window.focused;

    let want = if keys.just_pressed(KeyCode::Escape) || !window.focused {
        false
    } else if gained_focus || mouse.just_pressed(MouseButton::Left) {
        true
    } else {
        captured.0
    };
    if want != captured.0 {
        captured.0 = want;
        cursor.visible = !want;
        cursor.grab_mode = if !want {
            CursorGrabMode::None
        } else if cfg!(target_os = "windows") {
            // Windows can't lock the cursor; confine it to the window instead.
            CursorGrabMode::Confined
        } else {
            CursorGrabMode::Locked
        };
    }
    if captured.0 {
        // Keep the hidden cursor in the middle so it never rests on an edge.
        let center = Vec2::new(window.width(), window.height()) / 2.0;
        window.set_cursor_position(Some(center));
    }
}

fn orbit_input(
    mut rig: ResMut<CameraRig>,
    captured: Res<MouseCaptured>,
    motion: Res<AccumulatedMouseMotion>,
    scroll: Res<AccumulatedMouseScroll>,
    keys: Res<ButtonInput<KeyCode>>,
    pads: Query<&Gamepad>,
    time: Res<Time>,
) {
    let dt = time.delta_secs();
    let mut yaw = 0.0;
    let mut pitch = 0.0;
    if captured.0 {
        yaw -= motion.delta.x * 0.004;
        pitch += motion.delta.y * 0.003;
    }
    let key_axis =
        |p: KeyCode, n: KeyCode| keys.pressed(p) as i32 as f32 - keys.pressed(n) as i32 as f32;
    yaw += key_axis(KeyCode::ArrowLeft, KeyCode::ArrowRight) * 2.5 * dt;
    pitch += key_axis(KeyCode::ArrowDown, KeyCode::ArrowUp) * 1.5 * dt;
    for pad in &pads {
        let s = pad.right_stick();
        if s.length() > 0.15 {
            yaw -= s.x * 3.0 * dt;
            pitch -= s.y * 2.0 * dt;
        }
    }
    rig.yaw = (rig.yaw + yaw).rem_euclid(std::f32::consts::TAU);
    rig.pitch = (rig.pitch + pitch).clamp(-0.6, 1.0);
    rig.distance = (rig.distance - scroll.delta.y * 0.6).clamp(2.5, 12.0);
}

fn add_trauma(
    mut hits: MessageReader<HitLanded>,
    local: Res<LocalPlayer>,
    mut rig: ResMut<CameraRig>,
) {
    for hit in hits.read() {
        if hit.attacker == local.0 || hit.defender == local.0 {
            let amount = if hit.blocked {
                0.1
            } else if hit.heavy {
                0.5
            } else {
                0.22
            };
            rig.trauma = (rig.trauma + amount).min(1.0);
        }
    }
}

fn follow(
    mut rig: ResMut<CameraRig>,
    local: Res<LocalPlayer>,
    fighters: Query<(&PlayerSlot, &Transform), (With<Body>, Without<MainCamera>)>,
    mut camera: Query<&mut Transform, With<MainCamera>>,
    time: Res<Time>,
) {
    let dt = time.delta_secs();
    if let Some((_, t)) = fighters.iter().find(|(s, _)| **s == local.0) {
        let goal = t.translation + Vec3::Y * 1.75;
        let k = 1.0 - (-10.0 * dt).exp();
        rig.target = rig.target.lerp(goal, k);
    }
    rig.time += dt;
    rig.trauma = (rig.trauma - dt * 2.2).max(0.0);

    let Ok(mut cam) = camera.single_mut() else {
        return;
    };
    // Centred chase camera (ArcheBlade-style): orbit a pivot above the
    // robot's head and look along the aim, so the robot sits in the middle
    // of the lower half of the screen and the crosshair is above it.
    let (s, c) = rig.yaw.sin_cos();
    let forward = Vec3::new(s, 0.0, c);
    let pivot = rig.target + Vec3::Y * 1.0;
    let dir = forward * rig.pitch.cos() - Vec3::Y * rig.pitch.sin();
    let mut eye = pivot - dir * rig.distance;
    eye.y = eye.y.max(0.4);
    let look = pivot + dir * 20.0;

    let shake = rig.trauma * rig.trauma;
    let t = rig.time * 40.0;
    let jitter = Vec3::new(
        (t * 1.3).sin(),
        (t * 1.7 + 1.0).sin(),
        (t * 1.1 + 2.0).sin(),
    ) * 0.12
        * shake;
    *cam = Transform::from_translation(eye + jitter).looking_at(look + jitter * 0.5, Vec3::Y);
}
