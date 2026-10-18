//! Local devices (keyboard, mouse, gamepad) -> `PlayerInput` for the local
//! fighter. Bindings are data so a rebinding menu can edit them later.

use bevy::input::InputSystems;
use bevy::prelude::*;
use sim::{Buttons, ControlInput, PlayerInput, PlayerSlot, SimSet};

use crate::camera::CameraRig;

pub struct ControlsPlugin;

impl Plugin for ControlsPlugin {
    fn build(&self, app: &mut App) {
        app.init_resource::<Bindings>()
            .init_resource::<DeviceInput>()
            .insert_resource(LocalPlayer(PlayerSlot(0)))
            .add_systems(PreUpdate, gather_devices.after(InputSystems))
            .add_systems(sim::SimSchedule, apply_local_input.in_set(SimSet::Input));
    }
}

/// Which fighter this client controls.
#[derive(Resource, Clone, Copy, Debug)]
pub struct LocalPlayer(pub PlayerSlot);

/// One action's bindings across devices.
#[derive(Clone, Debug, Default)]
pub struct Binding {
    pub keys: Vec<KeyCode>,
    /// Mouse buttons only count while the cursor is captured.
    pub mouse: Vec<MouseButton>,
    pub pad: Vec<GamepadButton>,
}

impl Binding {
    fn new(keys: &[KeyCode], mouse: &[MouseButton], pad: &[GamepadButton]) -> Self {
        Self {
            keys: keys.to_vec(),
            mouse: mouse.to_vec(),
            pad: pad.to_vec(),
        }
    }
}

/// Default controls. These are deliberately new (see docs/MODERNIZATION.md);
/// the original's layout is recorded in docs/COMPATIBILITY.md.
#[derive(Resource, Clone, Debug)]
pub struct Bindings {
    pub actions: Vec<(Buttons, Binding)>,
    pub forward: Vec<KeyCode>,
    pub back: Vec<KeyCode>,
    pub left: Vec<KeyCode>,
    pub right: Vec<KeyCode>,
}

impl Default for Bindings {
    fn default() -> Self {
        use GamepadButton as G;
        use KeyCode as K;
        use MouseButton as M;
        Self {
            actions: vec![
                (
                    Buttons::LIGHT,
                    Binding::new(&[], &[M::Left], &[G::West, G::RightTrigger2]),
                ),
                (Buttons::HEAVY, Binding::new(&[], &[M::Right], &[G::North])),
                (
                    Buttons::GUARD,
                    Binding::new(
                        &[K::ControlLeft, K::KeyC],
                        &[M::Back],
                        &[G::LeftTrigger, G::LeftTrigger2],
                    ),
                ),
                (
                    Buttons::DODGE,
                    Binding::new(&[K::ShiftLeft], &[M::Forward], &[G::East]),
                ),
                (Buttons::JUMP, Binding::new(&[K::Space], &[], &[G::South])),
                (
                    Buttons::SKILL1,
                    Binding::new(&[K::KeyQ], &[], &[G::DPadLeft]),
                ),
                (Buttons::SKILL2, Binding::new(&[K::KeyE], &[], &[G::DPadUp])),
                (
                    Buttons::SKILL3,
                    Binding::new(&[K::KeyR], &[], &[G::DPadRight]),
                ),
                (
                    Buttons::SKILL4,
                    Binding::new(&[K::KeyF], &[], &[G::DPadDown]),
                ),
            ],
            forward: vec![K::KeyW],
            back: vec![K::KeyS],
            left: vec![K::KeyA],
            right: vec![K::KeyD],
        }
    }
}

/// Device state sampled every frame. `stick` is camera-relative
/// (x = right, y = away from the camera).
#[derive(Resource, Default, Debug)]
pub struct DeviceInput {
    pub stick: Vec2,
    pub held: Buttons,
    /// Presses since the last sim tick, so a tap shorter than a tick is
    /// never lost.
    pub latched: Buttons,
}

/// Set by the camera when the mouse is captured.
#[derive(Resource, Default)]
pub struct MouseCaptured(pub bool);

fn gather_devices(
    keys: Res<ButtonInput<KeyCode>>,
    mouse: Res<ButtonInput<MouseButton>>,
    pads: Query<&Gamepad>,
    bindings: Res<Bindings>,
    captured: Option<Res<MouseCaptured>>,
    mut out: ResMut<DeviceInput>,
) {
    let captured = captured.is_some_and(|c| c.0);
    let mut held = Buttons::NONE;
    let mut pressed = Buttons::NONE;
    for (button, b) in &bindings.actions {
        let is_held = b.keys.iter().any(|k| keys.pressed(*k))
            || (captured && b.mouse.iter().any(|m| mouse.pressed(*m)))
            || pads.iter().any(|p| b.pad.iter().any(|g| p.pressed(*g)));
        let just = b.keys.iter().any(|k| keys.just_pressed(*k))
            || (captured && b.mouse.iter().any(|m| mouse.just_pressed(*m)))
            || pads
                .iter()
                .any(|p| b.pad.iter().any(|g| p.just_pressed(*g)));
        if is_held {
            held |= *button;
        }
        if just {
            pressed |= *button;
        }
    }

    let axis = |pos: &[KeyCode], neg: &[KeyCode]| {
        let p = pos.iter().any(|k| keys.pressed(*k)) as i32 as f32;
        let n = neg.iter().any(|k| keys.pressed(*k)) as i32 as f32;
        p - n
    };
    let mut stick = Vec2::new(
        axis(&bindings.right, &bindings.left),
        axis(&bindings.forward, &bindings.back),
    );
    for pad in &pads {
        let s = pad.left_stick();
        if s.length() > 0.2 {
            stick += s;
        }
    }

    out.stick = stick.clamp_length_max(1.0);
    out.held = held;
    out.latched |= pressed;
}

fn apply_local_input(
    local: Res<LocalPlayer>,
    rig: Res<CameraRig>,
    mut devices: ResMut<DeviceInput>,
    mut fighters: Query<(&PlayerSlot, &mut ControlInput)>,
) {
    // Camera-relative stick -> world XZ direction.
    let (s, c) = rig.yaw.sin_cos();
    let forward = Vec2::new(s, c);
    let right = Vec2::new(-c, s);
    let world = right * devices.stick.x + forward * devices.stick.y;
    let input = PlayerInput::new(world, rig.yaw, devices.held | devices.latched);
    devices.latched = Buttons::NONE;

    for (slot, mut control) in &mut fighters {
        if *slot == local.0 {
            control.set(input);
        }
    }
}
