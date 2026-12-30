//! Does defending pay? Somebody who charges in and never stops mashing,
//! against every way to defend, played with human reactions (#80).
//!
//! The whole table, for tuning (a few seconds; change the data files, run again):
//!   cargo test -p sim --test defence -- --ignored --nocapture

use std::collections::VecDeque;
use std::f32::consts::PI;
use std::sync::Arc;

use bevy::prelude::*;
use sim::*;

const STRIKER: &str = include_str!("../../../assets/robots/striker.ron");
const VEX: &str = include_str!("../../../assets/robots/vex.ron");
const ARENA: &str = include_str!("../../../assets/arenas/orbit.ron");
const RULES: &str = include_str!("../../../assets/rules/combat.ron");

/// Ticks from seeing something to pressing a key (a quarter of a second).
const REACTION: usize = 15;
/// The mouse follows somebody a little faster.
const AIM_LAG: usize = 8;
const SKILLS: [Buttons; 4] = [
    Buttons::SKILL1,
    Buttons::SKILL2,
    Buttons::SKILL3,
    Buttons::SKILL4,
];

/// What the masher presses, over and over, also while being hit.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Mash {
    Light,
    Heavy,
    Mixed,
    /// Holds heavy every time (power attack).
    Power,
    /// Mixed, and every skill as soon as it is ready.
    Skills,
    /// Mixed, but knocked down they tech roll, roll away on the floor or get
    /// up behind their guard.
    Wary,
    /// Mixed, but waits next to somebody on the floor and strikes just as
    /// they get up, or breaks their guard then; runs after a roll.
    Hunter,
}
use Mash::*;
const MASHES: [Mash; 6] = [Light, Heavy, Mixed, Power, Skills, Wary];

#[derive(Clone, Copy, Debug, PartialEq)]
enum Way {
    Back,
    Side,
    /// Past them.
    Through,
}

/// Out of a knockdown.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Floor {
    way: Way,
    then: Answer,
}

/// What the defender does while the masher comes in.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Coming {
    /// Nothing: gets hit.
    Wait,
    Guard,
    /// Strikes first, as they come into reach.
    Strike,
    /// Dodges before the attack, on a guess.
    Dodge(Way),
    /// Dodges when an attack is seen.
    DodgeSeen(Way),
}

#[derive(Clone, Copy, Debug, PartialEq)]
enum Answer {
    Nothing,
    /// One light string.
    Strike,
    Skill(usize),
    Power,
    /// Holds guard for a second and a half.
    Guard,
    Dodge(Way),
    Jump,
}

#[derive(Clone, Copy, Debug)]
struct Plan {
    name: &'static str,
    coming: Coming,
    /// As soon as they can act again after being hit.
    hurt: Answer,
    /// Breaks out after three hits, and then?
    burst: Option<Answer>,
    dodged: Answer,
    /// After a blocked string, or after any blocked hit.
    blocked: Answer,
    blocked_any: bool,
    /// When they see heavy being held.
    charge: Answer,
    /// Rolls on the floor, and then? Or lies there and does `hurt`.
    floor: Option<Floor>,
}

/// They get hit first, and then...
const HIT: Plan = Plan {
    name: "",
    coming: Coming::Wait,
    hurt: Answer::Nothing,
    burst: None,
    dodged: Answer::Strike,
    blocked: Answer::Strike,
    blocked_any: false,
    charge: Answer::Nothing,
    floor: None,
};
/// Holds guard, strikes after the last blocked cut, steps aside when heavy is held.
const GOOD_GUARD: Plan = Plan {
    name: "good guard",
    coming: Coming::Guard,
    hurt: Answer::Guard,
    charge: Answer::Dodge(Way::Side),
    ..HIT
};
const FIRST: Plan = Plan {
    name: "strike first",
    coming: Coming::Strike,
    hurt: Answer::Strike,
    ..HIT
};

