//! Content definitions loaded from RON files under `assets/`.
//!
//! The sim never reads files itself: callers (the game, tests, a future
//! server) hand it the text, so the same code works with any content source.

use std::f32::consts::TAU;

use bevy::math::{Vec2, Vec3};
use serde::{Deserialize, Serialize};

use crate::fighter::Team;
use crate::ground::{Ground, Outline, PartDef};
use crate::hazards::{CoreDef, FireDef, PanelsDef, WireDef};
use crate::zone::ZonesDef;

/// Which attack button starts or continues a string.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub enum AttackInput {
    /// Left mouse.
    Light,
    /// Right mouse, tapped.
    Heavy,
    /// Right mouse, held past the charge threshold.
    Power,
    /// Skill keys (Q, E, R, F). Skills work on the ground and in the air.
    Skill1,
    Skill2,
    Skill3,
    Skill4,
}

impl AttackInput {
    pub const SKILLS: [AttackInput; 4] = [
        AttackInput::Skill1,
        AttackInput::Skill2,
        AttackInput::Skill3,
        AttackInput::Skill4,
    ];

    /// 0..4 for skills, `None` otherwise.
    pub fn skill_index(self) -> Option<usize> {
        Self::SKILLS.iter().position(|s| *s == self)
    }
}

/// A projectile fired on the first active frame.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct ProjectileDef {
    pub speed: f32,
    pub radius: f32,
    /// Ticks before it disappears.
    pub lifetime: u16,
    /// Spawn offset from the attacker's feet.
    pub forward: f32,
    pub up: f32,
    /// Fired this many degrees below horizontal (air shots).
    #[serde(default)]
    pub pitch_degrees: f32,
}

/// Aerial pursuit: dash after a launched target to continue the combo.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct PursuitDef {
    /// Ticks of hover (gravity x `hover_gravity`) after arriving.
    #[serde(default)]
    pub hover_ticks: u16,
    #[serde(default)]
    pub hover_gravity: f32,
    /// Upward speed (m/s) on arriving: a small hop, so the air string that
    /// follows has a jump arc to play out on.
    #[serde(default)]
    pub arrive_hop: f32,
    pub speed: f32,
    pub max_ticks: u16,
    pub stamina_cost: i32,
    /// Only targets within this distance.
    pub range: f32,
}

/// Overrides for the last hit of a multi-hit move.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct FinisherDef {
    pub damage: i32,
    pub reaction: Reaction,
    pub knockback: Knockback,
    /// Where it hits, if not where the hits before it do.
    #[serde(default)]
    pub hitbox: Option<HitboxDef>,
}

/// A body that is thrown becomes a projectile: what it does to each of their
/// team it hits on its way (see `MoveDef::hurls`).
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct HurlDef {
    pub damage: i32,
    pub knockback: Knockback,
    /// Of the ball round the middle of the body.
    pub radius: f32,
}

/// What a clean (unblocked) hit does to the defender.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub enum Reaction {
    /// Flinch in place for `hitstun` ticks.
    Stun,
    /// Pop up into the air; can be juggled; lands into a short knockdown.
    Launch,
    /// Knocked flat; lands into a full knockdown.
    Knockdown,
}

/// Which body part the presentation animates. Gameplay ignores it.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub enum Limb {
    LeftArm,
    RightArm,
    LeftLeg,
    RightLeg,
}

/// Animation style hint for the placeholder robot. Gameplay ignores it.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub enum Swing {
    /// Straight jab or kick forward.
    #[default]
    Thrust,
    /// Upward uppercut / launcher.
    Rising,
    /// Overhead chop or slam downward.
    Slam,
    /// Low sideways sweep.
    Sweep,
    /// Spinning rising uppercut (the whole body spins).
    Spiral,
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Knockback {
    /// Speed pushed away from the attacker, m/s.
    pub forward: f32,
    /// Upward speed, m/s.
    pub up: f32,
}

/// Hit volume: a sphere placed relative to the attacker's feet and facing.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct HitboxDef {
    pub forward: f32,
    pub up: f32,
    pub radius: f32,
    /// How wide the swing is: the ball also hits this many degrees to each
    /// side of straight ahead (180 = all around). Never further away.
    #[serde(default)]
    pub arc: f32,
}

fn default_true() -> bool {
    true
}

fn default_one() -> f32 {
    1.0
}

