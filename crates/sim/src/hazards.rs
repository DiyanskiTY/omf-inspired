//! What in an arena hurts whoever comes too close: the wire on the walls, the
//! panels in the floor (DECISIONS #97), its core, the disc in the middle (#101),
//! and the fire out of a ring in it (#105). They belong to no team and hit
//! everybody alike.

use std::f32::consts::TAU;

use bevy::prelude::*;
use serde::{Deserialize, Serialize};

use crate::fighter::*;
use crate::{Arena, Ground, MatchMode, MatchRules, MatchState, SimRng, SimTick, Wall, rounds};

/// So far (m) bots keep from fire.
const BESIDE_FIRE: f32 = 0.25;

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

    /// How far a panel reaches from its middle, looking this way.
    fn reach(&self, way: Vec2) -> f32 {
        // Its outer hexagons lie at 0, 60, ... degrees, their corners between.
        let furthest = |first: f32, far: f32| {
            (0..6)
                .map(|i| Vec2::from_angle((first + i as f32 * 60.0).to_radians()).dot(way) * far)
                .fold(0.0, f32::max)
        };
        furthest(0.0, self.tile) + furthest(30.0, self.tile / 3f32.sqrt())
    }

    /// The panels no further than `near` from here that lie clear of the walls
    /// and of these others.
    fn around(&self, at: Vec2, ground: &Ground, others: &[Vec2]) -> Vec<Vec2> {
        let far = |w: &Wall| (w.out, w.from_middle - self.border - self.reach(w.out));
        let limits: Vec<(Vec2, f32)> = ground.walls.iter().map(far).collect();
        let clear = |m: &Vec2| limits.iter().all(|(out, far)| m.dot(*out) <= *far);
        let rows = (self.near / self.row()).ceil() as i32 + 1;
        let across = (self.near / self.tile).ceil() as i32 + 1;
        let (row, n) = (
            (at.y / self.row()).round() as i32,
            (at.x / self.tile).round() as i32,
        );
        (row - rows..=row + rows)
            .flat_map(|r| (n - across..=n + across).map(move |i| (i, r)))
            .map(|(i, r)| self.middle(i, r))
            .filter(|m| m.distance(at) <= self.near && clear(m))
            .filter(|m| others.iter().all(|o| o.distance(*m) > self.tile * 2.5))
            .collect()
    }
}

/// The core: the disc in the middle of the arena. Now and then it charges, and
/// then shocks whoever is on it.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct CoreDef {
    /// How far it reaches from the middle (m).
    pub radius: f32,
    /// Ticks until it begins to charge: from the start of a fight, and from
    /// one time to the next.
    pub first: u16,
    pub every: u16,
    /// Ticks it only charges, and ticks it shocks after that.
    pub warn: u16,
    pub live: u16,
    pub damage: i32,
    pub stun: u16,
}

impl CoreDef {
    pub(crate) fn check(&self, panels: Option<&PanelsDef>) -> Result<(), String> {
        if self.radius <= 0.0 || self.every < self.warn + self.live {
            return Err("core: it has to rest before it charges again".into());
        }
        // Or one that came up just before would shock them a second time.
        if panels.is_some_and(|p| self.warn < p.warn + p.live) {
            return Err("core: it has to warn for as long as a panel lasts".into());
        }
        Ok(())
    }

    fn covers(&self, at: Vec2) -> bool {
        at.length() < self.radius
    }

    fn times(&self) -> Times {
        Times {
            first: self.first,
            every: self.every,
            warn: self.warn,
            live: self.live,
        }
    }
}

/// Fire out of a ring in the floor, round the middle of the arena. One arc of it
/// burns at a time, then the next one going round.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct FireDef {
    /// The ring is this far from the middle, from its inner to its outer edge (m).
    pub from: f32,
    pub to: f32,
    /// It burns everybody whose feet are lower than this (m, the arena's own
    /// floor is at 0): a good jump goes over it.
    pub high: f32,
    /// How many arcs there are, evenly round, and how wide each is (degrees).
    /// What lies between them never burns.
    pub arcs: u8,
    pub wide: f32,
    /// Where the middle of the first one is: 0 = +Z, 90 = +X.
    pub at: f32,
    /// Ticks until an arc begins to glow: from the start of a fight, and from
    /// one to the next.
    pub first: u16,
    pub every: u16,
    /// Ticks it only glows, and ticks it burns after that.
    pub warn: u16,
    pub live: u16,
    pub damage: i32,
    pub stun: u16,
}

