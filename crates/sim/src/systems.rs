//! The systems that make up one tick. Order is fixed by `SimSet`.

use bevy::prelude::*;

use crate::data::{AttackInput, Reaction, RobotDef};
use crate::fighter::*;
use crate::ground::with_flat;
use crate::input::{Buttons, ControlInput, INPUT_BUFFER_TICKS};

pub(crate) const SKILL_BUTTONS: [Buttons; 4] = [
    Buttons::SKILL1,
    Buttons::SKILL2,
    Buttons::SKILL3,
    Buttons::SKILL4,
];
use crate::{
    CombatNote, DT, Ground, HitLanded, MatchMode, MatchRules, NoteKind, PerfectCancel, SimTick,
};

pub(crate) fn begin_tick(mut q: Query<&mut Body>) {
    for mut body in &mut q {
        body.prev_position = body.position;
        body.prev_facing = body.facing;
    }
}

type FocusData<'a> = (
    &'a PlayerSlot,
    &'a Team,
    &'a Robot,
    &'a Body,
    &'a FighterState,
    &'a ControlInput,
    &'a LastHit,
    &'a mut ComboFocus,
);

/// Finds out whom each fighter is comboing (see `ComboFocus`). It starts with
/// a clean hit, lasts while that enemy can't act, and moves to somebody else
/// only when the player clearly turns the aim to them. Switched off, it is
/// simply whoever of the combo is closest to the aim.
pub(crate) fn follow_combo(
    mut q: Query<FocusData>,
    everyone: Query<(
        &PlayerSlot,
        &Team,
        &Body,
        &FighterState,
        &ComboTaken,
        &Robot,
    )>,
    rules: Res<MatchRules>,
    tick: Res<SimTick>,
) {
    let mut seen: Vec<_> = everyone.iter().collect();
    seen.sort_by_key(|s| *s.0);

    for (me, team, robot, body, state, input, last_hit, mut focus) in &mut q {
        (focus.way, focus.touching) = (None, false);
        let aim = input.current.aim();
        // Degrees between the aim and somebody.
        let off_aim = |at: Vec3| {
            yaw_towards(body.position, at)
                .map_or(0.0, |yaw| angle_diff(yaw, aim).abs().to_degrees())
        };
        // Enemies who can't act and have been hit by this fighter in this combo.
        let comboed = |(_, _, _, s, combo, _): &(_, _, _, &FighterState, &ComboTaken, _)| {
            matches!(
                s,
                FighterState::HitStun { .. }
                    | FighterState::Launched { .. }
                    | FighterState::GuardBroken { .. }
            ) && combo.uses.iter().any(|u| u.count > 0 && u.slot == me.0)
        };
        let closest_to_aim = || {
            seen.iter().filter(|s| comboed(s)).min_by(|a, b| {
                off_aim(a.2.position)
                    .total_cmp(&off_aim(b.2.position))
                    .then(a.0.cmp(b.0))
            })
        };
        let just_hit = last_hit.0.is_some_and(|(_, when)| when + 1 == tick.0);
        if just_hit {
            focus.aim_at_hit = aim;
        }
        let held = focus.target;
        let swinging = state
            .current_move(&robot.0)
            .is_some_and(|(m, frame)| !m.in_recovery(frame));
        // A swing on its way goes on to them even if they recover meanwhile,
        // and a dash inside a string hands them on to the attack after it.
        let on_the_way = swinging || state.current_move(&robot.0).is_some_and(|(m, _)| m.no_hit);
        let mut target = seen.iter().find(|s| {
            Some(*s.0) == held
                && (comboed(s)
                    || on_the_way
                        && matches!(
                            s.3,
                            FighterState::Free
                                | FighterState::Guard
                                | FighterState::BlockStun { .. }
                        ))
        });
        // Between attacks: has the player turned to somebody else?
        let turned = angle_diff(aim, focus.aim_at_hit).abs().to_degrees();
        if let Some(t) = target
            && !swinging
            && turned >= rules.combo_switch_turn
            && seen.iter().any(|s| {
                let off = off_aim(s.2.position);
                s.1 != team
                    && s.0 != t.0
                    && !matches!(s.3, FighterState::KnockedOut { .. })
                    && s.2.position.distance(body.position) <= rules.combo_switch_range
                    && off <= rules.combo_switch_aim
                    && off < off_aim(t.2.position)
            })
        {
            target = None;
        } else if target.is_none() && just_hit {
            target = closest_to_aim();
        }
        if !focus.on {
            target = closest_to_aim();
        }
        focus.target = target.map(|t| *t.0);
        focus.way = target.map(|t| {
            let d = t.2.position - body.position;
            let distance = Vec2::new(d.x, d.z).length();
            // Right above or below them there is no way to turn.
            let yaw = if distance < robot.0.radius * 0.5 {
                body.facing
            } else {
                d.x.atan2(d.z)
            };
            focus.touching = distance <= robot.0.radius + t.5.0.radius + TOUCH;
            (yaw, distance)
        });
    }
}

/// Fighters this close (m) touch each other.
const TOUCH: f32 = 0.1;

type ActData<'a> = (
    &'a PlayerSlot,
    &'a Team,
    &'a Robot,
    &'a LastHit,
    &'a ComboFocus,
    &'a mut Meters,
    &'a mut Body,
    &'a mut FighterState,
    &'a mut ControlInput,
    &'a mut Tempo,
    &'a mut ComboTaken,
);

struct Seen {
    slot: PlayerSlot,
    team: Team,
    position: Vec3,
    state: FighterState,
    grounded: bool,
}

