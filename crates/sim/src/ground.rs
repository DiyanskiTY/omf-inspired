//! Where the floor of an arena ends (DECISIONS #99), and how high it is
//! (#104). Every question about walls, steps and stairs is answered here, for
//! any shape, so nothing else needs to know what an arena looks like.

use std::f32::consts::TAU;

use bevy::prelude::*;
use serde::{Deserialize, Serialize};

use crate::Arena;
use crate::data::ArenaDef;
use crate::fighter::{Body, forward};

/// What you walk over without a jump or a fall (m), and how much lower than a
/// step your feet may still be when you land on it.
pub const CLIMB: f32 = 0.35;
/// The highest and lowest floor (m): low enough to jump onto.
const HIGHEST: f32 = 1.2;
/// Stairs rise at most this much for each metre, or the floor under the front
/// of a body would be more than a `CLIMB` above its feet.
const STEEPEST: f32 = 0.5;
/// Whoever comes down right beside a step moves clear of it by this much a tick
/// (m), instead of all at once.
const EASE: f32 = 0.1;
/// Whoever attacks or guards stays this far (m) from an edge.
const HOLD: f32 = 0.1;
/// Just beside a line, to see how high the floor is there (m).
const BESIDE: f32 = 0.02;
/// A way with a jump in it counts as this much longer (m) for bots.
const JUMP_COSTS: f32 = 3.0;

/// The shape of an arena or a part of it inside its `half_extents`. Never one
/// that bends inwards: whoever is in front of all walls is inside.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub enum Outline {
    /// Four walls, longer one way if the half extents differ.
    #[default]
    Square,
    /// This many walls of the same length, all as far from the middle as the
    /// half extents say. The first one is straight ahead (+Z).
    Sides(u8),
}

/// A raised or sunken part of the floor. One further down in the list lies on
/// top of those before it.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct PartDef {
    /// Its middle (x, z).
    pub at: (f32, f32),
    pub half_extents: (f32, f32),
    #[serde(default)]
    pub outline: Outline,
    /// How high its floor is (m). The arena's own is at 0.
    pub height: f32,
    /// At least one: nobody has to jump to get anywhere.
    pub stairs: Vec<StairsDef>,
}

/// Stairs to a part. They lie on the lower floor: beside a raised part, inside
/// a sunken one.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct StairsDef {
    /// In the middle of which side of the part: the way out of it in degrees,
    /// 0 = +Z, 90 = +X.
    pub side: f32,
    /// How wide they are, and how far they run (m).
    pub wide: f32,
    pub long: f32,
}

/// One straight wall. The arena is on the other side of it than `out` points.
/// Also the side of a part, seen from the middle of that part.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Wall {
    /// The way out, straight through it (x, z).
    pub out: Vec2,
    pub from_middle: f32,
    pub length: f32,
}

impl Wall {
    /// How far a body of this size is into it. Negative = still free.
    fn depth(&self, at: Vec2, radius: f32) -> f32 {
        at.dot(self.out) - (self.from_middle - radius)
    }

    /// Without the part that goes into the wall or away from it.
    fn along(&self, v: Vec2) -> Vec2 {
        let side = self.out.perp();
        side * v.dot(side)
    }

    /// Touching it from inside, at the same place along the wall.
    fn touching(&self, at: Vec2, radius: f32) -> Vec2 {
        // Rounding must not leave them inside a slanted wall: every tick would
        // stop them again, also on their way out. Straight walls are exact.
        let slanted = self.out.x != 0.0 && self.out.y != 0.0;
        let hair = if slanted { 1e-4 } else { 0.0 };
        self.along(at) + self.out * (self.from_middle - radius - hair)
    }

    /// Both ways along it, in the same order for walls across from each other.
    pub(crate) fn ways(&self) -> [Vec2; 2] {
        let side = self.out.perp();
        let backwards = side.y < 0.0 || side.y == 0.0 && side.x < 0.0;
        let side = if backwards { -side } else { side };
        [side, -side]
    }
}