fn plans() -> Vec<Plan> {
    use Answer::*;
    use Way::*;
    let hit = |name, hurt| Plan { name, hurt, ..HIT };
    let out = |name, then| Plan {
        name,
        hurt: then,
        burst: Some(then),
        ..HIT
    };
    let guard = |name, blocked, blocked_any| Plan {
        name,
        blocked,
        blocked_any,
        ..GOOD_GUARD
    };
    let roll = |name, way, then| Plan {
        name,
        hurt: then,
        floor: Some(Floor { way, then }),
        ..HIT
    };
    let dodge = |name, coming, dodged| Plan {
        name,
        coming,
        dodged,
        ..HIT
    };
    vec![
        hit("hit: do nothing", Nothing),
        hit("hit: strike back", Strike),
        hit("hit: Q", Skill(0)),
        hit("hit: jump away", Jump),
        hit("hit: guard", Guard),
        hit("hit: dodge back, strike", Dodge(Back)),
        hit("hit: dodge side, strike", Dodge(Side)),
        hit("hit: dodge through, strike", Dodge(Through)),
        Plan {
            dodged: Guard,
            ..hit("hit: dodge back, guard", Dodge(Back))
        },
        out("hit: break out, nothing", Nothing),
        out("hit: break out, strike", Strike),
        out("hit: break out, guard", Guard),
        roll("hit: floor roll back, guard", Back, Guard),
        roll("hit: floor roll back, strike", Back, Strike),
        roll("hit: floor roll side, guard", Side, Guard),
        roll("hit: floor roll side, strike", Side, Strike),
        roll("hit: floor roll through, strike", Through, Strike),
        guard("guard: never strike", Nothing, false),
        GOOD_GUARD,
        guard("guard: strike after any hit", Strike, true),
        guard("guard: Q after the string", Skill(0), false),
        guard("guard: hold R after the string", Power, false),
        guard("guard: dodge back after any", Dodge(Back), true),
        guard("guard: dodge side after any", Dodge(Side), true),
        Plan {
            name: "good guard, break out, guard",
            burst: Some(Guard),
            ..GOOD_GUARD
        },
        Plan {
            name: "good guard, break out, strike",
            burst: Some(Strike),
            ..GOOD_GUARD
        },
        Plan {
            floor: Some(Floor {
                way: Back,
                then: Guard,
            }),
            name: "good guard, floor roll back",
            ..GOOD_GUARD
        },
        dodge("dodge back, strike", Coming::Dodge(Back), Strike),
        dodge("dodge side, strike", Coming::Dodge(Side), Strike),
        dodge("dodge through, strike", Coming::Dodge(Through), Strike),
        dodge("dodge back, guard", Coming::Dodge(Back), Guard),
        dodge("dodge side, guard", Coming::Dodge(Side), Guard),
        dodge(
            "dodge side when seen, strike",
            Coming::DodgeSeen(Side),
            Strike,
        ),
        dodge(
            "dodge back when seen, strike",
            Coming::DodgeSeen(Back),
            Strike,
        ),
        FIRST,
        Plan {
            name: "strike first, break out, strike",
            burst: Some(Strike),
            ..FIRST
        },
        Plan {
            name: "strike first, break out, guard",
            burst: Some(Guard),
            ..FIRST
        },
    ]
}

#[derive(Clone, Copy, Debug)]
struct Look {
    body: Body,
    state: FighterState,
    combo: ComboTaken,
    meters: Meters,
}

/// Yaw and distance to somebody.
fn way(me: &Look, foe: &Look) -> (f32, f32) {
    let d = foe.body.position - me.body.position;
    (d.x.atan2(d.z), Vec2::new(d.x, d.z).length())
}

fn towards(yaw: f32) -> Vec2 {
    Vec2::new(yaw.sin(), yaw.cos())
}

/// Being hit, lying down or getting up.
fn helpless(s: &FighterState) -> bool {
    s.is_reeling()
        || matches!(
            s,
            FighterState::GetUp { .. }
                | FighterState::FloorRoll { .. }
                | FighterState::KnockedOut { .. }
        )
}

/// Pressing the same button again does not go on from it.
fn ends_string(l: &Look, r: &RobotDef) -> bool {
    l.state
        .current_move(r)
        .is_none_or(|(m, _)| r.find_move(m.input, Some(&m.id), m.air).is_none())
}

struct Masher {
    kind: Mash,
    /// The next press, the end of holding heavy (ticks left) and of guarding.
    next: u32,
    hold: u32,
    guard: u32,
    /// Hunter: breaks the guard of somebody getting up instead of striking.
    breaks: bool,
}