pub(crate) fn act(
    mut q: Query<ActData>,
    rules: Res<MatchRules>,
    ground: Res<Ground>,
    tick: Res<SimTick>,
    mut perfect_out: MessageWriter<PerfectCancel>,
    mut notes: MessageWriter<CombatNote>,
) {
    let mut seen: Vec<Seen> = q
        .iter()
        .map(|(slot, team, _, _, _, _, body, state, ..)| Seen {
            slot: *slot,
            team: *team,
            position: body.position,
            state: *state,
            grounded: body.grounded,
        })
        .collect();
    seen.sort_by_key(|s| s.slot);
    let find = |slot: PlayerSlot| seen.iter().find(|s| s.slot == slot);
    let mut bursts: Vec<(PlayerSlot, Team, Vec3)> = Vec::new();

    for (
        slot,
        team,
        robot,
        last_hit,
        focus,
        mut meters,
        mut body,
        mut state,
        mut input,
        mut tempo,
        mut combo,
    ) in &mut q
    {
        let robot = &robot.0;
        // Hit stop: frozen in place; presses are remembered for afterwards.
        tempo.frozen = tempo.hitstop > 0;
        if tempo.frozen {
            tempo.hitstop -= 1;
            input.update_buffer_frozen();
            input.end_tick();
            continue;
        }
        tempo.counter_window = tempo.counter_window.saturating_sub(1);
        if !matches!(*state, FighterState::Dodge { .. }) {
            tempo.dodge_perfected = false;
        }
        // Mid-action presses wait (don't expire) until they can be used.
        let busy = matches!(
            *state,
            FighterState::Attack { .. }
                | FighterState::Charging { .. }
                | FighterState::SkillCharging { .. }
                | FighterState::Pursuit { .. }
                | FighterState::Knockdown { .. }
        );
        input.update_buffer(busy);

        // 1. Advance timers.
        let before = *state;
        *state = match *state {
            FighterState::Attack {
                move_index,
                frame,
                hit_mask,
                ..
            } => {
                let mv = &robot.moves[move_index as usize];
                if frame >= mv.total_ticks() {
                    FighterState::Free
                } else {
                    // Overdrive: every Nth recovery tick counts double.
                    let fast = match robot.overdrive {
                        Some(o) if meters.overdrive > 0 && mv.in_recovery(frame) => {
                            tick.0.is_multiple_of(o.fast_recovery_every.max(1) as u64)
                        }
                        _ => false,
                    };
                    // Multi-hit moves can hit the same defender again in each
                    // new hit window.
                    let next = (frame + 1 + fast as u16).min(mv.total_ticks());
                    let fresh = robot.moves[move_index as usize].starts_new_hit(next);
                    let mut s = *state;
                    if let FighterState::Attack {
                        frame: f,
                        hit_mask: m,
                        ..
                    } = &mut s
                    {
                        *f = next;
                        *m = if fresh { 0 } else { hit_mask };
                    }
                    s
                }
            }
            FighterState::Burst { frame } => {
                if frame >= rules.burst_ticks {
                    FighterState::Free
                } else {
                    FighterState::Burst { frame: frame + 1 }
                }
            }
            FighterState::Dodge { frame, direction } => {
                if frame >= robot.dodge.ticks + robot.dodge.recovery {
                    FighterState::Free
                } else {
                    FighterState::Dodge {
                        frame: frame + 1,
                        direction,
                    }
                }
            }
            FighterState::BlockStun { remaining } => match remaining {
                0 | 1 => FighterState::Guard,
                r => FighterState::BlockStun { remaining: r - 1 },
            },
            FighterState::GuardBroken { remaining } => match remaining {
                0 | 1 => FighterState::Free,
                r => FighterState::GuardBroken { remaining: r - 1 },
            },
            FighterState::HitStun { remaining } => match remaining {
                0 | 1 => FighterState::Free,
                r => FighterState::HitStun { remaining: r - 1 },
            },
            FighterState::Knockdown { remaining, lying } => match remaining {
                0 | 1 => FighterState::GetUp {
                    remaining: robot.getup_ticks,
                },
                r => FighterState::Knockdown {
                    remaining: r - 1,
                    lying: lying + 1,
                },
            },
            FighterState::FloorRoll { frame, direction } => {
                if frame >= robot.floor_roll.ticks + robot.floor_roll.recovery {
                    FighterState::Free
                } else {
                    FighterState::FloorRoll {
                        frame: frame + 1,
                        direction,
                    }
                }
            }
            FighterState::GetUp { remaining } => match remaining {
                0 | 1 => FighterState::Free,
                r => FighterState::GetUp { remaining: r - 1 },
            },
            FighterState::KnockedOut { ticks } => FighterState::KnockedOut {
                ticks: ticks.saturating_add(1),
            },
            FighterState::Charging { ticks } => FighterState::Charging {
                ticks: ticks.saturating_add(1),
            },
            FighterState::SkillCharging {
                skill,
                ticks,
                perfect,
            } => FighterState::SkillCharging {
                skill,
                ticks: ticks.saturating_add(1),
                perfect,
            },
            s @ (FighterState::Free
            | FighterState::Guard
            | FighterState::Launched { .. }
            | FighterState::Pursuit { .. }) => s,
        };

        // No mashing through the end of a combo, either way:
        // - a move that ended keeps only presses from its last few ticks
        //   (the normal buffer), not ones remembered from early on;
        // - while being hit (or getting up) presses are dropped, except guard
        //   (burst) and dodge (tech and floor roll), and nothing carries over into
        //   the first free tick after recovering.
        if matches!(before, FighterState::Attack { .. })
            && *state == FighterState::Free
            && input.buffer_age > INPUT_BUFFER_TICKS
        {
            input.buffered = Buttons::NONE;
        }
        if stunned(&state) {
            input.buffered = input.buffered & (Buttons::GUARD | Buttons::DODGE);
        } else if stunned(&before) {
            input.buffered = Buttons::NONE;
        }

        // 2. Aerial pursuit in progress: home in on the target.
        if let FighterState::Pursuit { frame, target } = *state {
            let pursuit = robot.pursuit.expect("pursuit state needs a pursuit def");
            let goal = find(target).filter(|t| !t.grounded);
            match goal {
                Some(t) if frame <= pursuit.max_ticks => {
                    let flat = Vec2::new(
                        body.position.x - t.position.x,
                        body.position.z - t.position.z,
                    );
                    let side = if flat.length_squared() > 1e-4 {
                        flat.normalize()
                    } else {
                        let f = body.forward();
                        -Vec2::new(f.x, f.z)
                    };
                    let dest = t.position + Vec3::new(side.x, 0.0, side.y) * (robot.radius * 2.0);
                    let to = dest - body.position;
                    if let Some(yaw) = yaw_towards(body.position, t.position) {
                        body.facing = yaw;
                    }
                    if to.length() <= pursuit.speed * DT {
                        // Arrived: hover in place, ready for the air string.
                        body.position = dest;
                        body.velocity = Vec3::Y * pursuit.arrive_hop;
                        body.hover_ticks = pursuit.hover_ticks;
                        *state = FighterState::Free;
                    } else {
                        body.velocity = to.normalize() * pursuit.speed;
                        *state = FighterState::Pursuit {
                            frame: frame + 1,
                            target,
                        };
                    }
                }
                _ => {
                    body.velocity = Vec3::ZERO;
                    *state = FighterState::Free;
                }
            }
        }

        // Burst: press guard while being comboed to break out.
        if state.is_reeling()
            && !matches!(*state, FighterState::Knockdown { .. })
            && input.buffered.contains(Buttons::GUARD)
            && combo.hits >= rules.burst_min_hits
            && !combo.burst_used
            && meters.stamina >= rules.burst_stamina
        {
            input.consume(Buttons::GUARD);
            meters.spend_stamina(rules.burst_stamina, robot.stamina_delay);
            combo.burst_used = true;
            *state = FighterState::Burst { frame: 1 };
            body.velocity = Vec3::ZERO;
            bursts.push((*slot, *team, body.position));
            notes.write(CombatNote {
                tick: tick.0,
                slot: *slot,
                kind: NoteKind::Burst,
                position: body.position,
            });
            input.end_tick();
            continue;
        }

        // 3. Decide what to do this tick.
        let buffered = input.buffered;
        let air = !body.grounded;
        let mut start: Option<usize> = None;
        let mut chained = false;
        let mut perfect = false;
        let skill_pressed = SKILL_BUTTONS.iter().position(|b| buffered.contains(*b));
        let prev_suspended = matches!(
            *state,
            FighterState::Attack {
                suspended: true,
                ..
            }
        );

        // Aerial pursuit target, if a dash now would chase someone: the enemy
        // of the combo, or else the last one hit.
        let pursuit_target = robot.pursuit.and_then(|p| {
            let (last, when) = last_hit.0?;
            let fresh = tick.0.saturating_sub(when) <= rules.pursuit_window as u64;
            let affordable = meters.stamina >= p.stamina_cost as f32;
            let within_reach = |target: PlayerSlot| {
                find(target).is_some_and(|t| {
                    matches!(t.state, FighterState::Launched { .. })
                        && !t.grounded
                        && t.position.distance(body.position) <= p.range
                })
            };
            let target = focus.target.filter(|t| within_reach(*t)).unwrap_or(last);
            (fresh && affordable && within_reach(target)).then_some((target, p))
        });
        let pursue = buffered.contains(Buttons::DODGE) && pursuit_target.is_some();

        // Iaido Rhythm: was the buffered press inside the perfect window?
        let age = input.buffer_age as u16;
        let press_in_window = |current: &crate::MoveDef, frame: u16, hit_frame: u16| {
            let press_frame = frame.saturating_sub(age);
            current.iaido
                && hit_frame > 0
                && press_frame >= hit_frame
                && press_frame <= hit_frame + rules.perfect_window
        };

        // Begin skill `i`: hold variants wait in SkillCharging, others fire now.
        let begin_skill = |i: usize,
                           perfect_press: bool,
                           meters: &Meters,
                           input: &mut ControlInput,
                           state: &mut FighterState|
         -> (Option<usize>, bool) {
            input.consume(SKILL_BUTTONS[i]);
            let Some(found) = meters.skill(robot, i, air, false) else {
                return (None, false);
            };
            if robot.has_held_skill(i) && !robot.moves[found].skips_cooldown() {
                *state = FighterState::SkillCharging {
                    skill: i as u8,
                    ticks: 0,
                    perfect: perfect_press,
                };
                (None, false)
            } else {
                (Some(found), perfect_press)
            }
        };

        match *state {
            FighterState::Free | FighterState::Guard => {
                if pursue {
                    start_pursuit(&mut meters, &mut body, &mut state, pursuit_target);
                    input.consume(Buttons::DODGE);
                } else if !air
                    && buffered.contains(Buttons::DODGE)
                    && meters.stamina >= meters.dodge_cost(robot)
                {
                    start_dodge(robot, &mut meters, &body, &mut state, &input);
                    input.consume(Buttons::DODGE);
                } else if !air && buffered.contains(Buttons::JUMP) {
                    jump(robot, &mut body);
                    *state = FighterState::Free;
                    input.consume(Buttons::JUMP);
                } else if let Some(i) = skill_pressed {
                    // Skills work on the ground and in the air.
                    (start, perfect) = begin_skill(i, false, &meters, &mut input, &mut state);
                } else if air
                    && body.air_suspend_used
                    && buffered.intersects(Buttons::LIGHT | Buttons::HEAVY)
                {
                    // One air string (or one single air attack) per jump.
                    input.consume(Buttons::LIGHT | Buttons::HEAVY);
                } else if buffered.contains(Buttons::LIGHT) {
                    start = robot.find_move(AttackInput::Light, None, air);
                    input.consume(Buttons::LIGHT);
                } else if buffered.contains(Buttons::HEAVY) {
                    if air {
                        start = robot.find_move(AttackInput::Heavy, None, true);
                    } else {
                        *state = FighterState::Charging { ticks: 0 };
                    }
                    input.consume(Buttons::HEAVY);
                } else if !air && input.held(Buttons::GUARD) {
                    *state = FighterState::Guard;
                } else if *state == FighterState::Guard {
                    *state = FighterState::Free;
                }
            }
            FighterState::Charging { ticks } => {
                let power = robot.find_move(AttackInput::Power, None, false);
                if buffered.contains(Buttons::DODGE) && meters.stamina >= meters.dodge_cost(robot) {
                    start_dodge(robot, &mut meters, &body, &mut state, &input);
                    input.consume(Buttons::DODGE);
                } else if ticks >= robot.charge_ticks && power.is_some() {
                    start = power;
                } else if !input.held(Buttons::HEAVY) || ticks >= robot.charge_ticks * 3 {
                    start = robot.find_move(AttackInput::Heavy, None, false);
                    if start.is_none() {
                        *state = FighterState::Free;
                    }
                }
            }
            FighterState::SkillCharging {
                skill,
                ticks,
                perfect: p,
            } => {
                let i = skill as usize;
                let release = !input.held(SKILL_BUTTONS[i]);
                if release || ticks >= robot.skill_hold_ticks {
                    start = meters.skill(robot, i, air, !release);
                    perfect = p;
                    chained = p;
                    if start.is_none() {
                        *state = FighterState::Free;
                    }
                }
            }
            FighterState::Attack {
                move_index,
                frame,
                connected,
                hit_frame,
                ..
            } => {
                let current = &robot.moves[move_index as usize];
                let is_skill = current.input.skill_index().is_some();
                // `connected` is a clean hit; this counts a blocked one too.
                let touched = hit_frame > 0;
                // The next action (string, skill cancel, pursuit) comes no
                // earlier than the move's chain window, so strings keep their
                // rhythm, and a little later after a miss.
                let wait = if touched || current.no_hit {
                    0
                } else {
                    rules.whiff_delay
                };
                let chains = current.can_chain(frame) && frame >= current.chain_from + wait;
                let late = if current.chain_from > 0 {
                    chains
                } else {
                    current.in_recovery(frame)
                };
                let skill_cancel = if is_skill {
                    (current.cancel_into_skills && connected || current.flow_skills)
                        && current.in_recovery(frame)
                } else {
                    match current.skill_cancel {
                        crate::SkillCancel::Always => late,
                        crate::SkillCancel::OnHit => late && connected,
                        crate::SkillCancel::Never => false,
                    }
                };
                if let Some(i) = skill_pressed
                    && skill_cancel
                {
                    // Normal attacks (and some connected skills) cancel into skills.
                    chained = true;
                    let p = press_in_window(current, frame, hit_frame);
                    (start, perfect) = begin_skill(i, p, &meters, &mut input, &mut state);
                } else if pursue && connected && late {
                    start_pursuit(&mut meters, &mut body, &mut state, pursuit_target);
                    input.consume(Buttons::DODGE);
                } else if touched
                    && late
                    && body.grounded
                    && !current.air
                    && buffered.contains(Buttons::JUMP)
                    && !buffered.intersects(Buttons::LIGHT | Buttons::HEAVY)
                {
                    // Jump-cancel a ground attack that connected (a string
                    // press made first goes first: L R Space = launch, jump).
                    jump(robot, &mut body);
                    *state = FighterState::Free;
                    input.consume(Buttons::JUMP);
                } else if touched
                    && !pursue
                    && frame > hit_frame
                    && body.grounded
                    && buffered.contains(Buttons::DODGE)
                    && meters.stamina
                        >= robot.dodge.stamina_cost as f32 + rules.dodge_cancel_stamina
                {
                    // Dodge-cancel an attack that connected (costs extra).
                    meters.stamina -= rules.dodge_cancel_stamina;
                    start_dodge(robot, &mut meters, &body, &mut state, &input);
                    input.consume(Buttons::DODGE);
                } else if ((is_skill && connected) || current.flow_normals)
                    && current.in_recovery(frame)
                    && buffered.intersects(Buttons::LIGHT | Buttons::HEAVY)
                {
                    // A skill that hit cleanly (or a move made to flow, like
                    // a dash) can flow into a normal attack.
                    let input_kind = if buffered.contains(Buttons::LIGHT) {
                        AttackInput::Light
                    } else {
                        AttackInput::Heavy
                    };
                    start = robot.find_move(input_kind, None, air);
                    input.consume(Buttons::LIGHT | Buttons::HEAVY);
                } else if chains {
                    let after = Some(current.id.as_str());
                    chained = true;
                    if buffered.contains(Buttons::LIGHT) {
                        perfect = press_in_window(current, frame, hit_frame);
                        start = robot.find_move(AttackInput::Light, after, current.air);
                        input.consume(Buttons::LIGHT);
                    } else if buffered.contains(Buttons::HEAVY) {
                        perfect = press_in_window(current, frame, hit_frame);
                        start = robot.find_move(AttackInput::Heavy, after, current.air);
                        input.consume(Buttons::HEAVY);
                    } else if body.grounded
                        && buffered.contains(Buttons::DODGE)
                        && meters.stamina >= meters.dodge_cost(robot)
                    {
                        // Dodge-cancel the end of a string.
                        start_dodge(robot, &mut meters, &body, &mut state, &input);
                        input.consume(Buttons::DODGE);
                    }
                }
            }
            FighterState::Knockdown { lying, .. }
                if lying >= robot.floor_roll.after && buffered.contains(Buttons::DODGE) =>
            {
                input.consume(Buttons::DODGE);
                // Where the player pushes, or away from the enemies.
                let stick = input.current.direction();
                let direction = if stick.length_squared() > 0.01 {
                    stick.normalize()
                } else {
                    let enemies: Vec<Vec2> = seen
                        .iter()
                        .filter(|s| {
                            s.team != *team && !matches!(s.state, FighterState::KnockedOut { .. })
                        })
                        .map(|s| s.position.xz())
                        .collect();
                    roll_away(&body, robot, &ground, &enemies)
                };
                *state = FighterState::FloorRoll {
                    frame: 1,
                    direction,
                };
            }
            _ => {}
        }

        if let Some(index) = start {
            let mv = &robot.moves[index];
            if mv.track_aim && !mv.dash {
                body.facing = focus.aim(&input.current, follow_reach(mv, &rules));
            }
            if mv.dash {
                // Dash along the movement keys (or straight ahead).
                let stick = input.current.direction();
                if stick.length_squared() > 0.01 {
                    body.facing = stick.x.atan2(stick.y);
                }
            }
            if mv.stamina_cost > 0.0 {
                meters.spend_stamina(mv.stamina_cost, robot.stamina_delay);
            }
            if mv.overdrive > 0 {
                meters.overdrive = mv.overdrive;
            }
            if mv.overdrive_finisher {
                meters.overdrive = 0;
            }
            // One air string per jump. Air moves with `hang` suspend the
            // fighter for the string (held in place, never lifted); without
            // it they follow the jump arc.
            let suspended = if chained && mv.input.skill_index().is_none() {
                prev_suspended
            } else if !body.grounded && mv.air && !body.air_suspend_used {
                body.air_suspend_used = true;
                if mv.hang < 1.0 {
                    body.velocity.y = 0.0; // hold in place
                }
                mv.hang < 1.0
            } else {
                false
            };
            if !body.grounded && mv.hangs(1, suspended) {
                body.velocity.y = body.velocity.y.min(0.0);
            }
            if let Some(i) = mv.input.skill_index() {
                meters.light(robot, i, mv);
                // One that works on cooldown starts it anew.
                meters.cooldowns[i] = meters.cooldowns[i].max(mv.cooldown);
                // A skill used in the air also uses up the jump's air attack.
                if !body.grounded && !mv.overdrive_finisher {
                    body.air_suspend_used = true;
                }
            }
            // Iaido perfect cancel (or a perfect-dodge reward): the next move
            // starts a few frames in.
            if perfect {
                perfect_out.write(PerfectCancel {
                    tick: tick.0,
                    slot: *slot,
                });
            }
            let first_frame = if perfect || tempo.counter_window > 0 {
                1 + rules.perfect_startup_skip.min(mv.startup.saturating_sub(1))
            } else {
                1
            };
            *state = FighterState::Attack {
                move_index: index as u8,
                frame: first_frame,
                hit_mask: 0,
                connected: false,
                chained,
                suspended,
                hit_frame: 0,
                struck: 0,
            };
        }

        input.end_tick();
    }

    // Bursts throw nearby enemies away.
    for (b_slot, b_team, b_pos) in bursts {
        for (slot, team, robot, _, _, meters, mut body, mut state, _, mut tempo, mut combo) in
            &mut q
        {
            let untouched = state.is_invulnerable(&robot.0) || meters.safe > 0;
            if *slot == b_slot || *team == b_team || untouched {
                continue;
            }
            let d = body.position - b_pos;
            let flat = Vec2::new(d.x, d.z);
            if flat.length() > rules.burst_radius {
                continue;
            }
            let away = flat.normalize_or(Vec2::Y);
            body.velocity = Vec3::new(away.x, 0.0, away.y) * rules.burst_push + Vec3::Y * 3.0;
            body.grounded = false;
            tempo.hitstop = 0;
            // A way out, not a way in: no wall throws them back into a combo.
            combo.wall_bounced = true;
            *state = if rules.burst_knockdown {
                FighterState::Launched {
                    full: true,
                    floaty: false,
                }
            } else {
                FighterState::HitStun {
                    remaining: rules.burst_stun,
                }
            };
        }
    }
}