/// Going round, the first one straight ahead (+Z), the next towards +X.
fn sides((hx, hz): (f32, f32), outline: Outline) -> Vec<Wall> {
    let sides = match outline {
        Outline::Square => 4,
        Outline::Sides(n) => n,
    };
    // Exactly straight, not a rounding error beside it.
    let straight = |a: f32| if a.abs() < 1e-6 { 0.0 } else { a };
    let planes: Vec<(Vec2, f32)> = (0..sides)
        .map(|i| {
            let f = forward(TAU * i as f32 / sides as f32);
            let out = Vec2::new(straight(f.x), straight(f.z));
            (out, if out.x == 0.0 { hz } else { hx })
        })
        .collect();
    planes
        .iter()
        .enumerate()
        .map(|(i, (out, from_middle))| {
            // From the corner with the next wall to the same one mirrored.
            let (next, its) = planes[(i + 1) % planes.len()];
            let half = (its - from_middle * out.dot(next)) / out.perp_dot(next).abs();
            Wall {
                out: *out,
                from_middle: *from_middle,
                length: half * 2.0,
            }
        })
        .collect()
}

/// Stairs as they lie in the arena: an even slope, whatever they look like.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Stairs {
    /// The middle of their upper end, and the way down from there.
    pub top: Vec2,
    pub down: Vec2,
    pub wide: f32,
    pub long: f32,
    /// How high the floor is at the upper and at the lower end.
    pub high: f32,
    pub low: f32,
    /// Within their part, which is lower than what is around it.
    inside: bool,
    /// How far a round part lies behind the straight upper end at most.
    behind: f32,
}

impl Stairs {
    fn floor_at(&self, at: Vec2) -> Option<f32> {
        let from_top = at - self.top;
        let (along, across) = (from_top.dot(self.down), from_top.dot(self.down.perp()));
        let on = (-self.behind..=self.long).contains(&along) && across.abs() <= self.wide / 2.0;
        on.then(|| self.high + (self.low - self.high) * (along / self.long).clamp(0.0, 1.0))
    }

    /// The middle of the lower end.
    fn foot(&self) -> Vec2 {
        self.top + self.down * self.long
    }

    /// Left and right corner of the upper end, right and left of the lower one,
    /// as you look down them.
    pub fn corners(&self) -> [Vec2; 4] {
        let side = self.down.perp() * self.wide / 2.0;
        let (top, foot) = (self.top, self.foot());
        [top - side, top + side, foot + side, foot - side]
    }
}

/// A raised or sunken part as it lies in the arena.
#[derive(Clone, Debug, PartialEq)]
pub struct Part {
    pub middle: Vec2,
    pub height: f32,
    pub sides: Vec<Wall>,
    pub stairs: Vec<Stairs>,
}

impl Part {
    fn new(def: &PartDef, below: &Ground) -> Self {
        let mut part = Self {
            middle: Vec2::from(def.at),
            height: def.height,
            sides: sides(def.half_extents, def.outline),
            stairs: Vec::new(),
        };
        for s in &def.stairs {
            let way = forward(s.side.to_radians()).xz();
            let Some(side) = part.sides.iter().find(|side| side.out.dot(way) > 0.9999) else {
                continue; // refused by `check`
            };
            let edge = part.middle + side.out * side.from_middle;
            let around = below.floor_at(edge + side.out * BESIDE);
            let raised = part.height > around;
            part.stairs.push(Stairs {
                top: edge,
                down: if raised { side.out } else { -side.out },
                wide: s.wide,
                long: s.long,
                high: part.height.max(around),
                low: if raised {
                    below.floor_at(edge + side.out * (s.long + BESIDE))
                } else {
                    part.height
                },
                inside: !raised,
                behind: if raised { side.from_middle } else { 0.0 },
            });
        }
        part
    }