impl Masher {
    fn think(
        &mut self,
        t: u32,
        me: &Look,
        foe: &Look,
        r: &RobotDef,
        rng: &mut SimRng,
    ) -> PlayerInput {
        let (aim, d) = way(me, foe);
        let to = if d > 1.3 { towards(aim) } else { Vec2::ZERO };
        if self.kind == Wary {
            let falling = matches!(me.state, FighterState::Launched { .. })
                && me.body.velocity.y < 0.0
                && me.body.position.y < 0.6;
            if falling && t.is_multiple_of(4) && rng.below(100) < 30 {
                return PlayerInput::new(-towards(aim), aim, Buttons::DODGE);
            }
            if matches!(me.state, FighterState::Knockdown { .. })
                && t.is_multiple_of(4)
                && rng.below(100) < 15
            {
                return PlayerInput::new(-towards(aim), aim, Buttons::DODGE);
            }
            // After a roll the enemy has to come to them first.
            match me.state {
                FighterState::GetUp { .. } => self.guard = t + 40,
                FighterState::FloorRoll { .. } => self.guard = t + 70,
                _ => {}
            }
            if t < self.guard {
                return PlayerInput::new(Vec2::ZERO, aim, Buttons::GUARD);
            }
        }
        if self.hold > 0 {
            self.hold -= 1;
            return PlayerInput::new(to, aim, Buttons::HEAVY);
        }
        if self.kind == Hunter {
            let up_in = match foe.state {
                FighterState::Knockdown { remaining, .. } => Some(remaining + r.getup_ticks),
                FighterState::GetUp { remaining } => Some(remaining),
                FighterState::Launched { .. } => Some(99),
                _ => None,
            };
            if let Some(ticks) = up_in {
                // The first tick that hits is the first on which it can.
                let button = if self.breaks {
                    AttackInput::Power
                } else {
                    AttackInput::Light
                };
                let mv = &r.moves[r.find_move(button, None, false).unwrap()];
                let charge = if self.breaks { r.charge_ticks } else { 0 };
                let lead = mv.startup + charge + AIM_LAG as u16;
                if ticks <= lead && ticks + 4 > lead && d < 2.6 && t >= self.next {
                    self.next = t + 12;
                    if self.breaks {
                        self.hold = charge as u32 + 3;
                    }
                    self.breaks = rng.below(100) < 40;
                    let press = if charge > 0 {
                        Buttons::HEAVY
                    } else {
                        Buttons::LIGHT
                    };
                    return PlayerInput::new(to, aim, press);
                }
                if t >= self.next {
                    return PlayerInput::new(to, aim, Buttons::NONE);
                }
            }
            if matches!(foe.state, FighterState::FloorRoll { .. })
                && d > 2.6
                && t >= self.next
                && me.meters.stamina >= 25.0
            {
                self.next = t + 20;
                return PlayerInput::new(towards(aim), aim, Buttons::DODGE);
            }
        }
        if d > 2.6 || t < self.next {
            return PlayerInput::new(to, aim, Buttons::NONE);
        }
        self.next = t + 4 + rng.below(4);
        let press = match self.kind {
            Light => Buttons::LIGHT,
            Heavy => Buttons::HEAVY,
            Power => {
                self.hold = r.charge_ticks as u32 + 3;
                Buttons::HEAVY
            }
            Skills if rng.below(100) < 40 => SKILLS[rng.below(4) as usize],
            Mixed | Skills | Wary | Hunter if rng.below(100) < 35 => Buttons::HEAVY,
            _ => Buttons::LIGHT,
        };
        PlayerInput::new(to, aim, press)
    }
}

/// What the defender sees: everything about the enemy comes late.
struct Eyes {
    now: Look,
    me_late: Look,
    foe_now: Look,
    foe_aim: Look,
    foe_late: Look,
}

#[derive(Default)]
struct Defender {
    /// An answer on its way: what, and on which tick.
    todo: Option<(Answer, u32)>,
    striking: bool,
    started: u32,
    next: u32,
    /// Not before this tick again (dodging or striking on their own).
    rest: u32,
    guard_until: u32,
    was_helpless: bool,
    was_burst: bool,
    /// When to roll, in ticks on the floor, and whether they did.
    roll_at: u16,
    rolled: bool,
    was_blocking: bool,
    was_dodging: bool,
}

