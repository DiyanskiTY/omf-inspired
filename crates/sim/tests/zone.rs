//! Zone mode: who scores, how the ring moves, what ends a match, coming back
//! after a knockout, and bots that play for it.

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
/// A second.
const SECOND: u32 = 60;

fn rules() -> MatchRules {
    MatchRules {
        mode: MatchMode::Zone,
        ..MatchRules::from_ron(RULES).unwrap()
    }
}

fn robot(text: &str) -> Arc<RobotDef> {
    Arc::new(RobotDef::load(text, &rules().archetypes).unwrap())
}

/// Orbit with nothing in the floor, because nobody here moves out of its way.
fn orbit() -> ArenaDef {
    ArenaDef {
        panels: None,
        core: None,
        ..ArenaDef::from_ron(ORBIT).unwrap()
    }
}

fn zones() -> ZonesDef {
    orbit().zones.unwrap()
}

/// A match with this many fighters in each team, everybody at the place the
/// arena gives them.
fn a_match(arena: ArenaDef, sizes: &[usize]) -> (App, Vec<Entity>) {
    let one = |(i, n): (usize, &usize)| std::iter::repeat_n(Team(i as u8), *n);
    let teams: Vec<Team> = sizes.iter().enumerate().flat_map(one).collect();
    let places = arena.line_up(&teams);
    let mut app = headless_app(arena);
    app.insert_resource(rules());
    let striker = robot(STRIKER);
    let fighters = teams.iter().zip(places).enumerate();
    let fighters = fighters.map(|(i, (team, at))| {
        let slot = PlayerSlot(i as u8);
        let bundle = fighter_bundle(slot, *team, striker.clone(), at.position(), at.yaw);
        app.world_mut().spawn(bundle).id()
    });
    let fighters = fighters.collect();
    (app, fighters)
}

/// The same as the fight begins, with everybody far from every place the ring
/// can be in: the rows they start from are close to two of them.
fn a_fight(sizes: &[usize]) -> (App, Vec<Entity>) {
    let (mut app, f) = a_match(orbit(), sizes);
    fights(&mut app);
    scatter(&mut app, &f);
    (app, f)
}

fn scatter(app: &mut App, f: &[Entity]) {
    for (i, e) in f.iter().enumerate() {
        let corner = Vec2::from_angle((45.0 + 90.0 * i as f32).to_radians());
        let spot = corner * (12.0 + 1.5 * (i / 4) as f32);
        assert!((0..5).all(|p| !zones().covers(p, spot)));
        place(app, *e, spot);
    }
}

fn fights(app: &mut App) {
    for _ in 0..=rules().rounds.countdown_ticks {
        if matches!(state(app).phase, Phase::Fight { .. }) {
            return;
        }
        step(app);
    }
    panic!("still in {:?}", state(app).phase);
}

fn state(app: &App) -> &MatchState {
    app.world().resource::<MatchState>()
}

fn zone(app: &App) -> &Zone {
    app.world().resource::<Zone>()
}

fn points(app: &App) -> Vec<u32> {
    zone(app).teams.iter().map(ZoneTeam::points).collect()
}

/// Ticks each team has scored so far.
fn scored(app: &App) -> Vec<u32> {
    zone(app).teams.iter().map(|t| t.ticks).collect()
}

fn run(app: &mut App, ticks: u32) {
    for _ in 0..ticks {
        step(app);
    }
}

fn get<T: Component + Clone>(app: &App, e: Entity) -> T {
    app.world().get::<T>(e).unwrap().clone()
}

fn set<T: Component>(app: &mut App, e: Entity, value: T) {
    app.world_mut().entity_mut(e).insert(value);
}

fn place(app: &mut App, e: Entity, at: Vec2) {
    set(app, e, Body::at(Vec3::new(at.x, 0.0, at.y), 0.0));
}

fn at(app: &App, e: Entity) -> Vec2 {
    get::<Body>(app, e).position.xz()
}

fn knock_out(app: &mut App, e: Entity) {
    app.world_mut().get_mut::<Health>(e).unwrap().current = 0;
    set(app, e, FighterState::KnockedOut { ticks: 0 });
}

fn is_out(app: &App, e: Entity) -> bool {
    matches!(get(app, e), FighterState::KnockedOut { .. })
}

fn press(app: &mut App, e: Entity, way: Vec2, yaw: f32, b: Buttons) {
    let mut input = app.world_mut().get_mut::<ControlInput>(e).unwrap();
    input.set(PlayerInput::new(way, yaw, b));
}

/// Gives a team this many points, as if it had earned them.
fn give(app: &mut App, team: usize, points: u32) {
    app.world_mut().resource_mut::<Zone>().teams[team].ticks = points * SECOND;
}

/// Somewhere near the middle, this many of them beside each other.
fn spots(n: usize) -> impl Iterator<Item = Vec2> {
    (0..n).map(|i| Vec2::new(-2.2 + 1.1 * i as f32, 0.0))
}

// ---- The ring ----

#[test]
fn the_team_with_more_fighters_in_the_ring_gets_a_point_every_second() {
    // Who is in it, home and away, and who scores.
    for (home, away, holds) in [
        (0, 0, None),
        (1, 0, Some(HOME)),
        (0, 2, Some(AWAY)),
        (2, 1, Some(HOME)),
        (1, 1, None),
        (2, 2, None),
        (2, 3, Some(AWAY)),
    ] {
        let (mut app, f) = a_fight(&[3, 3]);
        let inside = f[..home].iter().chain(&f[3..3 + away]);
        for (e, spot) in inside.zip(spots(home + away)) {
            place(&mut app, *e, spot);
        }
        step(&mut app);
        assert_eq!(zone(&app).holds, holds, "{home} against {away}");
        let inside: Vec<u8> = zone(&app).teams.iter().map(|t| t.inside).collect();
        assert_eq!(inside, [home as u8, away as u8]);
        run(&mut app, 10 * SECOND - 1);
        let ten = |team| if holds == Some(team) { 10 } else { 0 };
        assert_eq!(points(&app), [ten(HOME), ten(AWAY)], "{home} : {away}");
        // A point comes at the end of its second, not before.
        run(&mut app, SECOND - 1);
        assert_eq!(points(&app), [ten(HOME), ten(AWAY)]);
    }
}

