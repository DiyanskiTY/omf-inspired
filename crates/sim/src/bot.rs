//! Bots are input producers: they read sim state and write `ControlInput`,
//! exactly like a keyboard and mouse would. No special-case bot logic in the sim.

use std::sync::Arc;

use bevy::prelude::*;

use crate::data::{MoveDef, RobotDef};
use crate::fighter::*;
use crate::hazards::{Core, Fire, Floor, Panels};
use crate::input::{Buttons, ControlInput, PlayerInput};
use crate::systems::SKILL_BUTTONS;
use crate::zone::{Zone, ZonesDef};
use crate::{Arena, BotRules, DT, Ground, MatchMode, MatchRules, SimRng, SimTick};

/// A bot that fights walks up to this distance (m) and starts a string.
const STRING_RANGE: f32 = 2.0;
/// A skill counts as reaching the enemy up to this part of its way: they move.
const SURE_REACH: f32 = 0.9;
/// Skills are kept for enemies less than this far (m) above or below.
const SKILL_HEIGHT: f32 = 1.5;
/// Floor that hurts in fewer ticks than this is left with a dodge.
const DODGE_OFF: u16 = 15;
/// Otherwise they walk, and look this far ahead (m) for a panel beside it.
const STEP_OFF: f32 = 2.3;
/// In the ring of zone mode means at least this far (m) from its edge, and
/// with nothing to do they stand within this part of it.
const WELL_IN: f32 = 0.4;
const INNER_PART: f32 = 0.6;
/// An enemy this far (m) outside of the ring is not worth leaving it for.
const LEFT_ALONE: f32 = 1.0;
/// On the way to the ring they fight whoever is closer than this (m), and keep
/// facing whoever is closer than that; otherwise they look where they go.
const IN_THE_WAY: f32 = 2.5;
const KEEPS_FACING: f32 = 6.0;
/// Ticks a heavy is held longer than it takes to charge it.
const HOLD_ON: u16 = 4;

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
    /// Walks up to the nearest enemy, attacks with strings and skills,
    /// sometimes guards.
    Fight,
    /// Stands, but breaks out of combos (burst), tech-rolls on landing and
    /// rolls away if that fails.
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
    /// Only ever fights, whatever else would win the match (Fight mode).
    pub brawls: bool,
    /// Ticks until the bot decides something new (Fight mode).
    pub cooldown: u16,
    /// Remaining presses in the string it is performing.
    pub string_left: u8,
    /// Use heavy to finish the current string.
    pub finish_heavy: bool,
    /// Use a skill to finish the current string if it hits.
    pub finish_skill: bool,
    /// Ticks towards the next thought of opening with a skill.
    pub skill_clock: u16,
    /// Go from the skill it is using into another one if it hits.
    pub skill_to_skill: bool,
    /// A skill key it holds down, and for how many more ticks.
    pub hold: Buttons,
    pub hold_ticks: u16,
    /// Ticks left holding guard.
    pub guard_ticks: u16,
    /// Knocked down: rolls away after this many ticks on the floor.
    pub roll_at: Option<u16>,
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
    grounded: bool,
    robot: Arc<RobotDef>,
    meters: Meters,
}

type SeenData<'a> = (
    &'a PlayerSlot,
    &'a Team,
    &'a Body,
    &'a FighterState,
    &'a Health,
    &'a ComboTaken,
    &'a Robot,
    &'a Meters,
);