impl Defender {
    fn think(
        &mut self,
        plan: &Plan,
        t: u32,
        eyes: &Eyes,
        robots: &[Arc<RobotDef>; 2],
        rng: &mut SimRng,
    ) -> PlayerInput {
        let now = &eyes.now;
        let (aim, d) = way(now, &eyes.foe_aim);
        let press = |b: Buttons| PlayerInput::new(Vec2::ZERO, aim, b);
        let holding = plan.coming == Coming::Guard || t < self.guard_until;
        let guard = if holding {
            Buttons::GUARD
        } else {
            Buttons::NONE
        };

        if helpless(&now.state) {
            self.todo = None;
            self.striking = false;
            self.was_helpless = true;
            if let Some(floor) = plan.floor {
                match now.state {
                    FighterState::Knockdown { lying: 0, .. } => {
                        self.roll_at = rng.below(30) as u16;
                    }
                    FighterState::Knockdown { lying, .. }
                        if lying >= self.roll_at && lying.is_multiple_of(2) =>
                    {
                        self.rolled = true;
                        return dodge(floor.way, aim, rng);
                    }
                    FighterState::FloorRoll { .. } => {
                        let hold = floor.then == Answer::Guard;
                        return press(if hold { Buttons::GUARD } else { Buttons::NONE });
                    }
                    _ => {}
                }
            }
            // They notice the third hit and break out.
            if plan.burst.is_some()
                && now.combo.hits >= 3
                && eyes.me_late.state.is_reeling()
                && t.is_multiple_of(2)
            {
                return press(Buttons::GUARD);
            }
            // Holding guard while lying there, for when they are up.
            let early = plan.hurt == Answer::Guard && helpless(&eyes.me_late.state);
            let hold = early && now.combo.hits < 3
                || matches!(now.state, FighterState::GetUp { .. }) && early;
            return press(if hold { Buttons::GUARD } else { Buttons::NONE });
        }
        if matches!(now.state, FighterState::Burst { .. }) {
            self.was_burst = true;
            return press(Buttons::NONE);
        }
        if self.was_helpless {
            let rolled = plan.floor.filter(|_| self.rolled).map(|f| f.then);
            let then = (plan.burst.filter(|_| self.was_burst))
                .or(rolled)
                .unwrap_or(plan.hurt);
            self.was_helpless = false;
            self.was_burst = false;
            self.rolled = false;
            let late = if then == Answer::Guard {
                0
            } else {
                rng.below(6)
            };
            self.todo = Some((then, t + late));
        }

        if let FighterState::BlockStun { remaining } = now.state {
            if !self.was_blocking && (plan.blocked_any || ends_string(&eyes.foe_now, &robots[0])) {
                self.todo = Some((plan.blocked, t + remaining as u32 + 2 + rng.below(6)));
            }
            self.was_blocking = true;
            // Nobody lets go in the middle of a string.
            self.guard_until = self.guard_until.max(t + 40);
            return press(guard);
        }
        self.was_blocking = false;

        let charging = matches!(eyes.foe_late.state, FighterState::Charging { ticks } if ticks > 3);
        if charging
            && plan.charge != Answer::Nothing
            && t >= self.rest
            && self.todo.is_none()
            && !self.striking
        {
            self.rest = t + 40;
            self.todo = Some((plan.charge, t));
        }
        let dodging = matches!(now.state, FighterState::Dodge { .. });
        if self.was_dodging && !dodging {
            let late = if plan.dodged == Answer::Guard {
                0
            } else {
                rng.below(6)
            };
            self.todo = Some((plan.dodged, t + late));
        }
        self.was_dodging = dodging;

        if let Some((answer, when)) = self.todo {
            if t < when {
                return press(guard);
            }
            self.todo = None;
            match answer {
                Answer::Nothing => {}
                Answer::Guard => {
                    self.guard_until = t + 90;
                    return press(Buttons::GUARD);
                }
                Answer::Jump => return PlayerInput::new(-towards(aim), aim, Buttons::JUMP),
                Answer::Dodge(w) => return dodge(w, aim, rng),
                Answer::Strike | Answer::Skill(_) | Answer::Power => {
                    // Runs up to them first, and waits until they get up.
                    let down = match eyes.foe_late.state {
                        FighterState::GetUp { remaining } => remaining as usize > REACTION + 5,
                        FighterState::Launched { .. } | FighterState::Knockdown { .. } => true,
                        _ => false,
                    };
                    if d > 2.2 || down {
                        self.todo = Some((answer, t));
                        let to = if d > 1.8 { towards(aim) } else { Vec2::ZERO };
                        return PlayerInput::new(to, aim, Buttons::NONE);
                    }
                    self.striking = true;
                    self.started = t;
                    self.next = t + 6;
                    return press(match answer {
                        Answer::Skill(i) if now.meters.cooldowns[i] == 0 => SKILLS[i],
                        Answer::Power => Buttons::HEAVY,
                        _ => Buttons::LIGHT,
                    });
                }
            }
        }
        if self.striking {
            match now.state {
                FighterState::Charging { .. } => return press(Buttons::HEAVY),
                FighterState::Attack { .. } | FighterState::SkillCharging { .. } => {
                    // Goes on with the string, unless they see it miss.
                    let missed = matches!(
                        eyes.me_late.state,
                        FighterState::Attack {
                            connected: false,
                            ..
                        }
                    ) && (eyes.me_late.state.current_move(&robots[1]))
                        .is_some_and(|(m, f)| m.in_recovery(f));
                    let more = !missed && !ends_string(now, &robots[1]) && t >= self.next;
                    if more {
                        self.next = t + 6;
                    }
                    return press(if more { Buttons::LIGHT } else { Buttons::NONE });
                }
                _ if t <= self.started + 3 => return press(Buttons::NONE),
                _ => self.striking = false,
            }
        }

        let can_dodge = t >= self.rest && now.meters.stamina >= 25.0;
        match plan.coming {
            Coming::Strike if d < 2.3 && t >= self.rest => {
                self.rest = t + 30;
                self.todo = Some((Answer::Strike, t + rng.below(4)));
            }
            Coming::Dodge(w) if d < 3.0 && can_dodge => {
                self.rest = t + 40;
                self.todo = Some((Answer::Dodge(w), t + rng.below(14)));
            }
            Coming::DodgeSeen(w) if way(now, &eyes.foe_late).1 < 3.2 && can_dodge => {
                if matches!(
                    eyes.foe_late.state,
                    FighterState::Attack { .. } | FighterState::Charging { .. }
                ) {
                    self.rest = t + 30;
                    return dodge(w, aim, rng);
                }
            }
            _ => {}
        }
        press(guard)
    }
}

