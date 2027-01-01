//! Matches in rounds: who wins, what a new round gives back, and that nobody
//! can do anything outside of the fight.

use std::sync::Arc;

use bevy::prelude::*;
use sim::bot::{Bot, BotMode};
use sim::*;

const RULES: &str = include_str!("../../../assets/rules/combat.ron");
const ORBIT: &str = include_str!("../../../assets/arenas/orbit.ron");
const STRIKER: &str = include_str!("../../../assets/robots/striker.ron");
const VEX: &str = include_str!("../../../assets/robots/vex.ron");

const HOME: Team = Team(0);
const AWAY: Team = Team(1);

fn rules() -> MatchRules {
    MatchRules {
        mode: MatchMode::Rounds,
        ..MatchRules::from_ron(RULES).unwrap()
    }
}

fn robot(text: &str) -> Arc<RobotDef> {
    Arc::new(RobotDef::load(text, &rules().archetypes).unwrap())
}

/// A match with this many fighters on each side, home first, and everybody at
/// the place the arena gives them.
fn a_match(home: usize, away: usize) -> (App, Vec<Entity>) {
    // Nothing in the floor: nobody here ever moves out of its way (hazards.rs).
    let arena = ArenaDef {
        panels: None,
        core: None,
        fire: None,
        ..ArenaDef::from_ron(ORBIT).unwrap()
    };
    let teams: Vec<Team> = (0..home + away)
        .map(|i| if i < home { HOME } else { AWAY })
        .collect();
    let places = arena.line_up(&teams);
    let mut app = headless_app(arena);
    app.insert_resource(rules());
    let striker = robot(STRIKER);
    let fighters = teams
        .iter()
        .zip(places)
        .enumerate()
        .map(|(i, (team, at))| {
            let slot = PlayerSlot(i as u8);
            let bundle = fighter_bundle(slot, *team, striker.clone(), at.position(), at.yaw);
            app.world_mut().spawn(bundle).id()
        })
        .collect();
    (app, fighters)
}

fn state(app: &App) -> &MatchState {
    app.world().resource::<MatchState>()
}

fn wins(app: &App) -> [u8; 2] {
    [HOME, AWAY].map(|t| state(app).wins_of(t))
}

/// Steps until `phase` holds, at most for as long as a whole round takes.
fn until(app: &mut App, phase: fn(Phase) -> bool) -> u32 {
    let r = rules().rounds;
    let longest = r.countdown_ticks as u32 + r.fight_ticks as u32 + r.pause_ticks as u32 + 10;
    for tick in 0..longest {
        if phase(state(app).phase) {
            return tick;
        }
        step(app);
    }
    panic!("still in {:?}", state(app).phase);
}

fn fights(app: &mut App) -> u32 {
    until(app, |p| matches!(p, Phase::Fight { .. }))
}

fn set_health(app: &mut App, e: Entity, health: i32) {
    app.world_mut().get_mut::<Health>(e).unwrap().current = health;
}

/// Out from one tick to the next, whoever did it.
fn knock_out(app: &mut App, e: Entity) {
    set_health(app, e, 0);
    *app.world_mut().get_mut::<FighterState>(e).unwrap() = FighterState::KnockedOut { ticks: 0 };
}

/// Plays one round in which these go out on the same tick.
fn round_lost_by(app: &mut App, out: &[Entity]) {
    fights(app);
    for e in out {
        knock_out(app, *e);
    }
    step(app);
}

#[test]
fn whoever_wins_three_rounds_wins_the_match() {
    let (mut app, f) = a_match(1, 1);
    for won in 1..=3 {
        round_lost_by(&mut app, &[f[1]]);
        assert_eq!(wins(&app), [won, 0]);
        assert_eq!(state(&app).round, won);
        assert_eq!(state(&app).round_won_by, [HOME]);
    }
    assert_eq!(state(&app).phase, Phase::Over);
    assert_eq!(state(&app).winners(), [HOME]);

    // Two each, then the last one counts.
    let (mut app, f) = a_match(1, 1);
    for loser in [0, 1, 1, 0] {
        round_lost_by(&mut app, &[f[loser]]);
        assert!(matches!(state(&app).phase, Phase::Pause { .. }));
        assert!(state(&app).winners().is_empty());
    }
    round_lost_by(&mut app, &[f[0]]);
    assert_eq!((wins(&app), state(&app).round), ([2, 3], 5));
    assert_eq!(state(&app).winners(), [AWAY]);
}