#[test]
fn the_ring_ends_where_its_radius_ends_and_height_does_not_matter() {
    let (mut app, f) = a_fight(&[1, 1]);
    let radius = zones().radius;
    for (far, inside) in [(radius - 0.05, true), (radius + 0.05, false)] {
        for way in [Vec2::X, Vec2::NEG_Y, Vec2::new(0.6, -0.8)] {
            place(&mut app, f[0], way * far);
            step(&mut app);
            assert_eq!(zone(&app).holds.is_some(), inside, "{far} m");
        }
    }
    let mut body = Body::at(Vec3::new(1.0, 2.0, 0.0), 0.0);
    body.grounded = false;
    set(&mut app, f[0], body);
    step(&mut app);
    assert!(!get::<Body>(&app, f[0]).grounded);
    assert_eq!(zone(&app).holds, Some(HOME), "in the air too");
}

#[test]
fn whoever_is_out_does_not_count() {
    let (mut app, f) = a_fight(&[2, 2]);
    for (e, spot) in f[..3].iter().zip(spots(3)) {
        place(&mut app, *e, spot);
    }
    step(&mut app);
    assert_eq!(zone(&app).holds, Some(HOME));
    knock_out(&mut app, f[0]);
    step(&mut app);
    assert_eq!(zone(&app).holds, None, "one each now");
    knock_out(&mut app, f[1]);
    step(&mut app);
    assert_eq!(zone(&app).holds, Some(AWAY));
}

#[test]
fn being_hit_or_thrown_does_not_put_you_out_of_the_ring() {
    let (mut app, f) = a_fight(&[1, 1]);
    place(&mut app, f[0], Vec2::ZERO);
    for state in [
        FighterState::HitStun { remaining: 9 },
        FighterState::GuardBroken { remaining: 9 },
        FighterState::Knockdown {
            remaining: 9,
            lying: 0,
        },
    ] {
        set(&mut app, f[0], state);
        step(&mut app);
        assert_eq!(zone(&app).holds, Some(HOME), "{state:?}");
    }
}

#[test]
fn the_ring_moves_after_thirty_seconds_and_says_where_to_before() {
    let (mut app, _) = a_fight(&[1, 1]);
    let times = rules().zone;
    let stay: u32 = times.stay_ticks.into();
    let mut been = vec![0; zones().places.len()];
    for turn in 0..40 {
        let here = zone(&app).at;
        been[here] += 1;
        if turn == 0 {
            assert_eq!(here, 0, "every match begins at the first place");
        }
        run(&mut app, stay - times.announce_ticks as u32 - 1);
        assert_eq!((zone(&app).at, zone(&app).next), (here, None));
        step(&mut app);
        let next = zone(&app).next.expect("everybody sees where it goes");
        assert_ne!(next, here, "never the same place twice in a row");
        assert_eq!(zone(&app).left, times.announce_ticks);
        run(&mut app, times.announce_ticks as u32 - 1);
        assert_eq!((zone(&app).at, zone(&app).next), (here, Some(next)));
        step(&mut app);
        assert_eq!((zone(&app).at, zone(&app).next), (next, None));
        assert_eq!(zone(&app).left, times.stay_ticks);
        // For this test the clock never runs out.
        app.world_mut().resource_mut::<MatchState>().phase = Phase::Fight { left: 9999 };
    }
    assert!(been.iter().all(|n| *n > 2), "every place comes: {been:?}");
}

#[test]
fn only_the_place_that_counts_scores_until_the_ring_has_moved() {
    let (mut app, f) = a_fight(&[1, 1]);
    let times = rules().zone;
    run(&mut app, (times.stay_ticks - times.announce_ticks) as u32);
    let next = zone(&app).next.unwrap();
    place(&mut app, f[0], zones().middle(0));
    place(&mut app, f[1], zones().middle(next));
    let left = zone(&app).left as u32;
    run(&mut app, left);
    assert_eq!(scored(&app), [times.announce_ticks as u32, 0]);
    run(&mut app, 100);
    assert_eq!(scored(&app), [times.announce_ticks as u32, 100]);
}

#[test]
fn the_same_seed_moves_the_ring_the_same_way() {
    let way = |seed| {
        let (mut app, _) = a_fight(&[1, 1]);
        app.insert_resource(SimRng::new(seed));
        let mut way = Vec::new();
        for _ in 0..8 {
            run(&mut app, rules().zone.stay_ticks as u32);
            way.push(zone(&app).at);
        }
        way
    };
    assert_eq!(way(7), way(7));
    assert!((8..14).any(|seed| way(seed) != way(7)));
}

// ---- Winning ----

#[test]
fn sixty_points_win_and_forty_when_nobody_has_a_teammate() {
    for (sizes, to_win) in [
        (vec![1, 1], 40),
        (vec![2, 2], 60),
        (vec![5, 5], 60),
        (vec![1, 1, 1], 40),
        (vec![1, 2], 60),
    ] {
        let (mut app, f) = a_fight(&sizes);
        assert_eq!(zone(&app).to_win, to_win, "{sizes:?}");
        place(&mut app, f[0], Vec2::ZERO);
        give(&mut app, 0, to_win as u32 - 1);
        run(&mut app, SECOND - 1);
        assert!(matches!(state(&app).phase, Phase::Fight { .. }));
        assert!(state(&app).winners().is_empty());
        step(&mut app);
        assert_eq!(state(&app).phase, Phase::Over);
        assert_eq!(state(&app).winners(), [HOME]);
        assert_eq!(state(&app).round_won_by, [HOME]);
        assert!(!state(&app).time_up);
    }
}

#[test]
fn the_other_side_wins_as_well_and_from_far_behind() {
    let (mut app, f) = a_fight(&[3, 3]);
    give(&mut app, 0, 59);
    place(&mut app, f[5], Vec2::ZERO);
    run(&mut app, 60 * SECOND);
    // By then the ring has moved on, so they have to go there.
    assert!(state(&app).winners().is_empty());
    assert_eq!(points(&app)[1], 30);
    let there = zones().middle(zone(&app).at);
    place(&mut app, f[5], there);
    give(&mut app, 1, 59);
    run(&mut app, SECOND);
    assert_eq!(state(&app).winners(), [AWAY]);
    assert_eq!(points(&app), [59, 60]);
}

/// Lets the clock run out.
fn time_up(app: &mut App) {
    let Phase::Fight { left } = state(app).phase else {
        panic!("{:?}", state(app).phase);
    };
    run(app, left as u32 - 1);
    assert_eq!(state(app).phase, Phase::Fight { left: 1 });
    step(app);
    assert_eq!(state(app).phase, Phase::Over);
    assert!(state(app).time_up);
}