fn dodge(w: Way, aim: f32, rng: &mut SimRng) -> PlayerInput {
    let side = if rng.below(2) == 0 { 1.0 } else { -1.0 };
    let turn = match w {
        Way::Back => PI,
        Way::Side => 1.6 * side,
        Way::Through => 0.6 * side,
    };
    PlayerInput::new(towards(aim + turn), aim, Buttons::DODGE)
}

/// How often something happened, and whose the next clean hit was within two
/// seconds.
#[derive(Clone, Copy, Debug, Default)]
struct Next {
    times: f32,
    mine: f32,
    theirs: f32,
}

/// What came of a fight, from the defender's side.
#[derive(Clone, Copy, Debug, Default)]
struct Tally {
    minutes: f32,
    dealt: f32,
    taken: f32,
    helpless: f32,
    broken: f32,
    /// After they could act again, broke out, dodged, blocked a whole string,
    /// were on their feet again after a knockdown.
    next: [Next; 5],
}
const WOKE: usize = 0;
const BURST: usize = 1;
const DODGED: usize = 2;
const BLOCKED: usize = 3;
const FLOORED: usize = 4;

impl Tally {
    fn add(&mut self, o: &Tally) {
        self.minutes += o.minutes;
        self.dealt += o.dealt;
        self.taken += o.taken;
        self.helpless += o.helpless;
        self.broken += o.broken;
        for (a, b) in self.next.iter_mut().zip(o.next) {
            a.times += b.times;
            a.mine += b.mine;
            a.theirs += b.theirs;
        }
    }
    /// Damage dealt for each point taken.
    fn worth(&self) -> f32 {
        self.dealt / self.taken.max(1.0)
    }
    /// Share of the next clean hits: the defender's, the masher's.
    fn share(&self, what: usize) -> (f32, f32) {
        let n = self.next[what];
        (n.mine / n.times.max(1.0), n.theirs / n.times.max(1.0))
    }
}