/// How far away an attack still turns to the enemy of the combo.
fn follow_reach(mv: &crate::MoveDef, rules: &MatchRules) -> f32 {
    rules.combo_follow_range.max(mv.flight())
}

/// Being hit, knocked down or getting up: no attacks can be buffered.
fn stunned(state: &FighterState) -> bool {
    state.is_reeling() || matches!(state, FighterState::GetUp { .. })
}

fn jump(robot: &crate::RobotDef, body: &mut Body) {
    body.velocity.y = robot.jump_velocity;
    body.grounded = false;
    body.air_steer = None;
}

fn start_pursuit(
    meters: &mut Meters,
    body: &mut Body,
    state: &mut FighterState,
    target: Option<(PlayerSlot, crate::data::PursuitDef)>,
) {
    let Some((target, p)) = target else {
        return;
    };
    meters.spend_stamina(p.stamina_cost as f32, 30);
    body.grounded = false;
    body.air_suspend_used = false;
    body.air_steer = None;
    body.velocity = Vec3::ZERO;
    *state = FighterState::Pursuit { frame: 1, target };
}

fn start_dodge(
    robot: &crate::RobotDef,
    meters: &mut Meters,
    body: &Body,
    state: &mut FighterState,
    input: &ControlInput,
) {
    let stick = input.current.direction();
    let direction = if stick.length_squared() > 0.01 {
        stick.normalize()
    } else {
        let f = body.forward();
        -Vec2::new(f.x, f.z)
    };
    let cost = meters.dodge_cost(robot);
    meters.spend_stamina(cost, robot.stamina_delay);
    *state = FighterState::Dodge {
        frame: 1,
        direction,
    };
}

