//! The shape of arenas (DECISIONS #99): walls at any angle do everything the
//! four of a square do. Goes through every file in `assets/arenas`, and through
//! shapes no file has yet.

use std::sync::Arc;

use bevy::prelude::*;
use sim::Outline; // by name, because Bevy's UI has one too
use sim::*;

const BAY: &str = include_str!("../../../assets/arenas/practice_bay.ron");
const ORBIT: &str = include_str!("../../../assets/arenas/orbit.ron");
const RULES: &str = include_str!("../../../assets/rules/combat.ron");
const STRIKER: &str = include_str!("../../../assets/robots/striker.ron");
const VEX: &str = include_str!("../../../assets/robots/vex.ron");
const TAU: f32 = std::f32::consts::TAU;

fn rules() -> MatchRules {
    MatchRules::from_ron(RULES).unwrap()
}

fn robots() -> [Arc<RobotDef>; 2] {
    [STRIKER, VEX].map(|text| Arc::new(RobotDef::load(text, &rules().archetypes).unwrap()))
}

fn orbit() -> ArenaDef {
    ArenaDef::from_ron(ORBIT).unwrap()
}

/// Every arena there is.
fn files() -> Vec<ArenaDef> {
    let folder = format!("{}/../../assets/arenas", env!("CARGO_MANIFEST_DIR"));
    let mut all: Vec<ArenaDef> = std::fs::read_dir(folder)
        .unwrap()
        .map(|file| {
            let path = file.unwrap().path();
            let arena = ArenaDef::from_ron(&std::fs::read_to_string(&path).unwrap()).unwrap();
            assert_eq!(path.file_stem().unwrap().to_str().unwrap(), arena.id);
            arena
        })
        .collect();
    all.sort_by(|a, b| a.id.cmp(&b.id));
    all
}

/// Those, all flat (heights.rs has the steps), and a round and a long one.
fn shapes() -> Vec<ArenaDef> {
    let other = |id: &str, half_extents, outline| ArenaDef {
        id: id.into(),
        half_extents,
        outline,
        ..orbit()
    };
    let mut all = files();
    for arena in &mut all {
        arena.parts.clear();
    }
    all.push(other("round", (15.0, 15.0), Outline::Sides(24)));
    all.push(other("long", (30.0, 12.0), Outline::Square));
    all
}

/// The way out through each wall and how far it is from the middle, worked out
/// here once more.
fn walls(arena: &ArenaDef) -> Vec<(Vec2, f32)> {
    let (hx, hz) = arena.half_extents;
    match arena.outline {
        Outline::Square => vec![
            (Vec2::Y, hz),
            (Vec2::X, hx),
            (Vec2::NEG_Y, hz),
            (Vec2::NEG_X, hx),
        ],
        Outline::Sides(n) => (0..n)
            .map(|i| {
                let turn = TAU * i as f32 / n as f32;
                (Vec2::new(turn.sin(), turn.cos()), hx)
            })
            .collect(),
    }
}

/// How far this spot is beyond the closest wall. Negative = inside.
fn beyond(arena: &ArenaDef, at: Vec2) -> f32 {
    let depth = walls(arena).into_iter().map(|(out, far)| at.dot(out) - far);
    depth.fold(f32::NEG_INFINITY, f32::max)
}

fn app(arena: &ArenaDef) -> App {
    let mut app = headless_app(arena.clone());
    app.insert_resource(rules());
    app
}

fn spawn(app: &mut App, slot: u8, robot: &Arc<RobotDef>, at: Vec2, yaw: f32) -> Entity {
    let at = Vec3::new(at.x, 0.0, at.y);
    let bundle = fighter_bundle(PlayerSlot(slot), Team(slot), robot.clone(), at, yaw);
    app.world_mut().spawn(bundle).id()
}

fn input(app: &mut App, e: Entity, dir: Vec2, yaw: f32, b: Buttons) {
    let mut control = app.world_mut().get_mut::<ControlInput>(e).unwrap();
    control.set(PlayerInput::new(dir, yaw, b));
}

fn body(app: &App, e: Entity) -> Body {
    *app.world().get::<Body>(e).unwrap()
}