    /// The floor here, if it is `below` without this part.
    fn floor_at(&self, at: Vec2, below: f32) -> f32 {
        let from_middle = at - self.middle;
        let inside = self.sides.iter().all(|s| s.depth(from_middle, 0.0) <= 0.0);
        let mut stairs = self.stairs.iter().filter(|s| s.inside == inside);
        match stairs.find_map(|s| s.floor_at(at)) {
            Some(height) => height,
            None if inside => self.height,
            None => below,
        }
    }

    /// Its corners, in the order of its sides: the first is where the first two
    /// meet.
    pub fn corners(&self) -> Vec<Vec2> {
        let corner = |(i, s): (usize, &Wall)| {
            let next = &self.sides[(i + 1) % self.sides.len()];
            let along = s.out.perp() * s.out.perp().dot(next.out).signum();
            self.middle + s.out * s.from_middle + along * s.length / 2.0
        };
        self.sides.iter().enumerate().map(corner).collect()
    }
}

/// A line on which the floor may change its height.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Edge {
    from: Vec2,
    to: Vec2,
}

/// An edge as somebody next to it finds it.
struct Step {
    /// The way from the higher floor to the lower one, at its ends round them.
    down: Vec2,
    /// How far they are from it, on the lower side. Negative = on the upper.
    distance: f32,
    /// The same measured straight across it.
    across: Vec2,
    beyond: f32,
    /// How high the floor is on both sides.
    high: f32,
    low: f32,
}

/// The way of a bot to somebody.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) struct Route {
    /// Where to go first.
    pub to: Vec2,
    /// Now, or it runs into a step.
    pub jump: bool,
}

/// The floor and its walls, laid from the [`Arena`] at the start of a tick.
#[derive(Resource, Clone, Debug, Default, PartialEq)]
pub struct Ground {
    /// Going round, the first one straight ahead (+Z), the next towards +X.
    pub walls: Vec<Wall>,
    /// What is higher or lower than the rest, the uppermost last.
    pub parts: Vec<Part>,
    /// The sides of all parts and of all stairs.
    edges: Vec<Edge>,
}

impl Ground {
    pub fn new(arena: &ArenaDef) -> Self {
        let mut ground = Self {
            walls: sides(arena.half_extents, arena.outline),
            ..default()
        };
        for def in &arena.parts {
            let part = Part::new(def, &ground);
            let corners = part.corners();
            let round = |i: usize| Edge {
                from: corners[i],
                to: corners[(i + 1) % corners.len()],
            };
            ground.edges.extend((0..corners.len()).map(round));
            for [left, right, right_foot, left_foot] in part.stairs.iter().map(Stairs::corners) {
                ground.edges.extend([
                    Edge {
                        from: left,
                        to: left_foot,
                    },
                    Edge {
                        from: right,
                        to: right_foot,
                    },
                ]);
            }
            ground.parts.push(part);
        }
        ground
    }

    /// What is wrong with the parts of this arena, if anything.
    pub(crate) fn check(arena: &ArenaDef) -> Result<(), String> {
        if arena.parts.is_empty() {
            return Ok(());
        }
        if arena.panels.is_some() || arena.core.is_some() {
            return Err("panels and the core need a flat floor".into());
        }
        let ground = Self::new(arena);
        for (i, (def, part)) in arena.parts.iter().zip(&ground.parts).enumerate() {
            let wrong = |what: &str| Err(format!("part {i}: {what}"));
            if matches!(def.outline, Outline::Sides(n) if n < 4 || def.half_extents.0 != def.half_extents.1)
            {
                return wrong("equal sides need at least four, and the same half extents");
            }
            if part.height.abs() > HIGHEST {
                return wrong("too high or too deep to jump out of it");
            }
            if def.stairs.is_empty() || part.stairs.len() < def.stairs.len() {
                return wrong("it needs stairs, each on one of its sides");
            }
            for s in &part.stairs {
                if s.high - s.low <= CLIMB {
                    return wrong("either as high as what is around it, or a real step");
                }
                if (s.high - s.low) / s.long > STEEPEST + 1e-4 {
                    return wrong("stairs too steep to walk up");
                }
                let across = |c: Vec2| (c - s.top).dot(s.down.perp()).abs();
                let half = part.corners().into_iter().map(across).fold(0.0, f32::max);
                if s.wide > half * 2.0 {
                    return wrong("stairs wider than the part itself");
                }
            }
        }
        Ok(())
    }