fn move_towards(v: Vec2, target: Vec2, max_delta: f32) -> Vec2 {
    let d = target - v;
    let len = d.length();
    if len <= max_delta || len < 1e-6 {
        target
    } else {
        v + d / len * max_delta
    }
}

fn turn_towards(current: f32, target: f32, max_delta: f32) -> f32 {
    current + angle_diff(target, current).clamp(-max_delta, max_delta)
}

type MoveData<'a> = (
    &'a PlayerSlot,
    &'a Robot,
    &'a mut ControlInput,
    &'a mut ComboTaken,
    &'a mut Meters,
    &'a Tempo,
    &'a ComboFocus,
    &'a mut Body,
    &'a mut FighterState,
);

pub(crate) fn integrate(
    mut q: Query<MoveData>,
    ground: Res<Ground>,
    rules: Res<MatchRules>,
    tick: Res<SimTick>,
    mut notes: MessageWriter<CombatNote>,
) {
    for (slot, robot, mut input, mut combo, mut meters, tempo, focus, mut body, mut state) in &mut q
    {
        let robot = &robot.0;
        if tempo.frozen {
            continue; // hit stop
        }
        let mut note = |kind: NoteKind, position: Vec3| {
            notes.write(CombatNote {
                tick: tick.0,
                slot: *slot,
                kind,
                position,
            });
        };
        let stick = input.current.direction();
        // In a combo you face the enemy you are hitting; a guard goes where
        // you really aim, to stop somebody else.
        let reach = state
            .current_move(robot)
            .map_or(rules.combo_follow_range, |(mv, _)| follow_reach(mv, &rules));
        let aim = if state.is_guarding() {
            input.current.aim()
        } else {
            focus.aim(&input.current, reach)
        };
        let mut flat = Vec2::new(body.velocity.x, body.velocity.z);
        let friction = robot.friction * DT;
        let turn = robot.turn_rate * DT;

        let walk = |speed: f32, facing: f32| {
            let f = forward(facing);
            let backwards = stick.dot(Vec2::new(f.x, f.z)) < -0.3;
            stick * speed * if backwards { robot.backpedal } else { 1.0 }
        };

        match *state {
            FighterState::Free => {
                body.facing = turn_towards(body.facing, aim, turn);
                let target = walk(robot.walk_speed, body.facing);
                if body.grounded {
                    let legs = if meters.slowed > 0 {
                        rules.slowed_walk
                    } else {
                        1.0
                    };
                    flat = target * legs;
                } else {
                    let accel = robot.air_control * robot.walk_speed * 10.0;
                    flat = move_towards(flat, target, accel * DT);
                }
            }
            FighterState::Guard => {
                body.facing = turn_towards(body.facing, aim, turn);
                flat = walk(robot.guard.walk_speed, body.facing);
            }
            FighterState::Charging { .. } => {
                body.facing = turn_towards(body.facing, aim, turn);
                flat = walk(robot.charge_walk_speed, body.facing);
            }
            FighterState::SkillCharging { .. } => {
                body.facing = turn_towards(body.facing, aim, turn);
                if body.grounded {
                    flat = walk(robot.charge_walk_speed, body.facing);
                }
            }
            FighterState::Pursuit { .. } => {
                // Velocity is set by `act` while homing in.
                flat = Vec2::new(body.velocity.x, body.velocity.z);
            }
            FighterState::Attack { .. } => {
                let (mv, frame) = state.current_move(robot).expect("attack has a move");
                if mv.track_aim && frame <= mv.startup {
                    body.facing = turn_towards(body.facing, aim, turn);
                }
                if mv.steer && mv.is_active(frame) {
                    body.facing = turn_towards(body.facing, aim, turn * 0.4);
                }
                let f = body.forward();
                let lunging = frame <= mv.startup + mv.active;
                let speed = match mv.active_lunge {
                    Some(v) if mv.is_active(frame) => v,
                    // Into the enemy of the combo: a dash ends there instead
                    // of sliding off them, or the next hit would go past.
                    _ if mv.dash && focus.blocks(body.facing, rules.dash_stops) => 0.0,
                    _ => mv.lunge,
                };
                if body.grounded || mv.dash {
                    flat = if lunging {
                        Vec2::new(f.x, f.z) * speed
                    } else {
                        move_towards(flat, Vec2::ZERO, friction * 2.0)
                    };
                } else if mv.vertical.is_some() && mv.is_active(frame) {
                    // Committed air moves (dives) travel at their own speed.
                    flat = Vec2::new(f.x, f.z) * speed;
                } else if mv.vertical.is_none() {
                    // Other air attacks follow the jump arc: the jump's
                    // momentum is kept, and you can steer only a little,
                    // only the first way you push during this jump's attacks.
                    let dir = match body.air_steer {
                        Some(d) if stick.dot(d) > 0.3 => Some(d),
                        Some(_) => None,
                        None if stick.length_squared() > 0.04 => {
                            body.air_steer = Some(stick.normalize());
                            body.air_steer
                        }
                        None => None,
                    };
                    if let Some(d) = dir {
                        // Speed toward the locked direction goes up to a
                        // small cap; momentum you already have is kept.
                        let cap = robot.walk_speed * robot.air_attack_steer;
                        let along = flat.dot(d);
                        if along < cap {
                            let accel = robot.air_control * robot.walk_speed * 10.0;
                            flat += d * (accel * DT).min(cap - along);
                        }
                    }
                } else {
                    flat *= 0.9;
                }
                // Vertical kick (e.g. a dive) when the active frames begin.
                if frame == mv.startup + 1
                    && let Some(v) = mv.vertical
                {
                    body.velocity.y = v;
                    if v > 0.0 {
                        body.grounded = false;
                    }
                }
            }
            FighterState::Dodge { frame, direction } => {
                flat = if frame <= robot.dodge.ticks {
                    direction
                        * robot.dodge.speed
                        * match robot.overdrive {
                            Some(o) if meters.overdrive > 0 => o.dodge_speed,
                            _ => 1.0,
                        }
                } else {
                    Vec2::ZERO
                };
            }
            FighterState::FloorRoll { frame, direction } => {
                // Comes up facing where the player aims.
                body.facing = turn_towards(body.facing, aim, turn);
                flat = if frame <= robot.floor_roll.ticks {
                    direction * robot.floor_roll.speed
                } else {
                    Vec2::ZERO
                };
            }
            FighterState::Launched { .. } => {}
            FighterState::Burst { .. } => {
                flat = Vec2::ZERO;
                body.velocity.y = 0.0;
            }
            FighterState::BlockStun { .. }
            | FighterState::GuardBroken { .. }
            | FighterState::HitStun { .. }
            | FighterState::Knockdown { .. }
            | FighterState::GetUp { .. }
            | FighterState::KnockedOut { .. } => {
                // Over an edge they come down beside it, as if they had stayed
                // on their feet, or the next hit would not reach them.
                if body.grounded || matches!(*state, FighterState::HitStun { .. }) {
                    flat = move_towards(flat, Vec2::ZERO, friction);
                }
            }
        }
        body.velocity.x = flat.x;
        body.velocity.z = flat.y;
        let keep = keeps_off_edges(&state, robot, &body);

        // Air attacks can slow the fall (never reverse it); see MoveDef::hang.
        let hang = match *state {
            FighterState::Attack {
                frame, suspended, ..
            } => state
                .current_move(robot)
                .filter(|(m, _)| m.hangs(frame, suspended))
                .map(|(m, _)| m.hang),
            _ => None,
        };
        // Pursuit and burst hold the fighter in the air.
        let pursuing = matches!(
            *state,
            FighterState::Pursuit { .. } | FighterState::Burst { .. }
        );
        // Post-pursuit hover lasts until it runs out or anything else starts.
        if body.hover_ticks > 0 && (body.grounded || *state != FighterState::Free) {
            body.hover_ticks = 0;
        }
        if !body.grounded && !pursuing {
            let hover = if body.hover_ticks > 0 {
                body.hover_ticks -= 1;
                robot.pursuit.map_or(1.0, |p| p.hover_gravity)
            } else {
                1.0
            };
            let g = robot.gravity * hang.unwrap_or(1.0) * hover;
            // Juggled fighters float (lower gravity, slower still around the
            // top of the arc) but fall faster with every air hit taken.
            let g = match *state {
                FighterState::Launched { full, floaty } => {
                    // Rise as normal (launch heights stay put), hang at the
                    // top, then drift down.
                    let vy = body.velocity.y;
                    let float = if full || !floaty || vy > 0.0 {
                        1.0
                    } else if vy > -rules.juggle_apex_speed {
                        rules.juggle_float * rules.juggle_apex_float
                    } else {
                        rules.juggle_float
                    };
                    g * float * (1.0 + rules.juggle_gravity_step * combo.air_hits as f32)
                }
                _ => g,
            };
            body.velocity.y -= g * DT;
        }
        let v = body.velocity;
        body.position += v * DT;

        // Bounce: launched hard into a wall or the side of a step, once per
        // combo.
        let bounces = |state: &FighterState, combo: &ComboTaken| {
            matches!(state, FighterState::Launched { .. })
                && !combo.wall_bounced
                && combo.air_hits < rules.max_air_hits
        };
        let (fast, back) = (rules.wall_bounce_speed, rules.wall_bounce_keep);
        let mut off_step = false;
        // The leap after somebody goes over every step.
        if !matches!(*state, FighterState::Pursuit { .. }) {
            off_step = bounces(&state, &combo)
                && ground.bounce_off_step(&mut body, robot.radius, fast, back);
            ground.stop_at_steps(&mut body, robot.radius, keep);
        }

        let floor = ground.floor_at(body.position.xz());
        if body.position.y <= floor
            && !body.grounded
            && body.velocity.y <= 0.0
            && !pursuing
            && !off_step
        {
            body.position.y = floor;
            body.velocity.y = 0.0;
            body.grounded = true;
            body.air_suspend_used = false;
            body.air_steer = None;
            combo.hurled = None;
            match *state {
                FighterState::Launched { .. } if combo.ground_bounce_pending => {
                    // Spiked: bounce off the floor, still juggleable.
                    combo.ground_bounce_pending = false;
                    combo.ground_bounced = true;
                    body.velocity.y = rules.ground_bounce_lift;
                    // Bounce in place, so the attacker can follow up.
                    body.velocity.x *= 0.3;
                    body.velocity.z *= 0.3;
                    body.grounded = false;
                    *state = FighterState::Launched {
                        full: false,
                        floaty: false,
                    };
                    note(NoteKind::GroundBounce, body.position);
                }
                FighterState::Launched { .. }
                    if input.buffered.contains(Buttons::DODGE)
                        && meters.stamina >= rules.tech_stamina =>
                {
                    // Tech roll: dodge right before landing to roll back up.
                    input.consume(Buttons::DODGE);
                    meters.spend_stamina(rules.tech_stamina, robot.stamina_delay);
                    let stick = input.current.direction();
                    let direction = if stick.length_squared() > 0.01 {
                        stick.normalize()
                    } else {
                        let f = body.forward();
                        -Vec2::new(f.x, f.z)
                    };
                    *state = FighterState::Dodge {
                        frame: 1,
                        direction,
                    };
                    note(NoteKind::Tech, body.position);
                }
                FighterState::Launched { full, .. } => {
                    *state = FighterState::Knockdown {
                        remaining: if full {
                            robot.knockdown_ticks
                        } else {
                            robot.launch_knockdown_ticks
                        },
                        lying: 0,
                    };
                    body.velocity.x *= 0.3;
                    body.velocity.z *= 0.3;
                }
                FighterState::Attack { .. } => {
                    let (mv, _) = state.current_move(robot).expect("attack has a move");
                    if mv.air && mv.vertical.is_none_or(|v| v >= 0.0) {
                        // Landing ends normal air attacks; dives play out on the ground.
                        *state = FighterState::Free;
                    }
                }
                _ => {}
            }
        }
        let off_wall = !off_step
            && bounces(&state, &combo)
            && ground.bounce(&mut body, robot.radius, fast, back);
        if off_step || off_wall {
            body.velocity.y = body.velocity.y.max(rules.wall_bounce_lift);
            body.grounded = false;
            combo.wall_bounced = true;
            combo.hit_wall = off_wall;
            *state = FighterState::Launched {
                full: false,
                floaty: false,
            };
            note(NoteKind::WallBounce, body.position);
            let at = ground.inside(body.position.xz(), robot.radius);
            body.position = with_flat(body.position, at);
        }
        ground.stop(&mut body, robot.radius);
        ground.settle(&mut body);
    }
}

