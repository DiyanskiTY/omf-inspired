//! Zone mode: a ring on the floor counts. The team with more fighters in it
//! scores, it moves every now and then, and whoever is knocked out comes back
//! after a while. One long fight without rounds; countdown and end are in
//! `rounds`. Any number of teams.

use std::f32::consts::TAU;

use bevy::prelude::*;
use serde::{Deserialize, Serialize};

use crate::fighter::*;
use crate::input::ControlInput;
use crate::rounds::{fresh, still_fighting};
use crate::{Arena, Ground, MatchMode, MatchRules, MatchState, SimRng, TICK_HZ};

/// Numbers of zone mode (`zone` in `combat.ron`).
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ZoneRules {
    /// Points a team needs to win. It gets one for every second it scores.
    pub to_win: u16,
    /// The same when nobody has a teammate.
    pub to_win_alone: u16,
    /// The longest a match can last.
    pub fight_ticks: u16,
    /// From one move of the ring to the next.
    pub stay_ticks: u16,
    /// So long before it moves everybody sees where to.
    pub announce_ticks: u16,
    /// From a knockout until they are back.
    pub back_ticks: u16,
    /// Then nobody can hit them for so long, unless they strike or step into
    /// the ring.
    pub safe_ticks: u16,
    /// They come back at least this far from every enemy, if there is such a
    /// place, and about this far from the ring (metres).
    pub back_from_enemies: f32,
    pub back_from_zone: f32,
}

impl Default for ZoneRules {
    fn default() -> Self {
        Self {
            to_win: 60,
            to_win_alone: 40,
            fight_ticks: 18000,
            stay_ticks: 1800,
            announce_ticks: 300,
            back_ticks: 300,
            safe_ticks: 120,
            back_from_enemies: 12.0,
            back_from_zone: 14.0,
        }
    }
}

/// Where the ring can be in an arena.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ZonesDef {
    /// From its middle to its edge (metres).
    pub radius: f32,
    /// It is at the first one when a match begins, so that one has to be as far
    /// from both teams.
    pub places: Vec<PlaceDef>,
}

/// One of the places of the ring.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct PlaceDef {
    /// What you call it in a team.
    pub name: String,
    /// Its middle (x, z).
    pub at: (f32, f32),
}

impl ZonesDef {
    /// What is wrong with it, if anything.
    pub(crate) fn check(&self, ground: &Ground) -> Result<(), String> {
        if self.places.len() < 2 {
            return Err("the zone needs two places at least, or it can't move".into());
        }
        if self.radius < 1.0 {
            return Err("the zone is too small to stand in".into());
        }
        for (i, place) in self.places.iter().enumerate() {
            if !ground.has(self.middle(i), self.radius) {
                return Err(format!("the zone '{}' goes into a wall", place.name));
            }
            let close = |o: usize| self.middle(o).distance(self.middle(i)) < self.radius * 2.0;
            if (0..i).any(close) {
                return Err(format!("the zone '{}' lies on another one", place.name));
            }
        }
        Ok(())
    }

    pub fn middle(&self, place: usize) -> Vec2 {
        self.places[place].at.into()
    }

    /// Whether somebody whose middle is here is in it. Their height does not
    /// matter.
    pub fn covers(&self, place: usize, at: Vec2) -> bool {
        at.distance(self.middle(place)) < self.radius
    }
}

/// How a team stands.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ZoneTeam {
    pub team: Team,
    /// Ticks it has scored.
    pub ticks: u32,
    /// Its fighters in the ring now, without those who are out.
    pub inside: u8,
}

impl ZoneTeam {
    /// One for every whole second. Only these count, because only these are
    /// seen.
    pub fn points(&self) -> u32 {
        self.ticks / TICK_HZ as u32
    }
}