#[test]
fn when_time_is_up_more_points_win_and_equal_is_a_draw() {
    for (home, away, winners) in [
        (31, 30, vec![HOME]),
        (0, 1, vec![AWAY]),
        (25, 25, vec![HOME, AWAY]),
        (0, 0, vec![HOME, AWAY]),
    ] {
        let (mut app, _) = a_fight(&[2, 2]);
        let whole = 5 * 60 * SECOND as u16;
        assert_eq!(state(&app).phase, Phase::Fight { left: whole });
        give(&mut app, 0, home);
        give(&mut app, 1, away);
        // Less than a second more is no point, so nobody sees it.
        app.world_mut().resource_mut::<Zone>().teams[1].ticks += 59;
        time_up(&mut app);
        assert_eq!(state(&app).winners(), winners, "{home} : {away}");
    }
}

#[test]
fn three_teams_can_play_for_the_ring() {
    let (mut app, f) = a_fight(&[2, 2, 2]);
    for (e, spot) in [f[0], f[2], f[4], f[5]].iter().zip(spots(4)) {
        place(&mut app, *e, spot);
    }
    step(&mut app);
    assert_eq!(zone(&app).holds, Some(Team(2)), "two against one and one");
    place(&mut app, f[1], Vec2::new(0.0, 2.0));
    step(&mut app);
    assert_eq!(zone(&app).holds, None, "two teams with two each");
    scatter(&mut app, &f);
    give(&mut app, 0, 12);
    give(&mut app, 2, 12);
    time_up(&mut app);
    assert_eq!(state(&app).winners(), [Team(0), Team(2)]);
}

#[test]
fn knockouts_win_nothing() {
    let (mut app, f) = a_fight(&[1, 1]);
    for _ in 0..3 {
        knock_out(&mut app, f[1]);
        run(&mut app, rules().zone.back_ticks as u32 + 5);
        assert!(matches!(state(&app).phase, Phase::Fight { .. }));
    }
    assert_eq!(points(&app), [0, 0]);
    // Nor does it end when everybody is out at once.
    knock_out(&mut app, f[0]);
    knock_out(&mut app, f[1]);
    run(&mut app, rules().zone.back_ticks as u32 + 5);
    assert!(f.iter().all(|e| !is_out(&app, *e)));
    assert!(matches!(state(&app).phase, Phase::Fight { .. }));
}

#[test]
fn outside_of_the_fight_nothing_counts() {
    // Before "Fight" somebody in the ring scores nothing and it does not move.
    let (mut app, f) = a_match(orbit(), &[1, 1]);
    place(&mut app, f[0], Vec2::ZERO);
    for _ in 0..rules().rounds.countdown_ticks {
        press(&mut app, f[0], Vec2::X, 1.0, Buttons::LIGHT);
        assert!(matches!(state(&app).phase, Phase::Countdown { .. }));
        step(&mut app);
        assert_eq!(at(&app, f[0]), Vec2::ZERO);
    }
    assert!(matches!(state(&app).phase, Phase::Fight { .. }));
    assert_eq!(scored(&app), [0, 0]);
    assert_eq!(zone(&app).left, rules().zone.stay_ticks);

    // Once it is over nobody scores, acts, is hurt or comes back.
    press(&mut app, f[0], Vec2::ZERO, 0.0, Buttons::NONE);
    give(&mut app, 0, 40);
    knock_out(&mut app, f[1]);
    step(&mut app);
    assert_eq!(state(&app).phase, Phase::Over);
    let end = (zone(&app).clone(), state(&app).clone());
    for _ in 0..rules().zone.back_ticks + 60 {
        press(&mut app, f[0], Vec2::X, 1.0, Buttons::LIGHT);
        step(&mut app);
    }
    assert_eq!((zone(&app).clone(), state(&app).clone()), end);
    assert!(is_out(&app, f[1]));
    assert_eq!(get::<FighterState>(&app, f[0]), FighterState::Free);
}

#[test]
fn a_new_start_forgets_the_old_score() {
    let (mut app, f) = a_fight(&[1, 1]);
    place(&mut app, f[0], Vec2::ZERO);
    run(&mut app, rules().zone.stay_ticks as u32 + 200);
    assert_ne!(zone(&app).at, 0);
    back_to_start(app.world_mut());
    step(&mut app);
    assert_eq!((zone(&app).at, scored(&app)), (0, vec![0, 0]));
}

// ---- Coming back ----

/// Somebody of the away team who has just come back, and a match around them.
fn just_back(sizes: &[usize]) -> (App, Vec<Entity>, Entity) {
    let (mut app, f) = a_fight(sizes);
    let who = f[sizes[0]];
    knock_out(&mut app, who);
    run(&mut app, rules().zone.back_ticks as u32 - 1);
    assert!(is_out(&app, who), "not before the time");
    step(&mut app);
    assert!(!is_out(&app, who));
    (app, f, who)
}

#[test]
fn whoever_is_out_comes_back_after_five_seconds_as_good_as_new() {
    let (mut app, f) = a_fight(&[1, 2]);
    let who = f[1];
    let new = get::<Meters>(&app, who);
    let mut spent = new;
    (spent.stamina, spent.armor, spent.cooldowns) = (0.0, 0.0, [900; 4]);
    (spent.overdrive, spent.glow, spent.slowed, spent.jammed) = (900, 900, 900, 900);
    set(&mut app, who, spent);
    let bot = Bot {
        mode: BotMode::Guard,
        brawls: true,
        hold_ticks: 9999,
        ..default()
    };
    set(&mut app, who, bot);
    app.world_mut().get_mut::<ComboFocus>(who).unwrap().on = true;
    knock_out(&mut app, who);
    // Still marked by the combo that did it.
    run(&mut app, 200);
    let hits = ComboTaken {
        hits: 7,
        burst_used: true,
        ..default()
    };
    set(&mut app, who, hits);
    run(&mut app, rules().zone.back_ticks as u32 - 200);
    assert_eq!(get::<FighterState>(&app, who), FighterState::Free);
    let health = get::<Health>(&app, who);
    assert_eq!(health.current, health.max);
    let back = Meters {
        safe: rules().zone.safe_ticks,
        ..new
    };
    assert_eq!(get::<Meters>(&app, who), back);
    assert_eq!(get::<ComboTaken>(&app, who), ComboTaken::default());
    let bot = get::<Bot>(&app, who);
    assert_eq!((bot.mode, bot.brawls), (BotMode::Guard, true));
    assert_eq!(bot.hold_ticks, 0);
    assert!(get::<ComboFocus>(&app, who).on, "an option, so it stays");
    // Nobody else notices.
    assert_eq!(get::<Meters>(&app, f[2]).safe, 0);
    assert_eq!(zone(&app).at, 0);
}

