//! Raised and sunken floor (DECISIONS #104): steps, stairs and edges, in every
//! arena file that has them and on single steps built here.

use std::sync::Arc;

use bevy::prelude::*;
use sim::Outline; // by name, because Bevy's UI has one too
use sim::bot::{Bot, BotMode};
use sim::ground::CLIMB;
use sim::*;

const BAY: &str = include_str!("../../../assets/arenas/practice_bay.ron");
const YARD: &str = include_str!("../../../assets/arenas/step_yard.ron");
const FOUNDRY: &str = include_str!("../../../assets/arenas/foundry.ron");
const RULES: &str = include_str!("../../../assets/rules/combat.ron");
const STRIKER: &str = include_str!("../../../assets/robots/striker.ron");
const VEX: &str = include_str!("../../../assets/robots/vex.ron");
/// Random stages on which several steps at once push somebody around: hard ones,
/// found among 2400 (1 to 2400 all pass).
const HARD_STAGES: [u64; 9] = [83, 144, 496, 521, 638, 711, 1208, 1507, 1623];
const TAU: f32 = std::f32::consts::TAU;
const PI: f32 = std::f32::consts::PI;

fn rules() -> MatchRules {
    let mut rules = MatchRules::from_ron(RULES).unwrap();
    rules.refill = false;
    rules
}

fn robots() -> [Arc<RobotDef>; 2] {
    [STRIKER, VEX].map(|text| Arc::new(RobotDef::load(text, &rules().archetypes).unwrap()))
}

/// Every arena file that is not flat.
fn files() -> Vec<ArenaDef> {
    let folder = format!("{}/../../assets/arenas", env!("CARGO_MANIFEST_DIR"));
    let mut all: Vec<ArenaDef> = std::fs::read_dir(folder)
        .unwrap()
        .map(|f| std::fs::read_to_string(f.unwrap().path()).unwrap())
        .map(|text| ArenaDef::from_ron(&text).unwrap())
        .filter(|arena| !arena.parts.is_empty())
        .collect();
    all.sort_by(|a, b| a.id.cmp(&b.id));
    assert!(!all.is_empty());
    all
}

fn part(at: (f32, f32), half: f32, height: f32, side: f32) -> PartDef {
    PartDef {
        at,
        half_extents: (half, half),
        outline: Outline::Square,
        height,
        stairs: vec![StairsDef {
            side,
            wide: 3.0,
            long: 3.0,
        }],
    }
}

/// Practice Bay, but large and with these parts.
fn bay_with(parts: Vec<PartDef>) -> ArenaDef {
    let mut arena = ArenaDef::from_ron(BAY).unwrap();
    arena.half_extents = (40.0, 40.0);
    arena.parts = parts;
    arena
}

/// The floor is this high from z = 0 on. Its stairs are far away.
fn with_step(height: f32) -> ArenaDef {
    bay_with(vec![part((0.0, 15.0), 15.0, height, 0.0)])
}

fn app(arena: &ArenaDef) -> App {
    let mut app = headless_app(arena.clone());
    app.insert_resource(rules());
    app
}

/// Standing on the floor, wherever that is there.
fn spawn(app: &mut App, slot: u8, robot: &Arc<RobotDef>, at: Vec2, yaw: f32) -> Entity {
    let height = Ground::new(&app.world().resource::<Arena>().0).floor_at(at);
    let at = Vec3::new(at.x, height, at.y);
    let bundle = fighter_bundle(PlayerSlot(slot), Team(slot), robot.clone(), at, yaw);
    let e = app.world_mut().spawn(bundle).id();
    app.world_mut().get_mut::<Body>(e).unwrap().grounded = true;
    e
}

fn input(app: &mut App, e: Entity, dir: Vec2, yaw: f32, b: Buttons) {
    let mut control = app.world_mut().get_mut::<ControlInput>(e).unwrap();
    control.set(PlayerInput::new(dir, yaw, b));
}

fn body(app: &App, e: Entity) -> Body {
    *app.world().get::<Body>(e).unwrap()
}

fn state(app: &App, e: Entity) -> FighterState {
    *app.world().get::<FighterState>(e).unwrap()
}

fn set_state(app: &mut App, e: Entity, state: FighterState) {
    *app.world_mut().get_mut::<FighterState>(e).unwrap() = state;
}

fn run(app: &mut App, ticks: u32) {
    for _ in 0..ticks {
        step(app);
    }
}

fn fights() -> Bot {
    Bot {
        mode: BotMode::Fight,
        ..default()
    }
}

fn hits(app: &mut App) -> Vec<HitLanded> {
    let mut messages = app.world_mut().resource_mut::<Messages<HitLanded>>();
    messages.drain().collect()
}

fn thrown(app: &mut App, e: Entity, velocity: Vec3) {
    let flying = FighterState::Launched {
        full: true,
        floaty: false,
    };
    app.world_mut()
        .entity_mut(e)
        .insert((flying, ComboTaken::default()));
    let mut body = app.world_mut().get_mut::<Body>(e).unwrap();
    body.velocity = velocity;
    body.grounded = false;
}

/// What has to be true of everybody on every tick, wherever they are.
fn check(ground: &Ground, robot: &RobotDef, before: &Body, now: &Body, what: &str) {
    let floor = ground.floor_at(now.position.xz());
    let (y, was) = (now.position.y, before.position.y);
    assert!(y >= floor - 1e-4, "{what}: in the floor, {now:?}");
    if now.grounded {
        assert!((y - floor).abs() < 1e-4, "{what}: hovers, {now:?}");
    }
    assert!(ground.has(now.position.xz(), robot.radius - 1e-3), "{what}");
    // Nobody is lifted onto a step.
    let highest = was.max(was + now.velocity.y.max(0.0) * DT) + CLIMB + 0.01;
    assert!(y <= highest, "{what}: {was} to {y}, {now:?}");
    // And nobody drops faster than they fall.
    let falls = -before.velocity.y.min(now.velocity.y).min(0.0) * DT;
    let lowest = was - falls - CLIMB - 0.02;
    assert!(y >= lowest, "{what}: {was} down to {y}, {now:?}");
}

/// A move of theirs, from its first tick.
fn attack(app: &mut App, e: Entity, r: &RobotDef, id: &str) {
    let state = FighterState::Attack {
        move_index: r.move_index(id).unwrap() as u8,
        frame: 1,
        hit_mask: 0,
        connected: false,
        chained: false,
        suspended: false,
        hit_frame: 0,
        struck: 0,
    };
    set_state(app, e, state);
}

fn blades(app: &mut App) -> Vec<Vec3> {
    let world = app.world_mut();
    let mut blades = world.query::<&Projectile>();
    blades.iter(world).map(|p| p.position).collect()
}