/// Where the ring is and how the teams stand. Means something in zone mode only.
#[derive(Resource, Clone, Debug, Default, PartialEq, Eq)]
pub struct Zone {
    /// Which of the places of the arena counts now.
    pub at: usize,
    /// Which one is next, once everybody can see it.
    pub next: Option<usize>,
    /// Ticks until it moves.
    pub left: u16,
    /// Who scores now: the only team with that many in it.
    pub holds: Option<Team>,
    /// In the order of the teams, empty before the first tick.
    pub teams: Vec<ZoneTeam>,
    /// Points that win this match.
    pub to_win: u16,
}

impl Zone {
    /// Who has won, `None` while it goes on. More than one = a draw, which only
    /// the clock can bring: no two teams score on the same tick.
    pub(crate) fn winners(&self, time_up: bool) -> Option<Vec<Team>> {
        let most = self.teams.iter().map(ZoneTeam::points).max()?;
        let best = self.teams.iter().filter(|t| t.points() == most);
        let done = time_up || most >= self.to_win.into();
        done.then(|| best.map(|t| t.team).collect())
    }
}

/// Who scores, and where the ring goes.
pub(crate) fn hold(
    mut zone: ResMut<Zone>,
    mut fighters: Query<(&Team, &Body, &FighterState, &mut Meters)>,
    arena: Res<Arena>,
    rules: Res<MatchRules>,
    state: Res<MatchState>,
    mut rng: ResMut<SimRng>,
) {
    let (zone, times) = (&mut *zone, rules.zone);
    if zone.teams.is_empty() {
        let mut all: Vec<Team> = fighters.iter().map(|f| *f.0).collect();
        all.sort();
        let fighters = all.len();
        all.dedup();
        let alone = fighters == all.len();
        let start = |team| ZoneTeam {
            team,
            ticks: 0,
            inside: 0,
        };
        *zone = Zone {
            left: times.stay_ticks,
            to_win: [times.to_win, times.to_win_alone][usize::from(alone)],
            teams: all.into_iter().map(start).collect(),
            ..default()
        };
    }
    let Some(def) = arena.0.zones.as_ref().filter(|_| still_fighting(&state)) else {
        return;
    };

    for team in &mut zone.teams {
        team.inside = 0;
    }
    for (team, body, state, mut meters) in &mut fighters {
        let out = matches!(state, FighterState::KnockedOut { .. });
        let inside = !out && def.covers(zone.at, body.position.xz());
        if inside && let Some(t) = zone.teams.iter_mut().find(|t| t.team == *team) {
            t.inside += 1;
        }
        meters.safe = if inside || state.strikes() {
            0
        } else {
            meters.safe.saturating_sub(1)
        };
    }
    let most = zone.teams.iter().map(|t| t.inside).max().unwrap_or(0);
    let mut best = zone.teams.iter_mut().filter(|t| t.inside == most);
    zone.holds = None;
    if let (Some(team), None) = (best.next(), best.next()) {
        team.ticks += 1;
        zone.holds = Some(team.team);
    }

    zone.left = zone.left.saturating_sub(1);
    if zone.next.is_none() && zone.left <= times.announce_ticks {
        // Any other one, each as likely.
        let other = rng.below(def.places.len() as u32 - 1) as usize;
        zone.next = Some(other + usize::from(other >= zone.at));
    }
    if zone.left == 0 {
        zone.at = zone.next.take().unwrap_or(zone.at);
        zone.left = times.stay_ticks;
    }
}

/// Directions in which somebody can come back, and how far from the wall (m).
const WAYS_BACK: usize = 24;
const FROM_WALL: f32 = 2.5;
/// Room they need round them: nobody else, and no step.
const ROOM: f32 = 2.0;
const LEVEL: f32 = 0.8;

type Somebody<'a> = (Entity, &'a PlayerSlot, &'a Team, &'a Body, &'a FighterState);