#[test]
fn they_come_back_along_the_walls_away_from_enemies_and_look_at_the_ring() {
    let (mut app, f) = a_fight(&[2, 2]);
    let ground = Ground::new(&orbit());
    // Enemies on one side, then on another one.
    for side in [Vec2::Y, Vec2::X, Vec2::NEG_Y, Vec2::new(-0.7, 0.7)] {
        place(&mut app, f[0], side * 14.0);
        place(&mut app, f[1], side * 12.0 + side.perp() * 2.0);
        knock_out(&mut app, f[2]);
        run(&mut app, rules().zone.back_ticks as u32);
        let body = get::<Body>(&app, f[2]);
        let spot = body.position.xz();
        for enemy in &f[..2] {
            assert!(spot.distance(at(&app, *enemy)) >= rules().zone.back_from_enemies);
        }
        assert!(ground.has(spot, 2.4) && !ground.has(spot, 2.6), "{spot}");
        assert_eq!(body.velocity, Vec3::ZERO);
        // Nothing slides there from where they lay.
        assert_eq!(body.position, body.prev_position);
        let to = zones().middle(zone(&app).at) - spot;
        let looks = Vec2::new(body.facing.sin(), body.facing.cos());
        assert!(looks.dot(to.normalize()) > 0.999);
    }
}

#[test]
fn a_whole_team_finds_room_wherever_the_ring_is() {
    for arena in arenas() {
        let ground = Ground::new(&arena);
        let def = arena.zones.clone().unwrap();
        for now in 0..def.places.len() {
            for next in [None, Some((now + 1) % def.places.len())] {
                let (mut app, f) = a_match(arena.clone(), &[5, 5]);
                fights(&mut app);
                let spread = |i: usize| Vec2::from_angle(i as f32 * 1.256) * 1.5;
                for (i, e) in f[..5].iter().enumerate() {
                    let at = def.middle(now) + spread(i);
                    let floor = Vec3::new(at.x, ground.floor_at(at), at.y);
                    set(&mut app, *e, Body::at(floor, 0.0));
                }
                for e in &f[5..] {
                    knock_out(&mut app, *e);
                    let ticks = rules().zone.back_ticks - 1;
                    set(&mut app, *e, FighterState::KnockedOut { ticks });
                }
                let mut ring = app.world_mut().resource_mut::<Zone>();
                (ring.at, ring.next, ring.left) = (now, next, 200);
                run(&mut app, 2);
                let spots: Vec<Vec2> = f[5..].iter().map(|e| at(&app, *e)).collect();
                for (i, spot) in spots.iter().enumerate() {
                    let what = format!("{} {now} {next:?}: {spot}", arena.id);
                    assert!(!is_out(&app, f[5 + i]), "{what}");
                    assert!(ground.has(*spot, 2.0), "{what}");
                    for place in [Some(now), next].into_iter().flatten() {
                        assert!(!def.covers(place, *spot), "{what}");
                    }
                    let body = get::<Body>(&app, f[5 + i]);
                    assert_eq!(body.position.y, ground.floor_at(*spot), "{what}");
                    assert!(body.grounded, "{what}");
                    for o in &spots[..i] {
                        assert!(o.distance(*spot) >= 2.0, "{what}");
                    }
                    for e in &f[..5] {
                        assert!(at(&app, *e).distance(*spot) > 5.0, "{what}");
                    }
                }
            }
        }
    }
}

/// One of the home side's flying blades, standing in the air at `position`.
/// Out of the ring and of the next one, on level ground and with room around,
/// however the others happen to stand.
#[test]
fn there_is_a_good_place_to_come_back_to_however_the_others_stand() {
    for arena in arenas() {
        let ground = Ground::new(&arena);
        let def = arena.zones.clone().unwrap();
        let mut rng = SimRng::new(7);
        let quiet = ArenaDef {
            core: None,
            fire: None,
            panels: None,
            ..arena.clone()
        };
        let (mut app, f) = a_match(quiet, &[5, 5]);
        fights(&mut app);
        let mut heights = Vec::new();
        for turn in 0..400 {
            for e in &f[..9] {
                let mut any = || rng.below(4000) as f32 / 100.0 - 20.0;
                let spot = std::iter::repeat_with(|| Vec2::new(any(), any()));
                let at = spot.take(1000).find(|at| ground.has(*at, 0.5)).unwrap();
                let floor = Vec3::new(at.x, ground.floor_at(at), at.y);
                set(&mut app, *e, Body::at(floor, 0.0));
                set(&mut app, *e, FighterState::Free);
            }
            knock_out(&mut app, f[9]);
            let ticks = rules().zone.back_ticks - 1;
            set(&mut app, f[9], FighterState::KnockedOut { ticks });
            let now = rng.below(5) as usize;
            let next = (turn % 3 > 0).then_some((now + 1 + rng.below(4) as usize) % 5);
            let mut ring = app.world_mut().resource_mut::<Zone>();
            (ring.at, ring.next, ring.left) = (now, next, 200);
            run(&mut app, 1);
            let what = format!("{} {turn}: {now} {next:?}", arena.id);
            assert!(!is_out(&app, f[9]), "{what}");
            let body = get::<Body>(&app, f[9]);
            let spot = body.position.xz();
            for place in [Some(now), next].into_iter().flatten() {
                assert!(!def.covers(place, spot), "{what}");
            }
            let floor = ground.floor_at(spot);
            assert_eq!(body.position.y, floor, "{what}");
            for i in 0..8 {
                let beside = spot + Vec2::from_angle(i as f32 * 0.785) * 0.5;
                assert!((ground.floor_at(beside) - floor).abs() < 0.01, "{what}");
            }
            for e in &f[..9] {
                assert!(at(&app, *e).distance(spot) > 1.8, "{what}");
            }
            heights.push(floor);
        }
        if arena.id == "step_yard" {
            assert!(heights.iter().any(|h| *h > 0.1), "never on the terrace");
        }
    }
}

fn blade(position: Vec3) -> Projectile {
    let owner = robot(STRIKER);
    Projectile {
        owner: PlayerSlot(0),
        team: HOME,
        move_index: owner.move_index("sonic_blade").unwrap() as u8,
        robot: owner,
        position,
        prev_position: position,
        velocity: Vec3::ZERO,
        radius: 0.5,
        ticks_left: 9999,
    }
}

/// What they have lost of health and armor.
fn lost(app: &App, e: Entity) -> i32 {
    let (health, meters) = (get::<Health>(app, e), get::<Meters>(app, e));
    health.max - health.current + (meters.max_armor - meters.armor) as i32
}