/// Stairs are as wide and as long as their file says, and round parts have no
/// gap behind them.
#[test]
fn stairs_lie_where_their_file_says() {
    let round = |height| PartDef {
        outline: Outline::Sides(24),
        ..part((0.0, 0.0), 5.0, height, 0.0)
    };
    let mut all = files();
    all.extend([1.0, -1.0].map(|height| bay_with(vec![round(height)])));
    for arena in all {
        let ground = Ground::new(&arena);
        for s in ground.parts.iter().flat_map(|p| &p.stairs) {
            let at = |down: f32, side: f32| {
                let across = s.down.perp() * side * s.wide;
                ground.floor_at(s.top + s.down * down + across)
            };
            let half = (s.high + s.low) / 2.0;
            for side in [-0.48, 0.0, 0.48] {
                assert!((at(s.long / 2.0, side) - half).abs() < 1e-3, "{s:?}");
                assert!((at(-0.02, side) - s.high).abs() < 1e-3, "{s:?}");
                assert!((at(s.long + 0.02, side) - s.low).abs() < 1e-3, "{s:?}");
            }
            for side in [-0.52, 0.52] {
                assert!((at(s.long / 2.0, side) - half).abs() > 0.2, "{s:?}");
            }
        }
    }
    // Beside the straight end of its stairs a round pit is not cut open.
    let pit = Ground::new(&bay_with(vec![round(-1.0)]));
    assert_eq!(pit.floor_at(Vec2::new(1.4, 4.9)), 0.0);
    let hill = Ground::new(&bay_with(vec![round(1.0)]));
    assert_eq!(hill.floor_at(Vec2::new(1.4, 4.9)), 1.0);
}

#[test]
fn stairs_take_you_up_and_down_on_your_feet() {
    for arena in files() {
        let ground = Ground::new(&arena);
        for (p, part) in ground.parts.iter().enumerate() {
            for (s, stairs) in part.stairs.iter().enumerate() {
                let foot = stairs.top + stairs.down * (stairs.long + 1.0);
                let top = stairs.top - stairs.down;
                assert!((ground.floor_at(top) - stairs.high).abs() < 1e-4);
                assert!((ground.floor_at(foot) - stairs.low).abs() < 1e-4);
                for r in robots() {
                    for (from, to) in [(foot, top), (top, foot)] {
                        let what = format!("{} part {p} stairs {s} {}", arena.id, r.name);
                        let mut app = app(&arena);
                        let e = spawn(&mut app, 0, &r, from, 0.0);
                        let way = (to - from).normalize();
                        let yaw = way.x.atan2(way.y);
                        app.world_mut().get_mut::<Body>(e).unwrap().facing = yaw;
                        input(&mut app, e, way, yaw, Buttons::NONE);
                        let ticks = from.distance(to) / r.walk_speed / DT;
                        let mut before = body(&app, e);
                        for _ in 0..ticks.round() as u32 {
                            step(&mut app);
                            let now = body(&app, e);
                            assert!(now.grounded, "{what}: {now:?}");
                            check(&ground, &r, &before, &now, &what);
                            before = now;
                        }
                        // Stairs are as fast as the flat floor.
                        let left = before.position.xz().distance(to);
                        assert!(left < 0.1, "{what}: {left} m short");
                    }
                }
            }
        }
    }
}

#[test]
fn a_step_stops_you_and_a_jump_takes_you_up() {
    for r in robots() {
        for height in [0.6, 1.2] {
            let mut app = app(&with_step(height));
            let e = spawn(&mut app, 0, &r, Vec2::new(0.0, -2.0), 0.0);
            input(&mut app, e, Vec2::Y, 0.0, Buttons::NONE);
            run(&mut app, 60);
            let at = body(&app, e).position;
            assert!((at.z + r.radius).abs() < 1e-3, "{at}");
            assert_eq!(at.y, 0.0);
            // Neither does a dodge, but a jump does, from right in front of it.
            input(&mut app, e, Vec2::Y, 0.0, Buttons::DODGE);
            run(&mut app, 30);
            assert_eq!(body(&app, e).position.y, 0.0);
            input(&mut app, e, Vec2::Y, 0.0, Buttons::JUMP);
            run(&mut app, 60);
            let up = body(&app, e);
            assert!(up.grounded && up.position.y == height, "{up:?}");
            assert!(up.position.z > 1.0, "{up:?}");
        }
    }
}

/// Along a step you slide on, as along a wall, and round its corners.
#[test]
fn a_step_does_not_hold_you() {
    for r in robots() {
        let mut app = app(&bay_with(vec![part((0.0, 5.0), 5.0, 1.0, 0.0)]));
        let e = spawn(&mut app, 0, &r, Vec2::new(0.0, -r.radius), 0.0);
        let way = Vec2::ONE.normalize();
        input(&mut app, e, way, PI / 4.0, Buttons::NONE);
        run(&mut app, 60);
        let gone = body(&app, e).position.x;
        let along = r.walk_speed * way.x;
        assert!((gone - along).abs() < 0.1, "{gone} of {along}");
        run(&mut app, 60);
        let at = body(&app, e).position;
        assert!(at.x > 5.5 && at.z > 0.5 && at.y == 0.0, "{at}");
        // Off a slanted way too, and away from it at full speed at once.
        input(&mut app, e, Vec2::NEG_X, 0.0, Buttons::NONE);
        run(&mut app, 60);
        let from = body(&app, e).position;
        assert!((from.x - 5.0 - r.radius).abs() < 1e-3, "{from}");
        input(&mut app, e, Vec2::X, PI / 2.0, Buttons::NONE);
        run(&mut app, 30);
        let gone = body(&app, e).position.x - from.x;
        assert!(gone > r.walk_speed * 0.45, "{gone}");
    }
}

/// What the fighter does at an edge 1.2 m high, one metre in front of it or
/// less, until they stand still again: do they end down there?
fn goes_over(r: &Arc<RobotDef>, far: f32, press: Buttons, ticks: i32, stick: Vec2) -> (bool, i32) {
    let arena = with_step(-1.2);
    let ground = Ground::new(&arena);
    let mut app = app(&arena);
    let e = spawn(&mut app, 0, r, Vec2::new(0.0, -far), 0.0);
    let health = |app: &App| {
        let entity = app.world().entity(e);
        entity.get::<Health>().unwrap().current + entity.get::<Meters>().unwrap().armor as i32
    };
    let full = health(&app);
    let mut before = body(&app, e);
    for t in 0..120 {
        let press = if t < ticks { press } else { Buttons::NONE };
        let acting = t < 5 || !matches!(state(&app, e), FighterState::Free);
        let stick = if acting { stick } else { Vec2::ZERO };
        input(&mut app, e, stick, 0.0, press);
        step(&mut app);
        let now = body(&app, e);
        check(&ground, r, &before, &now, &format!("{} {press:?}", r.name));
        before = now;
    }
    assert!(before.grounded);
    (before.position.y < -1.0, full - health(&app))
}

