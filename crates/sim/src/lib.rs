//! Headless gameplay rules. No rendering, audio, windowing, devices or
//! sockets live here, so the same code runs in the client, in tests and
//! later on a dedicated server.
//!
//! The sim advances one tick per run of [`SimSchedule`]. The game runs that
//! schedule from `FixedUpdate`; tests and servers call [`step`] directly.

pub mod bot;
pub mod data;
pub mod fighter;
pub mod ground;
pub mod hazards;
pub mod input;
pub mod rounds;
mod systems;
pub mod zone;

use bevy::ecs::schedule::ScheduleLabel;
use bevy::prelude::*;

pub use data::{
    AnimSetDef, Archetype, ArchetypeStats, ArenaDef, AttackInput, ClipDef, Empowered, FinisherDef,
    HurlDef, Limb, MoveDef, OverdriveDef, Reaction, RobotDef, RosterDef, RosterEntry, SkillCancel,
    Swing, TrialDef, TrialStep,
};
pub use fighter::*;
pub use ground::{Ground, Outline, Part, PartDef, Stairs, StairsDef, Wall};
pub use hazards::{Core, CoreDef, Fire, FireDef, Panels, PanelsDef, Shocked, WireDef};
pub use input::{Buttons, ControlInput, PlayerInput};
pub use rounds::{MatchState, Phase, RoundRules, back_to_start};
pub use zone::{PlaceDef, Zone, ZoneRules, ZoneTeam, ZonesDef};

/// Simulation rate. TODO(measure): the original's internal tick rate.
pub const TICK_HZ: f64 = 60.0;
pub const DT: f32 = 1.0 / TICK_HZ as f32;

/// Runs one simulation tick.
#[derive(ScheduleLabel, Debug, Clone, PartialEq, Eq, Hash)]
pub struct SimSchedule;

/// Explicit order of everything that happens in a tick.
#[derive(SystemSet, Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SimSet {
    /// Input producers (local devices, bots, network, replays) write
    /// `ControlInput::current` here.
    Input,
    /// Timers advance and new actions start.
    Act,
    /// Velocities, gravity, arena bounds, body collision.
    Move,
    /// Hit detection and damage.
    Combat,
    /// Match rules (practice refill, knockouts, tick counter).
    Rules,
}

/// Ticks since the match started.
#[derive(Resource, Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct SimTick(pub u64);

#[derive(Resource, Clone, Debug)]
pub struct Arena(pub ArenaDef);

#[derive(Clone, Copy, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub enum MatchMode {
    /// No rounds, no winner. Fighters revive after a knockout.
    Practice,
    /// Knocked out is out until the next round, see `rounds`.
    Rounds,
    /// Holding a ring that moves, see `zone`.
    Zone,
}

