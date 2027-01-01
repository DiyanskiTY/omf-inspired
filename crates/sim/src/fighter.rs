//! Fighter components and pure helper functions shared by the sim systems
//! and by anything that wants to look at sim state (rendering, debug draw).

use std::sync::Arc;

use bevy::prelude::*;

use crate::data::{Empowered, MoveDef, RobotDef};
use crate::input::{ControlInput, PlayerInput};

#[derive(Component, Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub struct PlayerSlot(pub u8);

#[derive(Component, Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub struct Team(pub u8);

/// Marker for anything that fights.
#[derive(Component, Clone, Copy, Debug, Default)]
pub struct Fighter;

/// The robot this fighter uses. Shared, immutable content.
#[derive(Component, Clone, Debug)]
pub struct Robot(pub Arc<RobotDef>);

/// Sim-space kinematics. Rendering reads `prev_*` and the current values and
/// interpolates; it never writes here.
#[derive(Component, Clone, Copy, Debug, Default, PartialEq)]
pub struct Body {
    pub position: Vec3,
    pub velocity: Vec3,
    /// Yaw in radians. Forward is `(sin yaw, 0, cos yaw)`.
    pub facing: f32,
    pub grounded: bool,
    /// This jump's one air string (or single air attack) has been used;
    /// no more air attacks until landing.
    pub air_suspend_used: bool,
    /// Ticks of low gravity left after an aerial pursuit arrives, so there
    /// is time to start the air string.
    pub hover_ticks: u16,
    /// Direction locked by the first steer input during an air attack this
    /// jump; later air-attack steering only goes this way.
    pub air_steer: Option<Vec2>,
    pub prev_position: Vec3,
    pub prev_facing: f32,
}

impl Body {
    pub fn at(position: Vec3, facing: f32) -> Self {
        Self {
            position,
            velocity: Vec3::ZERO,
            facing,
            grounded: position.y <= 0.0,
            air_suspend_used: false,
            hover_ticks: 0,
            air_steer: None,
            prev_position: position,
            prev_facing: facing,
        }
    }

    pub fn forward(&self) -> Vec3 {
        forward(self.facing)
    }
}

pub fn forward(yaw: f32) -> Vec3 {
    Vec3::new(yaw.sin(), 0.0, yaw.cos())
}

pub fn yaw_towards(from: Vec3, to: Vec3) -> Option<f32> {
    let d = to - from;
    let flat = Vec2::new(d.x, d.z);
    (flat.length_squared() > 1e-6).then(|| flat.x.atan2(flat.y))
}

/// Smallest signed difference between two angles, in -PI..PI.
pub fn angle_diff(a: f32, b: f32) -> f32 {
    use std::f32::consts::{PI, TAU};
    (a - b + PI).rem_euclid(TAU) - PI
}

#[derive(Component, Clone, Copy, Debug, PartialEq, Eq)]
pub struct Health {
    pub current: i32,
    pub max: i32,
    /// Practice: hits land as always, but health and armor stay full.
    pub locked: bool,
}

impl Health {
    pub fn full(max: i32) -> Self {
        Self {
            current: max,
            max,
            locked: false,
        }
    }

    /// Lock (which also fills both bars) or unlock.
    pub fn lock(&mut self, on: bool, meters: &mut Meters) {
        self.locked = on;
        if on {
            self.current = self.max;
            meters.armor = meters.max_armor;
        }
    }
}