    /// How high the floor is here.
    pub fn floor_at(&self, at: Vec2) -> f32 {
        let on = |below: f32, part: &Part| part.floor_at(at, below);
        self.parts.iter().fold(0.0, on)
    }

    /// What this edge is for somebody here.
    fn step(&self, edge: &Edge, at: Vec2) -> Step {
        let along = edge.to - edge.from;
        let length = along.length();
        let along = along / length;
        let far = (at - edge.from).dot(along);
        let look = edge.from + along * far.clamp(0.0, length);
        let out = along.perp();
        let (a, b) = (
            self.floor_at(look + out * BESIDE),
            self.floor_at(look - out * BESIDE),
        );
        let (out, high, low) = if a > b { (-out, a, b) } else { (out, b, a) };
        // Beside its end you are next to a corner, and go round it.
        let from_it = at - look;
        let past = (-far).max(far - length).max(0.0);
        let beyond = (at - edge.from).dot(out);
        let (down, distance) = if past > 0.0 && from_it.length() > 1e-4 {
            (from_it.normalize(), from_it.length())
        } else {
            (out, beyond)
        };
        Step {
            down,
            distance,
            across: out,
            beyond,
            high,
            low,
        }
    }

    /// The steps too high for feet at `y` that a body of this size is in here.
    fn steps_at(&self, at: Vec2, y: f32, radius: f32) -> impl Iterator<Item = (usize, Step)> {
        self.edges.iter().enumerate().filter_map(move |(i, edge)| {
            let step = self.step(edge, at);
            (step.distance < radius && step.distance > -radius && step.high > y + CLIMB)
                .then_some((i, step))
        })
    }

    /// Whether this spot is at least this far from every wall.
    pub fn has(&self, at: Vec2, room: f32) -> bool {
        self.walls.iter().all(|w| w.depth(at, room) <= 0.0)
    }

    /// The walls that a body of this size would be in here.
    pub fn walls_at(&self, at: Vec2, radius: f32) -> impl Iterator<Item = &Wall> {
        self.walls.iter().filter(move |w| w.depth(at, radius) > 0.0)
    }

    /// Which wall is closest to this spot.
    pub fn nearest_wall(&self, at: Vec2) -> usize {
        let depth = |i: &usize| self.walls[*i].depth(at, 0.0);
        (0..self.walls.len())
            .max_by(|a, b| depth(a).total_cmp(&depth(b)))
            .unwrap_or(0)
    }

    /// The same spot, or the one where the walls stop a body of this size.
    /// Once round is enough: at a corner the next wall never pushes them back
    /// into the one before it.
    pub fn inside(&self, at: Vec2, radius: f32) -> Vec2 {
        let stop = |at: Vec2, w: &Wall| {
            if w.depth(at, radius) > 0.0 {
                w.touching(at, radius)
            } else {
                at
            }
        };
        self.walls.iter().fold(at, stop)
    }