fn default_hits() -> u8 {
    1
}

fn default_air_attack_steer() -> f32 {
    0.2
}

fn default_hold() -> u16 {
    12
}

/// When a normal attack's recovery may be cancelled into a skill.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub enum SkillCancel {
    /// From its chain window (or recovery), hit or not.
    #[default]
    Always,
    /// Same, but only if it connected.
    OnHit,
    Never,
}

/// Which version of a skill a move is. A fighter with `glow_ticks` glows after
/// each skill, and an empowered version uses the glow up.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub enum Empowered {
    /// The normal one.
    #[default]
    No,
    /// Takes its place while the fighter glows (or is in overdrive).
    Glowing,
    /// The same key again, while the glow lit by that key lasts. Doesn't wait
    /// for the cooldown of the key; its own starts it anew.
    Again,
}

/// A timed power-up state (an ultimate): faster recovery, a better dodge.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct OverdriveDef {
    /// Every Nth recovery tick counts double (2 = recovery 1.5x as fast).
    pub fast_recovery_every: u16,
    /// Dodge speed multiplier.
    pub dodge_speed: f32,
    /// Dodge stamina cost multiplier.
    pub dodge_cost: f32,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct MoveDef {
    pub id: String,
    pub input: AttackInput,
    /// The move this one continues from. `None` = string starter.
    #[serde(default)]
    pub after: Option<String>,
    /// Usable only in the air (jump attacks). Ground moves need the ground.
    #[serde(default)]
    pub air: bool,
    /// Ticks before the hitbox appears.
    pub startup: u16,
    /// Ticks the hitbox is live.
    pub active: u16,
    /// Ticks after the hitbox ends before the fighter is free again.
    pub recovery: u16,
    /// From this frame on, a buffered press of the next move in the string
    /// starts it. 0 = this move ends the string.
    #[serde(default)]
    pub chain_from: u16,
    pub damage: i32,
    pub reaction: Reaction,
    /// Ticks of stun on a clean `Stun` hit (before combo decay).
    #[serde(default)]
    pub hitstun: u16,
    /// Ticks of blockstun when guarded.
    #[serde(default)]
    pub blockstun: u16,
    pub knockback: Knockback,
    /// Breaks guard instead of being blocked.
    #[serde(default)]
    pub guard_break: bool,
    /// Super armour from frame 1 until the end of the active frames:
    /// the attacker takes damage but is not interrupted (launches still win).
    #[serde(default)]
    pub armor: bool,
    /// Forward speed during startup and active ticks, m/s.
    #[serde(default)]
    pub lunge: f32,
    /// Vertical speed set when the active frames begin (air dives use a
    /// negative value, so the fighter hovers through startup, then drops).
    #[serde(default)]
    pub vertical: Option<f32>,
    /// Air suspension: the first air string of each jump suspends the
    /// fighter (gravity × `hang`) for the whole string, so all its hits can
    /// land at a relaxed rhythm. The starter stops any fall or rise in place.
    /// Later strings in the same jump, and late presses, fall normally.
    /// 1.0 = no suspension.
    #[serde(default = "default_one")]
    pub hang: f32,
    /// Also hang during startup + active outside a suspended string
    /// (e.g. a dive kick's wind-up hover).
    #[serde(default)]
    pub hang_always: bool,
    pub hitbox: HitboxDef,
    /// Number of hits spread evenly over the active frames (multi-hit).
    #[serde(default = "default_hits")]
    pub hits: u8,
    /// The last hit of a multi-hit move uses these instead.
    #[serde(default)]
    pub finisher: Option<FinisherDef>,
    /// Hits before the finisher carry the defender along with the attacker
    /// (e.g. up with a rising uppercut) instead of normal knockback.
    #[serde(default)]
    pub carry: bool,
    /// Ticks before this move can be used again (skills).
    #[serde(default)]
    pub cooldown: u16,
    /// Skills: this variant fires when the key is held (tap = the other one).
    #[serde(default)]
    pub held: bool,
    /// Can be steered with the mouse during its active frames.
    #[serde(default)]
    pub steer: bool,
    /// Iaido Rhythm: pressing the next attack or skill within the perfect
    /// window after this move connects starts it faster.
    #[serde(default)]
    pub iaido: bool,
    /// Launches into a floaty juggle (hang at the top, slow fall) so there is
    /// time for an aerial pursuit. The float lasts for the rest of the juggle.
    #[serde(default)]
    pub floaty: bool,
    /// Spikes an airborne target into a floor bounce (once per combo) so the
    /// combo can continue from the ground.
    #[serde(default)]
    pub ground_bounce: bool,
    /// Hit stop override in ticks (default from combat.ron by hit weight).
    #[serde(default)]
    pub hitstop: Option<u16>,
    /// When this move connects, its recovery can be cancelled into a skill
    /// (normally only normal attacks can be cancelled into skills).
    #[serde(default)]
    pub cancel_into_skills: bool,
    /// Forward speed during the active frames, if different from `lunge`.
    #[serde(default)]
    pub active_lunge: Option<f32>,
    /// Fires a projectile instead of a melee hitbox.
    #[serde(default)]
    pub projectile: Option<ProjectileDef>,
    /// Normal attacks: when this move's recovery can be cancelled into a
    /// skill (always from its chain window, only if it hit, or never).
    #[serde(default)]
    pub skill_cancel: SkillCancel,
    /// Movement skill with no hitbox (e.g. a dash).
    #[serde(default)]
    pub no_hit: bool,
    /// Lunges along the movement keys (or the facing when none are held)
    /// instead of toward the aim, turning to face that way.
    #[serde(default)]
    pub dash: bool,
    /// Invulnerable on frames 1..=invuln.
    #[serde(default)]
    pub invuln: u16,
    /// Stamina (SP) the move costs; it can't start without that much.
    #[serde(default)]
    pub stamina_cost: f32,
    /// Its recovery can be cancelled into a light or heavy attack, hit or not.
    #[serde(default)]
    pub flow_normals: bool,
    /// The same into any skill.
    #[serde(default)]
    pub flow_skills: bool,
    /// Skills: the version while the fighter glows, or for the same key again.
    #[serde(default)]
    pub empowered: Empowered,
    /// Hits through super armour (the target is interrupted anyway).
    #[serde(default)]
    pub pierce_armor: bool,
    /// Works on the inside: the armor bar does not protect the health behind
    /// it, both lose the full damage (and both count as damage of the combo).
    #[serde(default)]
    pub inside: bool,
    /// All hits of this move shorten the stun of the rest of the combo only
    /// once (normally each of them does).
    #[serde(default)]
    pub one_blow: bool,
    /// How much of its stun is left the second time it is used in one combo,
    /// in place of `MatchRules::repeat_hitstun` (1.0 = all of it).
    #[serde(default)]
    pub second_stun: Option<f32>,
    /// The last hit slows their legs: for this many ticks, counted from when
    /// they can act again, they walk at `MatchRules::slowed_walk` speed.
    #[serde(default)]
    pub slows: u16,
    /// The last hit jams their arms: for this many ticks, counted from when
    /// they can act again, they can't use skills.
    #[serde(default)]
    pub jams: u16,
    /// Until they land, the body of whoever the last hit throws knocks down
    /// everybody of their team it touches, each of them once.
    #[serde(default)]
    pub hurls: Option<HurlDef>,
    /// Starting this move puts the fighter into overdrive for this many ticks
    /// (see `OverdriveDef`).
    #[serde(default)]
    pub overdrive: u16,
    /// Only usable during overdrive (on the same key as the move that grants
    /// it, ignoring its cooldown); using it ends the overdrive.
    #[serde(default)]
    pub overdrive_finisher: bool,
    /// Name and one line of explanation for the move list. Gameplay ignores
    /// both.
    #[serde(default)]
    pub name: String,
    #[serde(default)]
    pub about: String,
    /// Presentation hints.
    pub limb: Limb,
    #[serde(default)]
    pub swing: Swing,
    /// Turns toward the aim direction during startup.
    #[serde(default = "default_true")]
    pub track_aim: bool,
}