impl FireDef {
    pub(crate) fn check(&self) -> Result<(), String> {
        if !(0.0 < self.from && self.from < self.to) {
            return Err("fire: the ring needs a width, and a middle that is free".into());
        }
        if self.arcs == 0 || self.wide <= 0.0 || self.wide * self.arcs as f32 > 360.0 {
            return Err("fire: its arcs have to fit into the ring".into());
        }
        if self.every <= self.warn + self.live {
            return Err("fire: an arc has to be out before the next one glows".into());
        }
        Ok(())
    }

    /// The way to the middle of this arc: 0 = +Z, a quarter turn = +X.
    pub fn middle(&self, arc: u8) -> f32 {
        self.at.to_radians() + TAU * arc as f32 / self.arcs as f32
    }

    /// Whether this spot is on this arc, or less than `beside` metres inside or
    /// outside of it.
    fn covers(&self, arc: u8, at: Vec2, beside: f32) -> bool {
        let off = angle_diff(at.x.atan2(at.y), self.middle(arc)).abs();
        (self.from - beside..self.to + beside).contains(&at.length())
            && off < self.wide.to_radians() / 2.0
    }

    fn times(&self) -> Times {
        Times {
            first: self.first,
            every: self.every,
            warn: self.warn,
            live: self.live,
        }
    }
}

/// When something in the floor goes off: ticks until it begins to warn, from the
/// start of a fight and from one time to the next, and how long it warns and hurts.
#[derive(Clone, Copy)]
struct Times {
    first: u16,
    every: u16,
    warn: u16,
    live: u16,
}

/// How far something is that goes off again and again.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct Rhythm {
    /// Whether it has begun to warn since the fight began.
    begun: bool,
    /// Ticks since it last did, or since the fight began.
    clock: u16,
    /// Whom it has hurt this time: once each. Bitmask of player slots.
    struck: u16,
}

impl Rhythm {
    fn tick(&mut self, times: Times) {
        self.clock += 1;
        if self.clock >= if self.begun { times.every } else { times.first } {
            *self = Self {
                begun: true,
                ..default()
            };
        }
    }

    /// Whether it warns or hurts now.
    fn is_lit(&self, times: Times) -> bool {
        self.begun && self.clock < times.warn + times.live
    }

    /// Ticks until it hurts, 0 while it does.
    fn warning(&self, times: Times) -> u16 {
        times.warn.saturating_sub(self.clock)
    }

    /// Ticks until it warns again, 0 while it is lit.
    fn rests_for(&self, times: Times) -> u16 {
        let every = if self.begun { times.every } else { times.first };
        if self.is_lit(times) {
            0
        } else {
            every - self.clock
        }
    }
}

/// How far the core is.
#[derive(Resource, Clone, Copy, Debug, Default, PartialEq)]
pub struct Core {
    /// Practice: whether it ever charges, as with the panels.
    pub on: bool,
    rhythm: Rhythm,
}

impl Core {
    /// It rests, and takes its time again until it charges.
    pub fn start_over(&mut self) {
        *self = Self {
            on: self.on,
            ..default()
        };
    }

    /// Whether it charges or shocks now.
    pub fn is_lit(&self, def: &CoreDef) -> bool {
        self.rhythm.is_lit(def.times())
    }

    /// Ticks until it shocks, 0 while it does.
    pub fn warning(&self, def: &CoreDef) -> u16 {
        self.rhythm.warning(def.times())
    }

    /// Ticks until it charges again, 0 while it is lit. It stays at the full
    /// time as long as no fight runs, or practice has it switched off.
    pub fn rests_for(&self, def: &CoreDef) -> u16 {
        self.rhythm.rests_for(def.times())
    }

    /// Whether somebody who has watched it for `seen` ticks knows that this
    /// spot is on it.
    fn seen_at(&self, def: &CoreDef, at: Vec2, seen: u16) -> bool {
        self.is_lit(def) && self.rhythm.clock >= seen && def.covers(at)
    }
}

/// How far the fire in the floor is.
#[derive(Resource, Clone, Copy, Debug, Default, PartialEq)]
pub struct Fire {
    /// Practice: whether it ever burns, as with the panels.
    pub on: bool,
    /// Which arc glows or burns, or is the next to.
    pub arc: u8,
    rhythm: Rhythm,
}