#[test]
fn a_team_is_beaten_when_its_last_fighter_is_out() {
    let (mut app, f) = a_match(3, 3);
    fights(&mut app);
    for out in [f[0], f[3], f[4], f[1]] {
        knock_out(&mut app, out);
        step(&mut app);
        assert!(matches!(state(&app).phase, Phase::Fight { .. }));
    }
    knock_out(&mut app, f[5]);
    step(&mut app);
    assert_eq!(wins(&app), [1, 0]);
}

#[test]
fn a_draw_gives_the_round_to_both() {
    let (mut app, f) = a_match(3, 3);
    fights(&mut app);
    for e in [f[0], f[1], f[3], f[4]] {
        knock_out(&mut app, e);
    }
    run(&mut app, 5);
    round_lost_by(&mut app, &[f[2], f[5]]);
    assert_eq!(wins(&app), [1, 1]);
    assert_eq!(state(&app).round_won_by, [HOME, AWAY]);

    // Two each and a draw: the match ends without a winner.
    let (mut app, f) = a_match(1, 1);
    for out in [vec![f[0]], vec![f[1]], vec![f[0]], vec![f[1]], f.clone()] {
        round_lost_by(&mut app, &out);
    }
    assert_eq!((state(&app).phase, wins(&app)), (Phase::Over, [3, 3]));
    assert_eq!(state(&app).winners(), [HOME, AWAY]);
}

#[test]
fn a_draw_among_three_teams_leaves_out_who_was_beaten_before() {
    let teams = [Team(0), Team(1), Team(2)];
    let arena = ArenaDef::from_ron(ORBIT).unwrap();
    let places = arena.line_up(&teams);
    let mut app = headless_app(arena);
    app.insert_resource(rules());
    let mut f = Vec::new();
    for (i, at) in places.iter().enumerate() {
        let slot = PlayerSlot(i as u8);
        let bundle = fighter_bundle(slot, teams[i], robot(VEX), at.position(), at.yaw);
        f.push(app.world_mut().spawn(bundle).id());
    }
    fights(&mut app);
    knock_out(&mut app, f[1]);
    run(&mut app, 5);
    round_lost_by(&mut app, &[f[0], f[2]]);
    assert_eq!(state(&app).round_won_by, [Team(0), Team(2)]);
}

/// Lets the clock run out and says who got the round.
fn time_up(app: &mut App) -> Vec<Team> {
    fights(app);
    run(app, rules().rounds.fight_ticks as u32 - 1);
    assert!(matches!(state(app).phase, Phase::Fight { left: 1 }));
    step(app);
    assert!(state(app).time_up);
    state(app).round_won_by.clone()
}

#[test]
fn when_time_is_up_more_fighters_win_then_more_health() {
    let (mut app, f) = a_match(3, 3);
    fights(&mut app);
    // Fewer left, even though that one is unhurt.
    knock_out(&mut app, f[0]);
    knock_out(&mut app, f[1]);
    knock_out(&mut app, f[3]);
    set_health(&mut app, f[4], 10);
    set_health(&mut app, f[5], 10);
    assert_eq!(time_up(&mut app), [AWAY]);

    let (mut app, f) = a_match(1, 1);
    fights(&mut app);
    set_health(&mut app, f[1], 1500);
    assert_eq!(time_up(&mut app), [HOME]);

    // Armor counts like health.
    let (mut app, f) = a_match(1, 1);
    fights(&mut app);
    set_health(&mut app, f[1], 1500);
    app.world_mut().get_mut::<Meters>(f[0]).unwrap().armor -= 60.0;
    assert_eq!(time_up(&mut app), [AWAY]);

    let (mut app, _) = a_match(1, 1);
    assert_eq!(time_up(&mut app), [HOME, AWAY]);
}

fn run(app: &mut App, ticks: u32) {
    for _ in 0..ticks {
        step(app);
    }
}

fn get<T: Component + Clone>(app: &App, e: Entity) -> T {
    app.world().get::<T>(e).unwrap().clone()
}

fn put<T: Component<Mutability = bevy::ecs::component::Mutable>>(app: &mut App, e: Entity, t: T) {
    *app.world_mut().get_mut::<T>(e).unwrap() = t;
}