#[test]
fn attacks_and_guard_stop_at_an_edge_and_the_rest_goes_over() {
    use Buttons as B;
    let [striker, vex] = robots();
    for r in [&striker, &vex] {
        for far in [0.1, 0.5, 1.0] {
            // Every strike and skill, tapped and held, and guard.
            for press in [
                B::LIGHT,
                B::HEAVY,
                B::SKILL2,
                B::SKILL3,
                B::SKILL4,
                B::GUARD,
            ] {
                for ticks in [1, 35] {
                    let over = goes_over(r, far, press, ticks, Vec2::ZERO);
                    assert_eq!(over, (false, 0), "{} {press:?} from {far}", r.name);
                }
            }
            // The way down costs nothing.
            for press in [B::NONE, B::DODGE] {
                let mut app = app(&with_step(-1.2));
                let e = spawn(&mut app, 0, r, Vec2::new(0.0, -far), 0.0);
                input(&mut app, e, Vec2::Y, 0.0, press);
                run(&mut app, 40);
                let (now, health) = (body(&app, e), app.world().get::<Health>(e).unwrap());
                assert!(now.grounded && now.position.y == -1.2, "{now:?}");
                assert_eq!(health.current, r.max_health);
            }
        }
    }
    // His Q stays up too. The held one is a leap and her Q a dash: they go over.
    assert!(!goes_over(&striker, 0.5, B::SKILL1, 1, Vec2::ZERO).0);
    assert!(goes_over(&striker, 0.5, B::SKILL1, 35, Vec2::ZERO).0);
    assert!(goes_over(&vex, 0.5, B::SKILL1, 1, Vec2::Y).0);
}

/// Whoever stands with one foot over the edge already can still turn round and
/// walk back, and isn't moved by their own strikes.
#[test]
fn right_at_the_edge_you_can_still_move() {
    for r in robots() {
        let mut app = app(&with_step(-1.2));
        let e = spawn(&mut app, 0, &r, Vec2::new(0.0, -0.01), 0.0);
        input(&mut app, e, Vec2::ZERO, 0.0, Buttons::LIGHT);
        run(&mut app, 10);
        let at = body(&app, e).position;
        assert!(at.z <= 0.0 && at.z > -0.02 && at.y == 0.0, "{at}");
        run(&mut app, 60);
        input(&mut app, e, Vec2::NEG_Y, 0.0, Buttons::NONE);
        run(&mut app, 30);
        assert!(body(&app, e).position.z < -1.0);
    }
}

/// Her dash goes over an edge and lands as far away as on a flat floor.
#[test]
fn a_dash_goes_over_an_edge_as_far_as_on_the_flat() {
    let vex = &robots()[1];
    let ends = |arena: &ArenaDef| {
        let mut app = app(arena);
        let e = spawn(&mut app, 0, vex, Vec2::new(0.0, -0.7), 0.0);
        input(&mut app, e, Vec2::Y, 0.0, Buttons::SKILL1);
        step(&mut app);
        input(&mut app, e, Vec2::ZERO, 0.0, Buttons::NONE);
        run(&mut app, 60);
        body(&app, e).position
    };
    let (flat, over) = (ends(&bay_with(Vec::new())), ends(&with_step(-1.2)));
    assert!(flat.z > 1.5, "{flat}");
    assert!((over.z - flat.z).abs() < 0.3, "{over}, flat {flat}");
    assert_eq!(over.y, -1.2);
}

/// Somebody runs into them from behind. Whoever guards, charges or strikes at an
/// edge stays up there, and nobody is pushed into a step.
#[test]
fn pushed_at_an_edge_they_stay_up_only_if_they_hold_on() {
    use Buttons as B;
    for r in robots() {
        for (press, stays) in [
            (B::GUARD, true),
            (B::HEAVY, true),
            (B::LIGHT, true),
            (B::NONE, false),
        ] {
            let arena = with_step(-1.2);
            let ground = Ground::new(&arena);
            let mut app = app(&arena);
            let e = spawn(&mut app, 0, &r, Vec2::new(0.0, -0.3), 0.0);
            let other = spawn(&mut app, 1, &r, Vec2::new(0.0, -2.0), 0.0);
            let mut before = body(&app, e);
            for t in 0..60 {
                // Light again and again, the others held. Heavy strikes by
                // itself in the end.
                let press = if press == B::LIGHT && t % 2 == 1 {
                    B::NONE
                } else {
                    press
                };
                input(&mut app, e, Vec2::ZERO, 0.0, press);
                input(&mut app, other, Vec2::Y, 0.0, B::NONE);
                step(&mut app);
                let now = body(&app, e);
                check(&ground, &r, &before, &now, "pushed");
                before = now;
            }
            let up = before.position.y == 0.0;
            assert_eq!(up, stays, "{} {press:?}: {before:?}", r.name);
        }
        // Against a step they stand still, however many push.
        let mut app = app(&with_step(1.2));
        let e = spawn(&mut app, 0, &r, Vec2::new(0.0, -r.radius), PI);
        let others = [-0.4, 0.4].map(|x| {
            let i = 1 + u8::from(x > 0.0);
            spawn(&mut app, i, &r, Vec2::new(x, -2.0), 0.0)
        });
        for _ in 0..60 {
            for other in others {
                input(&mut app, other, Vec2::Y, 0.0, B::NONE);
            }
            step(&mut app);
            let z = body(&app, e).position.z;
            assert!(z <= -r.radius + 1e-3, "{} is {z} into it", r.name);
        }
    }
}

/// At every corner, whichever way they go: strikes and guard never leave the
/// platform, running and dodging never gets anybody into it.
#[test]
fn corners_hold_too() {
    use Buttons as B;
    let round = PartDef {
        outline: Outline::Sides(8),
        ..part((0.0, 0.0), 3.0, 1.2, 0.0)
    };
    for shape in [part((0.0, 0.0), 3.0, 1.2, 0.0), round] {
        let arena = bay_with(vec![shape]);
        let ground = Ground::new(&arena);
        let corners = ground.parts[0].corners();
        for (r, i) in robots().iter().flat_map(|r| (0..16).map(move |i| (r, i))) {
            let way = Vec2::from_angle(TAU * i as f32 / 16.0);
            let yaw = way.x.atan2(way.y);
            // Two of the corners, and where the stairs begin.
            let stairs = ground.parts[0].stairs[0].corners();
            for corner in [corners[0], corners[1], stairs[0], stairs[3]] {
                let out = corner.normalize();
                for (far, press) in [
                    (-0.2, B::LIGHT),
                    (-0.6, B::HEAVY),
                    (-0.4, B::SKILL2),
                    (1.0, B::NONE),
                    (1.4, B::DODGE),
                    (1.4, B::SKILL4),
                ] {
                    let mut app = app(&arena);
                    let e = spawn(&mut app, 0, r, corner + out * far, yaw);
                    let (mut before, start) = (body(&app, e), ground.floor_at(corner + out * far));
                    for t in 0..70 {
                        let tap = press != B::LIGHT || t % 2 == 0;
                        let stick = if far > 0.0 { way } else { Vec2::ZERO };
                        input(&mut app, e, stick, yaw, if tap { press } else { B::NONE });
                        step(&mut app);
                        let now = body(&app, e);
                        let what = format!("{} {press:?} at {corner} to {way}", r.name);
                        check(&ground, r, &before, &now, &what);
                        assert!(far > 0.0 || start < 1.2 || now.grounded, "{what}");
                        before = now;
                    }
                }
            }
        }
    }
}