/// Match and combo rules. Loaded from `assets/rules/combat.ron` by the
/// game; missing fields fall back to the defaults below.
#[derive(Resource, Clone, Debug, serde::Serialize, serde::Deserialize)]
#[serde(default)]
pub struct MatchRules {
    pub mode: MatchMode,
    pub friendly_fire: bool,
    /// Practice: refill health, stamina and armor whenever a fighter is idle.
    pub refill: bool,
    /// Practice: skills are ready again at once, for trying them out. Combos
    /// have no limit while this is on (cooldowns keep a skill to once each).
    pub instant_cooldowns: bool,
    /// Practice: ticks a knocked-out fighter stays down before reviving.
    pub revive_ticks: u16,
    /// Each extra hit in a combo shortens stun by this fraction...
    pub hitstun_decay: f32,
    /// ...down to this fraction of the move's listed stun.
    pub min_hitstun_scale: f32,
    /// Max hits a fighter can take in the air before they are forced into a
    /// hard knockdown and can't be hit until they land and recover.
    pub max_air_hits: u16,
    /// A skill hit on an airborne fighter resets their air-hit count (each
    /// skill is once per combo thanks to cooldowns, which bounds this).
    pub skill_resets_air_hits: bool,
    /// Damage multiplier for the 1st, 2nd, 3rd... hit of a combo; the last
    /// value repeats for longer combos.
    pub damage_scaling: Vec<f32>,
    /// Repeat penalty: damage multiplier for the 1st, 2nd, 3rd... use of the
    /// same move in one combo (last value repeats). Varied routes beat loops.
    pub repeat_damage: Vec<f32>,
    /// Same for hitstun (ground stun and air lift).
    pub repeat_hitstun: Vec<f32>,
    /// Upward speed (m/s) a juggled fighter gets from the 1st, 2nd, 3rd...
    /// air hit; the last value repeats. Launchers on an airborne fighter
    /// are capped to this too, so relaunching gets weaker.
    pub juggle_lift: Vec<f32>,
    /// Extra gravity per air hit taken (0.1 = +10% each).
    pub juggle_gravity_step: f32,
    /// Gravity multiplier for a juggled (launched, not knocked down) fighter
    /// while falling...
    pub juggle_float: f32,
    /// ...times this until they fall faster than `juggle_apex_speed`
    /// (a floaty hang at the top of the arc).
    pub juggle_apex_float: f32,
    pub juggle_apex_speed: f32,
    /// Base health and armor per fighter class.
    pub archetypes: Vec<ArchetypeStats>,
    /// Damage multiplier for a hit landing on the defender's back...
    pub back_hit_multiplier: f32,
    /// ...meaning the attacker is within this many degrees of straight behind.
    pub back_hit_arc_degrees: f32,
    /// Iaido Rhythm: pressing within this many ticks after an `iaido` move
    /// connects is a perfect cancel...
    pub perfect_window: u16,
    /// ...which skips this many startup frames of the next move.
    pub perfect_startup_skip: u16,
    /// Aerial pursuit is possible this many ticks after your last hit.
    pub pursuit_window: u16,
    /// Only the hit that opens a combo gets the back bonus (otherwise a whole
    /// combo from behind would deal 1.5x).
    pub back_hit_opener_only: bool,

    /// Hit stop (both fighters freeze) in ticks: light hits, heavy hits
    /// (launch / knockdown / heavy button), each non-final hit of a multi-hit
    /// move, blocked hits. Counter hits add `hitstop_counter_bonus`.
    pub hitstop_light: u16,
    pub hitstop_heavy: u16,
    pub hitstop_multi: u16,
    pub hitstop_block: u16,
    pub hitstop_counter_bonus: u16,

    /// Ground attacks also reach this much higher or lower (m), as far as the
    /// floor under the target is higher or lower than their own.
    pub step_reach: f32,
    /// Ground attacks also reach an airborne target this much higher (m).
    pub air_reach: f32,

    /// In a combo your attacks turn to the enemy you are hitting while they
    /// are within this many metres (a projectile: as far as it flies).
    pub combo_follow_range: f32,
    /// You pick another enemy by turning the aim this many degrees since your
    /// last hit...
    pub combo_switch_turn: f32,
    /// ...to within this many degrees of one...
    pub combo_switch_aim: f32,
    /// ...at most this many metres away.
    pub combo_switch_range: f32,
    /// A dash into the enemy of your combo ends when it touches them, unless
    /// they are more than this many degrees to the side of its way.
    pub dash_stops: f32,
    /// How fast somebody with slowed legs walks (1 = as always). Everything
    /// else they do stays as it is.
    pub slowed_walk: f32,
    /// A hit that pulls somebody in the air down (`Stun` with a `knockback.up`
    /// below 0) brings them to about this many metres up for the next hit of
    /// the move, so they don't land in between.
    pub pulled_to: f32,

    /// Burst (press guard while being comboed): needs this many hits taken,
    /// costs stamina, once per combo. Invulnerable for `burst_ticks`; enemies
    /// within `burst_radius` are thrown away.
    pub burst_min_hits: u16,
    pub burst_stamina: f32,
    pub burst_ticks: u16,
    pub burst_radius: f32,
    pub burst_push: f32,
    /// Thrown enemies are knocked down; if not, stunned for `burst_stun`.
    pub burst_knockdown: bool,
    pub burst_stun: u16,
    /// After a swing that touched nobody the next attack of the string comes
    /// this many ticks later than after a hit or a block.
    pub whiff_delay: u16,
    /// Tech roll (dodge just before landing from a launch): stamina cost.
    pub tech_stamina: f32,

    /// Counter hit (hitting someone in their attack's startup): damage and
    /// stun multipliers.
    pub counter_damage: f32,
    pub counter_hitstun: f32,