/// Walks towards `yaw` and presses `b`, for as long as nothing else is set.
fn press(app: &mut App, e: Entity, yaw: f32, b: Buttons) {
    let way = Vec2::new(yaw.sin(), yaw.cos());
    app.world_mut()
        .get_mut::<ControlInput>(e)
        .unwrap()
        .set(PlayerInput::new(way, yaw, b));
}

#[test]
fn nobody_comes_back_within_a_round() {
    let (mut app, f) = a_match(2, 2);
    fights(&mut app);
    knock_out(&mut app, f[0]);
    set_health(&mut app, f[1], 700);
    app.world_mut().get_mut::<Meters>(f[1]).unwrap().armor = 5.0;
    run(&mut app, 1000);
    assert!(matches!(
        get::<FighterState>(&app, f[0]),
        FighterState::KnockedOut { .. }
    ));
    // Nor does health or armor, however long you stand around.
    assert_eq!(get::<Health>(&app, f[1]).current, 700);
    assert_eq!(get::<Meters>(&app, f[1]).armor, 5.0);
}

#[test]
fn everybody_starts_a_new_round_fresh() {
    let (mut app, f) = a_match(2, 2);
    let fresh: Vec<_> = f
        .iter()
        .map(|e| (get::<Body>(&app, *e), get::<Meters>(&app, *e)))
        .collect();
    app.world_mut().get_mut::<ComboFocus>(f[1]).unwrap().on = true;
    app.world_mut().get_mut::<Health>(f[1]).unwrap().locked = true;
    app.world_mut().entity_mut(f[2]).insert(Bot {
        mode: BotMode::Guard,
        hold_ticks: 9999,
        ..default()
    });
    fights(&mut app);
    // Somebody is hurt, somebody ran away, somebody is out of everything.
    run(&mut app, 60);
    press(&mut app, f[0], 1.0, Buttons::SKILL3);
    run(&mut app, 60);
    set_health(&mut app, f[0], 12);
    let mut spent = get::<Meters>(&app, f[1]);
    (spent.stamina, spent.armor, spent.cooldowns) = (0.0, 0.0, [900; 4]);
    (spent.overdrive, spent.glow, spent.slowed, spent.jammed) = (500, 200, 100, 100);
    put(&mut app, f[1], spent);
    assert_ne!(get::<Body>(&app, f[0]).position, fresh[0].0.position);
    assert_ne!(get::<Meters>(&app, f[0]).cooldowns, [0; 4]);

    round_lost_by(&mut app, &[f[2], f[3]]);
    app.world_mut().spawn(blade(&app_robot(), Vec3::Y));
    // The last tick before the new round, with the marks of a combo still on.
    until(&mut app, |p| p == Phase::Pause { left: 1 });
    let combo = ComboTaken {
        hits: 3,
        burst_used: true,
        ..default()
    };
    put(&mut app, f[2], combo);
    put(&mut app, f[0], LastHit(Some((PlayerSlot(2), 9))));
    until(&mut app, |p| matches!(p, Phase::Countdown { .. }));
    assert_eq!(state(&app).round, 2);
    for (e, (body, meters)) in f.iter().zip(&fresh) {
        assert_eq!(get::<Body>(&app, *e), *body);
        assert_eq!(get::<Meters>(&app, *e), *meters);
        assert_eq!(get::<FighterState>(&app, *e), FighterState::Free);
        let health = get::<Health>(&app, *e);
        assert_eq!(health.current, health.max);
        assert_eq!(get::<ComboTaken>(&app, *e), ComboTaken::default());
        assert_eq!(get::<LastHit>(&app, *e), LastHit::default());
    }
    let world = app.world_mut();
    assert_eq!(world.query::<&Projectile>().iter(world).count(), 0);
    assert!(get::<ComboFocus>(&app, f[1]).on, "an option, so it stays");
    assert!(get::<Health>(&app, f[1]).locked, "so does this one");
    let bot = get::<Bot>(&app, f[2]);
    assert_eq!((bot.mode, bot.hold_ticks), (BotMode::Guard, 0));
}

fn app_robot() -> Arc<RobotDef> {
    robot(STRIKER)
}

/// One of the home side's flying blades, standing in the air at `position`.
fn blade(owner: &Arc<RobotDef>, position: Vec3) -> Projectile {
    Projectile {
        owner: PlayerSlot(0),
        team: HOME,
        robot: owner.clone(),
        move_index: owner.move_index("sonic_blade").unwrap() as u8,
        position,
        prev_position: position,
        velocity: Vec3::ZERO,
        radius: 0.5,
        ticks_left: 9999,
    }
}