#[test]
fn whoever_has_just_come_back_can_not_be_hit() {
    let safe = rules().zone.safe_ticks as u32;
    // A strike, a flying blade, somebody who breaks out, the floor.
    for what in ["strike", "blade", "burst", "core"] {
        for protected in [true, false] {
            let (mut app, f, who) = just_back(&[1, 1]);
            if !protected {
                // Makes sure the test would notice.
                run(&mut app, safe);
            }
            let here = at(&app, who);
            place(&mut app, f[0], here - Vec2::Y * 1.3);
            match what {
                "strike" => press(&mut app, f[0], Vec2::ZERO, 0.0, Buttons::LIGHT),
                "blade" => {
                    let middle = Vec3::new(here.x, 1.0, here.y);
                    app.world_mut().spawn(blade(middle));
                }
                "burst" => {
                    set(&mut app, f[0], FighterState::HitStun { remaining: 30 });
                    let hits = ComboTaken {
                        hits: 4,
                        ..default()
                    };
                    set(&mut app, f[0], hits);
                    press(&mut app, f[0], Vec2::ZERO, 0.0, Buttons::GUARD);
                }
                _ => {
                    // A core as large as the arena that goes off right now.
                    let mut arena = app.world_mut().resource_mut::<Arena>();
                    arena.0.core = Some(CoreDef {
                        radius: 99.0,
                        first: 1,
                        every: 300,
                        warn: 1,
                        live: 100,
                        damage: 90,
                        stun: 40,
                    });
                }
            }
            let mut touched = false;
            for _ in 0..30 {
                step(&mut app);
                touched |=
                    lost(&app, who) > 0 || get::<FighterState>(&app, who) != FighterState::Free;
            }
            assert_eq!(touched, !protected, "{what}");
            assert_eq!(get::<Tempo>(&app, who).counter_window, 0, "no dodge either");
        }
    }
}

#[test]
fn the_protection_ends_by_time_by_striking_or_in_the_ring() {
    let safe = rules().zone.safe_ticks;
    let left = |app: &App, e| get::<Meters>(app, e).safe;

    let (mut app, _, who) = just_back(&[1, 1]);
    assert_eq!(left(&app, who), safe);
    run(&mut app, safe as u32 - 1);
    assert_eq!(left(&app, who), 1);
    step(&mut app);
    assert_eq!(left(&app, who), 0);

    // Walking, jumping, dodging and guarding keep it.
    for b in [Buttons::NONE, Buttons::JUMP, Buttons::DODGE, Buttons::GUARD] {
        let (mut app, _, who) = just_back(&[1, 1]);
        press(&mut app, who, Vec2::X, 0.0, b);
        run(&mut app, 30);
        assert_eq!(left(&app, who), safe - 30, "{b:?}");
    }
    // Whatever can hit somebody ends it.
    for b in [Buttons::LIGHT, Buttons::HEAVY, Buttons::SKILL3] {
        let (mut app, _, who) = just_back(&[1, 1]);
        press(&mut app, who, Vec2::ZERO, 0.0, b);
        run(&mut app, 3);
        assert_eq!(left(&app, who), 0, "{b:?}");
    }
    // So does the ring, but not the place it goes to next.
    let (mut app, _, who) = just_back(&[1, 1]);
    app.world_mut().resource_mut::<Zone>().next = Some(1);
    place(&mut app, who, zones().middle(1));
    step(&mut app);
    assert_eq!(left(&app, who), safe - 1);
    place(&mut app, who, zones().middle(0) + Vec2::X * 2.0);
    step(&mut app);
    assert_eq!((left(&app, who), zone(&app).holds), (0, Some(AWAY)));
}

#[test]
fn a_button_held_all_the_time_is_no_press_on_coming_back() {
    for b in [Buttons::LIGHT, Buttons::DODGE, Buttons::JUMP] {
        let (mut app, f) = a_fight(&[1, 1]);
        knock_out(&mut app, f[1]);
        for _ in 0..rules().zone.back_ticks + 20 {
            press(&mut app, f[1], Vec2::ZERO, 0.0, b);
            step(&mut app);
        }
        assert_eq!(get::<FighterState>(&app, f[1]), FighterState::Free);
        assert!(get::<Body>(&app, f[1]).grounded);
        assert!(get::<Meters>(&app, f[1]).safe > 90, "{b:?}");
        // Pressed again it counts at once.
        press(&mut app, f[1], Vec2::ZERO, 0.0, Buttons::NONE);
        step(&mut app);
        press(&mut app, f[1], Vec2::ZERO, 0.0, b);
        run(&mut app, 2);
        let acts = get::<FighterState>(&app, f[1]) != FighterState::Free
            || !get::<Body>(&app, f[1]).grounded;
        assert!(acts, "{b:?}");
    }
}

#[test]
fn in_rounds_and_in_practice_nobody_comes_back_this_way() {
    for mode in [MatchMode::Rounds, MatchMode::Practice] {
        let (mut app, f) = a_match(orbit(), &[2, 2]);
        app.world_mut().resource_mut::<MatchRules>().mode = mode;
        app.world_mut().resource_mut::<MatchRules>().revive_ticks = 9999;
        run(&mut app, 130);
        place(&mut app, f[0], Vec2::ZERO);
        knock_out(&mut app, f[2]);
        run(&mut app, 400);
        assert!(is_out(&app, f[2]), "{mode:?}");
        assert_eq!(*zone(&app), Zone::default(), "{mode:?}");
    }
}

// ---- The data ----

/// Every arena there is, in order of its id.
fn arenas() -> Vec<ArenaDef> {
    let folder = format!("{}/../../assets/arenas", env!("CARGO_MANIFEST_DIR"));
    let read = |path| ArenaDef::from_ron(&std::fs::read_to_string(path).unwrap()).unwrap();
    let files = std::fs::read_dir(folder).unwrap();
    let mut all: Vec<_> = files.map(|file| read(file.unwrap().path())).collect();
    all.sort_by(|a, b| a.id.cmp(&b.id));
    all
}

#[test]
fn every_arena_has_fair_places_for_the_ring() {
    for arena in arenas() {
        let def = arena.zones.as_ref().expect("made for zone mode");
        let ground = Ground::new(&arena);
        let teams: Vec<Team> = (0..10).map(|i| Team(i / 5)).collect();
        let starts = arena.line_up(&teams);
        // The first one is as far from both teams.
        let far = |team: usize| {
            let of_team = starts[team * 5..][..5].iter();
            let way = of_team.map(|s| s.position().xz().distance(def.middle(0)));
            way.fold(f32::MAX, f32::min)
        };
        assert!((far(0) - far(1)).abs() < 0.01, "{}", arena.id);
        assert_eq!(def.places.len(), 5, "{}", arena.id);
        for (i, place) in def.places.iter().enumerate() {
            let middle = def.middle(i);
            let what = format!("{} {}", arena.id, place.name);
            assert!(place.name.len() <= 12, "{what}");
            assert!(ground.has(middle, def.radius), "{what}");
            // All of it on one floor. Only Step Yard, made for trying out
            // heights, has one that goes up the block on its terrace.
            if place.name == "Terrace" {
                continue;
            }
            let here = ground.floor_at(middle);
            for k in 0..360 {
                let way = Vec2::from_angle((k as f32).to_radians());
                for part in [0.3, 0.6, 0.99] {
                    let floor = ground.floor_at(middle + way * def.radius * part);
                    assert!((floor - here).abs() < 0.001, "{what}: {k} degrees");
                }
            }
            // Nothing burns there, or whoever is first would be burned out.
            if let Some(fire) = arena.fire {
                let (near, far) = (middle.length() - def.radius, middle.length() + def.radius);
                assert!(near >= fire.to - 0.15 || far <= fire.from, "{what}");
            }
        }
    }
}