/// Any stage, with parts across each other too, and eight fighters who press
/// anything: nobody gets into a step or is lifted onto one, and whoever holds on
/// at an edge stays up. Only his held Q is a leap.
#[test]
fn on_any_stage_whatever_they_press() {
    use Buttons as B;
    const PRESSES: [Buttons; 11] = [
        B::NONE,
        B::NONE,
        B::LIGHT,
        B::HEAVY,
        B::GUARD,
        B::DODGE,
        B::JUMP,
        B::SKILL1,
        B::SKILL2,
        B::SKILL3,
        B::SKILL4,
    ];
    let robots = robots();
    let mut drops = 0;
    for seed in (1..=20).chain(HARD_STAGES) {
        let mut dice = SimRng::new(seed);
        let mut arena = bay_with(Vec::new());
        arena.half_extents = (14.0, 14.0);
        while arena.parts.len() < 3 {
            // The stairs end more than a body before the walls.
            let mut metres =
                |from: f32, to: f32| from + (to - from) * dice.below(1000) as f32 / 999.0;
            let (at, wide) = ((metres(-6.0, 6.0), metres(-6.0, 6.0)), metres(1.5, 3.0));
            let (x, z) = (metres(2.5, 4.2), metres(2.5, 4.2));
            let sides = [4, 6, 8, 12, 24][dice.below(5) as usize];
            let round = dice.below(2) == 0;
            arena.parts.push(PartDef {
                at,
                half_extents: (x, if round { x } else { z }),
                outline: if round {
                    Outline::Sides(sides)
                } else {
                    Outline::Square
                },
                height: [-1.2, -0.9, 0.6, 0.9, 1.2][dice.below(5) as usize],
                stairs: vec![StairsDef {
                    side: if round {
                        0.0
                    } else {
                        90.0 * dice.below(4) as f32
                    },
                    wide,
                    long: 2.4,
                }],
            });
            if ArenaDef::from_ron(&ron::to_string(&arena).unwrap()).is_err() {
                arena.parts.pop();
            }
        }
        let ground = Ground::new(&arena);
        let mut app = app(&arena);
        app.world_mut().resource_mut::<MatchRules>().refill = true;
        let all: Vec<(Entity, &Arc<RobotDef>)> = (0..8u8)
            .map(|i| {
                let at = Vec2::new(-11.9 + 3.4 * i as f32, [-13.2, 13.2][i as usize % 2]);
                let r = &robots[dice.below(2) as usize];
                (spawn(&mut app, i, r, at, 0.0), r)
            })
            .collect();
        let mut plans = [(0, PlayerInput::default()); 8];
        let mut before: Vec<_> = all
            .iter()
            .map(|(e, _)| (body(&app, *e), state(&app, *e)))
            .collect();
        for _ in 0..900 {
            for ((e, _), (left, plan)) in all.iter().zip(&mut plans) {
                if *left == 0 {
                    *left = 5 + dice.below(40);
                    let mut turn = || dice.below(1000) as f32 / 1000.0 * TAU;
                    let (way, yaw) = (Vec2::from_angle(turn()), turn());
                    let way = if dice.below(5) == 0 { Vec2::ZERO } else { way };
                    *plan = PlayerInput::new(way, yaw, PRESSES[dice.below(11) as usize]);
                }
                *left -= 1;
                app.world_mut()
                    .get_mut::<ControlInput>(*e)
                    .unwrap()
                    .set(*plan);
            }
            step(&mut app);
            for ((e, r), (was, then)) in all.iter().zip(&mut before) {
                let (now, does) = (body(&app, *e), state(&app, *e));
                let what = format!("stage {seed}, {} {does:?}", r.name);
                if !matches!(does, FighterState::Pursuit { .. }) {
                    check(&ground, r, was, &now, &what);
                }
                let holds = |s: &FighterState| match s.current_move(r) {
                    Some((m, _)) => !m.dash && m.id != "rising_spin",
                    None => s.is_guarding() || matches!(s, FighterState::Charging { .. }),
                };
                let falls = was.grounded && !now.grounded;
                assert!(!falls || !holds(then) || !holds(&does), "{what} falls");
                drops += u32::from(falls);
                (*was, *then) = (now, does);
            }
        }
    }
    assert!(drops > 200, "{drops}");
}

/// The leap after somebody who was launched goes over every step.
#[test]
fn the_leap_after_somebody_goes_up_a_step() {
    let striker = &robots()[0];
    let mut app = app(&with_step(1.2));
    let a = spawn(&mut app, 0, striker, Vec2::new(0.0, -3.0), 0.0);
    let d = spawn(&mut app, 1, striker, Vec2::new(0.0, 2.0), PI);
    app.world_mut().get_mut::<Body>(d).unwrap().position.y = 2.6;
    thrown(&mut app, d, Vec3::Y * 4.0);
    let target = PlayerSlot(1);
    set_state(&mut app, a, FighterState::Pursuit { frame: 1, target });
    run(&mut app, 24);
    let (a, d) = (body(&app, a).position, body(&app, d).position);
    assert!(a.distance(d) < 1.8, "{a} to {d}");
}

/// Struck over an edge: they fall and are still stunned, which is no juggle.
#[test]
fn whoever_is_struck_over_an_edge_can_be_struck_again() {
    let [striker, vex] = robots();
    for r in [&striker, &vex] {
        let mut app = app(&with_step(-1.2));
        let a = spawn(&mut app, 0, r, Vec2::new(0.0, -1.65), 0.0);
        let d = spawn(&mut app, 1, &striker, Vec2::new(0.0, -0.15), PI);
        input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
        let mut landed = Vec::new();
        for t in 0..90 {
            let press = [Buttons::LIGHT, Buttons::NONE][t % 2];
            input(&mut app, a, Vec2::ZERO, 0.0, press);
            step(&mut app);
            landed.extend(hits(&mut app));
            // The first three only stun, also while they fall.
            let now = state(&app, d);
            let flies = matches!(now, FighterState::Launched { .. });
            assert!(landed.len() > 3 || !flies, "{now:?}");
        }
        assert_eq!(body(&app, d).position.y, -1.2);
        assert!(landed[2].combo_hits == 3, "{landed:?}");
        assert_eq!(body(&app, a).position.y, 0.0);
    }
    // They come down as far away as the blow throws them on a flat floor.
    let gone = |arena: &ArenaDef, push: f32| {
        let mut app = app(arena);
        let d = spawn(&mut app, 0, &striker, Vec2::new(0.0, -0.15), PI);
        set_state(&mut app, d, FighterState::HitStun { remaining: 40 });
        app.world_mut().get_mut::<Body>(d).unwrap().velocity.z = push;
        run(&mut app, 45);
        body(&app, d).position
    };
    for push in [5.0, 8.0] {
        let (flat, over) = (
            gone(&bay_with(Vec::new()), push),
            gone(&with_step(-1.2), push),
        );
        assert!(flat.z > 0.1 && over.y == -1.2, "{flat}, {over}");
        // Or just clear of the edge.
        let want = flat.z.max(striker.radius);
        assert!((over.z - want).abs() < 0.02, "{over}, flat {flat}");
    }
}