/// Whoever attacks, charges or guards doesn't go over an edge by that. Running,
/// dodges, dashes and being hit take you down.
fn keeps_off_edges(state: &FighterState, robot: &RobotDef, body: &Body) -> bool {
    body.grounded
        && match state {
            FighterState::Attack { .. } => state.current_move(robot).is_some_and(|(m, _)| !m.dash),
            FighterState::Charging { .. } | FighterState::SkillCharging { .. } => true,
            _ => state.is_guarding(),
        }
}

/// Where a floor roll without a direction goes: straight away from the closest
/// enemy. When a wall or a step would cut that short, along it if that ends
/// further from everybody.
fn roll_away(body: &Body, robot: &RobotDef, ground: &Ground, enemies: &[Vec2]) -> Vec2 {
    let (from, roll) = (body.position.xz(), &robot.floor_roll);
    let distance = roll.speed * roll.ticks as f32 * DT;
    let away = enemies
        .iter()
        .map(|e| from - *e)
        .min_by(|a, b| a.length_squared().total_cmp(&b.length_squared()))
        .unwrap_or_default()
        .normalize_or(-body.forward().xz());
    let mut ways = vec![away];
    ways.extend(ground.ways_along(body.position, away * distance, robot.radius));
    let ends = |way: Vec2| {
        let end = ground.end_of(body.position, way * distance, robot.radius);
        let nearest = enemies.iter().map(|e| e.distance(end));
        (nearest.fold(f32::INFINITY, f32::min), end.distance(from))
    };
    ways.into_iter()
        .max_by(|a, b| {
            let (a, b) = (ends(*a), ends(*b));
            a.0.total_cmp(&b.0).then(a.1.total_cmp(&b.1))
        })
        .unwrap_or(away)
}

/// Fighters push each other apart so they cannot overlap. Whoever is knocked
/// out is in nobody's way.
pub(crate) fn separate_bodies(
    mut q: Query<(Entity, &PlayerSlot, &Robot, &FighterState, &mut Body)>,
    ground: Res<Ground>,
) {
    let mut list: Vec<(PlayerSlot, Entity, Vec3, f32, f32)> = q
        .iter()
        .filter(|f| !matches!(f.3, FighterState::KnockedOut { .. }))
        .map(|(e, slot, robot, _, body)| (*slot, e, body.position, robot.0.radius, robot.0.height))
        .collect();
    list.sort_by_key(|x| x.0);

    for i in 0..list.len() {
        for j in (i + 1)..list.len() {
            let (a, b) = (list[i], list[j]);
            if (a.2.y - b.2.y).abs() > a.4.min(b.4) {
                continue;
            }
            let d = Vec2::new(b.2.x - a.2.x, b.2.z - a.2.z);
            let min = a.3 + b.3;
            let dist = d.length();
            if dist >= min {
                continue;
            }
            let n = if dist > 1e-4 { d / dist } else { Vec2::X };
            let push = (min - dist) * 0.5;
            list[i].2 -= Vec3::new(n.x, 0.0, n.y) * push;
            list[j].2 += Vec3::new(n.x, 0.0, n.y) * push;
        }
    }

    for (_, e, pos, radius, _) in list {
        if let Ok((_, _, robot, state, mut body)) = q.get_mut(e)
            && body.position != pos
        {
            body.position = pos;
            let (keep, flies) = (keeps_off_edges(state, &robot.0, &body), body.velocity);
            ground.stop_at_steps(&mut body, radius, keep);
            ground.stop(&mut body, radius);
            ground.settle(&mut body);
            // Whoever throws them at a wall may bump into them while both are
            // frozen. They still fly, and the wall throws them back.
            if matches!(state, FighterState::Launched { .. }) {
                body.velocity = flies;
            }
        }
    }
}