#[test]
fn places_that_make_no_sense_are_refused() {
    let with = |change: &dyn Fn(&mut ZonesDef)| {
        let mut arena = ArenaDef::from_ron(ORBIT).unwrap();
        change(arena.zones.as_mut().unwrap());
        ArenaDef::from_ron(&ron::to_string(&arena).unwrap())
    };
    assert!(with(&|_| {}).is_ok());
    let refused = |change: &dyn Fn(&mut ZonesDef), why: &str| {
        let problem = with(change).expect_err(why);
        assert!(problem.contains(why), "{problem}");
        assert!(problem.contains("orbit"), "{problem}");
    };
    refused(&|z| z.places.truncate(1), "two places");
    refused(&|z| z.radius = 0.5, "too small");
    refused(&|z| z.places[2].at = (15.0, 0.0), "into a wall");
    refused(&|z| z.places[3].at = (0.0, 7.0), "another one");
}

// ---- Bots ----

fn bot(app: &mut App, e: Entity, mode: BotMode) {
    set(app, e, Bot { mode, ..default() });
}

#[test]
fn bots_go_into_the_ring_and_stay_there() {
    for (kit, arena) in [STRIKER, VEX]
        .iter()
        .flat_map(|kit| arenas().into_iter().map(move |a| (kit, a)))
    {
        // Without what is in the floor: that they leave it then is tested
        // below.
        let arena = ArenaDef {
            core: None,
            fire: None,
            panels: None,
            ..arena
        };
        let (mut app, f) = a_match(arena.clone(), &[1, 1]);
        set(&mut app, f[0], Robot(robot(kit)));
        bot(&mut app, f[0], BotMode::Fight);
        // The enemy stays where it is, far away.
        fights(&mut app);
        let def = arena.zones.unwrap();
        for turn in 0..4 {
            let stay = rules().zone.stay_ticks as u32;
            run(&mut app, 8 * SECOND);
            assert_eq!(zone(&app).holds, Some(HOME), "{} turn {turn}", arena.id);
            // Well in, and it does not walk about in there.
            let here = at(&app, f[0]);
            assert!(here.distance(def.middle(zone(&app).at)) < def.radius - 0.3);
            run(&mut app, 2 * SECOND);
            assert_eq!(at(&app, f[0]), here, "{}", arena.id);
            give(&mut app, 0, 0);
            run(&mut app, stay - 10 * SECOND);
        }
    }
}

#[test]
fn bots_set_out_for_the_next_place_in_time() {
    let (mut app, f) = a_fight(&[1, 1]);
    bot(&mut app, f[0], BotMode::Fight);
    place(&mut app, f[0], Vec2::ZERO);
    let times = rules().zone;
    run(&mut app, (times.stay_ticks - 2) as u32);
    let far = zones()
        .middle(zone(&app).next.unwrap())
        .distance(at(&app, f[0]));
    assert!(far < zones().radius, "already there: {far} m");
    let body = get::<Body>(&app, f[0]);
    assert!(
        body.velocity.xz().dot(body.forward().xz()) >= 0.0,
        "forwards"
    );
    // But it has not run off five seconds too early.
    let stayed = scored(&app)[0];
    assert!(stayed + 200 > times.stay_ticks as u32, "{stayed} ticks");
}

#[test]
fn bots_do_not_chase_anybody_far_out_of_the_ring() {
    for (far, leaves) in [(9.0, false), (4.5, true)] {
        let (mut app, f) = a_fight(&[1, 1]);
        bot(&mut app, f[0], BotMode::Fight);
        app.world_mut()
            .resource_mut::<MatchRules>()
            .bots
            .far_skill_chance = 0;
        place(&mut app, f[0], Vec2::ZERO);
        place(&mut app, f[1], Vec2::X * far);
        let mut left = false;
        for _ in 0..5 * SECOND {
            step(&mut app);
            left |= at(&app, f[0]).length() > 1.0;
        }
        assert_eq!(left, leaves, "an enemy {far} m from the middle");
    }
}

#[test]
fn bots_know_no_ring_in_rounds() {
    let (mut app, f) = a_match(orbit(), &[1, 1]);
    app.world_mut().resource_mut::<MatchRules>().mode = MatchMode::Rounds;
    fights(&mut app);
    bot(&mut app, f[0], BotMode::Fight);
    place(&mut app, f[0], Vec2::ZERO);
    place(&mut app, f[1], Vec2::X * 12.0);
    run(&mut app, 3 * SECOND);
    assert!(at(&app, f[0]).distance(at(&app, f[1])) < 4.0);
}

#[test]
fn bots_fight_whoever_is_in_the_ring() {
    let (mut app, f) = a_fight(&[1, 1]);
    bot(&mut app, f[0], BotMode::Fight);
    place(&mut app, f[0], Vec2::X * 2.5);
    place(&mut app, f[1], Vec2::X * -2.5);
    run(&mut app, 4 * SECOND);
    assert!(lost(&app, f[1]) > 0);
}

#[test]
fn bots_break_the_guard_of_somebody_who_only_sits_there() {
    let (mut app, f) = a_fight(&[1, 1]);
    bot(&mut app, f[0], BotMode::Fight);
    place(&mut app, f[0], Vec2::X * 2.0);
    place(&mut app, f[1], Vec2::ZERO);
    let mut broken = false;
    for _ in 0..6 * SECOND {
        let to = at(&app, f[0]) - at(&app, f[1]);
        press(&mut app, f[1], Vec2::ZERO, to.x.atan2(to.y), Buttons::GUARD);
        // So that it is a strike that breaks it, not an empty bar.
        app.world_mut().get_mut::<Meters>(f[1]).unwrap().stamina = 100.0;
        step(&mut app);
        broken |= matches!(get(&app, f[1]), FighterState::GuardBroken { .. });
    }
    assert!(broken);
}