    /// Steps stop whoever comes against them from below. `keep` = and nobody
    /// goes over an edge: they attack or guard.
    pub(crate) fn stop_at_steps(&self, body: &mut Body, radius: f32, keep: bool) {
        if self.parts.is_empty() {
            return;
        }
        let (y, from) = (body.position.y, body.prev_position.xz());
        if keep {
            for edge in &self.edges {
                let at = body.position.xz();
                let step = self.step(edge, at);
                let falls = (y - CLIMB..=y + CLIMB).contains(&step.high)
                    && step.low < y - CLIMB
                    && self.floor_at(at + step.across * HOLD * 1.01) < y - CLIMB;
                // Not closer to the edge than this, or than they were.
                let before = (from - edge.from).dot(step.across);
                let most = before.max(-HOLD);
                if falls && before <= 0.0 && step.beyond > most {
                    push(body, step.across, most - step.beyond);
                }
            }
        }
        for edge in &self.edges {
            let into = |at: Vec2| {
                let step = self.step(edge, at);
                let beside = step.distance < radius && step.distance > -radius;
                (beside && step.high > y + CLIMB).then_some((step.down, radius - step.distance))
            };
            if let Some((down, deep)) = into(body.position.xz()) {
                // Nobody gets deeper into it than they were, and out of it soon.
                let before = into(from).map_or(0.0, |(_, deep)| deep);
                push(body, down, (deep - (before - EASE).max(0.0)).max(0.0));
            }
        }
        // Between several of them one may push into the next: then nobody moves.
        let floor = self.floor_at(body.position.xz());
        if floor > y + CLIMB || keep && floor < y - CLIMB {
            body.position = with_flat(body.position, from);
        }
    }

    /// Feet on the floor, or off it where it ends. Nobody is ever in it.
    pub(crate) fn settle(&self, body: &mut Body) {
        let floor = self.floor_at(body.position.xz());
        if body.grounded && floor < body.position.y - CLIMB {
            body.grounded = false;
        } else if body.grounded || body.position.y < floor {
            body.position.y = floor;
        }
    }

    /// Walls stop whoever walks, slides or is pushed into them.
    pub(crate) fn stop(&self, body: &mut Body, radius: f32) {
        for w in &self.walls {
            if w.depth(body.position.xz(), radius) > 0.0 {
                let at = w.touching(body.position.xz(), radius);
                body.position = with_flat(body.position, at);
                body.velocity = with_flat(body.velocity, w.along(body.velocity.xz()));
            }
        }
    }

    /// Somebody who flies into a wall faster than `speed` comes back with
    /// `keep` of it, in a corner off one after the other. False = nothing to
    /// bounce off.
    pub(crate) fn bounce(&self, body: &mut Body, radius: f32, speed: f32, keep: f32) -> bool {
        let mut bounced = false;
        for w in &self.walls {
            let flat = body.velocity.xz();
            let into = flat.dot(w.out);
            if w.depth(body.position.xz(), radius) > 0.0 && into > speed {
                let back = w.along(flat) - w.out * (into * keep);
                body.velocity = with_flat(body.velocity, back);
                bounced = true;
            }
        }
        bounced
    }

    /// The same off the side of a step.
    pub(crate) fn bounce_off_step(
        &self,
        body: &mut Body,
        radius: f32,
        speed: f32,
        keep: f32,
    ) -> bool {
        let at = body.position;
        let hit = self
            .steps_at(at.xz(), at.y, radius)
            .map(|(_, step)| step.down)
            .find(|down| -body.velocity.xz().dot(*down) > speed);
        let Some(down) = hit else {
            return false;
        };
        let into = -body.velocity.xz().dot(down);
        let back = body.velocity.xz() + down * (into * (1.0 + keep));
        body.velocity = with_flat(body.velocity, back);
        true
    }

    /// Whether a flying blade that went from here to there in one tick ends: in
    /// the floor, or at the side of a step that is higher than its lower part.
    pub(crate) fn ends(&self, from: Vec3, to: Vec3, radius: f32) -> bool {
        let floor = self.floor_at(to.xz());
        let side = floor > self.floor_at(from.xz()) + CLIMB;
        to.y < floor || side && to.y - radius / 2.0 < floor
    }

    /// Where somebody ends who goes straight on for `way` from here, with
    /// everything that is in it.
    pub(crate) fn end_of(&self, from: Vec3, way: Vec2, radius: f32) -> Vec2 {
        if self.parts.is_empty() {
            return self.inside(from.xz() + way, radius);
        }
        let mut body = Body::at(from, 0.0);
        let pieces = (way.length() / 0.2).ceil().max(1.0);
        for _ in 0..pieces as u32 {
            body.prev_position = body.position;
            let next = body.position.xz() + way / pieces;
            body.position = with_flat(body.position, next);
            self.stop_at_steps(&mut body, radius, false);
            self.stop(&mut body, radius);
            body.position.y = self.floor_at(body.position.xz());
        }
        body.position.xz()
    }