/// In the air, thrown this way.
fn throw(app: &mut App, e: Entity, at: Vec2, flat: Vec2) {
    let thrown = FighterState::Launched {
        full: true,
        floaty: false,
    };
    app.world_mut()
        .entity_mut(e)
        .insert((thrown, ComboTaken::default()));
    let mut body = app.world_mut().get_mut::<Body>(e).unwrap();
    body.position = Vec3::new(at.x, 1.0, at.y);
    body.velocity = Vec3::new(flat.x, 2.0, flat.y);
    body.grounded = false;
}

/// In practice you start in the first place, up to nine bots in the others.
#[test]
fn every_arena_has_good_starting_places_for_ten() {
    for arena in files() {
        let id = &arena.id;
        assert!(arena.spawns.len() >= 10, "{id}");
        let me = arena.spawns[0].position();
        for (i, s) in arena.spawns.iter().enumerate() {
            let at = s.position();
            assert!(beyond(&arena, at.xz()) < -2.0, "{id}: {i} is at a wall");
            for other in &arena.spawns[..i] {
                assert!(at.distance(other.position()) > 3.0, "{id}: {i}");
            }
            if i == 0 {
                continue;
            }
            assert!(at.distance(me) > 5.0, "{id}: {i} starts next to the first");
            assert!(at.z > me.z, "{id}: {i} starts behind the first");
            let to_me = yaw_towards(at, me).unwrap();
            let limit = if i < 4 { 1.0 } else { 0.01 };
            assert!(angle_diff(s.yaw, to_me).abs() < limit, "{id}: {i}");
        }
    }
}

/// Name and line for the menu: there, and short enough for it.
#[test]
fn every_arena_says_what_it_is_like() {
    let mut names = Vec::new();
    for arena in files() {
        assert!((3..=16).contains(&arena.name.len()), "{}", arena.name);
        assert!((10..=90).contains(&arena.about.len()), "{}", arena.about);
        assert!(!names.contains(&arena.name), "{} twice", arena.name);
        names.push(arena.name);
    }
}

#[test]
fn arenas_have_the_shape_and_size_they_should() {
    let all: Vec<_> = files()
        .into_iter()
        .map(|a| (a.id.clone(), a.half_extents.0 * 2.0, a.outline))
        .collect();
    let expected = [
        ("foundry".into(), 30.0, Outline::Sides(24)),
        ("orbit".into(), 37.0, Outline::Sides(8)),
        ("practice_bay".into(), 30.0, Outline::Square),
        ("step_yard".into(), 40.0, Outline::Square),
    ];
    assert_eq!(all, expected);
    for arena in shapes() {
        let ground = Ground::new(&arena);
        let mine = walls(&arena);
        assert_eq!(ground.walls.len(), mine.len(), "{}", arena.id);
        for (wall, (out, far)) in ground.walls.iter().zip(mine) {
            assert!(wall.out.distance(out) < 1e-5, "{}: {wall:?}", arena.id);
            assert!((wall.from_middle - far).abs() < 1e-5);
            // Its two ends are corners: on this wall and on one more.
            for end in [-0.5, 0.5] {
                let corner = out * far + out.perp() * wall.length * end;
                let on = |(out, far): &(Vec2, f32)| (corner.dot(*out) - far).abs() < 1e-3;
                let touching = walls(&arena).iter().filter(|w| on(w)).count();
                assert_eq!(touching, 2, "{}: {wall:?}", arena.id);
                assert!(beyond(&arena, corner) < 1e-3);
            }
        }
    }
    // Orbit: 37 m across, and eight walls of 15.3 m.
    let ground = Ground::new(&orbit());
    assert!(ground.walls.iter().all(|w| (w.length - 15.33).abs() < 0.01));
}

#[test]
fn an_arena_that_can_not_be_built_is_refused() {
    let shaped = |text: &str| ArenaDef::from_ron(&ORBIT.replace("Sides(8)", text));
    assert!(shaped("Sides(12)").is_ok() && shaped("Square").is_ok());
    assert!(shaped("Sides(3)").is_err() && shaped("Sides(0)").is_err());
    let long = ORBIT.replace("(18.5, 18.5)", "(18.5, 30.0)");
    assert!(ArenaDef::from_ron(&long).is_err());
    assert!(ArenaDef::from_ron(&long.replace("Sides(8)", "Square")).is_ok());
}