#[test]
fn bots_leave_whoever_has_just_come_back_alone() {
    let (mut app, f) = a_fight(&[1, 1]);
    bot(&mut app, f[0], BotMode::Fight);
    place(&mut app, f[0], Vec2::ZERO);
    place(&mut app, f[1], Vec2::new(0.0, 4.5));
    for _ in 0..3 * SECOND {
        app.world_mut().get_mut::<Meters>(f[1]).unwrap().safe = 100;
        step(&mut app);
        assert!(!get::<FighterState>(&app, f[0]).strikes());
        assert!(at(&app, f[0]).length() < 1.0, "nor run at them");
    }
}

#[test]
fn bots_leave_the_ring_when_it_glows_also_with_nobody_around() {
    let arena = ArenaDef {
        panels: None,
        ..ArenaDef::from_ron(ORBIT).unwrap()
    };
    let core = arena.core.unwrap();
    let (mut app, f) = a_match(arena, &[1, 1]);
    fights(&mut app);
    bot(&mut app, f[0], BotMode::Fight);
    place(&mut app, f[0], Vec2::ZERO);
    for tick in 0..core.first + core.warn + core.live {
        // The other one never comes back.
        knock_out(&mut app, f[1]);
        step(&mut app);
        if tick < core.first {
            assert!(at(&app, f[0]).length() < zones().radius);
        }
        assert_eq!(lost(&app, f[0]), 0, "tick {tick}");
    }
    assert!(at(&app, f[0]).length() > core.radius);
}

/// What happened in a match between bots.
#[derive(Clone, Debug, Default, PartialEq)]
struct Seen {
    ticks: u32,
    hits: usize,
    /// Of these within 1.5 m of the ring, on a lower floor, close to a wall.
    at_ring: usize,
    sunken: usize,
    near_wall: usize,
    /// By the wire, by panels and core, by fire.
    shocks: [usize; 3],
    knockouts: usize,
    /// Ticks somebody was out, all added up.
    out: usize,
    /// Out again within 8 seconds of coming back.
    again: usize,
    /// Ticks in which a team scored, had as many as the other, was alone.
    held: usize,
    /// Who was ahead when the first one had half of the points.
    half: Option<Team>,
    points: Vec<u32>,
}

/// How a team plays: for the ring and against whoever is there, only against
/// enemies, or only sits in the ring and guards (on flat floors).
#[derive(Clone, Copy, Debug, PartialEq)]
enum Style {
    Both,
    Brawls,
    Sits,
}

fn sit(app: &mut App, me: Entity, all: &[Entity], arena: &ArenaDef) {
    let def = arena.zones.as_ref().unwrap();
    let here = at(app, me);
    let to = def.middle(zone(app).at) - here;
    let team = get::<Team>(app, me);
    let enemies = all
        .iter()
        .filter(|e| get::<Team>(app, **e) != team && !is_out(app, **e));
    let nearest = enemies
        .map(|e| at(app, *e) - here)
        .min_by(|a, b| a.length().total_cmp(&b.length()))
        .unwrap_or(to);
    let yaw = nearest.x.atan2(nearest.y);
    let inside = to.length() < def.radius - 0.5;
    let (way, b) = if inside && nearest.length() < 5.0 {
        (Vec2::ZERO, Buttons::GUARD)
    } else if to.length() > def.radius * 0.5 {
        (to.normalize(), Buttons::NONE)
    } else {
        (Vec2::ZERO, Buttons::NONE)
    };
    press(app, me, way, yaw, b);
}

/// A match between bots, the same fighters on both sides.
fn bot_match(
    arena: &ArenaDef,
    size: usize,
    seed: u64,
    styles: [Style; 2],
) -> (MatchState, Zone, Seen) {
    let robots = [robot(STRIKER), robot(VEX)];
    let ground = Ground::new(arena);
    let (mut app, f) = a_match(arena.clone(), &[size, size]);
    app.insert_resource(SimRng::new(seed));
    let style = |i: usize| styles[i / size];
    for (i, e) in f.iter().enumerate() {
        let kit = robots[(i % size + seed as usize) % 2].clone();
        let health = Health::full(kit.max_health);
        let all = (health, Meters::for_robot(&kit), Robot(kit));
        app.world_mut().entity_mut(*e).insert(all);
        if style(i) != Style::Sits {
            let brawls = style(i) == Style::Brawls;
            let mode = BotMode::Fight;
            let bot = Bot {
                mode,
                brawls,
                ..default()
            };
            app.world_mut().entity_mut(*e).insert(bot);
        }
    }
    let mut seen = Seen::default();
    let mut out = vec![None::<u32>; f.len()];
    let mut back = vec![None::<u32>; f.len()];
    let longest = rules().zone.fight_ticks as u32 + 200;
    for tick in 1..=longest {
        for (i, e) in f.iter().enumerate() {
            if style(i) == Style::Sits {
                sit(&mut app, *e, &f, arena);
            }
        }
        step(&mut app);
        let ring = arena.zones.as_ref().unwrap().middle(zone(&app).at);
        let radius = arena.zones.as_ref().unwrap().radius;
        let mut hits = app.world_mut().resource_mut::<Messages<HitLanded>>();
        for h in hits.drain() {
            let at = h.position.xz();
            seen.hits += 1;
            seen.at_ring += usize::from(at.distance(ring) < radius + 1.5);
            seen.sunken += usize::from(ground.floor_at(at) < 0.0);
            seen.near_wall += usize::from(!ground.has(at, 6.0));
        }
        let mut notes = app.world_mut().resource_mut::<Messages<CombatNote>>();
        notes.clear();
        let mut shocks = app.world_mut().resource_mut::<Messages<Shocked>>();
        for s in shocks.drain() {
            seen.shocks[if s.burns {
                2
            } else {
                usize::from(s.wall.is_none())
            }] += 1;
        }
        for (i, e) in f.iter().enumerate() {
            let now = is_out(&app, *e);
            seen.out += usize::from(now);
            if now && out[i].is_none() {
                seen.knockouts += 1;
                out[i] = Some(tick);
                let soon = back[i].is_some_and(|b| tick - b < 8 * SECOND);
                seen.again += usize::from(soon);
            } else if !now && out[i].take().is_some() {
                back[i] = Some(tick);
            }
        }
        seen.held += usize::from(zone(&app).holds.is_some());
        let score = points(&app);
        if seen.half.is_none() && score.iter().any(|p| p * 2 >= zone(&app).to_win as u32) {
            let most = *score.iter().max().unwrap();
            let team = score.iter().position(|p| *p == most).unwrap();
            seen.half = Some(Team(team as u8));
        }
        if state(&app).phase == Phase::Over {
            (seen.ticks, seen.points) = (tick, score);
            return (state(&app).clone(), zone(&app).clone(), seen);
        }
    }
    panic!("{} {size}v{size}, seed {seed}: no end", arena.id);
}

