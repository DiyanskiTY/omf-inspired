//! Bots are input producers: they read sim state and write `ControlInput`,
//! exactly like a keyboard and mouse would. No special-case bot logic in the sim.

use std::sync::Arc;

use bevy::prelude::*;

use crate::fighter::*;
use crate::input::{Buttons, ControlInput, PlayerInput};
use crate::{SimRng, SimTick};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum BotMode {
    /// Does nothing. A punching bag.
    #[default]
    Stand,
    /// Holds guard, facing the nearest enemy.
    Guard,
    /// Walks in a slow circle.
    Walk,
    /// Dodges sideways when an enemy close by starts an attack.
    Dodge,
    /// Walks up to the nearest enemy, attacks with strings, sometimes guards.
    Fight,
    /// Stands, but breaks out of combos (burst) and tech-rolls on landing.
    Escape,
    /// Plays back a recorded sequence of inputs in a loop.
    Replay,
}

impl BotMode {
    /// Modes cycled with the practice hotkey (Replay is entered by
    /// recording).
    pub const ALL: [BotMode; 6] = [
        BotMode::Stand,
        BotMode::Guard,
        BotMode::Walk,
        BotMode::Dodge,
        BotMode::Fight,
        BotMode::Escape,
    ];

    pub fn next(self) -> BotMode {
        let i = Self::ALL.iter().position(|m| *m == self).unwrap_or(0);
        Self::ALL[(i + 1) % Self::ALL.len()]
    }

    pub fn label(self) -> &'static str {
        match self {
            BotMode::Stand => "Stand",
            BotMode::Guard => "Guard",
            BotMode::Walk => "Walk",
            BotMode::Dodge => "Dodge",
            BotMode::Fight => "Fight back",
            BotMode::Escape => "Escape (burst / tech)",
            BotMode::Replay => "Replay recording",
        }
    }
}

/// One recorded tick of input, relative to the direction toward the
/// opponent, so a recording plays back from wherever the dummy stands.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct RelativeInput {
    /// Movement in the opponent frame: +Y = toward them, +X = their left.
    pub movement: Vec2,
    /// Aim relative to the direction of the opponent (radians).
    pub aim_offset: f32,
    pub buttons: Buttons,
}

impl RelativeInput {
    /// `toward`: yaw from the recording fighter to its opponent.
    pub fn record(input: &PlayerInput, toward: f32) -> Self {
        let (s, c) = toward.sin_cos();
        let d = input.direction();
        // World (x, z) into the frame where forward = (sin t, cos t).
        let fwd = d.x * s + d.y * c;
        let left = d.x * c - d.y * s;
        Self {
            movement: Vec2::new(left, fwd),
            aim_offset: angle_diff(input.aim(), toward),
            buttons: input.buttons,
        }
    }

    pub fn play(&self, toward: f32) -> PlayerInput {
        let (s, c) = toward.sin_cos();
        let (left, fwd) = (self.movement.x, self.movement.y);
        let world = Vec2::new(fwd * s + left * c, fwd * c - left * s);
        PlayerInput::new(world, toward + self.aim_offset, self.buttons)
    }
}

#[derive(Component, Clone, Debug, Default)]
pub struct Bot {
    pub mode: BotMode,
    /// Ticks until the bot decides something new (Fight mode).
    pub cooldown: u16,
    /// Remaining presses in the string it is performing.
    pub string_left: u8,
    /// Use heavy to finish the current string.
    pub finish_heavy: bool,
    /// Ticks left holding guard.
    pub guard_ticks: u16,
    /// Recorded inputs for Replay mode, and the playback position.
    pub recording: Arc<Vec<RelativeInput>>,
    pub replay_at: usize,
}

struct Seen {
    slot: PlayerSlot,
    team: Team,
    position: Vec3,
    velocity: Vec3,
    facing: f32,
    state: FighterState,
    alive: bool,
    combo_hits: u16,
}