/// Stamina (SP, for dodging and blocking) and armor (absorbs damage before
/// health), plus skill cooldowns.
#[derive(Component, Clone, Copy, Debug, PartialEq)]
pub struct Meters {
    pub stamina: f32,
    pub max_stamina: f32,
    /// Ticks until stamina starts regenerating.
    pub stamina_delay: u16,
    pub armor: f32,
    pub max_armor: f32,
    /// Ticks until each skill (Q, E, R, F) can be used again.
    pub cooldowns: [u16; 4],
    /// Ticks of overdrive left (0 = not in overdrive).
    pub overdrive: u16,
    /// Ticks the glow of the last skill still lasts (`RobotDef::glow_ticks`),
    /// and which key (0..4) lit it.
    pub glow: u16,
    pub lit_by: u8,
    /// Ticks their legs are still slow (`MoveDef::slows`). Waits while they
    /// can't act.
    pub slowed: u16,
    /// Ticks their arms are still jammed (`MoveDef::jams`): no skills. Waits
    /// like `slowed`.
    pub jammed: u16,
    /// Back after a knockout (zone mode): nobody and nothing can hit them for
    /// so many more ticks.
    pub safe: u16,
}

impl Meters {
    pub fn for_robot(robot: &RobotDef) -> Self {
        Self {
            stamina: robot.max_stamina as f32,
            max_stamina: robot.max_stamina as f32,
            stamina_delay: 0,
            armor: robot.max_armor as f32,
            max_armor: robot.max_armor as f32,
            cooldowns: [0; 4],
            overdrive: 0,
            glow: 0,
            lit_by: 0,
            slowed: 0,
            jammed: 0,
            safe: 0,
        }
    }

    /// The move that skill key `i` (0..4) gives right now, tapped or `held`:
    /// none while it is on cooldown, stamina is short or the arms are jammed.
    /// Overdrive and the glow decide which version it is.
    pub fn skill(&self, robot: &RobotDef, i: usize, air: bool, held: bool) -> Option<usize> {
        if self.jammed > 0 {
            return None;
        }
        let find = |version: fn(&MoveDef) -> bool| robot.find_skill(i, air, held, version);
        let finisher = (self.overdrive > 0).then(|| find(|m| m.overdrive_finisher));
        let lit = self.glow > 0 && self.lit_by as usize == i;
        let again = lit.then(|| find(|m| m.empowered == Empowered::Again));
        let ready = (self.cooldowns[i] == 0).then(|| {
            let glows = self.glow > 0 || self.overdrive > 0;
            let normal = find(|m| !m.is_special());
            let empowered = find(|m| m.empowered == Empowered::Glowing).filter(|_| glows);
            // A version made for the air (or the ground) goes first.
            let fits = |m: &usize| robot.moves[*m].air == air;
            let better = empowered.filter(|m| fits(m) || !normal.as_ref().is_some_and(fits));
            better.or(normal)
        });
        finisher
            .flatten()
            .or(again.flatten())
            .or(ready.flatten())
            .filter(|m| self.stamina >= robot.moves[*m].stamina_cost)
    }

    /// A skill starts: the normal ones light the glow, the others use it up.
    pub(crate) fn light(&mut self, robot: &RobotDef, i: usize, mv: &MoveDef) {
        self.glow = if mv.is_special() { 0 } else { robot.glow_ticks };
        self.lit_by = i as u8;
    }

    pub fn spend_stamina(&mut self, amount: f32, delay: u16) {
        self.stamina = (self.stamina - amount).max(0.0);
        self.stamina_delay = delay;
    }

    /// Stamina a dodge costs right now (cheaper in overdrive).
    pub fn dodge_cost(&self, robot: &RobotDef) -> f32 {
        let base = robot.dodge.stamina_cost as f32;
        match robot.overdrive {
            Some(o) if self.overdrive > 0 => base * o.dodge_cost,
            _ => base,
        }
    }

    /// Armor soaks up damage first. Returns the part that reaches health.
    pub fn absorb(&mut self, damage: i32) -> i32 {
        let soaked = (damage as f32).min(self.armor);
        self.armor -= soaked;
        damage - soaked.round() as i32
    }
}