fn bots_finish(size: usize) {
    std::thread::scope(|s| {
        for arena in arenas() {
            s.spawn(move || {
                for seed in 1..=3 {
                    let (end, zone, seen) = bot_match(&arena, size, seed, [Style::Both; 2]);
                    let what = format!("{} {size}v{size} {seed}: {seen:?}", arena.id);
                    assert!(!end.winners().is_empty() && end.round == 1, "{what}");
                    let most = *seen.points.iter().max().unwrap();
                    assert!(end.time_up || most == zone.to_win as u32, "{what}");
                    assert!(most > 10, "they play for it: {what}");
                    assert!(seen.at_ring * 2 > seen.hits, "{what}");
                }
            });
        }
    });
}

#[test]
fn bots_finish_1v1() {
    bots_finish(1);
}

#[test]
fn bots_finish_2v2_and_3v3() {
    bots_finish(2);
    bots_finish(3);
}

#[test]
fn bots_finish_5v5() {
    bots_finish(5);
}

#[test]
fn the_same_seed_gives_the_same_match() {
    let orbit = ArenaDef::from_ron(ORBIT).unwrap();
    let play = |seed| bot_match(&orbit, 3, seed, [Style::Both; 2]);
    assert_eq!(play(42), play(42));
    assert!((43..46).any(|seed| play(seed).2 != play(42).2));
}

#[test]
fn whoever_forgets_the_ring_loses() {
    let orbit = ArenaDef::from_ron(ORBIT).unwrap();
    std::thread::scope(|s| {
        for size in [1, 3] {
            for other in [Style::Brawls, Style::Sits] {
                let orbit = &orbit;
                s.spawn(move || {
                    let win = |seed| {
                        // The side must not matter, so they change it.
                        let home = seed % 2 == 0;
                        let styles = [Style::Both, other];
                        let styles = if home { styles } else { [styles[1], styles[0]] };
                        let end = bot_match(orbit, size, seed, styles).0;
                        end.winners() == [if home { HOME } else { AWAY }]
                    };
                    let won = (1..=8).filter(|seed| win(*seed)).count();
                    assert!(won >= 5, "{size}v{size}: {won} of 8 against {other:?}");
                });
            }
        }
    });
}

/// How many matches of a table: N=40 for a quick look.
fn how_many() -> u64 {
    let n = std::env::var("N").ok().and_then(|n| n.parse().ok());
    n.unwrap_or(200)
}

/// Plays all of these on eight threads and prints a line for each.
fn table(jobs: Vec<(ArenaDef, usize, [Style; 2])>) {
    let next = std::sync::atomic::AtomicUsize::new(0);
    let lines = std::sync::Mutex::new(vec![String::new(); jobs.len()]);
    let work = || {
        while let Some((i, (arena, size, styles))) = {
            let i = next.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
            jobs.get(i).map(|job| (i, job))
        } {
            lines.lock().unwrap()[i] = one_line(arena, *size, *styles);
        }
    };
    std::thread::scope(|s| {
        for _ in 0..8 {
            s.spawn(work);
        }
    });
    for line in lines.into_inner().unwrap() {
        println!("{line}");
    }
}

fn one_line(arena: &ArenaDef, size: usize, styles: [Style; 2]) -> String {
    let n = how_many();
    let all: Vec<_> = (1..=n)
        .map(|seed| bot_match(arena, size, seed, styles))
        .collect();
    let count = |f: &dyn Fn(&(MatchState, Zone, Seen)) -> bool| all.iter().filter(|m| f(m)).count();
    let sum = |f: &dyn Fn(&Seen) -> usize| all.iter().map(|m| f(&m.2)).sum::<usize>();
    let (hits, ticks) = (sum(&|s| s.hits).max(1), sum(&|s| s.ticks as usize));
    let each = |x: usize| x as f32 / n as f32;
    let mut times: Vec<u32> = all.iter().map(|m| m.2.ticks / 60).collect();
    times.sort();
    let decided = count(&|m| m.2.half.is_some() && m.0.winners().len() == 1);
    let kept = count(&|m| m.2.half.is_some_and(|t| m.0.winners() == [t]));
    format!(
        "{:12} {size}v{size} {:?}: {n} matches, home won {}, away {}, drawn {}, by the clock {} | {} s ({} to {}), scoring {}% | ahead at half wins {}% | hits: ring {}%, wall {}%, sunken {}% | a match: wire {:.2}, floor {:.1}, fire {:.2}, out {:.1} a fighter, {}% of the time, {}% again within 8 s",
        arena.name,
        styles,
        count(&|m| m.0.winners() == [HOME]),
        count(&|m| m.0.winners() == [AWAY]),
        count(&|m| m.0.winners().len() > 1),
        count(&|m| m.0.time_up),
        ticks / 60 / n as usize,
        times[times.len() / 20],
        times[times.len() * 19 / 20],
        100 * sum(&|s| s.held) / ticks,
        100 * kept / decided.max(1),
        100 * sum(&|s| s.at_ring) / hits,
        100 * sum(&|s| s.near_wall) / hits,
        100 * sum(&|s| s.sunken) / hits,
        each(sum(&|s| s.shocks[0])),
        each(sum(&|s| s.shocks[1])),
        each(sum(&|s| s.shocks[2])),
        each(sum(&|s| s.knockouts)) / (size * 2) as f32,
        100 * sum(&|s| s.out) / ticks / (size * 2),
        100 * sum(&|s| s.again) / sum(&|s| s.knockouts).max(1),
    )
}

/// How long matches last in every arena and whether the side matters. A table, not a check:
/// cargo test --release -p sim --test zone table_of_bot_matches -- --ignored --nocapture
#[test]
#[ignore]
fn table_of_bot_matches() {
    let sizes = [1, 2, 3, 5];
    let each = |a: ArenaDef| sizes.map(|n| (a.clone(), n, [Style::Both; 2]));
    table(arenas().into_iter().flat_map(each).collect());
}

/// Whether playing for the ring pays: against bots that only fight, and against
/// some that only sit in it. Call it like the other table.
#[test]
#[ignore]
fn table_of_styles() {
    let mut jobs = Vec::new();
    for size in [1, 2, 3, 5] {
        for other in [Style::Brawls, Style::Sits] {
            for arena in arenas() {
                // Who sits finds no stairs.
                if arena.parts.is_empty() || other == Style::Brawls {
                    jobs.push((arena, size, [Style::Both, other]));
                }
            }
        }
    }
    table(jobs);
}