impl MoveDef {
    /// Metres a projectile of this move flies (0 = it has none).
    pub fn flight(&self) -> f32 {
        self.projectile
            .map_or(0.0, |p| p.speed * p.lifetime as f32 * crate::DT)
    }

    /// Metres along the ground from where it starts to the furthest point it
    /// hits (a dash without a hit: how far it goes). For bots, which have to
    /// know when a skill makes sense.
    pub fn reach(&self) -> f32 {
        if let Some(p) = self.projectile {
            return p.forward + self.flight() + p.radius;
        }
        // One that rises is over their head before the end of its way.
        let active = if self.vertical.is_some() {
            0
        } else {
            self.active
        };
        let way = self.lunge * self.startup as f32
            + self.active_lunge.unwrap_or(self.lunge) * active as f32;
        // The ball at the end of that way: the one of the last hit.
        let end = self.hitbox_at(self.startup + active);
        way * crate::DT + end.forward + end.radius
    }

    pub fn total_ticks(&self) -> u16 {
        self.startup + self.active + self.recovery
    }

    /// `frame` is 1-based: frame 1 is the first tick of the move.
    pub fn is_active(&self, frame: u16) -> bool {
        frame > self.startup && frame <= self.startup + self.active
    }

    /// A skill that takes the place of the normal one on its key.
    pub fn is_special(&self) -> bool {
        self.overdrive_finisher || self.empowered != Empowered::No
    }