/// Stamina regenerates after a short delay; slower while guarding.
pub(crate) fn regen_meters(
    mut q: Query<(&Robot, &FighterState, &mut Meters)>,
    rules: Res<MatchRules>,
) {
    for (robot, state, mut m) in &mut q {
        for cd in &mut m.cooldowns {
            *cd = if rules.instant_cooldowns {
                0
            } else {
                cd.saturating_sub(1)
            };
        }
        m.overdrive = m.overdrive.saturating_sub(1);
        m.glow = m.glow.saturating_sub(1);
        if matches!(state, FighterState::KnockedOut { .. }) {
            (m.slowed, m.jammed) = (0, 0);
        } else if !stunned(state) {
            m.slowed = m.slowed.saturating_sub(1);
            m.jammed = m.jammed.saturating_sub(1);
        }
        if m.stamina_delay > 0 {
            m.stamina_delay -= 1;
            continue;
        }
        let rate = if state.is_guarding() { 0.4 } else { 1.0 };
        m.stamina = (m.stamina + robot.0.stamina_regen * rate * DT).min(m.max_stamina);
    }
}

/// Fires projectiles on the first active frame of projectile moves.
pub(crate) fn spawn_projectiles(
    mut commands: Commands,
    q: Query<(&PlayerSlot, &Team, &Robot, &Body, &FighterState)>,
) {
    let mut shooters: Vec<_> = q.iter().collect();
    shooters.sort_by_key(|(slot, ..)| **slot);
    for (slot, team, robot, body, state) in shooters {
        let FighterState::Attack {
            move_index, frame, ..
        } = *state
        else {
            continue;
        };
        let mv = &robot.0.moves[move_index as usize];
        let Some(p) = mv.projectile else {
            continue;
        };
        if frame != mv.startup + 1 {
            continue;
        }
        let f = body.forward();
        let pitch = p.pitch_degrees.to_radians();
        let dir = Vec3::new(f.x * pitch.cos(), -pitch.sin(), f.z * pitch.cos());
        let position = body.position + f * p.forward + Vec3::Y * p.up;
        commands.spawn(Projectile {
            owner: *slot,
            team: *team,
            robot: robot.0.clone(),
            move_index,
            position,
            prev_position: position,
            velocity: dir * p.speed,
            radius: p.radius,
            ticks_left: p.lifetime,
        });
    }
}

pub(crate) fn move_projectiles(
    mut commands: Commands,
    mut q: Query<(Entity, &mut Projectile)>,
    ground: Res<Ground>,
) {
    for (e, mut p) in &mut q {
        p.prev_position = p.position;
        let v = p.velocity;
        p.position += v * DT;
        p.ticks_left = p.ticks_left.saturating_sub(1);
        let out = !ground.has(p.position.xz(), 0.0);
        if p.ticks_left == 0 || out || ground.ends(p.prev_position, p.position, p.radius) {
            commands.entity(e).despawn();
        }
    }
}

struct PendingHit {
    attacker: Entity,
    defender: Entity,
    attacker_slot: PlayerSlot,
    defender_slot: PlayerSlot,
    move_index: usize,
    point: Vec3,
    /// Set when the hit came from a projectile (despawned on hit).
    projectile: Option<Entity>,
    /// Or from the body of this fighter, thrown by the attacker.
    body: Option<(PlayerSlot, Entity)>,
}

type HitData<'a> = (
    Entity,
    &'a PlayerSlot,
    &'a Team,
    &'a Robot,
    &'a mut Body,
    &'a mut FighterState,
    &'a mut Health,
    &'a mut Meters,
    &'a mut ComboTaken,
    &'a mut LastHit,
    &'a mut Tempo,
);