    /// Both ways along everything that ends the straight way there.
    pub(crate) fn ways_along(&self, from: Vec3, way: Vec2, radius: f32) -> Vec<Vec2> {
        let mut ways: Vec<Vec2> = self
            .walls_at(from.xz() + way, radius)
            .flat_map(Wall::ways)
            .collect();
        if !self.parts.is_empty() {
            let end = self.end_of(from, way, radius);
            let y = self.floor_at(end);
            for (i, _) in self.steps_at(end, y, radius + BESIDE) {
                let along = (self.edges[i].to - self.edges[i].from).normalize();
                ways.extend([along, -along]);
            }
        }
        ways
    }

    /// How far somebody at `from` can go straight there until a step is in
    /// their way. `None` = all of it.
    fn blocked(&self, from: Vec3, to: Vec2) -> Option<f32> {
        let way = to - from.xz();
        let far = way.length();
        let way = way.normalize_or_zero();
        let mut y = from.y;
        (1..=(far / 0.2) as u32).map(|i| i as f32 * 0.2).find(|d| {
            let floor = self.floor_at(from.xz() + way * *d);
            let blocked = floor > y + CLIMB;
            if !blocked {
                y = floor;
            }
            blocked
        })
    }

    /// Whether a step up is in the way there.
    pub(crate) fn step_between(&self, from: Vec3, to: Vec2) -> bool {
        !self.parts.is_empty() && self.blocked(from, to).is_some()
    }

    /// How a bot gets to somebody: straight, up the stairs, or with a jump onto
    /// the step that is in the way, but not where it burns.
    pub(crate) fn route(&self, from: Vec3, to: Vec2, radius: f32, burns: bool) -> Route {
        let straight = Route { to, jump: false };
        if self.parts.is_empty() {
            return straight;
        }
        let Some(gap) = self.blocked(from, to) else {
            return straight;
        };
        let at = from.xz();
        let over = Route {
            to,
            // Its feet are high enough when it gets there.
            jump: gap < radius + 0.9 && !burns,
        };
        let jump_costs = if burns { 100.0 } else { JUMP_COSTS };
        let mut best = (at.distance(to) + jump_costs, over);
        for s in self.parts.iter().flat_map(|p| &p.stairs) {
            if s.high <= from.y + CLIMB {
                continue;
            }
            // A little beyond both ends.
            let (top, foot) = (s.top - s.down * 0.4, s.foot() + s.down * 0.4);
            let (first, before) = if self.blocked(from, top).is_none() {
                (top, at.distance(top))
            } else if self.blocked(from, foot).is_none() {
                (foot, at.distance(foot) + foot.distance(top))
            } else {
                continue;
            };
            let up = with_flat(Vec3::Y * s.high, top);
            let jumps = self.blocked(up, to).map_or(0.0, |_| JUMP_COSTS);
            let whole = before + top.distance(to) + jumps;
            if whole < best.0 {
                let route = Route {
                    to: first,
                    jump: false,
                };
                best = (whole, route);
            }
        }
        best.1
    }
}

/// Moves somebody this far, and takes away the speed they had against it.
fn push(body: &mut Body, way: Vec2, far: f32) {
    let way = way * if far < 0.0 { -1.0 } else { 1.0 };
    let at = body.position.xz() + way * far.abs();
    body.position = with_flat(body.position, at);
    let against = body.velocity.xz().dot(way).min(0.0);
    let left = body.velocity.xz() - way * against;
    body.velocity = with_flat(body.velocity, left);
}

/// The height stays as it is.
pub(crate) fn with_flat(v: Vec3, flat: Vec2) -> Vec3 {
    Vec3::new(flat.x, v.y, flat.y)
}

pub(crate) fn lay(arena: Res<Arena>, mut ground: ResMut<Ground>) {
    *ground = Ground::new(&arena.0);
}