    /// Perfect dodge: an attack would have hit within the first this-many
    /// dodge frames. The attacker freezes, and your next attack within
    /// `perfect_dodge_window` ticks starts faster and counter-hits.
    pub perfect_dodge_frames: u16,
    pub perfect_dodge_freeze: u16,
    pub perfect_dodge_window: u16,
    /// Extra stamina for dodge-cancelling an attack that connected.
    pub dodge_cancel_stamina: f32,

    /// Wall bounce: a launched fighter hitting a wall faster than this (m/s)
    /// bounces back (once per combo) with this lift, keeping this fraction
    /// of its speed.
    pub wall_bounce_speed: f32,
    pub wall_bounce_lift: f32,
    pub wall_bounce_keep: f32,
    /// Ground bounce lift (moves marked `ground_bounce`).
    pub ground_bounce_lift: f32,

    /// How long a match in rounds and its parts last.
    pub rounds: RoundRules,
    /// The same for a match in zone mode, and how it is won.
    pub zone: ZoneRules,

    /// How bots that fight back use their skills and get off the floor.
    pub bots: BotRules,
}

/// How often a bot that fights back uses its skills and rolls away on the
/// floor. Chances in percent.
#[derive(Clone, Copy, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
#[serde(default)]
pub struct BotRules {
    /// It thinks of opening with a skill every so many ticks (at the least
    /// half as many)...
    pub skill_every: u16,
    /// ...and does it this often, if one is ready and reaches...
    pub skill_chance: u32,
    /// ...or this often, while the enemy is too far away for a string.
    pub far_skill_chance: u32,
    /// Holds the key, for the other version of the skill.
    pub hold_chance: u32,
    /// Ends a string that hits with a skill.
    pub string_skill_chance: u32,
    /// Goes from a skill that hits into another one, where the rules let it.
    pub skill_to_skill_chance: u32,
    /// Rolls away when knocked down, instead of waiting to get up.
    pub floor_roll_chance: u32,
    /// Ticks a panel, the core or fire glows before it walks off or round it.
    pub panel_notice: u16,
    /// Zone mode: holds heavy against somebody who guards, to break it.
    pub break_chance: u32,
}

impl Default for BotRules {
    fn default() -> Self {
        Self {
            skill_every: 60,
            skill_chance: 35,
            far_skill_chance: 75,
            hold_chance: 35,
            string_skill_chance: 35,
            skill_to_skill_chance: 50,
            floor_roll_chance: 50,
            panel_notice: 25,
            break_chance: 50,
        }
    }
}

impl Default for MatchRules {
    fn default() -> Self {
        Self {
            mode: MatchMode::Practice,
            friendly_fire: false,
            refill: true,
            instant_cooldowns: false,
            revive_ticks: 120,
            hitstun_decay: 0.08,
            min_hitstun_scale: 0.4,
            max_air_hits: 4,
            skill_resets_air_hits: true,
            damage_scaling: vec![
                1.0, 0.95, 0.9, 0.85, 0.8, 0.75, 0.7, 0.62, 0.54, 0.46, 0.38, 0.32, 0.27, 0.23, 0.2,
            ],
            repeat_damage: vec![1.0, 0.8, 0.65, 0.5],
            repeat_hitstun: vec![1.0, 0.9, 0.8],
            juggle_lift: vec![5.0, 3.5, 2.5, 2.0],
            juggle_gravity_step: 0.1,
            juggle_float: 0.5,
            juggle_apex_float: 0.35,
            juggle_apex_speed: 2.5,
            back_hit_multiplier: 1.5,
            back_hit_arc_degrees: 60.0,
            back_hit_opener_only: true,
            perfect_window: 6,
            perfect_startup_skip: 3,
            pursuit_window: 45,
            hitstop_light: 2,
            hitstop_heavy: 3,
            hitstop_multi: 1,
            hitstop_block: 2,
            hitstop_counter_bonus: 2,
            step_reach: 0.0,
            air_reach: 0.7,
            combo_follow_range: 5.0,
            combo_switch_turn: 30.0,
            combo_switch_aim: 20.0,
            combo_switch_range: 4.0,
            dash_stops: 60.0,
            slowed_walk: 0.6,
            pulled_to: 0.25,
            burst_min_hits: 3,
            burst_stamina: 50.0,
            burst_ticks: 20,
            burst_radius: 3.0,
            burst_push: 12.0,
            burst_knockdown: true,
            burst_stun: 24,
            whiff_delay: 4,
            tech_stamina: 10.0,
            counter_damage: 1.15,
            counter_hitstun: 1.5,
            perfect_dodge_frames: 6,
            perfect_dodge_freeze: 12,
            perfect_dodge_window: 40,
            dodge_cancel_stamina: 10.0,
            wall_bounce_speed: 4.0,
            wall_bounce_lift: 5.0,
            wall_bounce_keep: 0.4,
            ground_bounce_lift: 6.0,
            rounds: RoundRules::default(),
            zone: ZoneRules::default(),
            bots: BotRules::default(),
            archetypes: vec![
                ArchetypeStats {
                    archetype: Archetype::Tank,
                    health: 1950,
                    armor: 1300,
                    damage: 0.9,
                },
                ArchetypeStats {
                    archetype: Archetype::Zoner,
                    health: 1650,
                    armor: 850,
                    damage: 1.0,
                },
                ArchetypeStats {
                    archetype: Archetype::Rushdown,
                    health: 1550,
                    armor: 900,
                    damage: 1.05,
                },
            ],
        }
    }
}