#[allow(clippy::too_many_arguments)]
pub(crate) fn resolve_hits(
    mut commands: Commands,
    mut q: Query<HitData>,
    projectiles: Query<(Entity, &Projectile)>,
    ground: Res<Ground>,
    rules: Res<MatchRules>,
    tick: Res<SimTick>,
    mut hits_out: MessageWriter<HitLanded>,
    mut notes: MessageWriter<CombatNote>,
) {
    let mut fighters: Vec<_> = q
        .iter()
        .map(|(e, slot, team, robot, body, state, _, _, combo, _, _)| {
            (*slot, e, *team, robot.0.clone(), *body, *state, *combo)
        })
        .collect();
    fighters.sort_by_key(|f| f.0);
    // Back after a knockout: for them there is no attack at all.
    let safe: Vec<PlayerSlot> = q.iter().filter(|f| f.7.safe > 0).map(|f| *f.1).collect();
    // Dodgers an attack would have hit early in their dodge: (dodger, attacker).
    let mut perfect_dodges: Vec<(Entity, Option<Entity>)> = Vec::new();

    let mut pending = Vec::new();
    for (a_slot, a_e, a_team, a_robot, a_body, a_state, _) in &fighters {
        if active_hitbox(a_body, a_state, a_robot).is_none() {
            continue;
        }
        let FighterState::Attack {
            move_index,
            hit_mask,
            ..
        } = *a_state
        else {
            continue;
        };
        for (d_slot, d_e, d_team, d_robot, d_body, d_state, d_combo) in &fighters {
            // Skills ignore the air-hit limit: they can still hit a fighter
            // whose normal juggle has ended.
            let a_skill = a_state
                .current_move(a_robot)
                .is_some_and(|(m, _)| m.input.skill_index().is_some());
            let juggle_capped = !a_skill
                && matches!(d_state, FighterState::Launched { .. })
                && d_combo.air_hits >= rules.max_air_hits;
            if d_e == a_e
                || (!rules.friendly_fire && d_team == a_team)
                || juggle_capped
                || safe.contains(d_slot)
                || hit_mask & (1u16 << d_slot.0.min(15)) != 0
            {
                continue;
            }
            // A wide swing comes round to each of them (`HitboxDef::arc`).
            let Some((center, radius)) = hitbox_towards(a_body, a_state, a_robot, d_body.position)
            else {
                continue;
            };
            let capsule = hurt_capsule(d_body, d_robot);
            // Ground attacks reach a bit higher against airborne targets.
            let ground_move = a_state.current_move(a_robot).is_some_and(|(m, _)| !m.air);
            // Up or down a step, to the floor the target is on or over.
            let floor = |body: &Body| ground.floor_at(body.position.xz());
            let step = (floor(d_body) - floor(a_body)).clamp(-rules.step_reach, rules.step_reach);
            let higher = |by: f32| sphere_hits_capsule(center + Vec3::Y * by, radius, capsule);
            let touches = higher(0.0)
                || ground_move && !d_body.grounded && higher(rules.air_reach)
                || ground_move && step != 0.0 && higher(step);
            if d_state.is_invulnerable(d_robot) {
                if touches && is_perfect_dodge(d_state, &rules) {
                    perfect_dodges.push((*d_e, Some(*a_e)));
                }
                continue;
            }
            if touches {
                let (lo, hi, _) = capsule;
                let on_axis = Vec3::new(lo.x, center.y.clamp(lo.y, hi.y), lo.z);
                pending.push(PendingHit {
                    attacker: *a_e,
                    defender: *d_e,
                    attacker_slot: *a_slot,
                    defender_slot: *d_slot,
                    move_index: move_index as usize,
                    point: (on_axis + center) * 0.5,
                    projectile: None,
                    body: None,
                });
            }
        }
    }

    // Projectiles: each hits the first enemy it touches, then disappears.
    let mut shots: Vec<_> = projectiles.iter().collect();
    shots.sort_by_key(|(_, p)| (p.owner, p.ticks_left));
    for (pe, p) in shots {
        let Some(owner) = fighters.iter().find(|f| f.0 == p.owner) else {
            continue;
        };
        let mid = (p.prev_position + p.position) * 0.5;
        let touching = |d_robot: &crate::RobotDef, d_body: &Body| {
            [p.position, mid]
                .iter()
                .any(|c| sphere_hits_capsule(*c, p.radius, hurt_capsule(d_body, d_robot)))
        };
        for (d_slot, d_e, d_team, d_robot, d_body, d_state, _) in &fighters {
            if *d_slot != p.owner
                && (rules.friendly_fire || *d_team != p.team)
                && !safe.contains(d_slot)
                && d_state.is_invulnerable(d_robot)
                && is_perfect_dodge(d_state, &rules)
                && touching(d_robot, d_body)
            {
                perfect_dodges.push((*d_e, None));
            }
        }
        let target = fighters
            .iter()
            .find(|(d_slot, _, d_team, d_robot, d_body, d_state, _)| {
                *d_slot != p.owner
                    && (rules.friendly_fire || *d_team != p.team)
                    && !safe.contains(d_slot)
                    && !d_state.is_invulnerable(d_robot)
                    && touching(d_robot, d_body)
            });
        if let Some((d_slot, d_e, ..)) = target {
            pending.push(PendingHit {
                attacker: owner.1,
                defender: *d_e,
                attacker_slot: p.owner,
                defender_slot: *d_slot,
                move_index: p.move_index as usize,
                point: p.position,
                projectile: Some(pe),
                body: None,
            });
        }
    }

    // Thrown bodies: they hit everybody of their team on their way, once each.
    for (b_slot, b_e, _, b_robot, body, _, b_combo) in &fighters {
        let Some(h) = b_combo.hurled else {
            continue;
        };
        let Some((_, by, by_team, by_robot, _, by_state, _)) =
            fighters.iter().find(|f| f.0 == h.by)
        else {
            continue;
        };
        // Whoever the kick itself has reached, also if they blocked it.
        let kicked = match by_state {
            FighterState::Attack {
                move_index,
                hit_mask,
                ..
            } if *move_index == h.move_index => *hit_mask,
            _ => 0,
        };
        let Some(hurl) = by_robot.moves[h.move_index as usize].hurls else {
            continue;
        };
        let center = body.position + Vec3::Y * b_robot.height * 0.5;
        for (d_slot, d_e, d_team, d_robot, d_body, d_state, d_combo) in &fighters {
            // Several thrown by the same kick don't hit each other.
            if d_slot == b_slot
                || *d_slot == h.by
                || d_combo.hurled.is_some_and(|o| o.by == h.by)
                || (!rules.friendly_fire && d_team == by_team)
                || safe.contains(d_slot)
                || (h.struck | kicked) & (1u16 << d_slot.0.min(15)) != 0
                || !sphere_hits_capsule(center, hurl.radius, hurt_capsule(d_body, d_robot))
            {
                continue;
            }
            if d_state.is_invulnerable(d_robot) {
                if is_perfect_dodge(d_state, &rules) {
                    perfect_dodges.push((*d_e, None));
                }
                continue;
            }
            pending.push(PendingHit {
                attacker: *by,
                defender: *d_e,
                attacker_slot: h.by,
                defender_slot: *d_slot,
                move_index: h.move_index as usize,
                point: (center + d_body.position + Vec3::Y * center.y) * 0.5,
                projectile: None,
                body: Some((*b_slot, *b_e)),
            });
        }
    }

    // Perfect dodges: the attacker freezes, the dodger gets a counter window.
    for (dodger, attacker) in perfect_dodges {
        let Ok((_, slot, _, robot, body, _, _, mut meters, _, _, mut tempo)) = q.get_mut(dodger)
        else {
            continue;
        };
        if tempo.dodge_perfected {
            continue;
        }
        tempo.dodge_perfected = true;
        // Some fighters get stamina back for a perfect dodge.
        meters.stamina = (meters.stamina + robot.0.dodge.perfect_refund).min(meters.max_stamina);
        tempo.counter_window = rules.perfect_dodge_window;
        notes.write(CombatNote {
            tick: tick.0,
            slot: *slot,
            kind: NoteKind::PerfectDodge,
            position: body.position,
        });
        let dodger_slot = *slot;
        if let Some(a) = attacker
            && let Ok((_, _, _, _, _, mut a_state, .., mut a_tempo)) = q.get_mut(a)
        {
            a_tempo.hitstop = a_tempo.hitstop.max(rules.perfect_dodge_freeze);
            // That swing can't hit the dodger any more.
            if let FighterState::Attack { hit_mask, .. } = &mut *a_state {
                *hit_mask |= 1u16 << dodger_slot.0.min(15);
            }
        }
    }

    for hit in pending {
        // Attacker side: mark the hit.
        let shot = hit
            .projectile
            .and_then(|e| projectiles.get(e).ok().map(|(_, p)| p.clone()));
        if let Some(e) = hit.projectile {
            commands.entity(e).despawn();
        }
        // A thrown body flies on, but hits nobody twice.
        let thrown = hit.body.and_then(|(_, e)| {
            let (_, _, _, _, body, _, _, _, mut combo, ..) = q.get_mut(e).ok()?;
            combo.hurled.as_mut()?.struck |= 1u16 << hit.defender_slot.0.min(15);
            Some(*body)
        });
        let (attacker_pos, attacker_vel, mut mv, frame, attacker_arch, reward_counter, new_use) = {
            let Ok((_, _, _, robot, body, mut state, _, _, _, mut last_hit, mut a_tempo)) =
                q.get_mut(hit.attacker)
            else {
                continue;
            };
            if thrown.is_none() {
                last_hit.0 = Some((hit.defender_slot, tick.0));
            }
            // A perfect-dodge reward: this hit is a counter hit.
            let own = hit.projectile.is_none() && thrown.is_none();
            // Whoever the body hits, the kick itself leaves alone.
            if thrown.is_some()
                && let FighterState::Attack {
                    move_index,
                    hit_mask,
                    ..
                } = &mut *state
                && *move_index as usize == hit.move_index
            {
                *hit_mask |= 1u16 << hit.defender_slot.0.min(15);
            }
            let reward_counter = own && a_tempo.counter_window > 0;
            if reward_counter {
                a_tempo.counter_window = 0;
            }
            if let Some(p) = &shot {
                // Knockback and guard direction come from the projectile.
                (
                    p.prev_position,
                    p.velocity,
                    p.robot.moves[hit.move_index].clone(),
                    0,
                    robot.0.archetype,
                    false,
                    true,
                )
            } else if let Some(b) = &thrown {
                // From the body, with what it does instead of the move.
                let mv = robot.0.moves[hit.move_index].hurled();
                (
                    b.prev_position,
                    b.velocity,
                    mv,
                    0,
                    robot.0.archetype,
                    false,
                    true,
                )
            } else {
                let mut frame = 0;
                let mut new_use = true;
                if let FighterState::Attack {
                    hit_mask,
                    frame: f,
                    hit_frame,
                    struck,
                    ..
                } = &mut *state
                {
                    let bit = 1u16 << hit.defender_slot.0.min(15);
                    *hit_mask |= bit;
                    frame = *f;
                    // One use of the move for each fighter it hits.
                    new_use = *struck & bit == 0;
                    *struck |= bit;
                    if *hit_frame == 0 {
                        *hit_frame = *f;
                    }
                }
                (
                    body.position,
                    body.velocity,
                    robot.0.moves[hit.move_index].clone(),
                    frame,
                    robot.0.archetype,
                    reward_counter,
                    new_use,
                )
            }
        };
        // Multi-hit moves: the last hit may be a finisher; earlier hits may
        // carry the defender along with the attacker.
        let finisher_hit = mv.hits > 1 && mv.is_last_hit(frame);
        if finisher_hit && let Some(f) = mv.finisher {
            mv.damage = f.damage;
            mv.reaction = f.reaction;
            mv.knockback = f.knockback;
        }
        let carry = (mv.carry && !finisher_hit && shot.is_none()).then_some(attacker_vel);

        let Ok((
            _,
            _,
            _,
            robot,
            mut body,
            mut state,
            mut health,
            mut meters,
            mut combo,
            _,
            mut tempo,
        )) = q.get_mut(hit.defender)
        else {
            continue;
        };
        if matches!(*state, FighterState::KnockedOut { .. }) {
            continue;
        }
        let robot = robot.0.clone();

        let away = Vec2::new(
            body.position.x - attacker_pos.x,
            body.position.z - attacker_pos.z,
        );
        let away = if away.length_squared() > 1e-6 {
            away.normalize()
        } else {
            Vec2::Y
        };
        let toward_attacker = yaw_towards(body.position, attacker_pos).unwrap_or(body.facing);
        let off_facing = angle_diff(toward_attacker, body.facing).abs();
        let facing_attacker = off_facing <= robot.guard.arc_degrees.to_radians();
        let from_behind =
            off_facing >= std::f32::consts::PI - rules.back_hit_arc_degrees.to_radians();

        let mut blocked = false;
        let mut guard_broken = false;
        let mut armored = false;
        let mut dealt = 0;
        let mut combo_end = false;
        // Counter hit: caught in their own attack's startup (or a reward).
        let counter = reward_counter
            || match *state {
                FighterState::Attack {
                    move_index, frame, ..
                } => frame <= robot.moves[move_index as usize].startup,
                FighterState::Charging { .. } | FighterState::SkillCharging { .. } => true,
                _ => false,
            };
        let finisher_or_single = mv.hits <= 1 || finisher_hit;
        let mut hitstop = mv.hitstop.unwrap_or(if !finisher_or_single {
            rules.hitstop_multi
        } else if matches!(mv.input, AttackInput::Heavy | AttackInput::Power)
            || mv.reaction != Reaction::Stun
        {
            rules.hitstop_heavy
        } else {
            rules.hitstop_light
        });

        if state.is_guarding() && facing_attacker && !mv.guard_break {
            hitstop = rules.hitstop_block;
            // Blocked: no damage, blockstun, stamina drain.
            blocked = true;
            meters.spend_stamina(
                mv.damage as f32 * robot.guard.stamina_per_damage,
                robot.stamina_delay,
            );
            if meters.stamina <= 0.0 {
                guard_broken = true;
                *state = FighterState::GuardBroken {
                    remaining: robot.guard.broken_ticks,
                };
            } else {
                *state = FighterState::BlockStun {
                    remaining: mv.blockstun.max(1),
                };
            }
            body.velocity = Vec3::new(away.x, 0.0, away.y) * mv.knockback.forward * 0.6;
        } else {
            let hit_number = if state.is_reeling() {
                combo.hits + 1
            } else {
                1
            };
            // Getting hit never turns the defender (team fights: you choose
            // who to face). The back bonus can be limited to the opener.
            let back_bonus = from_behind && (hit_number == 1 || !rules.back_hit_opener_only);
            let multiplier = rules.damage_scale(hit_number)
                * rules.archetype_damage(attacker_arch)
                * if back_bonus {
                    rules.back_hit_multiplier
                } else {
                    1.0
                };
            let multiplier = if counter {
                multiplier * rules.counter_damage
            } else {
                multiplier
            };
            if counter {
                hitstop += rules.hitstop_counter_bonus;
            }
            if hit_number == 1 {
                *combo = ComboTaken::default();
            }
            // Repeat penalty: the same move again in one combo does less.
            let uses = combo.note_use(hit.attacker_slot.0, hit.move_index as u8, new_use);
            let (repeat_damage, repeat_stun) = rules.repeat_scale(uses);
            let blow = if mv.damage > 0 {
                ((mv.damage as f32 * multiplier * repeat_damage).round() as i32).max(1)
            } else {
                0
            };
            // What the armor soaks up, a blow to the inside takes from the
            // health as well.
            let through = if mv.inside {
                blow.min(meters.armor.round() as i32)
            } else {
                0
            };
            dealt = blow + through;
            combo.hits = hit_number;
            combo.wear += u16::from(new_use || !mv.one_blow);
            combo.damage += dealt;
            if finisher_or_single {
                meters.slowed = meters.slowed.max(mv.slows);
                meters.jammed = meters.jammed.max(mv.jams);
            }
            combo.hurled = (mv.hurls.is_some() && finisher_or_single).then_some(Hurled {
                by: hit.attacker_slot,
                move_index: hit.move_index as u8,
                struck: 0,
            });
            // Knocked over an edge while stunned they fall, but it is no juggle.
            let stunned = matches!(
                *state,
                FighterState::HitStun { .. } | FighterState::GuardBroken { .. }
            );
            let airborne = !body.grounded && !stunned;
            // Skills don't count toward the air-hit limit, and (optionally)
            // give the juggle a fresh count, so a full string fits after one.
            let skill = mv.input.skill_index().is_some();
            if airborne && !skill {
                combo.air_hits += 1;
                combo_end = combo.air_hits >= rules.max_air_hits;
            } else if airborne && skill && rules.skill_resets_air_hits {
                combo.air_hits = 0;
            }
            let lift = rules.juggle_lift_for(combo.air_hits) * repeat_stun;
            // A floaty launch keeps floating for the rest of the juggle.
            let floaty = mv.floaty || matches!(*state, FighterState::Launched { floaty: true, .. });
            // Armor soaks damage before health.
            if !health.locked {
                let to_health = meters.absorb(blow) + through;
                health.current = (health.current - to_health).max(0);
            }

            let scale = (1.0 - rules.hitstun_decay * (combo.wear.saturating_sub(1)) as f32)
                .max(rules.min_hitstun_scale)
                * if counter { rules.counter_hitstun } else { 1.0 }
                * match mv.second_stun {
                    Some(second) if uses == 2 => second,
                    _ => repeat_stun,
                };
            // A spike can bounce them off the floor (once per combo).
            if mv.ground_bounce && airborne && !combo_end && !combo.ground_bounced {
                combo.ground_bounce_pending = true;
            }
            let push = Vec3::new(away.x, 0.0, away.y) * mv.knockback.forward;

            if health.current == 0 {
                *state = FighterState::KnockedOut { ticks: 0 };
                body.velocity = push + Vec3::Y * 4.0;
                body.grounded = false;
            } else if state.has_armor(&robot) && mv.reaction == Reaction::Stun && !mv.pierce_armor {
                armored = true;
            } else if state.is_guarding() && mv.guard_break {
                guard_broken = true;
                *state = FighterState::GuardBroken {
                    remaining: robot.guard.broken_ticks,
                };
                body.velocity = push;
            } else {
                match mv.reaction {
                    Reaction::Stun if airborne => {
                        // Juggle: each air hit lifts less than the last.
                        *state = FighterState::Launched {
                            full: false,
                            floaty,
                        };
                        // Or it pulls them down into the next hit of the move.
                        let up = if mv.knockback.up < 0.0 {
                            let next = mv.active as f32 / mv.hits as f32 * DT;
                            let height = body.position.y - ground.floor_at(body.position.xz());
                            mv.knockback.up.max((rules.pulled_to - height) / next)
                        } else {
                            lift
                        };
                        body.velocity = push * 0.5 + Vec3::Y * up;
                    }
                    Reaction::Stun => {
                        let stun = (mv.hitstun as f32 * scale).round().max(1.0) as u16;
                        *state = FighterState::HitStun { remaining: stun };
                        body.velocity = push;
                    }
                    Reaction::Launch => {
                        *state = FighterState::Launched {
                            full: false,
                            floaty,
                        };
                        // Relaunching someone already in the air is capped.
                        let up = if airborne {
                            mv.knockback.up.min(lift)
                        } else {
                            mv.knockback.up
                        };
                        body.velocity = push + Vec3::Y * up;
                        body.grounded = false;
                    }
                    Reaction::Knockdown => {
                        *state = FighterState::Launched {
                            full: true,
                            floaty: false,
                        };
                        let up = if airborne {
                            mv.knockback.up.min(lift)
                        } else {
                            mv.knockback.up.max(2.0)
                        };
                        body.velocity = push + Vec3::Y * up;
                        body.grounded = false;
                    }
                }
                if let Some(v) = carry {
                    // Carried along (e.g. up with a rising uppercut).
                    *state = FighterState::Launched {
                        full: false,
                        floaty,
                    };
                    body.velocity = Vec3::new(v.x, v.y.max(0.0) + 1.5, v.z);
                    body.grounded = false;
                }
                if combo_end {
                    // Juggle limit reached: hard knockdown, no more hits until
                    // they land and get up.
                    *state = FighterState::Launched {
                        full: true,
                        floaty: false,
                    };
                }
            }
        }
        let knocked_out = health.current == 0;
        let (combo_hits, combo_damage) = (combo.hits, combo.damage);
        // Hit stop: both freeze (a projectile's owner doesn't).
        tempo.hitstop = tempo.hitstop.max(hitstop);
        if hit.projectile.is_none()
            && hit.body.is_none()
            && let Ok((_, _, _, _, _, mut a_state, .., mut a_tempo)) = q.get_mut(hit.attacker)
        {
            a_tempo.hitstop = a_tempo.hitstop.max(hitstop);
            // A blocked attack opens no follow-ups that need a hit.
            if !blocked && let FighterState::Attack { connected, .. } = &mut *a_state {
                *connected = true;
            }
        }

        hits_out.write(HitLanded {
            tick: tick.0,
            attacker: hit.attacker_slot,
            defender: hit.defender_slot,
            move_id: mv.id.clone(),
            limb: mv.limb,
            damage: dealt,
            position: hit.point,
            blocked,
            from_behind: from_behind && !blocked,
            guard_broken,
            armored,
            heavy: matches!(mv.input, AttackInput::Heavy | AttackInput::Power)
                || mv.reaction != Reaction::Stun,
            combo_hits,
            combo_damage,
            combo_end,
            knocked_out,
            counter: counter && !blocked,
            body: hit.body.map(|(slot, _)| slot),
            inside: mv.inside && finisher_or_single && !blocked,
        });
    }
}

