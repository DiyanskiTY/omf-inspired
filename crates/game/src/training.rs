//! Practice training tools: input display, frame advantage readout, dummy
//! record / replay (F5 / F6) and combo trials (F7).
//!
//! Bookkeeping runs inside the sim tick (after combat) so it sees every tick
//! and every hit exactly once; it only reads sim state, except for handing a
//! recording to the dummy's bot.

use std::collections::VecDeque;
use std::sync::Arc;

use bevy::prelude::*;
use sim::bot::{Bot, BotMode, RelativeInput};
use sim::{
    Body, Buttons, ControlInput, FighterState, HitLanded, PlayerSlot, SimSchedule, SimSet, SimTick,
    TrialDef, TrialStep, yaw_towards,
};

use crate::content::Content;
use crate::practice::{DUMMY, PLAYER, Picks};

pub struct TrainingPlugin;

impl Plugin for TrainingPlugin {
    fn build(&self, app: &mut App) {
        app.init_resource::<InputLog>()
            .init_resource::<Advantage>()
            .init_resource::<Recorder>()
            .init_resource::<Trials>()
            .add_systems(Startup, spawn_panels)
            .add_systems(Update, load_trials.run_if(resource_changed::<Picks>))
            .add_systems(
                SimSchedule,
                (log_inputs, track_advantage, record_inputs, track_trials).in_set(SimSet::Rules),
            )
            .add_systems(Update, (hotkeys, update_panels));
    }
}

/// Ticks of no new presses before the input log starts a new line.
const LOG_GAP_TICKS: u64 = 45;
/// Longest recording (ticks).
const MAX_RECORDING: usize = 600;

#[derive(Resource, Default)]
struct InputLog {
    entries: VecDeque<&'static str>,
    previous: Buttons,
    last_press: u64,
}

#[derive(Resource, Default)]
struct Advantage {
    /// (attacker, defender, blocked) of the exchange being measured.
    watching: Option<(PlayerSlot, PlayerSlot, bool)>,
    attacker_ready: Option<u64>,
    defender_ready: Option<u64>,
    /// Last result: frames the attacker can act before the defender.
    last: Option<(i64, bool)>,
}

#[derive(Resource, Default)]
struct Recorder {
    recording: bool,
    take: Vec<RelativeInput>,
}

#[derive(Resource, Default)]
struct Trials {
    list: Vec<TrialDef>,
    current: Option<usize>,
    /// Steps completed in the current attempt.
    done: usize,
    cleared: bool,
}

#[derive(Component)]
struct InputPanel;

#[derive(Component)]
struct TrialHeader;

#[derive(Component)]
struct TrialDone;

#[derive(Component)]
struct TrialRest;

/// The player's character's trials (again whenever the character changes).
fn load_trials(content: Res<Content>, picks: Res<Picks>, mut trials: ResMut<Trials>) {
    let character = &content.roster[picks.0[0] % content.roster.len()];
    *trials = Trials {
        list: character.trials.clone(),
        ..default()
    };
}

fn button_label(b: Buttons) -> Option<&'static str> {
    Some(match b {
        Buttons::LIGHT => "LMB",
        Buttons::HEAVY => "RMB",
        Buttons::SKILL1 => "Q",
        Buttons::SKILL2 => "E",
        Buttons::SKILL3 => "R",
        Buttons::SKILL4 => "F",
        Buttons::DODGE => "Shift",
        Buttons::JUMP => "Space",
        Buttons::GUARD => "Ctrl",
        _ => return None,
    })
}

const LOGGED: [Buttons; 9] = [
    Buttons::LIGHT,
    Buttons::HEAVY,
    Buttons::SKILL1,
    Buttons::SKILL2,
    Buttons::SKILL3,
    Buttons::SKILL4,
    Buttons::DODGE,
    Buttons::JUMP,
    Buttons::GUARD,
];

