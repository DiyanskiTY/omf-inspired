//! A match in rounds: the last team standing wins a round, enough rounds win
//! the match. Any number of teams. Zone mode (`zone`) is one long round that is
//! won by points. Practice has none of this (`MatchMode::Practice`).

use bevy::prelude::*;
use serde::{Deserialize, Serialize};

use crate::bot::Bot;
use crate::fighter::*;
use crate::hazards::{Core, Fire, Panels};
use crate::input::{Buttons, ControlInput, PlayerInput};
use crate::zone::Zone;
use crate::{MatchMode, MatchRules};

/// How long a match and its parts last (`rounds` in `combat.ron`).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct RoundRules {
    /// Rounds a team needs to win the match.
    pub to_win: u8,
    /// Before each round, when everybody can turn but not act.
    pub countdown_ticks: u16,
    /// The longest a round can last.
    pub fight_ticks: u16,
    /// After a round, until everybody is back at the start.
    pub pause_ticks: u16,
}

impl Default for RoundRules {
    fn default() -> Self {
        Self {
            to_win: 3,
            countdown_ticks: 120,
            fight_ticks: 5400,
            pause_ticks: 180,
        }
    }
}

/// The parts of a round, with the ticks left. Fighters can act, and be hit,
/// only in `Fight`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Phase {
    Countdown {
        left: u16,
    },
    Fight {
        left: u16,
    },
    /// The round is decided.
    Pause {
        left: u16,
    },
    /// The match is decided.
    Over,
}

/// How the match stands. Means nothing in practice.
#[derive(Resource, Clone, Debug, PartialEq, Eq)]
pub struct MatchState {
    /// Counts from 1; 0 = the match has not had its first tick.
    pub round: u8,
    pub phase: Phase,
    /// Rounds won by each team, in the order of the teams.
    pub wins: Vec<(Team, u8)>,
    /// Who won the last round. More than one = a draw, which counts as a won
    /// round for each of them.
    pub round_won_by: Vec<Team>,
    /// The clock decided the last round.
    pub time_up: bool,
    /// Teams with somebody left at the end of the last tick of the fight.
    standing: Vec<Team>,
}

impl Default for MatchState {
    fn default() -> Self {
        Self {
            round: 0,
            phase: Phase::Countdown { left: 0 },
            wins: Vec::new(),
            round_won_by: Vec::new(),
            time_up: false,
            standing: Vec::new(),
        }
    }
}

impl MatchState {
    pub fn wins_of(&self, team: Team) -> u8 {
        self.wins
            .iter()
            .find(|(t, _)| *t == team)
            .map_or(0, |(_, won)| *won)
    }

    /// Who won the match: nobody until it is over, more than one = a draw.
    pub fn winners(&self) -> Vec<Team> {
        if self.phase != Phase::Over {
            return Vec::new();
        }
        let most = self.wins.iter().map(|(_, won)| *won).max();
        self.wins
            .iter()
            .filter(|(_, won)| Some(*won) == most)
            .map(|(t, _)| *t)
            .collect()
    }
}

type Standing<'a> = (
    &'a PlayerSlot,
    &'a Team,
    &'a FighterState,
    &'a Health,
    &'a Meters,
);

/// Counts the phases down, and decides rounds and the match.
pub(crate) fn match_flow(
    mut commands: Commands,
    mut state: ResMut<MatchState>,
    fighters: Query<Standing>,
    zone: Res<Zone>,
    rules: Res<MatchRules>,
) {
    let fight_ticks = match rules.mode {
        MatchMode::Practice => return,
        MatchMode::Rounds => rules.rounds.fight_ticks,
        MatchMode::Zone => rules.zone.fight_ticks,
    };
    let times = rules.rounds;
    if state.round == 0 {
        let mut teams: Vec<Team> = fighters.iter().map(|f| *f.1).collect();
        teams.sort();
        teams.dedup();
        state.wins = teams.into_iter().map(|t| (t, 0)).collect();
        state.round = 1;
        state.phase = Phase::Countdown {
            left: times.countdown_ticks,
        };
    }
    state.phase = match state.phase {
        Phase::Countdown { left: 0 | 1 } => {
            state.standing = state.wins.iter().map(|(t, _)| *t).collect();
            Phase::Fight { left: fight_ticks }
        }
        Phase::Countdown { left } => Phase::Countdown { left: left - 1 },
        Phase::Fight { left } => {
            let time_up = left <= 1;
            let teams = teams_left(&fighters);
            let in_rounds = rules.mode == MatchMode::Rounds;
            let winners = if in_rounds {
                round_winners(&teams, &state.standing, time_up)
            } else {
                zone.winners(time_up)
            };
            state.standing = teams.iter().map(|t| t.team).collect();
            match winners {
                None => Phase::Fight { left: left - 1 },
                Some(winners) => {
                    for (team, won) in &mut state.wins {
                        *won += u8::from(winners.contains(team));
                    }
                    state.round_won_by = winners;
                    state.time_up = time_up;
                    let to_win = if in_rounds { times.to_win } else { 1 };
                    if state.wins.iter().any(|(_, won)| *won >= to_win) {
                        Phase::Over
                    } else {
                        Phase::Pause {
                            left: times.pause_ticks,
                        }
                    }
                }
            }
        }
        Phase::Pause { left: 0 | 1 } => {
            state.round += 1;
            commands.queue(back_to_start);
            Phase::Countdown {
                left: times.countdown_ticks,
            }
        }
        Phase::Pause { left } => Phase::Pause { left: left - 1 },
        Phase::Over => Phase::Over,
    };
}