/// The rules as they are in the game.
struct Setup {
    rules: MatchRules,
    robots: [Arc<RobotDef>; 2],
}

fn today() -> Setup {
    let rules = MatchRules::from_ron(RULES).unwrap();
    let robots = [STRIKER, VEX].map(|r| Arc::new(RobotDef::load(r, &rules.archetypes).unwrap()));
    Setup { rules, robots }
}

/// One fight. `who`: the robots of masher and defender (0 Striker, 1 Vex).
fn fight(setup: &Setup, who: [usize; 2], mash: Mash, plan: &Plan, seed: u64, ticks: u32) -> Tally {
    let mut app = headless_app(ArenaDef::from_ron(ARENA).unwrap());
    // Two fighters are not worth several threads: ten times as fast without.
    app.edit_schedule(SimSchedule, |s| {
        s.set_executor(bevy::ecs::schedule::SingleThreadedExecutor::new());
    });
    app.insert_resource(MatchRules {
        refill: false,
        ..setup.rules.clone()
    });
    let robots = who.map(|i| setup.robots[i].clone());
    let ids = [0u8, 1].map(|i| {
        let at = Vec3::new(0.0, 0.0, i as f32 * 5.0);
        let robot = robots[i as usize].clone();
        let one = fighter_bundle(PlayerSlot(i), Team(i), robot, at, i as f32 * PI);
        let e = app.world_mut().spawn(one).id();
        app.world_mut().get_mut::<Health>(e).unwrap().locked = true;
        e
    });
    let look = |app: &App| {
        let w = app.world();
        ids.map(|e| Look {
            body: *w.get(e).unwrap(),
            state: *w.get(e).unwrap(),
            combo: *w.get(e).unwrap(),
            meters: *w.get(e).unwrap(),
        })
    };
    let mut rng = SimRng::new(seed * 7919 + 13);
    let mut masher = Masher {
        kind: mash,
        next: 0,
        hold: 0,
        guard: 0,
        breaks: false,
    };
    let mut floored = false;
    let mut defender = Defender::default();
    let mut past: VecDeque<[Look; 2]> = VecDeque::from([look(&app)]);
    let mut out = Tally {
        minutes: ticks as f32 / 3600.0,
        ..default()
    };
    // Things that happened, waiting for the next clean hit.
    let mut open: Vec<(usize, u32)> = Vec::new();
    for t in 0..ticks {
        let at = |n: usize| past[n.min(past.len() - 1)];
        let was = at(0);
        let eyes = Eyes {
            now: was[1],
            me_late: at(REACTION)[1],
            foe_now: was[0],
            foe_aim: at(AIM_LAG)[0],
            foe_late: at(REACTION)[0],
        };
        let inputs = [
            masher.think(t, &was[0], &at(AIM_LAG)[1], &robots[0], &mut rng),
            defender.think(plan, t, &eyes, &robots, &mut rng),
        ];
        for (e, i) in ids.iter().zip(inputs) {
            app.world_mut().get_mut::<ControlInput>(*e).unwrap().set(i);
        }
        step(&mut app);
        let is = look(&app);
        past.push_front(is);
        past.truncate(REACTION + 1);

        let mut happened = |what: usize| {
            out.next[what].times += 1.0;
            open.push((what, t));
        };
        if matches!(is[1].state, FighterState::Burst { frame: 1 }) {
            happened(BURST);
        }
        if matches!(is[1].state, FighterState::Dodge { frame: 1, .. }) {
            happened(DODGED);
        }
        if helpless(&was[1].state) && !helpless(&is[1].state) {
            happened(WOKE);
            if std::mem::take(&mut floored) {
                happened(FLOORED);
            }
        }
        floored |= matches!(is[1].state, FighterState::Knockdown { .. });
        let mut messages = app.world_mut().resource_mut::<Messages<HitLanded>>();
        let hits: Vec<_> = messages.drain().collect();
        for h in hits {
            let mine = h.attacker.0 == 1;
            out.broken += (h.guard_broken && !mine) as u8 as f32;
            if h.blocked {
                if !mine && ends_string(&is[0], &robots[0]) {
                    out.next[BLOCKED].times += 1.0;
                    open.push((BLOCKED, t));
                }
                continue;
            }
            *if mine { &mut out.dealt } else { &mut out.taken } += h.damage as f32;
            for (what, _) in open.drain(..).filter(|(_, when)| t - when <= 120) {
                let n = &mut out.next[what];
                *if mine { &mut n.mine } else { &mut n.theirs } += 1.0;
            }
        }
        out.helpless += helpless(&is[1].state) as u8 as f32 / 3600.0;
    }
    out
}