/// What the fighter is doing. In-match state is plain sim data, not a Bevy
/// State, so it can be replicated and hashed.
#[derive(Component, Clone, Copy, Debug, Default, PartialEq)]
pub enum FighterState {
    /// Standing, walking, or in the air from a jump. Can act.
    #[default]
    Free,
    /// Holding guard.
    Guard,
    /// Holding heavy; released early = heavy, held long enough = power.
    Charging {
        ticks: u16,
    },
    Attack {
        move_index: u8,
        /// 1-based tick within the move.
        frame: u16,
        /// Bitmask of player slots already hit by this move instance.
        hit_mask: u16,
        connected: bool,
        /// Started on time from the previous move of a string.
        chained: bool,
        /// Part of this jump's suspended air string (see `MoveDef::hang`).
        suspended: bool,
        /// Frame on which this move first connected (0 = not yet).
        hit_frame: u16,
        /// Like `hit_mask`, but kept through all hits of the move: each
        /// defender counts one use of it (repeat penalty).
        struck: u16,
    },
    /// Holding a skill key: released early = tap variant, held = hold variant.
    SkillCharging {
        skill: u8,
        ticks: u16,
        /// The key was pressed in an Iaido perfect window.
        perfect: bool,
    },
    /// Dashing after a launched target (aerial pursuit).
    Pursuit {
        frame: u16,
        target: PlayerSlot,
    },
    Dodge {
        frame: u16,
        direction: Vec2,
    },
    BlockStun {
        remaining: u16,
    },
    GuardBroken {
        remaining: u16,
    },
    HitStun {
        remaining: u16,
    },
    /// Airborne after a launch or knockdown hit. `full` = lands into a full
    /// knockdown, otherwise a short one. `floaty` = launched by a `floaty`
    /// move: hangs at the top and drifts down (see `MatchRules::juggle_float`).
    Launched {
        full: bool,
        floaty: bool,
    },
    /// On the floor. Can't be hit, but can roll away (`RobotDef::floor_roll`).
    Knockdown {
        remaining: u16,
        /// Ticks on the floor so far.
        lying: u16,
    },
    /// Rolling away out of a knockdown.
    FloorRoll {
        frame: u16,
        direction: Vec2,
    },
    GetUp {
        remaining: u16,
    },
    /// Breaking out of a combo (burst): invulnerable, pushes enemies away.
    Burst {
        frame: u16,
    },
    /// Out of health.
    KnockedOut {
        ticks: u16,
    },
}

impl FighterState {
    pub fn current_move<'a>(&self, robot: &'a RobotDef) -> Option<(&'a MoveDef, u16)> {
        match *self {
            FighterState::Attack {
                move_index, frame, ..
            } => robot.moves.get(move_index as usize).map(|m| (m, frame)),
            _ => None,
        }
    }

    pub fn is_invulnerable(&self, robot: &RobotDef) -> bool {
        match *self {
            FighterState::Dodge { frame, .. } => frame <= robot.dodge.invuln_until,
            FighterState::FloorRoll { frame, .. } => frame <= robot.floor_roll.invuln_until,
            FighterState::Attack {
                move_index, frame, ..
            } => robot
                .moves
                .get(move_index as usize)
                .is_some_and(|m| frame <= m.invuln),
            FighterState::Knockdown { .. }
            | FighterState::GetUp { .. }
            | FighterState::Burst { .. }
            | FighterState::KnockedOut { .. } => true,
            _ => false,
        }
    }

    /// Strikes, uses a skill or gets ready for it.
    pub fn strikes(&self) -> bool {
        matches!(
            self,
            FighterState::Attack { .. }
                | FighterState::Charging { .. }
                | FighterState::SkillCharging { .. }
                | FighterState::Pursuit { .. }
        )
    }

    /// True while the fighter is being comboed (for combo counting).
    pub fn is_reeling(&self) -> bool {
        matches!(
            self,
            FighterState::HitStun { .. }
                | FighterState::Launched { .. }
                | FighterState::GuardBroken { .. }
                | FighterState::Knockdown { .. }
        )
    }

    pub fn is_guarding(&self) -> bool {
        matches!(self, FighterState::Guard | FighterState::BlockStun { .. })
    }

    pub fn has_armor(&self, robot: &RobotDef) -> bool {
        self.current_move(robot)
            .is_some_and(|(m, frame)| m.armored(frame))
    }
}