/// Brings back whoever has been out for long enough, as if the match had just
/// begun for them.
pub(crate) fn come_back(
    mut commands: Commands,
    fighters: Query<Somebody>,
    zone: Res<Zone>,
    arena: Res<Arena>,
    ground: Res<Ground>,
    rules: Res<MatchRules>,
    state: Res<MatchState>,
) {
    let Some(def) = &arena.0.zones else {
        return;
    };
    if !still_fighting(&state) {
        return;
    }
    let mut all: Vec<_> = fighters.iter().collect();
    all.sort_by_key(|f| *f.1);
    let (out, mut there): (Vec<_>, Vec<_>) = all
        .into_iter()
        .map(|(e, _, team, body, state)| (e, *team, body.position.xz(), *state))
        .partition(|f| matches!(f.3, FighterState::KnockedOut { .. }));
    for (e, team, _, state) in out {
        if !matches!(state, FighterState::KnockedOut { ticks } if ticks >= rules.zone.back_ticks) {
            continue;
        }
        let others: Vec<(Team, Vec2)> = there.iter().map(|f| (f.1, f.2)).collect();
        let at = way_back(&ground, def, &zone, &rules.zone, team, &others);
        let to = def.middle(zone.next.unwrap_or(zone.at)) - at;
        let start = StartPlace {
            position: Vec3::new(at.x, ground.floor_at(at), at.y),
            facing: to.x.atan2(to.y),
        };
        let safe = rules.zone.safe_ticks;
        commands.queue(move |world: &mut World| {
            let held = world.get::<ControlInput>(e).map(|input| input.previous);
            fresh(world, e, start);
            if let Some(mut meters) = world.get_mut::<Meters>(e) {
                meters.safe = safe;
            }
            // A button they still hold is no new press, or they would strike
            // and lose their protection at once.
            if let (Some(held), Some(mut input)) = (held, world.get_mut::<ControlInput>(e)) {
                input.previous = held;
            }
        });
        there.push((e, team, at, FighterState::Free));
    }
}

/// Where somebody of this team comes back: along the walls, away from enemies,
/// not in the ring, but not further from it than needed. `others`: everybody
/// who is not out.
fn way_back(
    ground: &Ground,
    def: &ZonesDef,
    zone: &Zone,
    rules: &ZoneRules,
    team: Team,
    others: &[(Team, Vec2)],
) -> Vec2 {
    let spot = |i: usize| {
        let way = Vec2::from_angle(TAU * i as f32 / WAYS_BACK as f32);
        let to_wall = ground.walls.iter().filter_map(|w| {
            let straight = w.out.dot(way);
            (straight > 0.01).then(|| (w.from_middle - FROM_WALL) / straight)
        });
        way * to_wall.fold(f32::MAX, f32::min)
    };
    let level = |at: Vec2| {
        let here = ground.floor_at(at);
        let round = (0..8).map(|i| at + Vec2::from_angle(TAU * i as f32 / 8.0) * LEVEL);
        round
            .map(|p| ground.floor_at(p))
            .all(|floor| (floor - here).abs() < 0.01)
    };
    let free = |at: &Vec2| {
        let in_ring = [Some(zone.at), zone.next]
            .into_iter()
            .flatten()
            .any(|place| def.covers(place, *at));
        !in_ring && level(*at) && others.iter().all(|o| o.1.distance(*at) >= ROOM)
    };
    let ring = def.middle(zone.next.unwrap_or(zone.at));
    let good = |at: &Vec2| {
        let enemies = others.iter().filter(|o| o.0 != team);
        let nearest = enemies.map(|o| o.1.distance(*at)).fold(f32::MAX, f32::min);
        nearest.min(rules.back_from_enemies)
            - (at.distance(ring) - rules.back_from_zone).abs() * 0.5
    };
    let better = |a: &Vec2, b: &Vec2| free(a).cmp(&free(b)).then(good(a).total_cmp(&good(b)));
    let spots = (0..WAYS_BACK).map(spot);
    spots.max_by(better).unwrap_or_default()
}

/// Zone mode, in an arena that has places for it.
pub(crate) fn is_on(rules: Res<MatchRules>) -> bool {
    rules.mode == MatchMode::Zone
}