/// All four pairings, a minute for each seed.
fn tally(setup: &Setup, mash: Mash, plan: &Plan, seeds: u64) -> Tally {
    let mut sum = Tally::default();
    for who in [[0, 0], [0, 1], [1, 0], [1, 1]] {
        (1..=seeds).for_each(|seed| sum.add(&fight(setup, who, mash, plan, seed, 3600)));
    }
    sum
}

/// One line for each set of rules and plan.
fn table(mashes: &[Mash], rows: &[(String, Setup, Plan)]) {
    println!(
        "\ndamage dealt for each point taken, by what they mash | next clean hit yours / theirs, after you..."
    );
    println!(
        "{:34}{}    all  taken/min stuck broken/min |  got up  broke out   dodged  blocked  floored",
        "",
        (mashes.iter().map(|m| format!("{:>8}", format!("{m:?}")))).collect::<String>()
    );
    let results: Vec<_> = std::thread::scope(|s| {
        let jobs: Vec<_> = rows
            .iter()
            .map(|(_, setup, plan)| {
                s.spawn(move || -> Vec<_> {
                    mashes.iter().map(|m| tally(setup, *m, plan, 5)).collect()
                })
            })
            .collect();
        jobs.into_iter().map(|j| j.join().unwrap()).collect()
    });
    for ((name, ..), row) in rows.iter().zip(results) {
        let mut all = Tally::default();
        row.iter().for_each(|r| all.add(r));
        let next = [WOKE, BURST, DODGED, BLOCKED, FLOORED].map(|what| {
            let (mine, theirs) = all.share(what);
            if all.next[what].times < 20.0 {
                return format!("{:>9}", "-");
            }
            format!(
                "{:>9}",
                format!("{:.0}/{:.0}", mine * 100.0, theirs * 100.0)
            )
        });
        println!(
            "{name:34}{} {:6.2} {:8.0} {:5.0}% {:9.1}  |{}",
            (row.iter().map(|r| format!("{:8.2}", r.worth().min(99.0)))).collect::<String>(),
            all.worth(),
            all.taken / all.minutes,
            all.helpless / all.minutes * 100.0,
            all.broken / all.minutes,
            next.concat(),
        );
    }
}

#[test]
#[ignore = "prints the table for tuning"]
fn report() {
    let rows: Vec<_> = plans()
        .into_iter()
        .map(|p| (p.name.into(), today(), p))
        .collect();
    table(&MASHES, &rows);
    table(&[Hunter], &rows);
}

fn plan(name: &str) -> Plan {
    *plans().iter().find(|p| p.name == name).unwrap()
}

/// A plan against several kinds of mashing together.
fn against(mashes: &[Mash], name: &str) -> Tally {
    let mut sum = Tally::default();
    let (setup, plan) = (today(), plan(name));
    (mashes.iter()).for_each(|m| sum.add(&tally(&setup, *m, &plan, 3)));
    sum
}

#[test]
fn guarding_and_striking_after_the_string_beats_every_kind_of_mashing() {
    for mash in MASHES {
        let t = against(&[mash], "good guard");
        assert!(t.worth() > 1.4, "{mash:?}: {:.2}", t.worth());
        // Steps aside instead when heavy is held.
        if mash != Power {
            let (mine, theirs) = t.share(BLOCKED);
            assert!(mine > 2.0 * theirs, "{mash:?}: {mine:.2} / {theirs:.2}");
        }
    }
}

