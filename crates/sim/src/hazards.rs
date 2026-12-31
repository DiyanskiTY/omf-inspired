//! What in an arena hurts whoever comes too close: the wire on the walls and
//! the panels in the floor (DECISIONS #97). They belong to no team and hit
//! everybody alike.

use bevy::prelude::*;
use serde::{Deserialize, Serialize};

use crate::fighter::*;
use crate::{Arena, MatchMode, MatchRules, MatchState, SimRng, SimTick, rounds};

/// The wire along the walls. Whoever is thrown into it so hard that they
/// bounce off hangs there for a moment first.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct WireDef {
    pub damage: i32,
    /// Ticks they hang there.
    pub hold: u16,
}

/// Panels in the floor: every now and then some glow, and then shock whoever
/// still stands on them. One panel is seven of the hexagons the floor is laid
/// with, one and those round it.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct PanelsDef {
    /// From one side of a hexagon to the other (m), as the floor is painted.
    pub tile: f32,
    /// Along the walls there are none (m).
    pub border: f32,
    /// Ticks from one wave to the next, and until the first one.
    pub every: u16,
    /// Ticks they only glow, and ticks they shock after that.
    pub warn: u16,
    pub live: u16,
    /// A wave has one panel for each fighter still in, no further from them
    /// than this (m).
    pub near: f32,
    pub damage: i32,
    pub stun: u16,
}

impl PanelsDef {
    pub(crate) fn check(&self) -> Result<(), String> {
        if self.tile <= 0.0 || self.every < self.warn + self.live {
            return Err("panels: a wave has to end before the next one".into());
        }
        Ok(())
    }

    /// From one row of hexagons to the next.
    fn row(&self) -> f32 {
        self.tile * 0.75f32.sqrt()
    }

    /// The middle of the n-th hexagon in this row.
    fn middle(&self, n: i32, row: i32) -> Vec2 {
        let shift = if row % 2 == 0 { 0.0 } else { 0.5 };
        Vec2::new((n as f32 + shift) * self.tile, row as f32 * self.row())
    }

    /// The middle of the hexagon this spot lies in.
    fn hexagon(&self, at: Vec2) -> Vec2 {
        let row = (at.y / self.row()).floor() as i32;
        let n = (at.x / self.tile).floor() as i32;
        (row..=row + 1)
            .flat_map(|r| (n - 1..=n + 1).map(move |i| (i, r)))
            .map(|(i, r)| self.middle(i, r))
            .min_by(|a, b| {
                a.distance_squared(at)
                    .total_cmp(&b.distance_squared(at))
                    .then(a.x.total_cmp(&b.x))
            })
            .unwrap_or(at)
    }

    /// Whether the panel with this middle has this spot on it.
    fn covers(&self, panel: Vec2, at: Vec2) -> bool {
        self.hexagon(at).distance(panel) < self.tile * 1.1
    }

    /// The panels no further than `near` from here that lie clear of the walls
    /// and of these others.
    fn around(&self, at: Vec2, half: Vec2, others: &[Vec2]) -> Vec<Vec2> {
        let out = Vec2::new(1.5 * self.tile, self.row() + self.tile / 3f32.sqrt());
        let room = half - self.border - out;
        let rows = (self.near / self.row()).ceil() as i32 + 1;
        let across = (self.near / self.tile).ceil() as i32 + 1;
        let (row, n) = (
            (at.y / self.row()).round() as i32,
            (at.x / self.tile).round() as i32,
        );
        (row - rows..=row + rows)
            .flat_map(|r| (n - across..=n + across).map(move |i| (i, r)))
            .map(|(i, r)| self.middle(i, r))
            .filter(|m| m.distance(at) <= self.near && m.abs().cmple(room).all())
            .filter(|m| others.iter().all(|o| o.distance(*m) > self.tile * 2.5))
            .collect()
    }
}