    /// Its key works even while it is on cooldown.
    pub fn skips_cooldown(&self) -> bool {
        self.overdrive_finisher || self.empowered == Empowered::Again
    }

    pub fn in_recovery(&self, frame: u16) -> bool {
        frame > self.startup + self.active
    }

    pub fn can_chain(&self, frame: u16) -> bool {
        self.chain_from > 0 && frame >= self.chain_from
    }

    /// Which hit (0-based) of a multi-hit move `frame` belongs to.
    pub fn hit_index(&self, frame: u16) -> Option<u8> {
        self.is_active(frame).then(|| {
            let i = (frame - self.startup - 1) as u32 * self.hits as u32 / self.active as u32;
            i.min(self.hits as u32 - 1) as u8
        })
    }

    /// True on the first frame of the 2nd, 3rd... hit window.
    pub fn starts_new_hit(&self, frame: u16) -> bool {
        self.hits > 1
            && frame > self.startup + 1
            && self.hit_index(frame).is_some()
            && self.hit_index(frame) != self.hit_index(frame - 1)
    }

    pub fn is_last_hit(&self, frame: u16) -> bool {
        self.hit_index(frame) == Some(self.hits.saturating_sub(1))
    }

    /// Where it hits on this frame.
    pub fn hitbox_at(&self, frame: u16) -> HitboxDef {
        self.finisher
            .filter(|_| self.is_last_hit(frame))
            .and_then(|f| f.hitbox)
            .unwrap_or(self.hitbox)
    }

    /// This move as the body it throws gives it on (`hurls`).
    pub(crate) fn hurled(&self) -> MoveDef {
        let mut mv = self.clone();
        if let Some(h) = mv.hurls.take() {
            (mv.damage, mv.knockback) = (h.damage, h.knockback);
        }
        (mv.reaction, mv.hits, mv.guard_break) = (Reaction::Knockdown, 1, false);
        mv
    }

    /// Whether this move slows the fall right now.
    pub fn hangs(&self, frame: u16, suspended: bool) -> bool {
        self.hang < 1.0 && (suspended || (self.hang_always && frame <= self.startup + self.active))
    }

    pub fn armored(&self, frame: u16) -> bool {
        self.armor && frame <= self.startup + self.active
    }
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct DodgeDef {
    pub speed: f32,
    /// Ticks of dodge movement.
    pub ticks: u16,
    /// Invulnerable on frames 1..=invuln_until.
    pub invuln_until: u16,
    /// Ticks after the movement before the fighter can act.
    pub recovery: u16,
    pub stamina_cost: i32,
    /// Stamina given back after a perfect dodge.
    #[serde(default)]
    pub perfect_refund: f32,
}

/// Rolling away out of a knockdown (dodge while on the floor). Costs nothing.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct FloorRollDef {
    /// Ticks on the floor before it can start.
    pub after: u16,
    pub speed: f32,
    /// Ticks of movement.
    pub ticks: u16,
    /// Invulnerable on frames 1..=invuln_until.
    pub invuln_until: u16,
    /// Ticks after the movement before the fighter can act.
    pub recovery: u16,
}