impl Fire {
    /// It is out, and takes its time again. Where it begins is up to chance.
    pub fn start_over(&mut self) {
        *self = Self {
            on: self.on,
            ..default()
        };
    }

    /// Whether an arc glows or burns now.
    pub fn is_lit(&self, def: &FireDef) -> bool {
        self.rhythm.is_lit(def.times())
    }

    /// Ticks until it burns, 0 while it does.
    pub fn warning(&self, def: &FireDef) -> u16 {
        self.rhythm.warning(def.times())
    }

    /// Ticks until the next arc glows, 0 while one does or burns. It stays at
    /// the full time as long as no fight runs, or practice has it switched off.
    pub fn rests_for(&self, def: &FireDef) -> u16 {
        self.rhythm.rests_for(def.times())
    }

    /// Whether somebody who has watched it for `seen` ticks knows that this
    /// spot is on it, or too close to it.
    fn seen_at(&self, def: &FireDef, at: Vec2, seen: u16) -> bool {
        self.is_lit(def) && self.rhythm.clock >= seen && def.covers(self.arc, at, BESIDE_FIRE)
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
    fn seen_at(&self, def: &PanelsDef, at: Vec2, seen: u16) -> bool {
        self.clock >= seen && self.lit.iter().any(|m| def.covers(*m, at))
    }
}

/// What bots know about the floor: everything that glows, shocks or burns,
/// `notice` ticks late.
#[derive(Clone, Copy)]
pub(crate) struct Floor<'a> {
    pub panels: Option<(&'a Panels, PanelsDef)>,
    pub core: Option<(&'a Core, CoreDef)>,
    pub fire: Option<(&'a Fire, FireDef)>,
    pub notice: u16,
}

impl Floor<'_> {
    fn panel(&self, at: Vec2, seen: u16) -> bool {
        self.panels
            .is_some_and(|(panels, def)| panels.seen_at(&def, at, seen))
    }

    fn core(&self, at: Vec2, seen: u16) -> bool {
        self.core
            .is_some_and(|(core, def)| core.seen_at(&def, at, seen))
    }

    fn fire(&self, at: Vec2, seen: u16) -> bool {
        self.fire
            .is_some_and(|(fire, def)| fire.seen_at(&def, at, seen))
    }

    /// Whether they know of fire on the straight way there. Nobody starts a
    /// string or a dash through it.
    pub fn fire_between(&self, at: Vec2, to: Vec2) -> bool {
        let pieces = (at.distance(to) / 0.3).ceil().max(1.0);
        let on = |i: u32| self.fire(at.lerp(to, i as f32 / pieces), self.notice);
        self.fire.is_some() && (0..=pieces as u32).any(on)
    }

    /// Whether they know that this spot hurts, or soon will.
    pub fn hurts(&self, at: Vec2) -> bool {
        self.panel(at, self.notice) || self.core(at, self.notice) || self.fire(at, self.notice)
    }

    /// The same, with the ticks that are left until then.
    pub fn hurts_in(&self, at: Vec2) -> Option<u16> {
        let panel = self.panels.filter(|_| self.panel(at, self.notice));
        let core = self.core.filter(|_| self.core(at, self.notice));
        let fire = self.fire.filter(|_| self.fire(at, self.notice));
        let panel = panel.map(|(panels, def)| panels.warning(&def));
        let core = core.map(|(core, def)| core.warning(&def));
        let fire = fire.map(|(fire, def)| fire.warning(&def));
        [panel, core, fire].into_iter().flatten().min()
    }

    /// The way off what they stand on, and not onto the next panel if they go
    /// `far` metres. Out of the core that is away from the middle, off a ring of
    /// fire to its nearer edge.
    pub fn way_off(&self, at: Vec2, far: f32) -> Vec2 {
        let panel = |spot: Vec2| self.panel(spot, 0);
        let out = at.normalize_or(Vec2::Y);
        let fire = self.fire.filter(|_| self.fire(at, self.notice));
        let inwards = fire.is_some_and(|(_, def)| at.length() < (def.from + def.to) / 2.0);
        if fire.is_some() || self.core(at, self.notice) {
            let off = if inwards { -out } else { out };
            let clear = |way: &Vec2| !panel(at + *way * far);
            return turned(off, &TURNS[..3]).find(clear).unwrap_or(off);
        }
        let under = self
            .panels
            .and_then(|(panels, def)| panels.lit.iter().find(|m| def.covers(**m, at)));
        let out = (at - under.copied().unwrap_or_default()).normalize_or(Vec2::Y);
        let clear = |way: &Vec2| !panel(at + *way * far) && !self.core(at + *way * far, 0);
        turned(out, &TURNS).find(clear).unwrap_or(out)
    }

    /// The way to somebody at `to`, or one to the side of it that leads over
    /// nothing that hurts. Zero = better wait, also for whoever is on the core:
    /// there is no way round to them.
    pub fn way_round(&self, at: Vec2, to: Vec2) -> Vec2 {
        let clear = |way: &Vec2| {
            let ahead = [0.31, 0.62, 1.08, 1.55].map(|far| at + *way * far);
            !ahead.iter().any(|spot| self.hurts(*spot))
        };
        let ways = if self.core(to, self.notice) { 1 } else { 5 };
        let way = (to - at).normalize_or_zero();
        let turns = match self.shorter_side(at, to) {
            // Along it until it ends, a little away from it too.
            Some(side) => [0.0, 45.0, 90.0, 135.0, -45.0].map(|turn| turn * side),
            None => [0.0, 45.0, -45.0, 90.0, -90.0],
        };
        let mut ways = turned(way, &turns[..ways]);
        ways.find(clear).unwrap_or(Vec2::ZERO)
    }

    /// To which side the arc that burns ends sooner, 1 or -1 as `turned` counts,
    /// for somebody who wants to get past it.
    fn shorter_side(&self, at: Vec2, to: Vec2) -> Option<f32> {
        let (fire, def) = self.fire.filter(|(fire, def)| fire.is_lit(def))?;
        let beyond_middle = angle_diff(at.x.atan2(at.y), def.middle(fire.arc)) > 0.0;
        let inwards = to.length() < (def.from + def.to) / 2.0;
        Some(if beyond_middle == inwards { 1.0 } else { -1.0 })
    }
}

/// This way, and then more and more to the side of it.
const TURNS: [f32; 8] = [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0];

/// This way turned by each of these degrees.
fn turned(way: Vec2, turns: &[f32]) -> impl Iterator<Item = Vec2> {
    let turned = move |turn: &f32| Vec2::from_angle(turn.to_radians()).rotate(way);
    turns.iter().map(turned)
}

/// Sent when the arena shocks or burns somebody.
#[derive(Message, Clone, Debug, PartialEq)]
pub struct Shocked {
    pub tick: u64,
    pub slot: PlayerSlot,
    pub position: Vec3,
    /// What it took from health and armor together.
    pub damage: i32,
    /// Ticks it holds them: on the wire, or stunned. 0 = it does not.
    pub holds: u16,
    /// By the wire on this one of the arena's walls, otherwise by the floor: a
    /// panel, the core or fire.
    pub wall: Option<u8>,
    /// It was fire.
    pub burns: bool,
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
    ground: Res<Ground>,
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
            wall: Some(ground.nearest_wall(body.position.xz()) as u8),
            burns: false,
            knocked_out,
        });
    }
}