fn log_inputs(
    mut log: ResMut<InputLog>,
    fighters: Query<(&PlayerSlot, &ControlInput)>,
    tick: Res<SimTick>,
) {
    let Some((_, input)) = fighters.iter().find(|(s, _)| **s == PLAYER) else {
        return;
    };
    let now = input.current.buttons;
    let pressed = now & !log.previous;
    log.previous = now;
    for b in LOGGED {
        if pressed.contains(b)
            && let Some(label) = button_label(b)
        {
            if tick.0.saturating_sub(log.last_press) > LOG_GAP_TICKS && !log.entries.is_empty() {
                log.entries.push_back("|");
            }
            log.last_press = tick.0;
            log.entries.push_back(label);
            while log.entries.len() > 14 {
                log.entries.pop_front();
            }
        }
    }
}

/// Free to act (start a move, guard, dodge).
fn actionable(state: &FighterState) -> bool {
    matches!(state, FighterState::Free | FighterState::Guard)
}

fn track_advantage(
    mut adv: ResMut<Advantage>,
    mut hits: MessageReader<HitLanded>,
    fighters: Query<(&PlayerSlot, &FighterState)>,
    tick: Res<SimTick>,
) {
    for hit in hits.read() {
        if hit.attacker == PLAYER || hit.defender == PLAYER {
            // A new hit restarts the measurement (combos measure the end).
            adv.watching = Some((hit.attacker, hit.defender, hit.blocked));
            adv.attacker_ready = None;
            adv.defender_ready = None;
        }
    }
    let Some((a, d, blocked)) = adv.watching else {
        return;
    };
    let ready = |slot: PlayerSlot| {
        fighters
            .iter()
            .find(|(s, _)| **s == slot)
            .is_some_and(|(_, st)| actionable(st))
    };
    if adv.attacker_ready.is_none() && ready(a) {
        adv.attacker_ready = Some(tick.0);
    }
    if adv.defender_ready.is_none() && ready(d) {
        adv.defender_ready = Some(tick.0);
    }
    if let (Some(ar), Some(dr)) = (adv.attacker_ready, adv.defender_ready) {
        // Shown from the local player's side.
        let frames = dr as i64 - ar as i64;
        let frames = if a == PLAYER { frames } else { -frames };
        adv.last = Some((frames, blocked));
        adv.watching = None;
    }
}

fn record_inputs(mut rec: ResMut<Recorder>, fighters: Query<(&PlayerSlot, &ControlInput, &Body)>) {
    if !rec.recording {
        return;
    }
    let find = |slot: PlayerSlot| fighters.iter().find(|(s, ..)| **s == slot);
    let (Some((_, input, me)), Some((_, _, them))) = (find(PLAYER), find(DUMMY)) else {
        return;
    };
    let toward = yaw_towards(me.position, them.position).unwrap_or(me.facing);
    rec.take.push(RelativeInput::record(&input.current, toward));
    if rec.take.len() >= MAX_RECORDING {
        rec.recording = false;
    }
}

fn track_trials(mut trials: ResMut<Trials>, mut hits: MessageReader<HitLanded>) {
    let Some(i) = trials.current else {
        hits.read().for_each(drop);
        return;
    };
    let steps = trials.list[i].steps.clone();
    for hit in hits.read() {
        if hit.attacker != PLAYER || hit.blocked || hit.parried {
            continue;
        }
        let (done, cleared) = advance_trial(
            &steps,
            trials.done,
            trials.cleared,
            &hit.move_id,
            hit.combo_hits,
        );
        trials.done = done;
        trials.cleared = cleared;
    }
}