/// Live hit volume of an attacking fighter, in world space.
pub fn active_hitbox(body: &Body, state: &FighterState, robot: &RobotDef) -> Option<(Vec3, f32)> {
    let (mv, frame) = state.current_move(robot)?;
    (mv.is_active(frame) && mv.projectile.is_none() && !mv.no_hit).then(|| {
        let hit = mv.hitbox_at(frame);
        let c = body.position + body.forward() * hit.forward + Vec3::Y * hit.up;
        (c, hit.radius)
    })
}

/// The live hit volume for somebody at `target`: a wide swing
/// (`HitboxDef::arc`) comes round to them, but no further out than ahead.
pub fn hitbox_towards(
    body: &Body,
    state: &FighterState,
    robot: &RobotDef,
    target: Vec3,
) -> Option<(Vec3, f32)> {
    let (mv, frame) = state.current_move(robot)?;
    let arc = mv.hitbox_at(frame).arc.to_radians();
    let turn = yaw_towards(body.position, target)
        .map_or(0.0, |yaw| angle_diff(yaw, body.facing).clamp(-arc, arc));
    let turned = Body {
        facing: body.facing + turn,
        ..*body
    };
    active_hitbox(&turned, state, robot)
}

/// Hurt capsule as (bottom centre, top centre, radius).
pub fn hurt_capsule(body: &Body, robot: &RobotDef) -> (Vec3, Vec3, f32) {
    let r = robot.radius;
    (
        body.position + Vec3::Y * r,
        body.position + Vec3::Y * (robot.height - r),
        r,
    )
}

pub fn sphere_hits_capsule(center: Vec3, radius: f32, capsule: (Vec3, Vec3, f32)) -> bool {
    let (a, b, r) = capsule;
    let ab = b - a;
    let t = ((center - a).dot(ab) / ab.length_squared().max(1e-6)).clamp(0.0, 1.0);
    let closest = a + ab * t;
    closest.distance_squared(center) <= (radius + r) * (radius + r)
}

/// The last fighter this one hit, and when (for aerial pursuit).
#[derive(Component, Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct LastHit(pub Option<(PlayerSlot, u64)>);

/// The enemy this fighter is comboing: Shift after a launch goes to them. If
/// it is switched on, attacks turn to them by themselves too, wherever the
/// player aims (DECISIONS #76, off at the start since #78).
#[derive(Component, Clone, Copy, Debug, PartialEq)]
pub struct ComboFocus {
    /// Off = every attack goes where the player aims, and the target is
    /// whoever of the combo is closest to that aim.
    pub on: bool,
    pub target: Option<PlayerSlot>,
    /// Where the player aimed when their last hit landed. Turning away from
    /// it is how they pick somebody else.
    pub(crate) aim_at_hit: f32,
    /// Direction and distance of the target this tick.
    pub(crate) way: Option<(f32, f32)>,
    /// They stand close enough to touch.
    pub(crate) touching: bool,
}

impl ComboFocus {
    pub fn new(on: bool) -> Self {
        Self {
            on,
            target: None,
            aim_at_hit: 0.0,
            way: None,
            touching: false,
        }
    }

    /// Where an attack that carries this far goes: to the target, or where
    /// the player aims.
    pub(crate) fn aim(&self, input: &PlayerInput, reach: f32) -> f32 {
        match self.way {
            Some((yaw, distance)) if self.on && distance <= reach => yaw,
            _ => input.aim(),
        }
    }

    /// The target is in the way of somebody who dashes there, up to this many
    /// degrees to the side.
    pub(crate) fn blocks(&self, yaw: f32, degrees: f32) -> bool {
        self.touching
            && self
                .way
                .is_some_and(|(to, _)| angle_diff(to, yaw).abs().to_degrees() <= degrees)
    }
}