/// Lets the core charge, and then shock whoever is on it.
#[allow(clippy::too_many_arguments)]
pub(crate) fn core(
    mut q: Query<Victim>,
    mut core: ResMut<Core>,
    arena: Res<Arena>,
    rules: Res<MatchRules>,
    state: Res<MatchState>,
    tick: Res<SimTick>,
    mut out: MessageWriter<Shocked>,
) {
    let Some(def) = arena.0.core else {
        return;
    };
    let off = rules.mode == MatchMode::Practice && !core.on;
    if off || !rounds::fighting(Res::clone(&rules), state) {
        core.start_over();
        return;
    }
    core.rhythm.tick(def.times());
    if core.is_lit(&def) && core.warning(&def) == 0 {
        let on = |body: &Body| body.grounded && def.covers(body.position.xz());
        let blow = Blow {
            damage: def.damage,
            stun: def.stun,
            burns: false,
        };
        let struck = &mut core.rhythm.struck;
        strike(&mut q, on, struck, blow, &rules, tick.0, &mut out);
    }
}

/// Lets one arc of the ring glow and then burn whoever is in it, then the next.
#[allow(clippy::too_many_arguments)]
pub(crate) fn fire(
    mut q: Query<Victim>,
    mut fire: ResMut<Fire>,
    mut rng: ResMut<SimRng>,
    arena: Res<Arena>,
    rules: Res<MatchRules>,
    state: Res<MatchState>,
    tick: Res<SimTick>,
    mut out: MessageWriter<Shocked>,
) {
    let Some(def) = arena.0.fire else {
        return;
    };
    let off = rules.mode == MatchMode::Practice && !fire.on;
    if off || !rounds::fighting(Res::clone(&rules), state) {
        fire.start_over();
        return;
    }
    if fire.rhythm == Rhythm::default() {
        fire.arc = rng.below(def.arcs.into()) as u8;
    }
    let was_lit = fire.is_lit(&def);
    fire.rhythm.tick(def.times());
    if was_lit && !fire.is_lit(&def) {
        fire.arc = (fire.arc + 1) % def.arcs;
    }
    if fire.is_lit(&def) && fire.warning(&def) == 0 {
        let arc = fire.arc;
        let on =
            |body: &Body| body.position.y < def.high && def.covers(arc, body.position.xz(), 0.0);
        let blow = Blow {
            damage: def.damage,
            stun: def.stun,
            burns: true,
        };
        let struck = &mut fire.rhythm.struck;
        strike(&mut q, on, struck, blow, &rules, tick.0, &mut out);
    }
}