/// Progress through a trial after one landed hit. Returns (steps done,
/// cleared).
fn advance_trial(
    steps: &[TrialStep],
    mut done: usize,
    mut cleared: bool,
    move_id: &str,
    combo_hits: u16,
) -> (usize, bool) {
    if combo_hits <= 1 {
        done = 0;
        cleared = false;
    }
    if cleared {
        return (done, cleared);
    }
    let matches = |k: usize| steps[k].moves.iter().any(|m| m == move_id);
    // Next step that needs a hit (non-hit steps are skipped).
    let mut next = done;
    while next < steps.len() && steps[next].moves.is_empty() {
        next += 1;
    }
    let last_hit_step = (0..done).rev().find(|k| !steps[*k].moves.is_empty());
    if next < steps.len() && matches(next) {
        done = next + 1;
    } else if last_hit_step.is_some_and(matches) {
        // Another hit of the same (multi-hit) move: fine.
    } else {
        // Wrong move: start over.
        done = 0;
    }
    // Trailing non-hit steps count as done.
    let mut d = done;
    while d > 0 && d < steps.len() && steps[d].moves.is_empty() {
        d += 1;
    }
    if d >= steps.len() {
        return (steps.len(), true);
    }
    (done, false)
}

fn hotkeys(
    keys: Res<ButtonInput<KeyCode>>,
    mut rec: ResMut<Recorder>,
    mut trials: ResMut<Trials>,
    mut bots: Query<&mut Bot>,
) {
    if keys.just_pressed(KeyCode::F5) {
        if rec.recording {
            rec.recording = false;
            // Hand the take to the dummy and start playing it.
            let take = Arc::new(std::mem::take(&mut rec.take));
            if !take.is_empty() {
                for mut bot in &mut bots {
                    bot.recording = take.clone();
                    bot.replay_at = 0;
                    bot.mode = BotMode::Replay;
                }
            }
        } else {
            rec.take.clear();
            rec.recording = true;
        }
    }
    if keys.just_pressed(KeyCode::F6) {
        for mut bot in &mut bots {
            if bot.mode == BotMode::Replay {
                bot.mode = BotMode::Stand;
            } else if !bot.recording.is_empty() {
                bot.mode = BotMode::Replay;
                bot.replay_at = 0;
            }
        }
    }
    if keys.just_pressed(KeyCode::F7) {
        let n = trials.list.len();
        trials.current = match trials.current {
            None if n > 0 => Some(0),
            Some(i) if i + 1 < n => Some(i + 1),
            _ => None,
        };
        trials.done = 0;
        trials.cleared = false;
    }
}

fn spawn_panels(mut commands: Commands) {
    // Bottom left, above the health bars: inputs and frame advantage.
    commands.spawn((
        Node {
            position_type: PositionType::Absolute,
            bottom: px(100),
            left: px(24),
            width: percent(40),
            ..default()
        },
        children![(
            Text::new(""),
            TextFont::from_font_size(16.0),
            TextColor(Color::srgba(0.85, 0.9, 1.0, 0.9)),
            InputPanel,
        )],
    ));
    // Top centre: combo trial (header, then steps: done in green).
    commands.spawn((
        Node {
            position_type: PositionType::Absolute,
            top: px(90),
            left: percent(25),
            width: percent(50),
            flex_direction: FlexDirection::Column,
            align_items: AlignItems::Center,
            ..default()
        },
        children![
            (
                Text::new(""),
                TextFont::from_font_size(18.0),
                TextColor(Color::srgb(1.0, 0.85, 0.3)),
                TrialHeader,
            ),
            (
                Text::new(""),
                TextFont::from_font_size(22.0),
                TextColor(Color::srgb(0.35, 1.0, 0.45)),
                TrialDone,
                children![(
                    TextSpan::new(""),
                    TextFont::from_font_size(22.0),
                    TextColor(Color::srgb(0.95, 0.95, 0.95)),
                    TrialRest,
                )],
            ),
        ],
    ));
}