#[test]
fn everybody_starts_well_inside() {
    for arena in files() {
        for s in &arena.spawns {
            assert!(beyond(&arena, s.position().xz()) < -1.0, "{}", arena.id);
        }
        for size in 1..=5 {
            let teams: Vec<Team> = (0..size * 2).map(|i| Team(i / size)).collect();
            for s in arena.line_up(&teams) {
                let room = -beyond(&arena, s.position().xz());
                assert!(room >= 2.5, "{} {size}v{size}: {room} m", arena.id);
            }
        }
    }
}

#[test]
fn walls_stop_whoever_runs_into_them() {
    for arena in shapes() {
        for r in robots() {
            // Straight at walls, into corners and at every angle between.
            for i in 0..36 {
                let way = Vec2::from_angle(TAU * i as f32 / 36.0 + 0.01);
                let mut app = app(&arena);
                let e = spawn(&mut app, 0, &r, Vec2::ZERO, 0.0);
                input(&mut app, e, way, 0.0, Buttons::NONE);
                let far = arena.half_extents.0.max(arena.half_extents.1) * 2.0;
                let mut deepest = f32::NEG_INFINITY;
                for _ in 0..(far / r.walk_speed * 60.0 / r.backpedal) as u32 {
                    step(&mut app);
                    let at = body(&app, e).position.xz();
                    deepest = deepest.max(beyond(&arena, at) + r.radius);
                }
                assert!(deepest.abs() < 1e-3, "{} {way}: {deepest}", arena.id);
            }
        }
    }
}

/// Along a slanted wall you go on, as along a straight one.
#[test]
fn whoever_runs_along_a_wall_slides_on_it() {
    let r = &robots()[0];
    for (i, (out, far)) in walls(&orbit()).into_iter().enumerate() {
        for side in [out.perp(), -out.perp()] {
            let mut app = app(&orbit());
            let from = out * (far - r.radius) - side * 3.0;
            let e = spawn(&mut app, 0, r, from, out.x.atan2(out.y));
            // Half towards the wall, half along it.
            let way = (out + side).normalize();
            input(&mut app, e, way, out.x.atan2(out.y), Buttons::NONE);
            for _ in 0..60 {
                step(&mut app);
            }
            let gone = body(&app, e).position.xz() - from;
            let along = r.walk_speed * way.dot(side);
            assert!((gone.dot(side) - along).abs() < 0.1, "wall {i}: {gone}");
            assert!(gone.dot(out).abs() < 1e-3, "wall {i}: {gone}");
            // And away from it at full speed, at once.
            input(&mut app, e, -out, out.x.atan2(out.y), Buttons::NONE);
            let from = body(&app, e).position.xz();
            step(&mut app);
            let back = (from - body(&app, e).position.xz()).dot(out);
            let full = r.walk_speed * r.backpedal * DT;
            assert!((back - full).abs() < 1e-3, "wall {i}: {back} of {full}");
        }
    }
}

#[test]
fn every_wall_throws_back_whoever_flies_into_it() {
    let rules = rules();
    for arena in shapes() {
        for (i, (out, far)) in walls(&arena).into_iter().enumerate() {
            // Straight into it, and from the left and the right.
            for sideways in [0.0, 3.0, -3.0] {
                let mut app = app(&arena);
                let e = spawn(&mut app, 0, &robots()[0], Vec2::ZERO, 0.0);
                let flat = out * 10.0 + out.perp() * sideways;
                throw(&mut app, e, out * (far - 1.2), flat);
                let mut before = flat;
                while !app.world().get::<ComboTaken>(e).unwrap().wall_bounced {
                    before = body(&app, e).velocity.xz();
                    step(&mut app);
                    let height = body(&app, e).position.y;
                    assert!(height > 0.0, "{} {i}: never bounced", arena.id);
                }
                let after = body(&app, e);
                let back = -after.velocity.xz().dot(out);
                let hint = format!("{} wall {i}, {sideways}: {after:?}", arena.id);
                // Air drag may take a little of it within the tick.
                let want = before.dot(out) * rules.wall_bounce_keep;
                assert!(back > want * 0.9 && back <= want + 1e-3, "{hint}");
                let along = after.velocity.xz().dot(out.perp());
                assert!((along - before.dot(out.perp())).abs() < 0.2, "{hint}");
                assert!(after.velocity.y >= rules.wall_bounce_lift, "{hint}");
                assert!(beyond(&arena, after.position.xz()) < 0.0, "{hint}");
                let mut notes = app.world_mut().resource_mut::<Messages<CombatNote>>();
                let bounces = notes.drain().filter(|n| n.kind == NoteKind::WallBounce);
                assert_eq!(bounces.count(), 1, "{hint}");
            }
        }
    }
}