fn nth_or_last(values: &[f32], n: u16, fallback: f32) -> f32 {
    if values.is_empty() {
        return fallback;
    }
    values[(n.max(1) as usize - 1).min(values.len() - 1)]
}

impl MatchRules {
    pub fn from_ron(text: &str) -> Result<Self, String> {
        ron::from_str(text).map_err(|e| e.to_string())
    }

    /// Damage multiplier for the `hit`-th hit of a combo (1-based).
    pub fn damage_scale(&self, hit: u16) -> f32 {
        nth_or_last(&self.damage_scaling, hit, 1.0)
    }

    /// Damage multiplier for attacks by this archetype.
    pub fn archetype_damage(&self, archetype: Archetype) -> f32 {
        self.archetypes
            .iter()
            .find(|a| a.archetype == archetype)
            .map_or(1.0, |a| a.damage)
    }

    /// What all hits of a move do together, for the move list: with the
    /// archetype, before combo scaling, repeats and bonuses.
    pub fn move_damage(&self, archetype: Archetype, mv: &MoveDef) -> i32 {
        let hit = |base: i32| (base as f32 * self.archetype_damage(archetype)).round() as i32;
        let last = mv.finisher.filter(|_| mv.hits > 1);
        hit(mv.damage) * (mv.hits as i32 - 1) + hit(last.map_or(mv.damage, |f| f.damage))
    }

    /// Damage and stun multipliers for the `use_count`-th use (1-based) of
    /// the same move in one combo.
    pub fn repeat_scale(&self, use_count: u8) -> (f32, f32) {
        (
            nth_or_last(&self.repeat_damage, use_count as u16, 1.0),
            nth_or_last(&self.repeat_hitstun, use_count as u16, 1.0),
        )
    }

    /// Upward speed for the `air_hit`-th air hit (1-based).
    pub fn juggle_lift_for(&self, air_hit: u16) -> f32 {
        nth_or_last(&self.juggle_lift, air_hit, 3.0)
    }
}

/// Seeded RNG for anything random in the sim (bots, later hazards).
/// xorshift64*: tiny, fast and identical on every platform.
#[derive(Resource, Clone, Debug)]
pub struct SimRng(u64);

impl SimRng {
    pub fn new(seed: u64) -> Self {
        Self(seed.max(1))
    }
    pub fn next_u64(&mut self) -> u64 {
        let mut x = self.0;
        x ^= x >> 12;
        x ^= x << 25;
        x ^= x >> 27;
        self.0 = x;
        x.wrapping_mul(0x2545_F491_4F6C_DD1D)
    }
    /// Uniform in 0..n.
    pub fn below(&mut self, n: u32) -> u32 {
        ((self.next_u64() >> 32) % n as u64) as u32
    }
}

/// Notable combat moments for presentation (HUD notes, effects).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum NoteKind {
    PerfectDodge,
    Burst,
    Tech,
    WallBounce,
    GroundBounce,
}

/// Sent for perfect dodges, bursts, techs and bounces.
#[derive(Message, Clone, Debug, PartialEq)]
pub struct CombatNote {
    pub tick: u64,
    /// The fighter it happened to (the dodger, burster, bouncer...).
    pub slot: PlayerSlot,
    pub kind: NoteKind,
    pub position: Vec3,
}