#[allow(clippy::too_many_arguments)] // Bevy system parameters
fn update_panels(
    log: Res<InputLog>,
    adv: Res<Advantage>,
    rec: Res<Recorder>,
    trials: Res<Trials>,
    bots: Query<&Bot>,
    mut input_text: Query<&mut Text, (With<InputPanel>, Without<TrialDone>, Without<TrialHeader>)>,
    mut done_text: Query<&mut Text, (With<TrialDone>, Without<InputPanel>, Without<TrialHeader>)>,
    mut header_text: Query<&mut Text, (With<TrialHeader>, Without<InputPanel>, Without<TrialDone>)>,
    mut rest_text: Query<&mut TextSpan, With<TrialRest>>,
) {
    if let Ok(mut t) = input_text.single_mut() {
        let inputs: Vec<&str> = log.entries.iter().copied().collect();
        let mut s = inputs.join(" ");
        if let Some((frames, blocked)) = adv.last {
            let sign = if frames > 0 { "+" } else { "" };
            let on = if blocked { "on block" } else { "on hit" };
            s.push_str(&format!("\nframe advantage {sign}{frames} {on}"));
        }
        if rec.recording {
            s.push_str(&format!(
                "\nREC {:.1} s  (F5 to stop and replay)",
                rec.take.len() as f32 / 60.0
            ));
        } else if bots.iter().any(|b| b.mode == BotMode::Replay) {
            s.push_str("\nDummy replaying your recording  (F6 to stop)");
        }
        t.0 = s;
    }
    let (header, done, rest) = match trials.current {
        None => (String::new(), String::new(), String::new()),
        Some(i) => {
            let trial = &trials.list[i];
            let labels: Vec<&str> = trial.steps.iter().map(|s| s.label.as_str()).collect();
            let header = format!("TRIAL {}/{}: {}", i + 1, trials.list.len(), trial.name);
            let n = trials.done.min(labels.len());
            let done = labels[..n].join("  ");
            let rest = if trials.cleared {
                "\nCLEAR!  (F7 next trial)".to_string()
            } else if n > 0 {
                format!("  {}", labels[n..].join("  "))
            } else {
                labels.join("  ")
            };
            (header, done, rest)
        }
    };
    if let Ok(mut t) = header_text.single_mut() {
        t.0 = header;
    }
    if let Ok(mut t) = done_text.single_mut() {
        t.0 = done;
    }
    if let Ok(mut t) = rest_text.single_mut() {
        t.0 = rest;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn step(label: &str, moves: &[&str]) -> TrialStep {
        TrialStep {
            label: label.into(),
            moves: moves.iter().map(|m| m.to_string()).collect(),
        }
    }

    fn run(steps: &[TrialStep], hits: &[(&str, u16)]) -> (usize, bool) {
        let (mut done, mut cleared) = (0, false);
        for (m, n) in hits {
            (done, cleared) = advance_trial(steps, done, cleared, m, *n);
        }
        (done, cleared)
    }

    #[test]
    fn trial_progress() {
        let steps = [
            step("LMB", &["slash1"]),
            step("Q", &["rising_blade"]),
            step("Shift", &[]),
            step("air LMB", &["air1"]),
            step("E", &["razor_spin_air"]),
        ];
        // In order, skipping the non-hit step, with multi-hit repeats.
        let ok = [
            ("slash1", 1),
            ("rising_blade", 2),
            ("air1", 3),
            ("razor_spin_air", 4),
            ("razor_spin_air", 5),
        ];
        assert_eq!(run(&steps, &ok[..4]), (5, true));
        assert_eq!(run(&steps, &ok), (5, true));
        // A wrong move resets; a new combo starts over.
        assert_eq!(run(&steps, &[("slash1", 1), ("slash2", 2)]).0, 0);
        assert_eq!(
            run(&steps, &[("slash1", 1), ("rising_blade", 2), ("slash1", 1)]).0,
            1
        );
        // Shift is shown done once the hit after it lands.
        assert_eq!(
            run(&steps, &[("slash1", 1), ("rising_blade", 2), ("air1", 3)]).0,
            4
        );
    }
}