#[test]
fn outside_of_the_fight_everybody_only_turns() {
    let all = [
        Buttons::LIGHT,
        Buttons::HEAVY,
        Buttons::JUMP,
        Buttons::DODGE,
        Buttons::GUARD,
        Buttons::SKILL1,
        Buttons::SKILL4,
    ];
    for b in all {
        let (mut app, f) = a_match(1, 1);
        let at = get::<Body>(&app, f[0]).position;
        for tick in 0..rules().rounds.countdown_ticks {
            // Held all the time, and tapped again and again.
            press(&mut app, f[0], 1.0, b);
            let tapped = if tick % 2 == 0 { b } else { Buttons::NONE };
            press(&mut app, f[1], 1.0, tapped);
            assert!(matches!(state(&app).phase, Phase::Countdown { .. }));
            step(&mut app);
            for e in &f {
                assert_eq!(get::<FighterState>(&app, *e), FighterState::Free);
            }
        }
        let body = get::<Body>(&app, f[0]);
        assert_eq!(body.position, at);
        assert!((body.facing - 1.0).abs() < 0.01, "you can look round");

        // From the first tick of the fight on it counts.
        press(&mut app, f[0], 1.0, b);
        step(&mut app);
        step(&mut app);
        let acts = get::<FighterState>(&app, f[0]) != FighterState::Free
            || !get::<Body>(&app, f[0]).grounded;
        assert!(acts, "{b:?}");
    }
}

#[test]
fn a_decided_round_hurts_nobody_any_more() {
    let (mut app, f) = a_match(1, 2);
    fights(&mut app);
    // A strike and a blade are on their way as the clock runs out.
    let left = rules().rounds.fight_ticks as u32;
    run(&mut app, left - 4);
    let at = get::<Body>(&app, f[1]).position;
    put(&mut app, f[0], Body::at(at - Vec3::Z * 1.3, 0.0));
    press(&mut app, f[0], 0.0, Buttons::LIGHT);
    step(&mut app);
    press(&mut app, f[0], 0.0, Buttons::NONE);
    let other = get::<Body>(&app, f[2]).position;
    run(&mut app, 3);
    assert!(matches!(state(&app).phase, Phase::Pause { .. }));
    app.world_mut().spawn(blade(&app_robot(), other + Vec3::Y));
    let swings = matches!(get(&app, f[0]), FighterState::Attack { .. });
    assert!(swings, "the strike has begun");
    let hurt = |app: &App| f[1..].iter().any(|e| get::<Meters>(app, *e).armor < 900.0);
    for _ in 0..60 {
        step(&mut app);
        assert!(!hurt(&app));
        assert_eq!(get::<FighterState>(&app, f[1]), FighterState::Free);
    }
}

#[test]
fn the_same_strike_hurts_during_the_fight() {
    // Makes sure the test above would notice.
    let (mut app, f) = a_match(1, 2);
    fights(&mut app);
    let at = get::<Body>(&app, f[1]).position;
    put(&mut app, f[0], Body::at(at - Vec3::Z * 1.3, 0.0));
    press(&mut app, f[0], 0.0, Buttons::LIGHT);
    let other = get::<Body>(&app, f[2]).position;
    app.world_mut().spawn(blade(&app_robot(), other + Vec3::Y));
    run(&mut app, 20);
    for e in &f[1..] {
        assert!(get::<Meters>(&app, *e).armor < 900.0);
    }
}

#[test]
fn bodies_of_the_beaten_do_not_block_the_way() {
    let (mut app, f) = a_match(2, 2);
    fights(&mut app);
    put(&mut app, f[2], Body::at(Vec3::new(0.0, 0.0, 0.0), 0.0));
    knock_out(&mut app, f[2]);
    put(&mut app, f[0], Body::at(Vec3::new(0.05, 0.0, -2.0), 0.0));
    for _ in 0..40 {
        press(&mut app, f[0], 0.0, Buttons::NONE);
        step(&mut app);
    }
    let (me, body) = (get::<Body>(&app, f[0]), get::<Body>(&app, f[2]));
    assert!(me.position.z > 1.0, "straight over them");
    assert!((me.position.x - 0.05).abs() < 0.001);
    assert_eq!((body.position.x, body.position.z), (0.0, 0.0));
}