/// The panels that glow or shock now.
#[derive(Resource, Clone, Debug, Default, PartialEq)]
pub struct Panels {
    /// Practice: whether there are any (not at the start). A match always has
    /// them, if the arena does.
    pub on: bool,
    /// Their middles (x, z).
    pub lit: Vec<Vec2>,
    /// Ticks since they came up, or since the fight began.
    clock: u16,
    /// Whom this wave has shocked: once each. Bitmask of player slots.
    struck: u16,
}

impl Panels {
    /// None glow, and the first wave takes its time again.
    pub fn start_over(&mut self) {
        *self = Self {
            on: self.on,
            ..default()
        };
    }

    /// Ticks until they shock, 0 while they do.
    pub fn warning(&self, def: &PanelsDef) -> u16 {
        def.warn.saturating_sub(self.clock)
    }

    /// Whether somebody who has watched them for `seen` ticks knows that this
    /// spot is on one.
    pub(crate) fn seen_at(&self, def: &PanelsDef, at: Vec2, seen: u16) -> bool {
        self.clock >= seen && self.lit.iter().any(|m| def.covers(*m, at))
    }

    /// Somebody who knows that they stand on one: the way off it, and not onto
    /// the next one if they go `far` metres.
    pub(crate) fn way_off(&self, def: &PanelsDef, at: Vec2, far: f32, seen: u16) -> Option<Vec2> {
        let panel = self.lit.iter().find(|m| def.covers(**m, at))?;
        let out = (at - *panel).normalize_or(Vec2::Y);
        let clear = |way: &Vec2| !self.seen_at(def, at + *way * far, 0);
        (self.clock >= seen).then(|| turned(out).find(clear).unwrap_or(out))
    }

    /// The same way, or one to the side of it that leads over none of them.
    /// Zero = better wait.
    pub(crate) fn way_round(&self, def: &PanelsDef, at: Vec2, way: Vec2, seen: u16) -> Vec2 {
        let clear = |way: &Vec2| {
            let ahead = [0.2, 0.4, 0.7, 1.0].map(|step| at + *way * step * def.tile);
            !ahead.iter().any(|spot| self.seen_at(def, *spot, seen))
        };
        turned(way).take(5).find(clear).unwrap_or(Vec2::ZERO)
    }
}

/// This way, and then more and more to the side of it.
fn turned(way: Vec2) -> impl Iterator<Item = Vec2> {
    [0.0f32, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0]
        .into_iter()
        .map(move |turn| Vec2::from_angle(turn.to_radians()).rotate(way))
}

/// Sent when the arena shocks somebody.
#[derive(Message, Clone, Debug, PartialEq)]
pub struct Shocked {
    pub tick: u64,
    pub slot: PlayerSlot,
    pub position: Vec3,
    /// What it took from health and armor together.
    pub damage: i32,
    /// Ticks it holds them: on the wire, or stunned. 0 = it does not.
    pub holds: u16,
    /// By the wire on a wall, otherwise by a panel.
    pub wire: bool,
    pub knocked_out: bool,
}

type Victim<'a> = (
    &'a PlayerSlot,
    &'a Robot,
    &'a mut Body,
    &'a mut FighterState,
    &'a mut Health,
    &'a mut Meters,
    &'a mut ComboTaken,
    &'a mut Tempo,
);

/// A shock is a hit of the combo they are in, with its scaling, or opens one.
/// Returns what it took.
fn hurt(
    rules: &MatchRules,
    damage: i32,
    state: &FighterState,
    health: &mut Health,
    meters: &mut Meters,
    combo: &mut ComboTaken,
) -> i32 {
    if !state.is_reeling() {
        *combo = ComboTaken::default();
    }
    combo.hits += 1;
    combo.wear += 1;
    let dealt = (damage as f32 * rules.damage_scale(combo.hits)).round() as i32;
    combo.damage += dealt;
    if !health.locked {
        health.current = (health.current - meters.absorb(dealt)).max(0);
    }
    dealt
}

