//! The one input seam. Keyboard, mouse, gamepad, bots, network and replays
//! all produce a [`PlayerInput`] per fighter per tick.

use std::f32::consts::PI;

use bevy::prelude::*;
use serde::{Deserialize, Serialize};

/// Held-button bitmask. Plain data so it serializes for netcode and replays.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct Buttons(pub u16);

impl Buttons {
    pub const NONE: Buttons = Buttons(0);
    pub const LIGHT: Buttons = Buttons(1 << 0);
    pub const HEAVY: Buttons = Buttons(1 << 1);
    pub const JUMP: Buttons = Buttons(1 << 2);
    pub const DODGE: Buttons = Buttons(1 << 3);
    pub const GUARD: Buttons = Buttons(1 << 4);
    pub const SKILL1: Buttons = Buttons(1 << 5);
    pub const SKILL2: Buttons = Buttons(1 << 6);
    pub const SKILL3: Buttons = Buttons(1 << 7);
    pub const SKILL4: Buttons = Buttons(1 << 8);

    pub fn contains(self, other: Buttons) -> bool {
        other.0 != 0 && self.0 & other.0 == other.0
    }
    pub fn intersects(self, other: Buttons) -> bool {
        self.0 & other.0 != 0
    }
    pub fn is_empty(self) -> bool {
        self.0 == 0
    }
}

impl std::ops::BitOr for Buttons {
    type Output = Buttons;
    fn bitor(self, rhs: Buttons) -> Buttons {
        Buttons(self.0 | rhs.0)
    }
}
impl std::ops::BitOrAssign for Buttons {
    fn bitor_assign(&mut self, rhs: Buttons) {
        self.0 |= rhs.0;
    }
}
impl std::ops::BitAnd for Buttons {
    type Output = Buttons;
    fn bitand(self, rhs: Buttons) -> Buttons {
        Buttons(self.0 & rhs.0)
    }
}
impl std::ops::Not for Buttons {
    type Output = Buttons;
    fn not(self) -> Buttons {
        Buttons(!self.0)
    }
}

/// One tick of input for one fighter. Movement is already in world space
/// (X, Z); `aim_yaw` is where the player is looking (mouse / right stick).
/// Quantized so it is compact and deterministic.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct PlayerInput {
    pub move_x: i8,
    pub move_z: i8,
    pub aim_yaw: i16,
    pub buttons: Buttons,
}

impl PlayerInput {
    pub fn new(direction: Vec2, aim_yaw: f32, buttons: Buttons) -> Self {
        let d = direction.clamp_length_max(1.0);
        let wrapped = (aim_yaw + PI).rem_euclid(2.0 * PI) - PI;
        Self {
            move_x: (d.x * 127.0).round() as i8,
            move_z: (d.y * 127.0).round() as i8,
            aim_yaw: (wrapped / PI * 32767.0).round() as i16,
            buttons,
        }
    }

    /// World-space movement on the XZ plane, length 0..=1.
    pub fn direction(&self) -> Vec2 {
        Vec2::new(self.move_x as f32, self.move_z as f32) / 127.0
    }

    pub fn aim(&self) -> f32 {
        self.aim_yaw as f32 / 32767.0 * PI
    }
}

/// How many ticks a press stays buffered while the fighter is busy.
/// TODO(tune).
pub const INPUT_BUFFER_TICKS: u8 = 8;

/// Per-fighter input state the sim reads. Producers write `current` in
/// `SimSet::Input`; the sim derives presses, releases and the buffer.
#[derive(Component, Clone, Debug, Default)]
pub struct ControlInput {
    pub current: PlayerInput,
    pub previous: Buttons,
    /// Buttons pressed recently that have not been consumed yet.
    pub buffered: Buttons,
    /// Ticks since the buffered press.
    pub buffer_age: u8,
    /// Ticks the press has waited while the fighter was free to use it;
    /// it expires after `INPUT_BUFFER_TICKS` of these. Ticks spent busy
    /// (mid-attack, hit stop) don't count, so early presses are remembered.
    pub buffer_idle: u8,
}

impl ControlInput {
    pub fn set(&mut self, input: PlayerInput) {
        self.current = input;
    }

    pub fn held(&self, b: Buttons) -> bool {
        self.current.buttons.contains(b)
    }

    pub fn released(&self, b: Buttons) -> bool {
        self.previous.contains(b) && !self.current.buttons.contains(b)
    }

    /// Called once per tick before actions are decided. `busy`: the fighter
    /// is mid-action, so pending presses are kept until it can use them.
    pub(crate) fn update_buffer(&mut self, busy: bool) {
        let pressed = self.current.buttons & !self.previous;
        if !pressed.is_empty() {
            // New presses join the ones still waiting (L then Q both count).
            self.buffered |= pressed;
            self.buffer_age = 0;
            self.buffer_idle = 0;
        } else if !self.buffered.is_empty() {
            self.buffer_age = self.buffer_age.saturating_add(1);
            if !busy {
                self.buffer_idle = self.buffer_idle.saturating_add(1);
            }
            if self.buffer_idle > INPUT_BUFFER_TICKS {
                self.buffered = Buttons::NONE;
            }
        }
    }

    /// During hit stop: register new presses but don't age anything (the
    /// Iaido timing window counts only unfrozen ticks).
    pub(crate) fn update_buffer_frozen(&mut self) {
        let pressed = self.current.buttons & !self.previous;
        if !pressed.is_empty() {
            self.buffered |= pressed;
            self.buffer_age = 0;
            self.buffer_idle = 0;
        }
    }

    pub(crate) fn end_tick(&mut self) {
        self.previous = self.current.buttons;
    }

    pub(crate) fn consume(&mut self, b: Buttons) {
        self.buffered = self.buffered & !b;
    }
}