/// Dodging, and still early enough in the dodge for a perfect dodge.
fn is_perfect_dodge(state: &FighterState, rules: &MatchRules) -> bool {
    matches!(*state, FighterState::Dodge { frame, .. } if frame <= rules.perfect_dodge_frames)
}

/// Forgets a combo that is over. In practice also brings back whoever is knocked
/// out, and refills bars.
pub(crate) fn practice_rules(
    mut q: Query<(
        &Robot,
        &mut FighterState,
        &mut Health,
        &mut Meters,
        &mut ComboTaken,
    )>,
    rules: Res<MatchRules>,
) {
    let practice = rules.mode == MatchMode::Practice;
    for (robot, mut state, mut health, mut meters, mut combo) in &mut q {
        match *state {
            FighterState::KnockedOut { ticks } if practice && ticks >= rules.revive_ticks => {
                health.current = health.max;
                meters.armor = meters.max_armor;
                *state = FighterState::GetUp {
                    remaining: robot.0.getup_ticks,
                };
            }
            FighterState::KnockedOut { .. } => {}
            s if !s.is_reeling() => {
                if combo.hits > 0 {
                    *combo = ComboTaken::default();
                }
                if practice && rules.refill && matches!(s, FighterState::Free | FighterState::Guard)
                {
                    // Health and armor only: stamina always regenerates at
                    // its normal pace, so practice feels like a real match.
                    health.current = health.max;
                    meters.armor = meters.max_armor;
                }
            }
            _ => {}
        }
    }
}

pub(crate) fn advance_tick(mut tick: ResMut<SimTick>) {
    tick.0 += 1;
}