#[test]
fn teams_line_up_across_from_each_other_in_every_arena() {
    let folder = format!("{}/../../assets/arenas", env!("CARGO_MANIFEST_DIR"));
    for file in std::fs::read_dir(folder).unwrap() {
        let text = std::fs::read_to_string(file.unwrap().path()).unwrap();
        let arena = ArenaDef::from_ron(&text).unwrap();
        for size in 1..=5 {
            // However the slots are dealt out.
            for by_turns in [false, true] {
                let teams: Vec<Team> = (0..size * 2)
                    .map(|i| Team(if by_turns { i % 2 } else { i / size } as u8))
                    .collect();
                let places = arena.line_up(&teams);
                assert_eq!(places.len(), teams.len());
                for (i, (p, team)) in places.iter().zip(&teams).enumerate() {
                    let at = p.position();
                    let ground = Ground::new(&arena);
                    assert!(ground.has(at.xz(), 2.5), "clear of slanted walls too");
                    let behind = arena.half_extents.1 - at.z.abs();
                    assert!(
                        (3.0..5.0).contains(&behind),
                        "at the ends: {behind} m to the wall"
                    );
                    let looks = Vec3::new(p.yaw.sin(), 0.0, p.yaw.cos());
                    assert!(looks.dot(-at) > 1.0, "towards the others");
                    // The first of a team in the middle, the last at an end.
                    let nth = teams[..i].iter().filter(|t| *t == team).count();
                    let from_middle = arena.line_up.beside * (size - 1) as f32 / 2.0;
                    if nth == 0 {
                        assert!(at.x.abs() < arena.line_up.beside * 0.51);
                    } else if nth == size - 1 {
                        assert!((at.x.abs() - from_middle).abs() < 0.001);
                    }
                    // Somebody of the other team stands right across.
                    let across = places
                        .iter()
                        .zip(&teams)
                        .any(|(o, t)| t != team && (o.position() + at).length() < 0.001);
                    assert!(across, "{} {size}v{size} place {i}", arena.id);
                    for o in &places[..i] {
                        assert!(o.position().distance(at) > 1.5);
                    }
                }
            }
        }
    }
}

/// What happened where in a match between bots.
#[derive(Debug, Default, PartialEq)]
struct Seen {
    hits: usize,
    on_core: usize,
    /// On a floor below 0.
    sunken: usize,
    near_wall: usize,
    /// By a wire, a panel, the core and fire.
    shocks: [usize; 4],
}

/// Every arena there is, in order of its id.
fn arenas() -> Vec<ArenaDef> {
    let folder = format!("{}/../../assets/arenas", env!("CARGO_MANIFEST_DIR"));
    let read = |path| ArenaDef::from_ron(&std::fs::read_to_string(path).unwrap()).unwrap();
    let mut all: Vec<_> = std::fs::read_dir(folder)
        .unwrap()
        .map(|file| read(file.unwrap().path()))
        .collect();
    all.sort_by(|a, b| a.id.cmp(&b.id));
    all
}

/// A match between bots, the same fighters on both sides. Returns it when it
/// is over, with the ticks it took and what `Seen` counts.
fn bot_match(arena: &ArenaDef, size: usize, seed: u64) -> (MatchState, u32, Seen) {
    let robots = [robot(STRIKER), robot(VEX)];
    let core = arena.core;
    let on_core = |at: Vec2| core.is_some_and(|c| at.length() < c.radius);
    let ground = Ground::new(arena);
    let teams: Vec<Team> = (0..size * 2).map(|i| Team((i / size) as u8)).collect();
    let places = arena.line_up(&teams);
    let mut app = headless_app(arena.clone());
    app.insert_resource(rules())
        .insert_resource(SimRng::new(seed));
    for (i, at) in places.iter().enumerate() {
        let kit = robots[(i % size + seed as usize) % 2].clone();
        let slot = PlayerSlot(i as u8);
        let bundle = fighter_bundle(slot, teams[i], kit, at.position(), at.yaw);
        let mode = BotMode::Fight;
        app.world_mut().spawn((bundle, Bot { mode, ..default() }));
    }
    let r = rules().rounds;
    let round = r.countdown_ticks as u32 + r.fight_ticks as u32 + r.pause_ticks as u32;
    let mut seen = Seen::default();
    for tick in 1..=round * 5 {
        step(&mut app);
        let mut hits = app.world_mut().resource_mut::<Messages<HitLanded>>();
        for h in hits.drain() {
            let at = h.position.xz();
            seen.hits += 1;
            seen.on_core += usize::from(on_core(at));
            seen.sunken += usize::from(ground.floor_at(at) < 0.0);
            seen.near_wall += usize::from(!ground.has(at, 6.0));
        }
        app.world_mut()
            .resource_mut::<Messages<CombatNote>>()
            .clear();
        let mut shocks = app.world_mut().resource_mut::<Messages<Shocked>>();
        for s in shocks.drain().collect::<Vec<_>>() {
            let live = app.world().resource::<Core>();
            let live = core.is_some_and(|c| live.is_lit(&c) && live.warning(&c) == 0);
            let by_core = live && on_core(s.position.xz());
            seen.shocks[if s.burns {
                3
            } else if by_core {
                2
            } else {
                usize::from(s.wall.is_none())
            }] += 1;
        }
        if state(&app).phase == Phase::Over {
            return (state(&app).clone(), tick, seen);
        }
    }
    panic!(
        "{} {size}v{size}, seed {seed}: no end, {:?}",
        arena.id,
        state(&app)
    );
}