/// Up and down a step the first strike of both still reaches.
#[test]
fn strikes_reach_up_and_down_a_step() {
    for r in robots() {
        for height in [-1.2, -0.6, 0.6, 1.2] {
            for (press, name) in [(Buttons::LIGHT, "L"), (Buttons::HEAVY, "R")] {
                let mut app = app(&with_step(height));
                let a = spawn(&mut app, 0, &r, Vec2::new(0.0, -r.radius), 0.0);
                let d = spawn(&mut app, 1, &r, Vec2::new(0.0, r.radius + 0.1), PI);
                input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
                input(&mut app, a, Vec2::ZERO, 0.0, press);
                step(&mut app);
                input(&mut app, a, Vec2::ZERO, 0.0, Buttons::NONE);
                run(&mut app, 30);
                assert_eq!(hits(&mut app).len(), 1, "{} {name}, {height} m", r.name);
            }
        }
    }
    // But not any height: from the deepest pit nobody reaches the highest step.
    for (floor, lands) in [(0.6, true), (-1.2, false)] {
        let striker = &robots()[0];
        let mut parts = vec![part((0.0, 15.0), 15.0, 1.2, 0.0)];
        parts.push(part((0.0, -15.0), 15.0, floor, 180.0));
        let mut app = app(&bay_with(parts));
        let a = spawn(&mut app, 0, striker, Vec2::new(0.0, -striker.radius), 0.0);
        spawn(
            &mut app,
            1,
            striker,
            Vec2::new(0.0, striker.radius + 0.1),
            PI,
        );
        attack(&mut app, a, striker, "sweep");
        run(&mut app, 30);
        assert_eq!(hits(&mut app).len() == 1, lands, "from {floor} m");
    }
}

/// Strikes in the air know no step: what counts is how high the two are.
#[test]
fn strikes_in_the_air_reach_as_far_as_on_the_flat() {
    let striker = &robots()[0];
    let lands = |arena: &ArenaDef, up: f32| {
        let mut app = app(arena);
        let a = spawn(&mut app, 0, striker, Vec2::new(0.0, -0.5), 0.0);
        let d = spawn(&mut app, 1, striker, Vec2::new(0.0, 0.7), PI);
        let floor = body(&app, d).position.y;
        let mut b = app.world_mut().get_mut::<Body>(a).unwrap();
        b.position.y = floor + up;
        b.grounded = false;
        attack(&mut app, a, striker, "air1");
        run(&mut app, 12);
        !hits(&mut app).is_empty()
    };
    let mut both = [false; 2];
    for i in 0..30 {
        let up = 1.0 + i as f32 * 0.1;
        let flat = lands(&bay_with(Vec::new()), up);
        assert_eq!(lands(&with_step(-0.6), up), flat, "{up} m above them");
        both[usize::from(flat)] = true;
    }
    assert_eq!(both, [true, true], "some land and some don't");
}

#[test]
fn thrown_against_a_step_you_bounce_off_it_once() {
    let rules = rules();
    for r in robots() {
        // Low and fast, so they are still below the edge when they get there.
        let mut arena = with_step(1.2);
        arena.wire = Some(WireDef {
            damage: 90,
            hold: 24,
        });
        let mut app = app(&arena);
        let e = spawn(&mut app, 0, &r, Vec2::new(0.0, -2.0), 0.0);
        thrown(&mut app, e, Vec3::new(1.0, 3.0, 10.0));
        let combo = |app: &App| *app.world().get::<ComboTaken>(e).unwrap();
        for _ in 0..30 {
            step(&mut app);
            if combo(&app).wall_bounced {
                break;
            }
        }
        let now = body(&app, e);
        let back = 10.0 * rules.wall_bounce_keep;
        assert!(combo(&app).wall_bounced, "{now:?}");
        assert!((now.velocity.z + back).abs() < 0.2, "{now:?}");
        assert!((now.velocity.x - 1.0).abs() < 0.1, "{now:?}");
        assert_eq!(now.velocity.y, rules.wall_bounce_lift);
        // A step has no wire on it.
        assert!(!combo(&app).hit_wall);
        run(&mut app, 3);
        assert!(body(&app, e).velocity.z < -1.0, "goes on, without hanging");
        // The second time it only stops them.
        let mut body_mut = app.world_mut().get_mut::<Body>(e).unwrap();
        body_mut.velocity = Vec3::new(0.0, 0.0, 10.0);
        run(&mut app, 20);
        let now = body(&app, e);
        assert!(now.position.z <= -r.radius + 1e-3, "{now:?}");
        assert!(now.velocity.z.abs() < 0.1, "{now:?}");
    }
    // High enough they land on it, too slow they slide down beside it.
    for (up, speed, high) in [(8.0, 8.0, true), (2.0, 3.0, false)] {
        let mut app = app(&with_step(1.2));
        let e = spawn(&mut app, 0, &robots()[0], Vec2::new(0.0, -2.0), 0.0);
        thrown(&mut app, e, Vec3::new(0.0, up, speed));
        run(&mut app, 60);
        assert!(!app.world().get::<ComboTaken>(e).unwrap().wall_bounced);
        assert_eq!(body(&app, e).position.y, if high { 1.2 } else { 0.0 });
    }
}

/// Also whoever stands right before it, with the one who throws them so close
/// that they bump into each other (arenas.rs does the same at the walls).
#[test]
fn whoever_stands_before_a_step_is_thrown_against_it_too() {
    for r in robots() {
        for (gap, room) in [(0.0, 1.2), (0.0, 1.9), (0.3, 1.2), (0.3, 1.9)] {
            let mut app = app(&with_step(1.2));
            let z = -r.radius - gap;
            let a = spawn(&mut app, 0, &r, Vec2::new(0.0, z - room), 0.0);
            let e = spawn(&mut app, 1, &r, Vec2::new(0.0, z), PI);
            let mut bounced = false;
            for tick in 0..90 {
                let held = if tick < 40 {
                    Buttons::HEAVY
                } else {
                    Buttons::NONE
                };
                input(&mut app, a, Vec2::ZERO, 0.0, held);
                step(&mut app);
                bounced |= app.world().get::<ComboTaken>(e).unwrap().wall_bounced;
            }
            assert!(bounced, "{}, {gap} m before it, from {room} m", r.id);
        }
    }
}