pub(crate) fn drive_bots(
    fighters: Query<(
        &PlayerSlot,
        &Team,
        &Body,
        &FighterState,
        &Health,
        &ComboTaken,
    )>,
    mut bots: Query<(&PlayerSlot, &mut Bot, &mut ControlInput)>,
    tick: Res<SimTick>,
    mut rng: ResMut<SimRng>,
) {
    let mut seen: Vec<Seen> = fighters
        .iter()
        .map(|(slot, team, body, state, health, combo)| Seen {
            slot: *slot,
            team: *team,
            position: body.position,
            velocity: body.velocity,
            facing: body.facing,
            state: *state,
            alive: health.current > 0,
            combo_hits: combo.hits,
        })
        .collect();
    seen.sort_by_key(|s| s.slot);

    // Iterate bots in slot order so RNG draws are deterministic.
    let mut order: Vec<_> = bots.iter().map(|(slot, _, _)| *slot).collect();
    order.sort();

    for slot in order {
        let Some((_, mut bot, mut input)) = bots.iter_mut().find(|(s, _, _)| **s == slot) else {
            continue;
        };
        let Some(me) = seen.iter().find(|s| s.slot == slot) else {
            continue;
        };
        let enemy = seen
            .iter()
            .filter(|s| s.team != me.team && s.alive)
            .min_by(|a, b| {
                a.position
                    .distance(me.position)
                    .total_cmp(&b.position.distance(me.position))
                    .then(a.slot.cmp(&b.slot))
            });
        let aim = enemy
            .and_then(|e| yaw_towards(me.position, e.position))
            .unwrap_or(me.facing);
        bot.cooldown = bot.cooldown.saturating_sub(1);

        let t = tick.0 as f32 / 60.0;
        let out = match bot.mode {
            BotMode::Stand => PlayerInput::new(Vec2::ZERO, me.facing, Buttons::NONE),
            BotMode::Guard => PlayerInput::new(Vec2::ZERO, aim, Buttons::GUARD),
            BotMode::Walk => {
                PlayerInput::new(Vec2::new(t.cos(), t.sin()) * 0.5, aim, Buttons::NONE)
            }
            BotMode::Dodge => {
                let threat = enemy.filter(|e| {
                    e.position.distance(me.position) < 3.5
                        && matches!(e.state, FighterState::Attack { frame: 1..=3, .. })
                });
                match threat {
                    Some(e) if me.state == FighterState::Free => {
                        let to = (e.position - me.position).normalize_or_zero();
                        let side = Vec2::new(-to.z, to.x);
                        PlayerInput::new(side, aim, Buttons::DODGE)
                    }
                    _ => PlayerInput::new(Vec2::ZERO, aim, Buttons::NONE),
                }
            }
            BotMode::Fight => fight(&mut bot, me, enemy, aim, &mut rng),
            BotMode::Escape => {
                // Burst after a few hits; dodge as the landing approaches.
                let landing = matches!(me.state, FighterState::Launched { .. })
                    && me.velocity.y < 0.0
                    && me.position.y < 0.6;
                let buttons = if me.state.is_reeling() && me.combo_hits >= 3 && !landing {
                    Buttons::GUARD
                } else if landing {
                    Buttons::DODGE
                } else {
                    Buttons::NONE
                };
                // Alternate press / release so each tick can be a new press.
                let buttons = if tick.0.is_multiple_of(2) {
                    buttons
                } else {
                    Buttons::NONE
                };
                PlayerInput::new(Vec2::ZERO, aim, buttons)
            }
            BotMode::Replay => {
                if bot.recording.is_empty() {
                    PlayerInput::new(Vec2::ZERO, aim, Buttons::NONE)
                } else {
                    let i = bot.replay_at % bot.recording.len();
                    bot.replay_at = i + 1;
                    bot.recording[i].play(aim)
                }
            }
        };
        input.set(out);
    }
}

fn fight(
    bot: &mut Bot,
    me: &Seen,
    enemy: Option<&Seen>,
    aim: f32,
    rng: &mut SimRng,
) -> PlayerInput {
    let Some(e) = enemy else {
        return PlayerInput::new(Vec2::ZERO, aim, Buttons::NONE);
    };
    let to = e.position - me.position;
    let flat = Vec2::new(to.x, to.z);
    let dist = flat.length();

    // Guard against an incoming attack sometimes.
    let threatened = dist < 3.0 && matches!(e.state, FighterState::Attack { frame: 1..=4, .. });
    if bot.guard_ticks > 0 {
        bot.guard_ticks -= 1;
        return PlayerInput::new(Vec2::ZERO, aim, Buttons::GUARD);
    }
    if threatened && me.state == FighterState::Free && rng.below(100) < 35 {
        bot.guard_ticks = 25;
        bot.string_left = 0;
        return PlayerInput::new(Vec2::ZERO, aim, Buttons::GUARD);
    }

    if dist > 2.0 && bot.string_left == 0 {
        return PlayerInput::new(flat.normalize_or_zero(), aim, Buttons::NONE);
    }
    if bot.cooldown > 0 {
        return PlayerInput::new(Vec2::ZERO, aim, Buttons::NONE);
    }
    if bot.string_left == 0 {
        if me.state != FighterState::Free {
            return PlayerInput::new(Vec2::ZERO, aim, Buttons::NONE);
        }
        bot.string_left = 1 + rng.below(3) as u8;
        bot.finish_heavy = rng.below(100) < 40;
    }
    // Press once every few ticks; presses are buffered, so this chains.
    bot.string_left -= 1;
    bot.cooldown = if bot.string_left == 0 {
        30 + rng.below(40) as u16
    } else {
        8
    };
    let button = if bot.string_left == 0 && bot.finish_heavy {
        Buttons::HEAVY
    } else {
        Buttons::LIGHT
    };
    PlayerInput::new(Vec2::ZERO, aim, button)
}