#[test]
fn guard_alone_wins_nothing() {
    let t = against(&MASHES, "guard: never strike");
    assert!(t.worth() < 0.3, "{:.2}", t.worth());
    assert!(t.broken / t.minutes > 5.0, "broken {:.1}", t.broken);
    // Nor does striking in the middle of their string.
    let any = against(&MASHES, "guard: strike after any hit").worth();
    let good = against(&MASHES, "good guard").worth();
    assert!(any * 2.0 < good, "{any:.2}, {good:.2}");
}

#[test]
fn a_strike_after_a_dodge_comes_first_more_often_than_not() {
    for name in [
        "dodge back, strike",
        "dodge side, strike",
        "dodge through, strike",
        "dodge side when seen, strike",
        "hit: dodge side, strike",
        "hit: dodge through, strike",
    ] {
        let (mine, theirs) = against(&MASHES, name).share(DODGED);
        assert!(mine > 1.3 * theirs, "{name}: {mine:.2} / {theirs:.2}");
        // But dodging all the time is no better than a good guard.
        let worth = against(&MASHES, name).worth();
        assert!(worth < 2.5, "{name}: {worth:.2}");
    }
}

#[test]
fn whoever_was_hit_and_strikes_back_is_not_mashed_down_again() {
    let (mine, theirs) = against(&MASHES, "hit: strike back").share(WOKE);
    assert!(mine > 1.3 * theirs, "{mine:.2} / {theirs:.2}");
    // It is no way to win, though: they got hit first.
    let worth = against(&MASHES, "hit: strike back").worth();
    assert!(worth < 1.0, "{worth:.2}");
}

#[test]
fn breaking_out_gives_the_next_hit_to_whoever_uses_it() {
    let mashers = [Light, Mixed, Skills];
    let (mine, theirs) = against(&mashers, "hit: break out, strike").share(BURST);
    assert!(mine > 0.8 && theirs < 0.1, "{mine:.2} / {theirs:.2}");
    // Standing around afterwards wins nothing.
    let idle = against(&mashers, "hit: break out, nothing").worth();
    assert!(idle < 0.1, "{idle:.2}");
    // Somebody who rolls away or gets up behind their guard mostly gets away...
    let (mine, _) = against(&[Wary], "hit: break out, strike").share(BURST);
    assert!(mine < 0.6, "{mine:.2}");
    // ...and it adds only a little to a good guard.
    let without = against(&MASHES, "good guard").worth();
    let with = against(&MASHES, "good guard, break out, strike").worth();
    assert!(with < 1.3 * without, "{with:.2}, {without:.2}");
}

#[test]
fn rolling_on_the_floor_ends_the_wait_for_you_to_get_up() {
    // Somebody waits next to you and strikes as you get up: whoever does
    // anything but guard is hit again, every time...
    for name in ["hit: strike back", "hit: dodge back, strike"] {
        let (_, theirs) = against(&[Hunter], name).share(FLOORED);
        assert!(theirs > 0.8, "{name}: {theirs:.2}");
    }
    // ...unless they roll away first, although the other one runs after them.
    for name in [
        "hit: floor roll back, strike",
        "hit: floor roll side, strike",
    ] {
        let (mine, theirs) = against(&[Hunter], name).share(FLOORED);
        assert!(mine > theirs, "{name}: {mine:.2} / {theirs:.2}");
    }
    for name in ["hit: floor roll back, guard", "hit: floor roll side, guard"] {
        let (_, theirs) = against(&[Hunter], name).share(FLOORED);
        assert!(theirs < 0.45, "{name}: {theirs:.2}");
    }
}

#[test]
fn rolling_on_the_floor_is_an_even_start_not_an_advantage() {
    for name in [
        "hit: floor roll back, strike",
        "hit: floor roll side, strike",
    ] {
        let (mine, theirs) = against(&MASHES, name).share(FLOORED);
        assert!(
            mine < 0.7 && theirs > 0.3,
            "{name}: {mine:.2} / {theirs:.2}"
        );
    }
    // Nor does it make a good guard better against mashing.
    let without = against(&MASHES, "good guard").worth();
    let with = against(&MASHES, "good guard, floor roll back").worth();
    assert!(with < 1.2 * without, "{with:.2}, {without:.2}");
}