/// Coming down on an edge with half the body they are eased off or land on it,
/// never pulled aside at once.
#[test]
fn nobody_jumps_aside_when_they_land_at_an_edge() {
    let r = &robots()[0];
    for height in [0.6, 1.2] {
        let arena = with_step(height);
        let ground = Ground::new(&arena);
        for i in 0..40 {
            let z = -1.0 + i as f32 * 0.05;
            let mut app = app(&arena);
            let e = spawn(&mut app, 0, r, Vec2::new(0.0, z), 0.0);
            let mut b = app.world_mut().get_mut::<Body>(e).unwrap();
            b.position.y = height + 1.0;
            b.prev_position = b.position;
            b.grounded = false;
            let mut before = body(&app, e);
            for _ in 0..60 {
                step(&mut app);
                let now = body(&app, e);
                let aside = (now.position.z - before.position.z).abs();
                assert!(aside < 0.11, "{z}: {aside} m in one tick");
                check(&ground, r, &before, &now, "falls at an edge");
                before = now;
            }
            // On the step, or clear of it.
            let clear = -before.position.z - r.radius;
            let on = before.position.y == height;
            assert!(before.grounded && (on || clear > -1e-3), "{z}: {before:?}");
        }
    }
}

#[test]
fn a_flying_blade_ends_at_a_step_and_flies_over_a_pit() {
    let striker = &robots()[0];
    for (height, reaches) in [(1.2, false), (0.6, true), (-1.2, true)] {
        let mut app = app(&with_step(height));
        let a = spawn(&mut app, 0, striker, Vec2::new(0.0, -3.0), 0.0);
        input(&mut app, a, Vec2::ZERO, 0.0, Buttons::SKILL3);
        step(&mut app);
        input(&mut app, a, Vec2::ZERO, 0.0, Buttons::NONE);
        let mut far = f32::NEG_INFINITY;
        for _ in 0..60 {
            step(&mut app);
            let world = app.world_mut();
            for p in world.query::<&Projectile>().iter(world) {
                far = far.max(p.position.z);
            }
        }
        // It flies 1.3 m up and is as large as 0.6 m each way.
        assert_eq!(far > 5.0, reaches, "{height} m: {far}");
        assert!(reaches || far < 0.5, "{far}");
    }
    let shoots = |arena: &ArenaDef, from: Vec3, id: &str| {
        let mut app = app(arena);
        let a = spawn(&mut app, 0, striker, from.xz(), 0.0);
        let mut b = app.world_mut().get_mut::<Body>(a).unwrap();
        (b.position, b.grounded) = (from, false);
        attack(&mut app, a, striker, id);
        let mut all = Vec::new();
        for _ in 0..60 {
            step(&mut app);
            all.extend(blades(&mut app));
        }
        all
    };
    // Down from the air it ends in the floor, wherever that is.
    for height in [-1.2, 0.0, 1.2] {
        let arena = with_step(if height == 0.0 { 1.0 } else { height });
        let z = if height == 0.0 { -15.0 } else { 1.0 };
        let all = shoots(&arena, Vec3::new(0.0, height + 1.5, z), "sonic_blade_air");
        let lowest = all.iter().map(|p| p.y).fold(f32::INFINITY, f32::min);
        assert!((lowest - height).abs() < 0.3, "{height} m: {lowest}");
    }
    // Up the stairs it flies on, over the platform.
    let up = bay_with(vec![part((0.0, 15.0), 15.0, 1.2, 180.0)]);
    let all = shoots(&up, Vec3::new(0.0, 0.0, -5.0), "sonic_blade");
    let far = all.iter().map(|p| p.z).fold(f32::NEG_INFINITY, f32::max);
    assert!(far > 3.0, "{far}");
}

#[test]
fn a_floor_roll_goes_along_a_step_behind_you() {
    for r in robots() {
        for far in [0.0, 1.0] {
            let mut app = app(&with_step(1.0));
            let at = Vec2::new(0.0, -r.radius - far);
            let e = spawn(&mut app, 0, &r, at, PI);
            // The enemy stands in front, a little to one side.
            let foe = spawn(&mut app, 1, &r, at + Vec2::new(0.4, -1.5), 0.0);
            input(&mut app, foe, Vec2::ZERO, 0.0, Buttons::NONE);
            let lying = FighterState::Knockdown {
                remaining: 40,
                lying: 15,
            };
            set_state(&mut app, e, lying);
            input(&mut app, e, Vec2::ZERO, PI, Buttons::DODGE);
            run(&mut app, 30);
            let gone = body(&app, e).position.xz() - at;
            assert!(gone.x < -3.8, "{} from {far}: {gone}", r.name);
            assert!(gone.y.abs() < 0.01, "{gone}");
        }
        // With room enough before the step it is straight back, and with an
        // edge that drops it goes over.
        for (height, far) in [(1.0, 4.5), (-1.0, 1.0)] {
            let mut app = app(&with_step(height));
            let at = Vec2::new(0.0, -r.radius - far);
            let e = spawn(&mut app, 0, &r, at, PI);
            spawn(&mut app, 1, &r, at + Vec2::new(0.0, -1.5), 0.0);
            let lying = FighterState::Knockdown {
                remaining: 40,
                lying: 15,
            };
            set_state(&mut app, e, lying);
            input(&mut app, e, Vec2::ZERO, PI, Buttons::DODGE);
            run(&mut app, 45);
            let now = body(&app, e).position;
            assert!(now.z - at.y > 3.8, "{} {height}: {now}", r.name);
            assert_eq!(now.y, height.min(0.0));
        }
    }
}

/// Ten bots fight in it for a while: nobody is ever in a floor, a step or a
/// wall, hovers, or is lifted up.
#[test]
fn ten_fighters_never_get_into_a_step() {
    for arena in files() {
        let ground = Ground::new(&arena);
        let half = Vec2::from(arena.half_extents) - 1.0;
        let mut levels = std::collections::BTreeMap::new();
        for seed in 1..=6u64 {
            let mut app = app(&arena);
            app.insert_resource(SimRng::new(seed));
            let robots = robots();
            let all: Vec<Entity> = (0..10u8)
                .map(|i| {
                    // Spread out, and none of them inside a step.
                    let turn = (i as f32 + seed as f32 * 0.37) / 10.0 * TAU;
                    let at = Vec2::from_angle(turn) * half * [0.35, 0.8][i as usize % 2];
                    let e = spawn(&mut app, i, &robots[i as usize % 2], at, 0.0);
                    app.world_mut()
                        .entity_mut(e)
                        .insert((Team(i % 2), fights()));
                    e
                })
                .collect();
            run(&mut app, 30); // out of the way of the steps they started in
            let mut before: Vec<Body> = all.iter().map(|e| body(&app, *e)).collect();
            for _ in 0..1800 {
                step(&mut app);
                for (i, e) in all.iter().enumerate() {
                    let now = body(&app, *e);
                    let what = format!("{} seed {seed} {i} {:?}", arena.id, state(&app, *e));
                    // The leap after a launch goes up at any speed.
                    if !matches!(state(&app, *e), FighterState::Pursuit { .. }) {
                        check(&ground, &robots[i % 2], &before[i], &now, &what);
                    }
                    if now.grounded {
                        let level = (now.position.y * 10.0).round() as i32;
                        *levels.entry(level).or_insert(0u32) += 1;
                    }
                    before[i] = now;
                }
            }
        }
        // They really were everywhere.
        println!("{}: {levels:?}", arena.id);
        for part in &ground.parts {
            let level = (part.height * 10.0).round() as i32;
            assert!(levels.get(&level).is_some_and(|n| *n > 60), "{level}");
        }
    }
}