/// Too slow against a wall, or fast but only along it: it just stops them.
#[test]
fn a_soft_push_does_not_bounce_off_a_slanted_wall() {
    let speed = rules().wall_bounce_speed;
    for (out, far) in walls(&orbit()) {
        for flat in [out * (speed - 0.2), out * 2.0 + out.perp() * 9.0] {
            let mut app = app(&orbit());
            let r = &robots()[0];
            let e = spawn(&mut app, 0, r, Vec2::ZERO, 0.0);
            throw(&mut app, e, out * (far - r.radius - 0.1), flat);
            for _ in 0..30 {
                step(&mut app);
                assert!(!app.world().get::<ComboTaken>(e).unwrap().wall_bounced);
                assert!(beyond(&orbit(), body(&app, e).position.xz()) < -r.radius + 1e-3);
            }
            assert!(body(&app, e).velocity.xz().dot(out).abs() < 1e-3);
        }
    }
}

/// Off each of its two walls in turn. Nobody stays in it.
#[test]
fn a_corner_throws_back_into_the_arena() {
    for arena in shapes() {
        let walls = walls(&arena);
        for i in 0..walls.len() {
            let ((a, far_a), (b, far_b)) = (walls[i], walls[(i + 1) % walls.len()]);
            let way = (a + b).normalize();
            // Their corner, and a start two metres in front of it.
            let along = (far_b - far_a * a.dot(b)) / a.perp_dot(b).abs();
            let side = if a.perp().dot(b) > 0.0 { 1.0 } else { -1.0 };
            let corner = a * far_a + a.perp() * along * side;
            let mut app = app(&arena);
            let e = spawn(&mut app, 0, &robots()[1], Vec2::ZERO, 0.0);
            throw(&mut app, e, corner - way * 2.0, way * 12.0);
            for _ in 0..70 {
                step(&mut app);
                let at = body(&app, e).position.xz();
                assert!(beyond(&arena, at) < -0.5, "{} corner {i}: {at}", arena.id);
            }
            assert!(app.world().get::<ComboTaken>(e).unwrap().wall_bounced);
            let gone = corner.distance(body(&app, e).position.xz());
            assert!(gone > 2.0, "{} corner {i}: {gone} m", arena.id);
        }
    }
}

#[test]
fn flying_blades_end_at_the_walls() {
    let r = &robots()[0];
    let blade = r.moves.iter().position(|m| m.projectile.is_some()).unwrap() as u8;
    for arena in shapes() {
        for i in 0..40 {
            let way = Vec2::from_angle(TAU * i as f32 / 40.0);
            let mut app = app(&arena);
            let e = app
                .world_mut()
                .spawn(Projectile {
                    owner: PlayerSlot(0),
                    team: Team(0),
                    robot: r.clone(),
                    move_index: blade,
                    position: Vec3::Y,
                    prev_position: Vec3::Y,
                    velocity: Vec3::new(way.x, 0.0, way.y) * 24.0,
                    radius: 0.4,
                    ticks_left: 1000,
                })
                .id();
            let mut last = Vec2::ZERO;
            while let Some(p) = app.world().get::<Projectile>(e) {
                last = p.position.xz();
                assert!(beyond(&arena, last) <= 0.0, "{} {way}: {last}", arena.id);
                step(&mut app);
            }
            // The next step would have been through it.
            let next = last + way * 24.0 * DT;
            assert!(beyond(&arena, next) > -1e-3, "{} {way}: {last}", arena.id);
        }
    }
}