/// Whoever has just been thrown into a wall hangs on its wire, and only then
/// bounces off.
pub(crate) fn wire(
    mut q: Query<Victim>,
    arena: Res<Arena>,
    rules: Res<MatchRules>,
    tick: Res<SimTick>,
    mut out: MessageWriter<Shocked>,
) {
    for (slot, _, body, mut state, mut health, mut meters, mut combo, mut tempo) in &mut q {
        if !combo.hit_wall {
            continue;
        }
        combo.hit_wall = false;
        let Some(def) = arena.0.wire else {
            continue;
        };
        let (health, combo) = (&mut *health, &mut *combo);
        let damage = hurt(&rules, def.damage, &state, health, &mut meters, combo);
        let knocked_out = health.current == 0;
        if knocked_out {
            *state = FighterState::KnockedOut { ticks: 0 };
        }
        tempo.hitstop = tempo.hitstop.max(def.hold);
        out.write(Shocked {
            tick: tick.0,
            slot: *slot,
            position: body.position,
            damage,
            holds: def.hold,
            wire: true,
            knocked_out,
        });
    }
}

/// Lights the panels, lets them glow and then shock whoever stands on them.
/// Only what stops a foot from touching the floor keeps it off: a jump, or
/// being thrown. A guard does not.
#[allow(clippy::too_many_arguments)]
pub(crate) fn panels(
    mut q: Query<Victim>,
    mut panels: ResMut<Panels>,
    mut rng: ResMut<SimRng>,
    arena: Res<Arena>,
    rules: Res<MatchRules>,
    state: Res<MatchState>,
    tick: Res<SimTick>,
    mut out: MessageWriter<Shocked>,
) {
    let Some(def) = arena.0.panels else {
        return;
    };
    let off = rules.mode == MatchMode::Practice && !panels.on;
    if off || !rounds::fighting(Res::clone(&rules), state) {
        panels.start_over();
        return;
    }
    panels.clock += 1;
    if panels.clock >= def.every {
        panels.start_over();
        let mut there: Vec<(PlayerSlot, Vec2)> = q
            .iter()
            .filter(|f| !matches!(f.3, FighterState::KnockedOut { .. }))
            .map(|f| (*f.0, f.2.position.xz()))
            .collect();
        there.sort_by_key(|f| f.0);
        for (_, at) in there {
            let spots = def.around(at, arena.0.half_extents.into(), &panels.lit);
            if !spots.is_empty() {
                let pick = rng.below(spots.len() as u32) as usize;
                panels.lit.push(spots[pick]);
            }
        }
    }
    if panels.clock >= def.warn + def.live {
        panels.lit.clear();
    }
    if panels.lit.is_empty() || panels.warning(&def) > 0 {
        return;
    }
    for (slot, robot, mut body, mut state, mut health, mut meters, mut combo, _) in &mut q {
        let bit = 1u16 << slot.0.min(15);
        let lying = matches!(*state, FighterState::Knockdown { .. });
        let at = body.position.xz();
        if panels.struck & bit != 0
            || !body.grounded
            || state.is_invulnerable(&robot.0) && !lying
            || !panels.lit.iter().any(|m| def.covers(*m, at))
        {
            continue;
        }
        panels.struck |= bit;
        let (health, combo) = (&mut *health, &mut *combo);
        let damage = hurt(&rules, def.damage, &state, health, &mut meters, combo);
        let knocked_out = health.current == 0;
        let mut holds = 0;
        if knocked_out {
            *state = FighterState::KnockedOut { ticks: 0 };
            body.velocity = Vec3::Y * 4.0;
            body.grounded = false;
        } else if !lying && !state.has_armor(&robot.0) {
            let worn = 1.0 - rules.hitstun_decay * (combo.wear - 1) as f32;
            let stun = def.stun as f32 * worn.max(rules.min_hitstun_scale);
            let stun = stun.round().max(1.0) as u16;
            holds = stun;
            // Whoever can't act for longer than that anyway stays as they are.
            if !matches!(*state, FighterState::HitStun { remaining } | FighterState::GuardBroken { remaining } if remaining >= stun)
            {
                *state = FighterState::HitStun { remaining: stun };
            }
            body.velocity = Vec3::ZERO;
        }
        out.write(Shocked {
            tick: tick.0,
            slot: *slot,
            position: body.position,
            damage,
            holds,
            wire: false,
            knocked_out,
        });
    }
}