/// From every level of every arena a bot gets to somebody on every other one,
/// and a stair is used where it is the shorter way.
#[test]
fn bots_find_their_way_up_and_down() {
    let mut jumps = 0;
    let mut stairs = 0;
    for arena in files() {
        let ground = Ground::new(&arena);
        let mut places: Vec<Vec2> = ground.parts.iter().map(|p| p.middle).collect();
        places.extend(arena.spawns.iter().map(|s| s.position().xz()));
        for r in robots() {
            for from in &places {
                for to in &places {
                    if from.distance(*to) < 3.0 {
                        continue;
                    }
                    let mut app = app(&arena);
                    let bot = spawn(&mut app, 0, &r, *from, 0.0);
                    app.world_mut().entity_mut(bot).insert(fights());
                    let foe = spawn(&mut app, 1, &r, *to, 0.0);
                    let limit = (from.distance(*to) / r.walk_speed * 60.0 * 1.6) as u32 + 120;
                    let there = |app: &App| {
                        let way = body(app, foe).position - body(app, bot).position;
                        way.xz().length() < 2.0
                    };
                    let mut took = 0;
                    while !there(&app) {
                        let before = body(&app, bot);
                        step(&mut app);
                        let now = body(&app, bot);
                        jumps += u32::from(now.velocity.y > 5.0 && before.velocity.y <= 0.0);
                        let climbs = now.grounded && now.position.y > before.position.y;
                        stairs += u32::from(climbs);
                        took += 1;
                        let hint = format!("{} {} {from} to {to}", arena.id, r.name);
                        assert!(took < limit, "{hint}: is at {}", now.position);
                    }
                }
            }
        }
    }
    println!("{jumps} jumps, {stairs} ticks up a stair");
    assert!(
        jumps > 10 && stairs > 100,
        "{jumps} jumps, {stairs} on stairs"
    );
}

/// Stairs close by they walk up. Without any they jump, right before the step.
#[test]
fn bots_take_stairs_close_by_and_else_jump_right_at_the_step() {
    for r in robots() {
        let beside = bay_with(vec![part((0.0, 10.0), 10.0, 1.2, 180.0)]);
        for (arena, x, on_foot) in [(beside, 3.0, true), (with_step(1.2), 0.0, false)] {
            let mut app = app(&arena);
            let bot = spawn(&mut app, 0, &r, Vec2::new(x, -7.0), 0.0);
            app.world_mut().entity_mut(bot).insert(fights());
            spawn(&mut app, 1, &r, Vec2::new(x, 6.0), PI);
            let mut jumped = Vec::new();
            for _ in 0..300 {
                step(&mut app);
                let input = app.world().get::<ControlInput>(bot).unwrap().current;
                let at = body(&app, bot).position;
                if input.buttons.contains(Buttons::JUMP) {
                    jumped.push(at.z);
                }
                if at.z > 1.0 {
                    break;
                }
            }
            assert!(body(&app, bot).position.y > 1.0, "{}", r.name);
            assert_eq!(jumped.is_empty(), on_foot, "{}: {jumped:?}", r.name);
            assert!(jumped.iter().all(|z| *z > -1.9), "{jumped:?}");
        }
    }
}

/// A blade or a dash would end at the step between them, so bots keep those.
#[test]
fn bots_throw_nothing_at_a_step() {
    let mut thrown = [0, 0];
    for r in robots() {
        for (k, height) in [0.0, 1.2].into_iter().enumerate() {
            let arena = if height == 0.0 {
                bay_with(Vec::new())
            } else {
                with_step(height)
            };
            for seed in 1..=20 {
                let mut app = app(&arena);
                app.insert_resource(SimRng::new(seed));
                let bot = spawn(&mut app, 0, &r, Vec2::new(0.0, -20.0), 0.0);
                app.world_mut().entity_mut(bot).insert(fights());
                spawn(&mut app, 1, &r, Vec2::new(0.0, 2.0), PI);
                while body(&app, bot).position.z < -r.radius - 0.7 && body(&app, bot).grounded {
                    step(&mut app);
                    let mv = state(&app, bot).current_move(&r).map(|(m, _)| m.clone());
                    if mv.is_some_and(|m| m.projectile.is_some() || m.no_hit) {
                        thrown[k] += 1;
                        break;
                    }
                }
            }
        }
    }
    assert!(thrown[0] > 5, "{thrown:?}");
    assert_eq!(thrown[1], 0);
}

/// Bots that break out roll off as they land, on a floor of any height.
#[test]
fn bots_tech_roll_on_every_floor() {
    for r in robots() {
        for height in [-1.2, 0.0, 1.2] {
            let arena = if height == 0.0 {
                bay_with(Vec::new())
            } else {
                with_step(height)
            };
            let mut app = app(&arena);
            let e = spawn(&mut app, 0, &r, Vec2::new(0.0, 10.0), 0.0);
            spawn(&mut app, 1, &r, Vec2::new(0.0, 14.0), PI);
            app.world_mut().entity_mut(e).insert(Bot {
                mode: BotMode::Escape,
                ..default()
            });
            thrown(&mut app, e, Vec3::new(0.0, 7.0, 1.0));
            let mut rolled = false;
            for _ in 0..90 {
                step(&mut app);
                let now = state(&app, e);
                rolled |= matches!(now, FighterState::Dodge { .. });
                let lies = matches!(now, FighterState::Knockdown { .. });
                assert!(!lies, "{} at {height} m", r.name);
            }
            assert!(rolled, "{} at {height} m", r.name);
        }
    }
}

/// On a flat floor bots still never jump.
#[test]
fn bots_only_jump_at_a_step() {
    let r = &robots()[0];
    let mut app = app(&bay_with(Vec::new()));
    for i in 0..4u8 {
        let at = Vec2::new(i as f32 * 3.0 - 4.5, -5.0 + (i % 2) as f32 * 10.0);
        let e = spawn(&mut app, i, r, at, 0.0);
        app.world_mut()
            .entity_mut(e)
            .insert((Team(i % 2), fights()));
    }
    for _ in 0..1200 {
        step(&mut app);
        let world = app.world_mut();
        for c in world.query::<&ControlInput>().iter(world) {
            assert!(!c.current.buttons.contains(Buttons::JUMP));
        }
    }
}