#[allow(clippy::too_many_arguments)]
pub fn drive_bots(
    fighters: Query<SeenData>,
    mut bots: Query<(&PlayerSlot, &mut Bot, &mut ControlInput)>,
    rules: Res<MatchRules>,
    arena: Res<Arena>,
    ground: Res<Ground>,
    panels: Res<Panels>,
    core: Res<Core>,
    fire: Res<Fire>,
    (tick, zone): (Res<SimTick>, Res<Zone>),
    mut rng: ResMut<SimRng>,
) {
    let zones = arena.0.zones.as_ref();
    let zones = zones.filter(|_| rules.mode == MatchMode::Zone);
    let floor = Floor {
        panels: arena.0.panels.map(|def| (&*panels, def)),
        core: arena.0.core.map(|def| (&*core, def)),
        fire: arena.0.fire.map(|def| (&*fire, def)),
        notice: rules.bots.panel_notice,
    };
    let mut seen: Vec<Seen> = fighters
        .iter()
        .map(
            |(slot, team, body, state, health, combo, robot, meters)| Seen {
                slot: *slot,
                team: *team,
                position: body.position,
                velocity: body.velocity,
                facing: body.facing,
                state: *state,
                alive: health.current > 0,
                combo_hits: combo.hits,
                grounded: body.grounded,
                robot: robot.0.clone(),
                meters: *meters,
            },
        )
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
            // Whoever has just come back can't be hit, so they leave them alone.
            .filter(|s| s.team != me.team && s.alive && s.meters.safe == 0)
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
            BotMode::Fight => {
                let floor = (&*ground, floor);
                let goal = zones.filter(|_| !bot.brawls);
                let goal = goal.map(|def| Goal::new(def, &zone, me));
                fight(&mut bot, me, enemy, aim, floor, goal, &rules.bots, &mut rng)
            }
            BotMode::Escape => {
                // Burst after a few hits; dodge as the landing approaches.
                let landing = matches!(me.state, FighterState::Launched { .. })
                    && me.velocity.y < 0.0
                    && me.position.y - ground.floor_at(me.position.xz()) < 0.6;
                let buttons = if me.state.is_reeling() && me.combo_hits >= 3 && !landing {
                    Buttons::GUARD
                } else if landing || matches!(me.state, FighterState::Knockdown { .. }) {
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

/// The ring a bot wants to be in.
#[derive(Clone, Copy)]
struct Goal {
    at: Vec2,
    radius: f32,
}

impl Goal {
    /// The one that counts, or the next one when it is time to go there.
    fn new(def: &ZonesDef, zone: &Zone, me: &Seen) -> Self {
        let way = |place: usize| def.middle(place).distance(me.position.xz());
        let soon = |place: &usize| zone.left as f32 * DT <= way(*place) / me.robot.walk_speed;
        let place = zone.next.filter(soon).unwrap_or(zone.at);
        Self {
            at: def.middle(place),
            radius: def.radius,
        }
    }

    /// What somebody does about it who has nothing else to do, `None` = nothing
    /// keeps them from fighting this enemy.
    fn calls(&self, at: Vec2, enemy: Option<Vec2>) -> Option<Move> {
        let off = at.distance(self.at);
        let inside = off < self.radius - WELL_IN;
        let worth_it = enemy.is_some_and(|e| {
            let in_the_way = e.distance(at) <= IN_THE_WAY;
            let comes_in = e.distance(self.at) <= self.radius + LEFT_ALONE;
            if inside { comes_in } else { in_the_way }
        });
        let stays = off <= self.radius * INNER_PART;
        (!worth_it).then_some(if stays { Move::Stay } else { Move::Go })
    }
}

enum Move {
    Stay,
    Go,
}

/// Walks there: up the stairs or, if they are far round, onto the step with a
/// jump, and round what hurts.
fn walk(me: &Seen, to: Vec2, aim: f32, ground: &Ground, floor: &Floor, fire: bool) -> PlayerInput {
    let route = ground.route(me.position, to, me.robot.radius, fire);
    let way = floor.way_round(me.position.xz(), route.to);
    let jumps = route.jump && me.grounded && me.state == FighterState::Free;
    let press = if jumps { Buttons::JUMP } else { Buttons::NONE };
    PlayerInput::new(way, aim, press)
}

fn can_step_off(me: &Seen) -> bool {
    matches!(
        me.state,
        FighterState::Free | FighterState::Guard | FighterState::Attack { .. }
    )
}

/// On floor that glows: off it, with a dodge if there is no time to walk. Once
/// it shocks it has got them already.
fn step_off(bot: &mut Bot, me: &Seen, aim: f32, floor: &Floor) -> Option<PlayerInput> {
    let at = me.position.xz();
    let left = floor.hurts_in(at).filter(|_| can_step_off(me))?;
    let hurry = (1..DODGE_OFF).contains(&left);
    let far = if hurry {
        me.robot.dodge.speed * me.robot.dodge.ticks as f32 * DT
    } else {
        STEP_OFF
    };
    (bot.string_left, bot.hold_ticks, bot.guard_ticks) = (0, 0, 0);
    let press = if hurry { Buttons::DODGE } else { Buttons::NONE };
    Some(PlayerInput::new(floor.way_off(at, far), aim, press))
}

#[allow(clippy::too_many_arguments)]
fn fight(
    bot: &mut Bot,
    me: &Seen,
    enemy: Option<&Seen>,
    aim: f32,
    (ground, floor): (&Ground, Floor),
    goal: Option<Goal>,
    rules: &BotRules,
    rng: &mut SimRng,
) -> PlayerInput {
    let at = me.position.xz();
    let go = |goal: Goal| {
        let fire = floor.fire_between(at, goal.at);
        let near = |e: &Seen| e.position.xz().distance(at) < KEEPS_FACING;
        let way = goal.at - at;
        let aim = if enemy.is_some_and(near) {
            aim
        } else {
            way.x.atan2(way.y)
        };
        walk(me, goal.at, aim, ground, &floor, fire)
    };
    let Some(e) = enemy else {
        let wait = PlayerInput::new(Vec2::ZERO, aim, Buttons::NONE);
        let Some(goal) = goal else {
            return wait;
        };
        return step_off(bot, me, aim, &floor).unwrap_or_else(|| match goal.calls(at, None) {
            Some(Move::Go) => go(goal),
            _ => wait,
        });
    };
    let to = e.position - me.position;
    let flat = Vec2::new(to.x, to.z);
    let dist = flat.length();

    // On the floor: rolls away from them, straight or to one side, sooner or
    // later, or gets up where it is.
    if let FighterState::Knockdown { remaining, lying } = me.state {
        if lying == 0 {
            bot.hold_ticks = 0;
            let rolls = rng.below(100) < rules.floor_roll_chance;
            bot.roll_at = rolls.then(|| rng.below((remaining - 1).max(1).into()) as u16);
        }
        // Straight is left to the rules, which know where the walls are.
        let way = [Vec2::ZERO, flat.perp() - flat, -flat.perp() - flat][rng.below(3) as usize];
        let press = if bot.roll_at == Some(lying) {
            Buttons::DODGE
        } else {
            Buttons::NONE
        };
        return PlayerInput::new(way, aim, press);
    }

    if let Some(off) = step_off(bot, me, aim, &floor) {
        return off;
    }
    // Not after somebody who stands on it: better wait for them outside.
    if can_step_off(me)
        && bot.string_left == 0
        && dist <= STRING_RANGE
        && floor.hurts(e.position.xz())
    {
        return PlayerInput::new(Vec2::ZERO, aim, Buttons::NONE);
    }

    let fire = floor.fire_between(at, e.position.xz());

    if bot.hold_ticks > 0 {
        bot.hold_ticks -= 1;
        return PlayerInput::new(Vec2::ZERO, aim, bot.hold);
    }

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
    // Or slip past it, if a skill can (Phase Step), and strike from the side.
    if threatened
        && me.state == FighterState::Free
        && let Some(i) = (0..SKILL_BUTTONS.len())
            .find(|i| skill_move(me, (*i, false)).is_some_and(|m| m.dash && m.invuln > 0))
        && rng.below(100) < rules.skill_chance
    {
        let side = if rng.below(2) == 0 {
            flat.perp()
        } else {
            -flat.perp()
        };
        return use_skill(bot, me, (i, false), flat + side, aim, rules, rng);
    }

    // From a skill that hits into the next one, or from a dash at its end.
    if bot.skill_to_skill
        && let FighterState::Attack {
            move_index,
            frame,
            connected,
            ..
        } = me.state
        && let mv = &me.robot.moves[move_index as usize]
        && (mv.cancel_into_skills && connected || mv.flow_skills && mv.in_recovery(frame + 1))
    {
        bot.skill_to_skill = false;
        if let Some(skill) = pick_skill(ground, me, e, fire, None, rng) {
            return use_skill(bot, me, skill, flat, aim, rules, rng);
        }
    }

    // Now and then it opens with a skill, also from further away.
    bot.skill_clock = bot.skill_clock.saturating_add(1);
    if bot.skill_clock >= rules.skill_every
        && bot.cooldown == 0
        && bot.string_left == 0
        && me.state == FighterState::Free
    {
        bot.skill_clock = rng.below(rules.skill_every as u32 / 2 + 1) as u16;
        let chance = if dist > STRING_RANGE {
            rules.far_skill_chance
        } else {
            rules.skill_chance
        };
        if rng.below(100) < chance {
            let hold = rng.below(100) < rules.hold_chance;
            if let Some(skill) = pick_skill(ground, me, e, fire, Some(hold), rng) {
                return use_skill(bot, me, skill, flat, aim, rules, rng);
            }
        }
    }

    if let Some(goal) = goal
        && bot.string_left == 0
        && me.state == FighterState::Free
    {
        // Whoever only stands there guarding gets a held heavy.
        if bot.cooldown == 0
            && dist <= STRING_RANGE
            && e.state.is_guarding()
            && rng.below(100) < rules.break_chance
        {
            bot.hold = Buttons::HEAVY;
            bot.hold_ticks = me.robot.charge_ticks + HOLD_ON;
            bot.cooldown = bot.hold_ticks + 30;
            return PlayerInput::new(Vec2::ZERO, aim, Buttons::HEAVY);
        }
        // Whoever comes in is fought, but nobody is chased far out of it.
        match goal.calls(at, Some(e.position.xz())) {
            Some(Move::Go) => return go(goal),
            Some(Move::Stay) => return PlayerInput::new(Vec2::ZERO, aim, Buttons::NONE),
            None => {}
        }
    }

    if dist > STRING_RANGE && bot.string_left == 0 {
        return walk(me, e.position.xz(), aim, ground, &floor, fire);
    }
    if bot.cooldown > 0 {
        return PlayerInput::new(Vec2::ZERO, aim, Buttons::NONE);
    }
    if bot.string_left == 0 {
        if me.state != FighterState::Free {
            return PlayerInput::new(Vec2::ZERO, aim, Buttons::NONE);
        }
        begin_string(bot, rules, rng);
    }
    // Press once every few ticks; presses are buffered, so this chains.
    bot.string_left -= 1;
    bot.cooldown = if bot.string_left == 0 {
        30 + rng.below(40) as u16
    } else {
        8
    };
    let hit = matches!(
        me.state,
        FighterState::Attack {
            connected: true,
            ..
        }
    );
    if bot.string_left == 0
        && bot.finish_skill
        && hit
        && let Some(skill) = pick_skill(ground, me, e, fire, None, rng)
    {
        return use_skill(bot, me, skill, flat, aim, rules, rng);
    }
    let button = if bot.string_left == 0 && bot.finish_heavy {
        Buttons::HEAVY
    } else {
        Buttons::LIGHT
    };
    PlayerInput::new(Vec2::ZERO, aim, button)
}

fn begin_string(bot: &mut Bot, rules: &BotRules, rng: &mut SimRng) {
    bot.string_left = 1 + rng.below(3) as u8;
    bot.finish_heavy = rng.below(100) < 40;
    bot.finish_skill = rng.below(100) < rules.string_skill_chance;
}

/// A skill to use: its key (0..4) and whether to hold it.
type Skill = (usize, bool);

/// One of the skills that are ready and reach the enemy, any of them as
/// likely as the others. `opening`: it is not part of a combo, so there is
/// time to hold the key (true) where that is a version that reaches, unless
/// the enemy is just falling, and one that flies is kept for enemies further
/// away. Dashes and flying blades would end at a step in between, and with
/// `fire` in between only a blade goes there.
fn pick_skill(
    ground: &Ground,
    me: &Seen,
    enemy: &Seen,
    fire: bool,
    opening: Option<bool>,
    rng: &mut SimRng,
) -> Option<Skill> {
    let dist = (enemy.position - me.position).xz().length();
    let off_level = (enemy.position.y - me.position.y).abs() > SKILL_HEIGHT;
    if off_level || enemy.state.is_invulnerable(&enemy.robot) {
        return None;
    }
    let clear = !ground.step_between(me.position, enemy.position.xz());
    let mut usable: Vec<Skill> = Vec::new();
    for i in 0..SKILL_BUTTONS.len() {
        for held in [true, false] {
            let good = skill_move(me, (i, held)).is_some_and(|m| {
                let wasted = opening.is_some() && m.projectile.is_some() && dist <= STRING_RANGE;
                let ends = !clear && (m.no_hit || m.projectile.is_some());
                let burns = fire && m.projectile.is_none();
                !wasted && !ends && !burns && reaches(m, dist - enemy.robot.radius)
            });
            if good && (!held || opening == Some(true) && enemy.grounded) {
                usable.push((i, held));
                break;
            }
        }
    }
    (!usable.is_empty()).then(|| usable[rng.below(usable.len() as u32) as usize])
}

/// The move this key gives now, if the bot wants it.
fn skill_move(me: &Seen, (i, held): Skill) -> Option<&MoveDef> {
    let found = me.meters.skill(&me.robot, i, !me.grounded, held)?;
    let mv = &me.robot.moves[found];
    // The finisher ends the overdrive, so the first half is for enjoying it.
    let whole = me.robot.moves.iter().map(|m| m.overdrive).max();
    let early = me.meters.overdrive * 2 > whole.unwrap_or(0);
    (!mv.overdrive_finisher || !early).then_some(mv)
}

/// `gap`: metres to the nearest side of the enemy.
fn reaches(mv: &MoveDef, gap: f32) -> bool {
    if mv.no_hit {
        // A dash: worth it if a string can start where it ends.
        gap > STRING_RANGE && gap - mv.reach() <= STRING_RANGE
    } else {
        gap <= mv.reach() * SURE_REACH
    }
}

fn use_skill(
    bot: &mut Bot,
    me: &Seen,
    skill: Skill,
    way: Vec2,
    aim: f32,
    rules: &BotRules,
    rng: &mut SimRng,
) -> PlayerInput {
    let button = SKILL_BUTTONS[skill.0];
    bot.string_left = 0;
    bot.cooldown = 30 + rng.below(40) as u16;
    bot.skill_to_skill = rng.below(100) < rules.skill_to_skill_chance;
    if skill.1 {
        bot.hold = button;
        bot.hold_ticks = me.robot.skill_hold_ticks;
    }
    if let Some(dash) = skill_move(me, skill).filter(|m| m.no_hit) {
        // It goes this way, and a string starts at the end of it.
        begin_string(bot, rules, rng);
        bot.cooldown = dash.startup + dash.active;
        return PlayerInput::new(way.normalize_or_zero(), aim, button);
    }
    PlayerInput::new(Vec2::ZERO, aim, button)
}