/// What a team has left.
struct TeamLeft {
    team: Team,
    fighters: usize,
    /// Health and armor of all of them, 1 = everything one fighter can have.
    bars: f32,
}

/// Every team with somebody left, in the order of the teams.
fn teams_left(fighters: &Query<Standing>) -> Vec<TeamLeft> {
    let mut all: Vec<_> = fighters
        .iter()
        .filter(|f| !matches!(f.2, FighterState::KnockedOut { .. }))
        .collect();
    all.sort_by_key(|f| (f.1, f.0));
    let mut teams: Vec<TeamLeft> = Vec::new();
    for (_, team, _, health, meters) in all {
        let most = health.max as f32 + meters.max_armor;
        let bars = (health.current as f32 + meters.armor) / most.max(1.0);
        match teams.last_mut().filter(|t| t.team == *team) {
            Some(t) => {
                t.fighters += 1;
                t.bars += bars;
            }
            None => teams.push(TeamLeft {
                team: *team,
                fighters: 1,
                bars,
            }),
        }
    }
    teams
}

/// Who has won the round, `None` while it goes on: the last team standing; if
/// the last ones went out on the same tick, all who stood `before` it; when
/// time is up the team with the most fighters left, then with the most health
/// and armor left. More than one = a draw.
fn round_winners(left: &[TeamLeft], before: &[Team], time_up: bool) -> Option<Vec<Team>> {
    match left {
        [] => Some(before.to_vec()),
        [last] => Some(vec![last.team]),
        _ if time_up => {
            let more = |a: &&TeamLeft, b: &&TeamLeft| {
                a.fighters.cmp(&b.fighters).then(a.bars.total_cmp(&b.bars))
            };
            let best = left.iter().max_by(more)?;
            let as_good = left.iter().filter(|t| more(t, &best).is_eq());
            Some(as_good.map(|t| t.team).collect())
        }
        _ => None,
    }
}

/// Whether fighters can act and be hit now. Always in practice.
pub(crate) fn fighting(rules: Res<MatchRules>, state: Res<MatchState>) -> bool {
    rules.mode == MatchMode::Practice || still_fighting(&state)
}

/// The same in a match.
pub(crate) fn still_fighting(state: &MatchState) -> bool {
    matches!(state.phase, Phase::Fight { .. })
}

/// Outside of the fight only the aim of any input counts, whoever it comes
/// from.
pub(crate) fn hold_still(mut inputs: Query<&mut ControlInput>) {
    for mut input in &mut inputs {
        let aim = input.current.aim();
        input.set(PlayerInput::new(Vec2::ZERO, aim, Buttons::NONE));
        input.buffered = Buttons::NONE;
    }
}

/// Everybody back where they started (`fresh`), and nothing in the air.
pub fn back_to_start(world: &mut World) {
    let blades: Vec<Entity> = world
        .query_filtered::<Entity, With<Projectile>>()
        .iter(world)
        .collect();
    for blade in blades {
        world.despawn(blade);
    }
    world.resource_mut::<Panels>().start_over();
    world.resource_mut::<Core>().start_over();
    world.resource_mut::<Fire>().start_over();
    *world.resource_mut::<Zone>() = Zone::default();
    let fighters: Vec<(Entity, StartPlace)> = world
        .query::<(Entity, &StartPlace)>()
        .iter(world)
        .map(|(e, start)| (e, *start))
        .collect();
    for (e, start) in fighters {
        fresh(world, e, start);
    }
}

/// One fighter in this place as at the start of a match: full bars, all skills
/// ready, nothing left of the fight so far. Locked bars, combo follow and what
/// a bot is told to do stay as they are.
pub(crate) fn fresh(world: &mut World, e: Entity, start: StartPlace) {
    let mut fighter = world.entity_mut(e);
    let (Some(robot), Some(health), Some(focus)) = (
        fighter.get::<Robot>().map(|r| r.0.clone()),
        fighter.get::<Health>().copied(),
        fighter.get::<ComboFocus>().map(|f| f.on),
    ) else {
        return;
    };
    let mut input = ControlInput::default();
    input.set(PlayerInput::new(Vec2::ZERO, start.facing, Buttons::NONE));
    fighter.insert((
        Body::at(start.position, start.facing),
        FighterState::Free,
        Health {
            locked: health.locked,
            ..Health::full(robot.max_health)
        },
        Meters::for_robot(&robot),
        input,
        ComboTaken::default(),
        LastHit::default(),
        ComboFocus::new(focus),
        Tempo::default(),
    ));
    if let Some(mut bot) = fighter.get_mut::<Bot>() {
        *bot = Bot {
            mode: bot.mode,
            brawls: bot.brawls,
            recording: bot.recording.clone(),
            ..default()
        };
    }
}