/// A projectile in flight. Its move data comes from the owner's robot.
#[derive(Component, Clone, Debug)]
pub struct Projectile {
    pub owner: PlayerSlot,
    pub team: Team,
    pub robot: Arc<RobotDef>,
    pub move_index: u8,
    pub position: Vec3,
    pub prev_position: Vec3,
    pub velocity: Vec3,
    pub radius: f32,
    pub ticks_left: u16,
}

/// Hits taken in the current combo; reset when the fighter recovers.
#[derive(Component, Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct ComboTaken {
    pub hits: u16,
    pub damage: i32,
    /// Hits that shorten the stun: `hits` without the later ones of a move
    /// that is `one_blow`.
    pub wear: u16,
    /// Hits taken while airborne in this combo (juggle limit).
    pub air_hits: u16,
    /// Already burst out once this combo.
    pub burst_used: bool,
    /// Already bounced off a wall / the floor this combo (once each).
    pub wall_bounced: bool,
    /// That was on this tick: a wire on it shocks them (`hazards::wire`).
    pub hit_wall: bool,
    pub ground_bounced: bool,
    /// The last hit spiked them: bounce off the floor on landing.
    pub ground_bounce_pending: bool,
    /// Flying as a projectile (`MoveDef::hurls`), until they land.
    pub hurled: Option<Hurled>,
    /// Moves used on this fighter this combo (repeat penalty).
    pub uses: [MoveUse; 16],
}

/// Who threw this body, with which move, and whom it has hit on its way.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Hurled {
    pub by: PlayerSlot,
    pub move_index: u8,
    /// Bitmask of player slots.
    pub struck: u16,
}

/// How often one attacker's move has hit in the current combo.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct MoveUse {
    pub slot: u8,
    pub move_index: u8,
    /// 0 = empty entry.
    pub count: u8,
}

impl ComboTaken {
    /// Count a use of a move (when `new_use`) and return how many times it
    /// has been used this combo, this one included.
    pub fn note_use(&mut self, slot: u8, move_index: u8, new_use: bool) -> u8 {
        if let Some(u) = self
            .uses
            .iter_mut()
            .find(|u| u.count > 0 && u.slot == slot && u.move_index == move_index)
        {
            if new_use {
                u.count = u.count.saturating_add(1);
            }
            return u.count;
        }
        if let Some(u) = self.uses.iter_mut().find(|u| u.count == 0) {
            *u = MoveUse {
                slot,
                move_index,
                count: 1,
            };
        }
        1
    }
}

/// Short-lived timing state: hit stop, rewards.
#[derive(Component, Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Tempo {
    /// Hit stop: frozen for this many more ticks (no timers, no movement).
    pub hitstop: u16,
    /// Frozen this tick (set by `act`, read by movement).
    pub frozen: bool,
    /// After a perfect dodge: ticks in which the next attack starts faster
    /// and lands as a counter hit.
    pub counter_window: u16,
    /// This dodge has already produced a perfect dodge.
    pub dodge_perfected: bool,
}

/// Where a fighter starts, and starts again (`back_to_start`).
#[derive(Component, Clone, Copy, Debug, PartialEq)]
pub struct StartPlace {
    pub position: Vec3,
    pub facing: f32,
}

/// Everything a fighter needs. Spawn with `commands.spawn(fighter_bundle(..))`.
pub fn fighter_bundle(
    slot: PlayerSlot,
    team: Team,
    robot: Arc<RobotDef>,
    position: Vec3,
    facing: f32,
) -> impl Bundle {
    (
        Fighter,
        slot,
        team,
        Health::full(robot.max_health),
        Meters::for_robot(&robot),
        Robot(robot),
        StartPlace { position, facing },
        Body::at(position, facing),
        FighterState::Free,
        ControlInput::default(),
        ComboTaken::default(),
        LastHit::default(),
        ComboFocus::new(false),
        Tempo::default(),
    )
}