/// Sent when a fighter lands an Iaido perfect cancel.
#[derive(Message, Clone, Debug, PartialEq)]
pub struct PerfectCancel {
    pub tick: u64,
    pub slot: PlayerSlot,
}

/// Sent whenever an attack connects. Presentation (sparks, sound, HUD)
/// listens to this; the sim does not depend on anyone reading it.
#[derive(Message, Clone, Debug, PartialEq)]
pub struct HitLanded {
    pub tick: u64,
    pub attacker: PlayerSlot,
    pub defender: PlayerSlot,
    pub move_id: String,
    pub limb: Limb,
    /// What it took from health and armor together (0 when blocked).
    pub damage: i32,
    pub position: Vec3,
    pub blocked: bool,
    /// Landed on the defender's back (bonus damage).
    pub from_behind: bool,
    pub guard_broken: bool,
    /// Defender has super armour and kept going.
    pub armored: bool,
    pub heavy: bool,
    pub combo_hits: u16,
    pub combo_damage: i32,
    /// This hit used up the juggle limit: forced hard knockdown.
    pub combo_end: bool,
    pub knocked_out: bool,
    /// Hit them during their attack's startup (or after a perfect dodge).
    pub counter: bool,
    /// Hit by the body of this fighter, thrown by the attacker
    /// (`MoveDef::hurls`).
    pub body: Option<PlayerSlot>,
    /// The last blow of a move that works on the inside: it goes off within
    /// them (see `MoveDef::inside`).
    pub inside: bool,
}

pub struct SimPlugin;

impl Plugin for SimPlugin {
    fn build(&self, app: &mut App) {
        app.init_schedule(SimSchedule)
            .init_resource::<SimTick>()
            .init_resource::<MatchRules>()
            .init_resource::<MatchState>()
            .init_resource::<Zone>()
            .init_resource::<Panels>()
            .init_resource::<Core>()
            .init_resource::<Fire>()
            .init_resource::<Ground>()
            .insert_resource(SimRng::new(0x5EED))
            .add_message::<HitLanded>()
            .add_message::<PerfectCancel>()
            .add_message::<CombatNote>()
            .add_message::<Shocked>()
            .configure_sets(
                SimSchedule,
                (
                    SimSet::Input,
                    SimSet::Act,
                    SimSet::Move,
                    SimSet::Combat,
                    SimSet::Rules,
                )
                    .chain(),
            )
            .add_systems(SimSchedule, bot::drive_bots.in_set(SimSet::Input))
            .add_systems(
                SimSchedule,
                (
                    ground::lay.run_if(resource_changed::<Arena>),
                    // First after `Input`: whoever writes inputs is done by now.
                    rounds::hold_still.run_if(not(rounds::fighting)),
                    systems::begin_tick,
                    systems::follow_combo,
                    systems::act,
                )
                    .chain()
                    .in_set(SimSet::Act),
            )
            .add_systems(
                SimSchedule,
                (
                    systems::integrate,
                    systems::separate_bodies,
                    systems::regen_meters,
                )
                    .chain()
                    .in_set(SimSet::Move),
            )
            .add_systems(
                SimSchedule,
                (
                    systems::spawn_projectiles,
                    systems::move_projectiles,
                    hazards::wire.run_if(rounds::fighting),
                    systems::resolve_hits.run_if(rounds::fighting),
                    hazards::core,
                    hazards::fire,
                    hazards::panels,
                )
                    .chain()
                    .in_set(SimSet::Combat),
            )
            .add_systems(
                SimSchedule,
                (
                    systems::practice_rules,
                    zone::hold.run_if(zone::is_on),
                    rounds::match_flow,
                    zone::come_back.run_if(zone::is_on),
                    systems::advance_tick,
                )
                    .chain()
                    .in_set(SimSet::Rules),
            );
    }
}

/// A windowless app with just the sim, for tests, tools and servers.
pub fn headless_app(arena: ArenaDef) -> App {
    let mut app = App::new();
    app.add_plugins(SimPlugin).insert_resource(Arena(arena));
    app
}

/// Advance the sim by one tick.
pub fn step(app: &mut App) {
    app.world_mut().run_schedule(SimSchedule);
}