/// Lights the panels, lets them glow and then shock whoever stands on them.
#[allow(clippy::too_many_arguments)]
pub(crate) fn panels(
    mut q: Query<Victim>,
    mut panels: ResMut<Panels>,
    core: Res<Core>,
    mut rng: ResMut<SimRng>,
    arena: Res<Arena>,
    ground: Res<Ground>,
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
        // Never one on the core while that is lit.
        let lit = arena.0.core.filter(|def| core.is_lit(def));
        let clear = |m: &Vec2| {
            let inwards = m.length() - def.reach(-m.normalize_or_zero());
            lit.is_none_or(|core| inwards > core.radius)
        };
        for (_, at) in there {
            let mut spots = def.around(at, &ground, &panels.lit);
            spots.retain(clear);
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
    let Panels { lit, struck, .. } = &mut *panels;
    let here = |at: Vec2| lit.iter().any(|m| def.covers(*m, at));
    let on = |body: &Body| body.grounded && here(body.position.xz());
    let blow = Blow {
        damage: def.damage,
        stun: def.stun,
        burns: false,
    };
    strike(&mut q, on, struck, blow, &rules, tick.0, &mut out);
}

/// What the floor does to whoever it gets.
struct Blow {
    damage: i32,
    stun: u16,
    burns: bool,
}

/// The floor strikes everybody who is `on` the part of it that hurts, but nobody
/// in `struck`. Electricity needs a foot on the floor: a jump or being thrown
/// keeps it off. Nothing else does, a guard neither.
fn strike(
    q: &mut Query<Victim>,
    on: impl Fn(&Body) -> bool,
    struck: &mut u16,
    blow: Blow,
    rules: &MatchRules,
    tick: u64,
    out: &mut MessageWriter<Shocked>,
) {
    for (slot, robot, mut body, mut state, mut health, mut meters, mut combo, _) in q {
        let bit = 1u16 << slot.0.min(15);
        let lying = matches!(*state, FighterState::Knockdown { .. });
        // Whoever lies there or flies through only takes the damage.
        let goes_on = lying || matches!(*state, FighterState::Launched { .. });
        let untouched = state.is_invulnerable(&robot.0) && !lying || meters.safe > 0;
        if *struck & bit != 0 || untouched || !on(&body) {
            continue;
        }
        *struck |= bit;
        let (health, combo) = (&mut *health, &mut *combo);
        let damage = hurt(rules, blow.damage, &state, health, &mut meters, combo);
        let knocked_out = health.current == 0;
        let mut holds = 0;
        if knocked_out {
            *state = FighterState::KnockedOut { ticks: 0 };
            body.velocity = Vec3::Y * 4.0;
            body.grounded = false;
        } else if !goes_on && !state.has_armor(&robot.0) {
            let worn = 1.0 - rules.hitstun_decay * (combo.wear - 1) as f32;
            let stun = blow.stun as f32 * worn.max(rules.min_hitstun_scale);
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
            tick,
            slot: *slot,
            position: body.position,
            damage,
            holds,
            wall: None,
            burns: blow.burns,
            knocked_out,
        });
    }
}