/// Lying with their back to a wall, an enemy in front.
#[test]
fn a_floor_roll_goes_along_every_wall_behind_you() {
    for r in robots() {
        for (i, (out, far)) in walls(&orbit()).into_iter().enumerate() {
            for (gap, off) in [(0.0, 0.0), (0.0, 0.5), (1.0, -0.5), (2.0, 0.5)] {
                let at = out * (far - r.radius - gap);
                let foe = at - out * 1.5 + out.perp() * off;
                let mut app = app(&orbit());
                spawn(&mut app, 0, &r, foe, 0.0);
                let e = spawn(&mut app, 1, &r, at, 0.0);
                let down = FighterState::Knockdown {
                    remaining: 30,
                    lying: r.floor_roll.after,
                };
                app.world_mut().entity_mut(e).insert(down);
                input(&mut app, e, Vec2::ZERO, 0.0, Buttons::DODGE);
                for _ in 0..r.floor_roll.ticks + 3 {
                    step(&mut app);
                    input(&mut app, e, Vec2::ZERO, 0.0, Buttons::NONE);
                }
                let gone = body(&app, e).position.xz() - at;
                let along = gone.dot(out.perp());
                let hint = format!("{} wall {i}, {gap} m, {off}: {gone}", r.id);
                assert!(along.abs() > 3.5, "{hint}");
                assert!(along * off <= 0.0, "away from them: {hint}");
            }
        }
    }
}

/// Pushed through by another body: never outside, and not stuck to it.
#[test]
fn a_crowd_does_not_push_anybody_through_a_wall() {
    let r = &robots()[0];
    for (out, far) in walls(&orbit()) {
        let mut app = app(&orbit());
        let ids: Vec<Entity> = (0..6u8)
            .map(|i| {
                let at = out * (far - 1.0) + Vec2::from_angle(i as f32) * 0.3;
                spawn(&mut app, i, r, at, 0.0)
            })
            .collect();
        for _ in 0..90 {
            for e in &ids {
                input(&mut app, *e, out, 0.0, Buttons::NONE);
            }
            step(&mut app);
            for e in &ids {
                let deep = beyond(&orbit(), body(&app, *e).position.xz()) + r.radius;
                assert!(deep < 1e-3, "{out}: {deep}");
            }
        }
    }
}

#[test]
fn the_wire_tells_which_wall_it_was() {
    let bay = ArenaDef {
        wire: orbit().wire,
        ..ArenaDef::from_ron(BAY).unwrap()
    };
    for arena in [orbit(), bay] {
        for (i, (out, far)) in walls(&arena).into_iter().enumerate() {
            let mut app = app(&arena);
            let e = spawn(&mut app, 0, &robots()[0], Vec2::ZERO, 0.0);
            throw(&mut app, e, out * (far - 1.5) + out.perp() * 4.0, out * 9.0);
            for _ in 0..12 {
                step(&mut app);
            }
            let mut shocked = app.world_mut().resource_mut::<Messages<Shocked>>();
            let told: Vec<_> = shocked.drain().map(|s| s.wall).collect();
            assert_eq!(told, [Some(i as u8)], "{}", arena.id);
        }
    }
}

/// Also whoever stands right at it already: the one who throws them bumps into
/// them, and that must not take the throw away.
#[test]
fn whoever_stands_at_the_wire_is_thrown_into_it_too() {
    for (out, far) in walls(&orbit()).into_iter().take(2) {
        for (r, gap, room) in robots().iter().flat_map(|r| {
            let gaps = [0.0, 0.2, 0.6].into_iter();
            gaps.flat_map(move |gap| [1.2, 1.5, 1.9, 2.3].map(|room| (r, gap, room)))
        }) {
            let mut app = app(&orbit());
            let at = out * (far - r.radius - gap);
            let yaw = out.x.atan2(out.y);
            let a = spawn(&mut app, 0, r, at - out * room, yaw);
            spawn(&mut app, 1, r, at, yaw + TAU / 2.0);
            let mut shocks = 0;
            for tick in 0..90 {
                let held = if tick < 40 {
                    Buttons::HEAVY
                } else {
                    Buttons::NONE
                };
                input(&mut app, a, Vec2::ZERO, yaw, held);
                step(&mut app);
                let mut shocked = app.world_mut().resource_mut::<Messages<Shocked>>();
                shocks += shocked.drain().count();
            }
            assert_eq!(
                shocks, 1,
                "{} {out}, {gap} m before it, from {room} m",
                r.id
            );
        }
    }
}