impl Default for FloorRollDef {
    fn default() -> Self {
        Self {
            after: 12,
            speed: 12.0,
            ticks: 20,
            invuln_until: 20,
            recovery: 6,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct GuardDef {
    /// Walk speed while guarding, m/s. 0 = guarding holds you on the spot.
    pub walk_speed: f32,
    /// Hits from within this angle (degrees either side of facing) are blocked.
    pub arc_degrees: f32,
    /// Stamina lost per point of blocked damage.
    pub stamina_per_damage: f32,
    /// Stagger when the guard is broken (guard-break move or stamina empty).
    pub broken_ticks: u16,
}

/// Fighter class. Sets base health and armor (see `assets/rules/combat.ron`).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub enum Archetype {
    /// Tanks / grapplers.
    Tank,
    /// Ranged / zoners.
    Zoner,
    /// Melee / assassins / rushdown.
    Rushdown,
}

/// Base stats for an archetype.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct ArchetypeStats {
    pub archetype: Archetype,
    pub health: i32,
    pub armor: i32,
    /// Multiplier on all damage this class deals.
    #[serde(default = "default_one")]
    pub damage: f32,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct RobotDef {
    pub id: String,
    pub name: String,
    pub archetype: Archetype,
    /// 0 = use the archetype's health.
    #[serde(default)]
    pub max_health: i32,
    /// Stamina (SP): dodges and blocking.
    pub max_stamina: i32,
    /// Stamina regained per second once the regen delay has passed.
    pub stamina_regen: f32,
    /// Ticks after spending stamina before it starts to regenerate.
    pub stamina_delay: u16,
    /// Armor: absorbs damage before health. Does not regenerate.
    /// 0 = use the archetype's armor.
    #[serde(default)]
    pub max_armor: i32,
    /// Hurt capsule radius, also used for body collision.
    pub radius: f32,
    /// Hurt capsule height from the feet.
    pub height: f32,
    pub walk_speed: f32,
    /// Multiplier on walk speed when moving away from the aim direction.
    pub backpedal: f32,
    /// Radians per second the body turns toward the aim.
    pub turn_rate: f32,
    pub jump_velocity: f32,
    pub gravity: f32,
    /// 0 = no steering in the air, 1 = full ground control.
    pub air_control: f32,
    /// Steering during an air attack, as a fraction of walk speed. Locked to
    /// the first direction pressed (no reversing mid-string).
    #[serde(default = "default_air_attack_steer")]
    pub air_attack_steer: f32,
    /// Horizontal deceleration while stunned or knocked down, m/s².
    pub friction: f32,
    /// Ticks the heavy button must be held for a power attack.
    pub charge_ticks: u16,
    /// Walk speed while holding a power attack or a skill, m/s.
    pub charge_walk_speed: f32,
    /// Ticks a skill key must be held for its `held` variant.
    #[serde(default = "default_hold")]
    pub skill_hold_ticks: u16,
    /// Dodge after launching someone = dash after them (aerial pursuit).
    #[serde(default)]
    pub pursuit: Option<PursuitDef>,
    /// Rigged glTF model for the client, relative to `assets/`. Presentation
    /// only; the sim never reads it. None = placeholder box robot.
    #[serde(default)]
    pub model: Option<String>,
    /// Which animation clip plays for each state and move (client only),
    /// relative to `assets/`. Needs a `model` with those clips.
    #[serde(default)]
    pub animations: Option<String>,
    pub dodge: DodgeDef,
    /// Overdrive effects, for robots with a move that grants it.
    #[serde(default)]
    pub overdrive: Option<OverdriveDef>,
    /// Ticks the fighter glows after a skill; the next one is empowered
    /// (see `Empowered`). 0 = never.
    #[serde(default)]
    pub glow_ticks: u16,
    pub guard: GuardDef,
    pub knockdown_ticks: u16,
    /// Shorter knockdown after a launcher's juggle.
    pub launch_knockdown_ticks: u16,
    /// Get-up ticks; the fighter is invulnerable throughout.
    pub getup_ticks: u16,
    /// The other way up: rolling away.
    #[serde(default)]
    pub floor_roll: FloorRollDef,
    pub moves: Vec<MoveDef>,
}

impl RobotDef {
    pub fn move_index(&self, id: &str) -> Option<usize> {
        self.moves.iter().position(|m| m.id == id)
    }

    /// The presses that lead to `mv`, from the start of its string.
    pub fn presses(&self, mv: &MoveDef) -> Vec<AttackInput> {
        let mut inputs = vec![mv.input];
        let mut after = mv.after.as_deref();
        // No string is longer than the list, even if the data goes in circles.
        while let Some(prev) = after.filter(|_| inputs.len() < self.moves.len()) {
            let Some(i) = self.move_index(prev) else {
                break;
            };
            inputs.push(self.moves[i].input);
            after = self.moves[i].after.as_deref();
        }
        inputs.reverse();
        inputs
    }

    /// Next move for `input`, continuing from `after` (or a starter when
    /// `after` is `None`), on the ground or in the air.
    pub fn find_move(&self, input: AttackInput, after: Option<&str>, air: bool) -> Option<usize> {
        self.moves.iter().position(|m| {
            m.input == input && m.after.as_deref() == after && m.air == air && !m.held
        })
    }

    /// Skill `i` (0..4) in this version: the one for the air when in the air
    /// if there is one, otherwise the one for the ground; `held` picks the
    /// hold variant. What a key does right now: `Meters::skill`.
    pub(crate) fn find_skill(
        &self,
        i: usize,
        air: bool,
        held: bool,
        version: impl Fn(&MoveDef) -> bool,
    ) -> Option<usize> {
        let find = |air: bool| {
            self.moves.iter().position(|m| {
                m.input == AttackInput::SKILLS[i]
                    && m.after.is_none()
                    && m.held == held
                    && m.air == air
                    && version(m)
            })
        };
        find(air).or_else(|| find(!air))
    }

    pub fn has_held_skill(&self, i: usize) -> bool {
        self.moves
            .iter()
            .any(|m| m.input == AttackInput::SKILLS[i] && m.held)
    }

    /// Parse a robot and fill in health/armor from its archetype.
    pub fn load(text: &str, archetypes: &[ArchetypeStats]) -> Result<Self, String> {
        let mut def: RobotDef = ron::from_str(text).map_err(|e| e.to_string())?;
        if let Some(base) = archetypes.iter().find(|a| a.archetype == def.archetype) {
            if def.max_health == 0 {
                def.max_health = base.health;
            }
            if def.max_armor == 0 {
                def.max_armor = base.armor;
            }
        }
        def.validate()?;
        Ok(def)
    }

    pub fn validate(&self) -> Result<(), String> {
        let err = |m: String| Err(format!("robot '{}': {m}", self.id));
        if self.max_health <= 0 || self.max_stamina <= 0 || self.max_armor < 0 {
            return err("health/stamina must be positive, armor non-negative".into());
        }
        if self.radius <= 0.0 || self.height < 2.0 * self.radius {
            return err("height must be at least 2 * radius".into());
        }
        if self.dodge.invuln_until > self.dodge.ticks {
            return err("dodge.invuln_until exceeds dodge.ticks".into());
        }
        for (i, m) in self.moves.iter().enumerate() {
            if (m.overdrive > 0 || m.overdrive_finisher) && self.overdrive.is_none() {
                return err(format!(
                    "move '{}' uses overdrive but the robot has none",
                    m.id
                ));
            }
            if m.empowered != Empowered::No {
                if self.glow_ticks == 0 {
                    return err(format!(
                        "move '{}' is empowered but the robot has no glow_ticks",
                        m.id
                    ));
                }
                let normal = |o: &MoveDef| o.input == m.input && o.empowered == Empowered::No;
                if m.input.skill_index().is_none() || !self.moves.iter().any(normal) {
                    return err(format!(
                        "move '{}' is empowered but its key has no normal skill",
                        m.id
                    ));
                }
            }
            if m.active == 0 {
                return err(format!("move '{}' has zero active ticks", m.id));
            }
            if m.damage < 0 || (!m.no_hit && m.hitbox.radius <= 0.0) {
                return err(format!(
                    "move '{}' has negative damage or empty hitbox",
                    m.id
                ));
            }
            if m.hurls.is_some_and(|h| h.radius <= 0.0 || h.damage < 0) {
                return err(format!("move '{}': bad hurls", m.id));
            }
            let last = m.finisher.and_then(|f| f.hitbox);
            if last.is_some_and(|h| h.radius <= 0.0 || !(0.0..=180.0).contains(&h.arc)) {
                return err(format!("move '{}': bad hitbox of the finisher", m.id));
            }
            if !(0.0..=180.0).contains(&m.hitbox.arc) {
                return err(format!("move '{}': hitbox arc must be 0..=180", m.id));
            }
            if m.hits == 0 || m.hits as u16 > m.active {
                return err(format!("move '{}': hits must be 1..=active", m.id));
            }
            if m.chain_from > m.total_ticks() {
                return err(format!(
                    "move '{}': chain_from past the end of the move",
                    m.id
                ));
            }
            if let Some(prev) = &m.after {
                let Some(p) = self.move_index(prev) else {
                    return err(format!("move '{}' follows unknown move '{prev}'", m.id));
                };
                if self.moves[p].chain_from == 0 {
                    return err(format!(
                        "move '{}' follows '{prev}', which ends its string",
                        m.id
                    ));
                }
            }
            if self.moves.iter().skip(i + 1).any(|o| o.id == m.id) {
                return err(format!("duplicate move id '{}'", m.id));
            }
            let clash = self.moves.iter().skip(i + 1).any(|o| {
                o.input == m.input
                    && o.after == m.after
                    && o.air == m.air
                    && o.held == m.held
                    && o.overdrive_finisher == m.overdrive_finisher
                    && o.empowered == m.empowered
            });
            if clash {
                return err(format!("two moves share input/after/air with '{}'", m.id));
            }
        }
        if self.find_move(AttackInput::Light, None, false).is_none() {
            return err("needs a ground light starter".into());
        }
        Ok(())
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct SpawnPoint {
    pub position: (f32, f32, f32),
    pub yaw: f32,
}

impl SpawnPoint {
    pub fn position(&self) -> Vec3 {
        Vec3::new(self.position.0, self.position.1, self.position.2)
    }
}

/// Teams start in rows round the middle, facing it. Metres.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct LineUp {
    /// From one row to the one across.
    pub apart: f32,
    /// From one fighter to the next in a row.
    pub beside: f32,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct ArenaDef {
    pub id: String,
    pub name: String,
    /// One line for whoever chooses an arena; its size is told anyway.
    #[serde(default)]
    pub about: String,
    /// Half size of the walkable floor on X and Z, centred on the origin.
    pub half_extents: (f32, f32),
    /// The shape of the floor within that size.
    #[serde(default)]
    pub outline: Outline,
    /// Starting places in practice, by slot.
    pub spawns: Vec<SpawnPoint>,
    /// How teams line up for a match.
    pub line_up: LineUp,
    /// What hurts you here: a wire on the walls, panels in the floor, the core
    /// in the middle, fire out of a ring round it.
    pub wire: Option<WireDef>,
    pub panels: Option<PanelsDef>,
    pub core: Option<CoreDef>,
    pub fire: Option<FireDef>,
    /// What is higher or lower than the rest of the floor (none = all flat).
    #[serde(default)]
    pub parts: Vec<PartDef>,
    /// Where the ring of zone mode can be (none = not for zone mode).
    pub zones: Option<ZonesDef>,
}

impl ArenaDef {
    pub fn from_ron(text: &str) -> Result<Self, String> {
        let def: ArenaDef = ron::from_str(text).map_err(|e| e.to_string())?;
        if def.spawns.is_empty() {
            return Err(format!("arena '{}': no spawn points", def.id));
        }
        let (hx, hz) = def.half_extents;
        if matches!(def.outline, Outline::Sides(n) if n < 4 || hx != hz) {
            return Err(format!(
                "arena '{}': equal sides need at least four, and the same half extents",
                def.id
            ));
        }
        if let Some(panels) = &def.panels {
            panels
                .check()
                .map_err(|e| format!("arena '{}': {e}", def.id))?;
        }
        if let Some(core) = &def.core {
            core.check(def.panels.as_ref())
                .map_err(|e| format!("arena '{}': {e}", def.id))?;
        }
        if let Some(fire) = &def.fire {
            fire.check()
                .map_err(|e| format!("arena '{}': {e}", def.id))?;
        }
        Ground::check(&def).map_err(|e| format!("arena '{}': {e}", def.id))?;
        if let Some(zones) = &def.zones {
            zones
                .check(&Ground::new(&def))
                .map_err(|e| format!("arena '{}': {e}", def.id))?;
        }
        Ok(def)
    }

    /// The same place, on the floor there.
    fn on_the_floor(&self, mut place: SpawnPoint) -> SpawnPoint {
        let (x, _, z) = place.position;
        place.position.1 = Ground::new(self).floor_at(Vec2::new(x, z));
        place
    }

    /// Spawn point for the n-th fighter; wraps and offsets when there are
    /// more fighters than authored spawns.
    pub fn spawn_for(&self, index: usize) -> SpawnPoint {
        let base = self.spawns[index % self.spawns.len()];
        let lap = (index / self.spawns.len()) as f32;
        let mut p = base;
        p.position.0 += lap * 1.5;
        self.on_the_floor(p)
    }

    /// Where everybody starts a round, one place for each entry of `teams`.
    /// Every team gets the same row, turned round the middle; its first fighter
    /// stands in the middle of it, the next ones by turns on both sides.
    pub fn line_up(&self, teams: &[Team]) -> Vec<SpawnPoint> {
        let mut order = teams.to_vec();
        order.sort();
        order.dedup();
        let place = |(i, team): (usize, &Team)| {
            let nth = order.iter().position(|t| t == team).unwrap_or(0);
            let size = teams.iter().filter(|t| *t == team).count();
            let before = teams[..i].iter().filter(|t| *t == team).count();
            let yaw = TAU * nth as f32 / order.len() as f32;
            let (ahead, left) = (
                Vec2::new(yaw.sin(), yaw.cos()),
                Vec2::new(yaw.cos(), -yaw.sin()),
            );
            let side = if before % 2 == 1 { 1.0 } else { -1.0 };
            let from_middle = before.div_ceil(2) as f32 * side;
            // Two or four have nobody in the middle: half a place to the side.
            let shift = if size % 2 == 0 { 0.5 } else { 0.0 };
            let along = (from_middle - shift) * self.line_up.beside;
            let at = left * along - ahead * self.line_up.apart / 2.0;
            self.on_the_floor(SpawnPoint {
                position: (at.x, 0.0, at.y),
                yaw,
            })
        };
        teams.iter().enumerate().map(place).collect()
    }
}

/// One step of a combo trial: what to show, and which move ids count.
/// No moves = a non-hit step (e.g. "Shift" for the pursuit dash).
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct TrialStep {
    pub label: String,
    #[serde(default)]
    pub moves: Vec<String>,
}

/// The playable characters (`assets/robots/roster.ron`), in menu order.
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct RosterDef {
    pub characters: Vec<RosterEntry>,
}

/// One playable character: its robot file plus client-side extras.
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct RosterEntry {
    /// Robot definition, relative to `assets/`.
    pub robot: String,
    /// Combo trials, relative to `assets/`.
    #[serde(default)]
    pub trials: Option<String>,
    /// The character's lines of the controls help.
    #[serde(default)]
    pub help: String,
}

impl RosterDef {
    pub fn from_ron(text: &str) -> Result<Self, String> {
        let r: Self = ron::from_str(text).map_err(|e| e.to_string())?;
        if r.characters.is_empty() {
            return Err("roster: no characters".into());
        }
        Ok(r)
    }
}

/// A combo trial for practice mode (`assets/trials/*.ron`).
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct TrialDef {
    pub name: String,
    pub steps: Vec<TrialStep>,
}

impl TrialDef {
    pub fn list_from_ron(text: &str) -> Result<Vec<TrialDef>, String> {
        ron::from_str(text).map_err(|e| e.to_string())
    }
}

/// One animation clip use: which clip, which part of it, and how it is timed.
/// Times are seconds into the clip.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct ClipDef {
    pub clip: String,
    pub start: f32,
    /// End of the used part (None = the clip's end).
    pub end: Option<f32>,
    /// Moves: the moment the blade connects. The move's startup frames play
    /// `start..hit`, everything after plays `hit..end`, so the swing lands on
    /// the first active frame.
    pub hit: Option<f32>,
    /// Loops / timed states: playback speed.
    pub speed: Option<f32>,
    /// Freeze on this time (a held pose).
    pub hold: Option<f32>,
}

/// Animation set for a fighter model (client only): states and moves to
/// clips. See `assets/robots/striker_anims.ron`.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct AnimSetDef {
    /// Crossfade between clips, seconds.
    pub blend: f32,
    /// Ground speeds (m/s) the walk and run clips were made for.
    pub walk_speed: f32,
    pub run_speed: f32,
    /// By state: idle, walk, run, air, guard, block_stun, guard_broken,
    /// charging, skill_charging, pursuit, dodge, hit_stun, launched,
    /// knockdown, get_up, knocked_out, burst.
    pub states: std::collections::BTreeMap<String, ClipDef>,
    /// By move id.
    pub moves: std::collections::BTreeMap<String, ClipDef>,
}

impl AnimSetDef {
    pub fn from_ron(text: &str) -> Result<Self, String> {
        ron::from_str(text).map_err(|e| e.to_string())
    }
}