/// How every stage has to be built, so that nobody is ever shut in: every spot
/// can be walked to and from without a jump.
#[test]
fn everything_can_be_reached_on_foot() {
    const CELL: f32 = 0.25;
    for arena in files() {
        let ground = Ground::new(&arena);
        let size = Vec2::from(arena.half_extents) / CELL;
        let (w, h) = (size.x as i32, size.y as i32);
        let spot = |(x, z): (i32, i32)| Vec2::new(x as f32, z as f32) * CELL;
        let radius = 0.6;
        // Where the largest body fits without being in a step from there.
        let fits = |c: (i32, i32)| {
            let at = spot(c);
            let y = ground.floor_at(at);
            let clear = |i: i32| {
                let next = at + Vec2::from_angle(TAU * i as f32 / 16.0) * radius;
                ground.floor_at(next) <= y + CLIMB
            };
            ground.has(at, radius) && (0..16).all(clear)
        };
        let mut free = std::collections::BTreeSet::new();
        for x in -w..=w {
            for z in -h..=h {
                if fits((x, z)) {
                    free.insert((x, z));
                }
            }
        }
        // Walked up only over what is no step, from the first starting place.
        let first = arena.spawns[0].position().xz() / CELL;
        let start = (first.x as i32, first.y as i32);
        assert!(free.contains(&start));
        for down in [true, false] {
            let mut seen = std::collections::BTreeSet::from([start]);
            let mut next = vec![start];
            while let Some(c) = next.pop() {
                let y = ground.floor_at(spot(c));
                for (dx, dz) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let to = (c.0 + dx, c.1 + dz);
                    let rise = ground.floor_at(spot(to)) - y;
                    // The way there, or the way back from there.
                    let rise = if down { rise } else { -rise };
                    if rise <= CLIMB && free.contains(&to) && seen.insert(to) {
                        next.push(to);
                    }
                }
            }
            let shut: Vec<Vec2> = free.difference(&seen).map(|c| spot(*c)).collect();
            assert!(shut.is_empty(), "{} {down}: {shut:?}", arena.id);
        }
        // A match starts on the flat, with room to every step.
        for size in 1..=5 {
            let teams: Vec<Team> = (0..size * 2).map(|i| Team(i / size)).collect();
            for s in arena.line_up(&teams) {
                let at = s.position();
                assert_eq!(at.y, 0.0, "{} {size}v{size}: {at}", arena.id);
                for i in 0..16 {
                    let next = at.xz() + Vec2::from_angle(TAU * i as f32 / 16.0) * 1.5;
                    assert_eq!(ground.floor_at(next), 0.0, "{} {at}", arena.id);
                }
            }
        }
        for s in &arena.spawns {
            let at = s.position().xz();
            for i in 0..16 {
                let next = at + Vec2::from_angle(TAU * i as f32 / 16.0);
                let step = ground.floor_at(next) - ground.floor_at(at);
                assert!(step.abs() < 1e-4, "{} starts at a step: {at}", arena.id);
            }
        }
    }
}

#[test]
fn everybody_starts_on_the_floor() {
    for arena in files() {
        let ground = Ground::new(&arena);
        let mut raised = 0;
        for i in 0..10 {
            let at = arena.spawn_for(i).position();
            assert_eq!(at.y, ground.floor_at(at.xz()), "{} {i}", arena.id);
            raised += u32::from(at.y != 0.0);
        }
        assert!(raised > 0);
    }
}

#[test]
fn floors_that_can_not_be_built_are_refused() {
    let good = part((0.0, 0.0), 5.0, 1.0, 0.0);
    let builds = |change: &dyn Fn(&mut ArenaDef)| {
        let mut arena = bay_with(vec![good.clone()]);
        change(&mut arena);
        let text = ron::to_string(&arena).unwrap();
        ArenaDef::from_ron(&text).err()
    };
    assert_eq!(builds(&|_| {}), None);
    let refused = |what: &str, change: &dyn Fn(&mut ArenaDef)| {
        let error = builds(change).unwrap_or_else(|| panic!("{what} was taken"));
        assert!(error.contains(what), "{error}");
    };
    refused("needs stairs", &|a| a.parts[0].stairs.clear());
    refused("needs stairs", &|a| a.parts[0].stairs[0].side = 45.0);
    refused("too high", &|a| a.parts[0].height = 1.3);
    refused("too high", &|a| a.parts[0].height = -1.3);
    refused("real step", &|a| a.parts[0].height = 0.3);
    refused("too steep", &|a| a.parts[0].stairs[0].long = 1.9);
    refused("wider", &|a| a.parts[0].stairs[0].wide = 10.1);
    refused("equal sides", &|a| a.parts[0].outline = Outline::Sides(3));
    refused("equal sides", &|a| {
        a.parts[0].outline = Outline::Sides(8);
        a.parts[0].half_extents = (5.0, 4.0);
    });
    // On top of another one it counts from there.
    refused("real step", &|a| {
        let on_top = PartDef {
            half_extents: (2.0, 2.0),
            height: 1.2,
            ..good.clone()
        };
        a.parts.push(on_top);
    });
    refused("flat floor", &|a| {
        let orbit = include_str!("../../../assets/arenas/orbit.ron");
        a.core = ArenaDef::from_ron(orbit).unwrap().core;
    });
}

/// The test stage is what its file says.
#[test]
fn the_step_yard_has_its_levels() {
    let ground = Ground::new(&ArenaDef::from_ron(YARD).unwrap());
    let at = |x: f32, z: f32| ground.floor_at(Vec2::new(x, z));
    assert_eq!(at(0.0, 0.0), -0.9);
    assert_eq!((at(0.0, 5.9), at(0.0, 6.1)), (-0.9, 0.0));
    assert_eq!((at(-13.5, 0.0), at(-13.5, 4.9)), (1.2, 1.2));
    assert_eq!((at(12.0, 5.0), at(17.0, 0.0)), (0.6, 1.2));
    // Half way up or down a stair.
    assert!((at(4.8, 0.0) + 0.45).abs() < 1e-4);
    assert!((at(-8.5, 0.0) - 0.6).abs() < 1e-4);
    assert!((at(13.2, 0.0) - 0.9).abs() < 1e-4);
    // Beside a stair it is a step.
    assert_eq!((at(4.8, 1.4) < 0.0, at(4.8, 1.6)), (true, -0.9));
    assert_eq!(at(-8.5, 1.6), 0.0);
}

/// Its pit, the four stairs into it, and the fire along its edge.
#[test]
fn the_foundry_has_its_pit() {
    let foundry = ArenaDef::from_ron(FOUNDRY).unwrap();
    let ground = Ground::new(&foundry);
    let at = |x: f32, z: f32| ground.floor_at(Vec2::new(x, z));
    assert_eq!((at(0.0, 0.0), at(5.3, 5.3)), (-0.9, -0.9));
    assert_eq!((at(5.8, 5.8), at(0.0, 14.0)), (0.0, 0.0));
    // Half way down each stair, and beside it.
    for (x, z) in [(0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0)] {
        assert!((at(x * 6.8, z * 6.8) + 0.45).abs() < 1e-4);
        assert_eq!(at(x * 6.8 + z * 1.6, z * 6.8 + x * 1.6), -0.9);
    }
    let (fire, pit) = (foundry.fire.unwrap(), foundry.parts[0].half_extents.0);
    assert!(((fire.from + fire.to) / 2.0 - pit).abs() < 1e-4);
}