fn bots_finish(size: usize) {
    for arena in arenas() {
        for seed in 1..=6 {
            let (end, ..) = bot_match(&arena, size, seed);
            assert!(end.round <= 5 && !end.winners().is_empty(), "{end:?}");
            assert!(end.wins.iter().all(|(_, won)| *won <= 3));
            assert!(!end.time_up, "bots don't need 90 seconds: {end:?}");
        }
    }
}

#[test]
fn bots_finish_1v1() {
    bots_finish(1);
}

#[test]
fn bots_finish_3v3() {
    bots_finish(3);
}

#[test]
fn bots_finish_5v5() {
    bots_finish(5);
}

#[test]
fn the_same_seed_gives_the_same_match() {
    let orbit = ArenaDef::from_ron(ORBIT).unwrap();
    let play = |seed| bot_match(&orbit, 3, seed);
    assert_eq!(play(42), play(42));
    let others: Vec<u32> = (43..46).map(|seed| play(seed).1).collect();
    assert!(others.iter().any(|t| *t != play(42).1));
}

/// How long matches last in every arena and whether the side matters. A table, not a check:
/// cargo test --release -p sim --test rounds -- --ignored --nocapture
#[test]
#[ignore]
fn table_of_bot_matches() {
    std::thread::scope(|s| {
        for (arena, size) in arenas()
            .into_iter()
            .flat_map(|a| [1, 2, 3, 5].map(|n| (a.clone(), n)))
        {
            s.spawn(move || {
                let all: Vec<_> = (1..=200).map(|seed| bot_match(&arena, size, seed)).collect();
                let count = |f: &dyn Fn(&MatchState) -> bool| all.iter().filter(|m| f(&m.0)).count();
                let home = count(&|m| m.winners() == [HOME]);
                let away = count(&|m| m.winners() == [AWAY]);
                let rounds: u32 = all.iter().map(|m| m.0.round as u32).sum();
                let won: u32 = all.iter().map(|m| m.0.wins_of(HOME) as u32).sum();
                let seconds: u32 = all.iter().map(|m| m.1 / 60).sum();
                let sum = |f: &dyn Fn(&Seen) -> usize| all.iter().map(|m| f(&m.2)).sum::<usize>();
                let part = |n| 100 * n / sum(&|s| s.hits);
                println!(
                    "{} {size}v{size}: {} matches, home won {home}, away {away}, drawn {}, home's part of the rounds {:.0}%, {:.1} rounds and {} s a match, shocked by wire {}, panels {}, core {} times, burned {}, {}% of the hits on the core, {}% on a sunken floor, {}% within 6 m of a wall",
                    arena.name,
                    all.len(),
                    all.len() - home - away,
                    100.0 * won as f32 / rounds as f32,
                    rounds as f32 / all.len() as f32,
                    seconds / all.len() as u32,
                    sum(&|s| s.shocks[0]),
                    sum(&|s| s.shocks[1]),
                    sum(&|s| s.shocks[2]),
                    sum(&|s| s.shocks[3]),
                    part(sum(&|s| s.on_core)),
                    part(sum(&|s| s.sunken)),
                    part(sum(&|s| s.near_wall)),
                );
            });
        }
    });
}
