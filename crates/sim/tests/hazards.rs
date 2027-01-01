//! What the arena does to fighters: the wire on its walls, the panels in its
//! floor (DECISIONS #97) and the core in its middle (#101).

use std::sync::{Arc, LazyLock};

use bevy::prelude::*;
use sim::bot::Bot;
use sim::*;

const ROBOT: &str = include_str!("../../../assets/robots/striker.ron");
const ORBIT: &str = include_str!("../../../assets/arenas/orbit.ron");
const RULES: &str = include_str!("../../../assets/rules/combat.ron");
const PI: f32 = std::f32::consts::PI;

fn rules() -> MatchRules {
    let mut rules = MatchRules::from_ron(RULES).unwrap();
    rules.refill = false;
    rules
}

fn orbit() -> ArenaDef {
    // Asked for so often that reading it every time takes a minute.
    static READ: LazyLock<ArenaDef> = LazyLock::new(|| ArenaDef::from_ron(ORBIT).unwrap());
    READ.clone()
}

/// From the middle of Orbit to a wall.
fn wall() -> f32 {
    orbit().half_extents.1
}

fn def() -> PanelsDef {
    orbit().panels.unwrap()
}

/// Practice in Orbit, with its panels.
fn app() -> App {
    let mut app = headless_app(orbit());
    app.insert_resource(rules());
    app.world_mut().resource_mut::<Panels>().on = true;
    app
}

/// Without armor, so that damage is easy to check.
fn spawn(app: &mut App, slot: u8, team: u8, at: Vec3, yaw: f32) -> Entity {
    let mut r = RobotDef::load(ROBOT, &rules().archetypes).unwrap();
    r.max_armor = 0;
    let bundle = fighter_bundle(PlayerSlot(slot), Team(team), Arc::new(r), at, yaw);
    app.world_mut().spawn(bundle).id()
}

fn input(app: &mut App, e: Entity, dir: Vec2, yaw: f32, b: Buttons) {
    let mut control = app.world_mut().get_mut::<ControlInput>(e).unwrap();
    control.set(PlayerInput::new(dir, yaw, b));
}

fn get<T: Component + Clone>(app: &App, e: Entity) -> T {
    app.world().get::<T>(e).unwrap().clone()
}

fn set<T: Component>(app: &mut App, e: Entity, value: T) {
    app.world_mut().entity_mut(e).insert(value);
}

fn state(app: &App, e: Entity) -> FighterState {
    get(app, e)
}

fn lost(app: &App, e: Entity) -> i32 {
    let health: Health = get(app, e);
    health.max - health.current
}

fn lit(app: &App) -> Vec<Vec2> {
    app.world().resource::<Panels>().lit.clone()
}

fn shocks(app: &mut App) -> Vec<Shocked> {
    let mut all = app.world_mut().resource_mut::<Messages<Shocked>>();
    all.drain().collect()
}

fn put(app: &mut App, e: Entity, at: Vec2) {
    let mut body = app.world_mut().get_mut::<Body>(e).unwrap();
    (body.position.x, body.position.z) = (at.x, at.y);
}

/// Runs until the panels of the next wave have glowed for `ticks` ticks.
fn next_wave(app: &mut App, ticks: u16) {
    while !lit(app).is_empty() {
        step(app);
    }
    for _ in 0..def().every {
        if lit(app).is_empty() {
            step(app);
        }
    }
    assert!(!lit(app).is_empty(), "a wave without a panel");
    for _ in 0..ticks {
        step(app);
    }
}

// ---- the wire

/// Somebody flying towards the wall at +Z with this speed, in a combo of two
/// hits, one metre away from it.
fn thrown(app: &mut App, speed: f32) -> Entity {
    let e = spawn(app, 1, 1, Vec3::new(0.0, 1.0, wall() - 1.6), PI);
    set(
        app,
        e,
        FighterState::Launched {
            full: true,
            floaty: false,
        },
    );
    let combo = ComboTaken {
        hits: 2,
        damage: 300,
        ..default()
    };
    set(app, e, combo);
    let mut body = app.world_mut().get_mut::<Body>(e).unwrap();
    (body.velocity, body.grounded) = (Vec3::new(0.0, 2.0, speed), false);
    e
}

#[test]
fn whoever_is_thrown_into_the_wire_hangs_there_and_takes_damage() {
    let wire = orbit().wire.unwrap();
    let mut app = app();
    let e = thrown(&mut app, 12.0);
    while shocks(&mut app).is_empty() {
        assert_eq!(lost(&app, e), 0);
        step(&mut app);
        if lost(&app, e) > 0 {
            break;
        }
    }
    // The third hit of the combo.
    let damage = (wire.damage as f32 * rules().damage_scale(3)).round() as i32;
    let combo: ComboTaken = get(&app, e);
    assert_eq!(lost(&app, e), damage);
    assert_eq!((combo.hits, combo.damage), (3, 300 + damage));
    // They hang on it, and then it throws them back.
    let there = get::<Body>(&app, e).position;
    for _ in 0..wire.hold {
        step(&mut app);
        assert_eq!(get::<Body>(&app, e).position, there);
    }
    step(&mut app);
    let body: Body = get(&app, e);
    assert!(
        body.position.z < there.z && body.velocity.y > 0.0,
        "{body:?}"
    );
    // Once.
    for _ in 0..200 {
        step(&mut app);
    }
    assert_eq!(lost(&app, e), damage);
}

#[test]
fn the_wire_tells_whom_it_shocked_and_how_much() {
    let mut app = app();
    let e = thrown(&mut app, 12.0);
    let mut all = Vec::new();
    for _ in 0..60 {
        step(&mut app);
        all.extend(shocks(&mut app));
    }
    assert_eq!(all.len(), 1);
    let s = &all[0];
    assert!(s.wall == Some(0) && s.slot == PlayerSlot(1) && !s.knocked_out);
    assert_eq!(s.holds, orbit().wire.unwrap().hold);
    assert_eq!(s.damage, lost(&app, e));
    assert!(s.position.z > wall() - 2.0);
}

#[test]
fn the_wire_only_shocks_who_flies_into_it_hard() {
    // Too slow to bounce off, walking into it, thrown away by a burst.
    let mut app = app();
    let slow = thrown(&mut app, 3.0);
    let walker = spawn(&mut app, 2, 1, Vec3::new(5.0, 0.0, wall() - 1.6), 0.0);
    input(&mut app, walker, Vec2::Y, 0.0, Buttons::NONE);
    for _ in 0..60 {
        step(&mut app);
    }
    assert!(get::<Body>(&app, walker).position.z > wall() - 1.0);
    assert_eq!((lost(&app, slow), lost(&app, walker)), (0, 0));

    let mut app = self::app();
    let burst = thrown(&mut app, 12.0);
    let combo = ComboTaken {
        wall_bounced: true,
        ..get(&app, burst)
    };
    set(&mut app, burst, combo);
    for _ in 0..60 {
        step(&mut app);
    }
    assert!(get::<Body>(&app, burst).position.z > wall() - 2.0);
    assert_eq!(lost(&app, burst), 0);
}

#[test]
fn an_arena_without_a_wire_only_throws_you_back() {
    let mut app = headless_app(ArenaDef {
        wire: None,
        ..orbit()
    });
    app.insert_resource(rules());
    let e = thrown(&mut app, 12.0);
    let mut fastest_back = 0.0f32;
    for _ in 0..60 {
        step(&mut app);
        fastest_back = fastest_back.min(get::<Body>(&app, e).velocity.z);
    }
    assert!(fastest_back < -2.0);
    assert_eq!(lost(&app, e), 0);
}

#[test]
fn the_wire_can_knock_out() {
    let mut app = app();
    let e = thrown(&mut app, 12.0);
    let health = Health {
        current: 40,
        ..get(&app, e)
    };
    set(&mut app, e, health);
    let mut all = Vec::new();
    for _ in 0..40 {
        step(&mut app);
        all.extend(shocks(&mut app));
    }
    assert!(matches!(state(&app, e), FighterState::KnockedOut { .. }));
    assert!(all[0].knocked_out);
}

#[test]
fn locked_bars_stay_full() {
    let mut app = app();
    let e = thrown(&mut app, 12.0);
    let health = Health {
        locked: true,
        ..get(&app, e)
    };
    set(&mut app, e, health);
    for _ in 0..40 {
        step(&mut app);
    }
    assert_eq!(lost(&app, e), 0);
    assert_eq!(get::<ComboTaken>(&app, e).hits, 3);
}

// ---- the panels

/// The middles of the hexagons as the floor is painted (tools/arenas/orbit.py).
fn on_the_painted_grid(m: Vec2, tile: f32) -> bool {
    let h = tile * 3f32.sqrt() / 2.0;
    [(0.0, 0.0), (tile / 2.0, h)].iter().any(|(ox, oz)| {
        let (i, j) = ((m.x - ox) / tile, (m.y - oz) / (2.0 * h));
        (i - i.round()).abs() < 1e-3 && (j - j.round()).abs() < 1e-3
    })
}

/// From the panel with this middle to the closest of the eight walls: the
/// nearest corner of its hexagons counts.
fn clear_of_walls(m: Vec2, tile: f32) -> f32 {
    let turned = |degrees: f32| Vec2::from_angle(degrees.to_radians());
    let (wall, mut closest) = (wall(), f32::INFINITY);
    for side in 0..8 {
        let out = turned(side as f32 * 45.0);
        for hexagon in 0..6 {
            let its = m + turned(hexagon as f32 * 60.0) * tile;
            for corner in 0..6 {
                let at = its + turned(30.0 + corner as f32 * 60.0) * tile / 3f32.sqrt();
                closest = closest.min(wall - at.dot(out));
            }
        }
    }
    closest
}

/// Wherever somebody stands, also along slanted walls and in corners, there is
/// room for a panel near them, and none reaches the strip along the walls.
#[test]
fn panels_find_room_along_every_wall() {
    let def = def();
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    let mut closest = f32::INFINITY;
    for i in 0..32 {
        let way = Vec2::from_angle(i as f32 * std::f32::consts::TAU / 32.0);
        let at = Ground::new(&orbit()).inside(way * 40.0, 0.6);
        put(&mut app, e, at);
        next_wave(&mut app, 0);
        let m = lit(&app)[0];
        assert!(m.distance(at) <= def.near, "{m} for {at}");
        closest = closest.min(clear_of_walls(m, def.tile));
        assert!(closest >= def.border - 1e-3, "{m} for {at}: {closest}");
    }
    assert!(closest < def.border + 1.0, "but not far from it: {closest}");
}

#[test]
fn every_wave_has_a_panel_near_each_fighter() {
    let def = def();
    let mut app = app();
    let places = [
        Vec2::ZERO,
        Vec2::new(1.0, 2.0),
        // In a corner between a straight wall and a slanted one.
        Vec2::new(wall() * (PI / 8.0).tan() - 0.5, wall() - 1.0),
        Vec2::new(2.5 - wall(), 3.0),
    ];
    let who: Vec<_> = (0..4)
        .map(|i| {
            let at = places[i];
            spawn(
                &mut app,
                i as u8,
                i as u8 % 2,
                Vec3::new(at.x, 0.0, at.y),
                0.0,
            )
        })
        .collect();
    let mut seen: Vec<Vec2> = Vec::new();
    for tick in 1..=def.every as u32 * 12 {
        for (e, at) in who.iter().zip(places) {
            put(&mut app, *e, at);
            let health = Health::full(5000);
            set(&mut app, *e, health);
        }
        step(&mut app);
        let now = lit(&app);
        // They come on time, and go on time.
        let age = tick % def.every as u32;
        let glows = tick >= def.every as u32 && age < (def.warn + def.live) as u32;
        assert_eq!(now.len(), if glows { 4 } else { 0 }, "tick {tick}");
        for (i, m) in now.iter().enumerate() {
            assert!(m.distance(places[i]) <= def.near, "{m} for {i}");
            assert!(on_the_painted_grid(*m, def.tile), "{m}");
            assert!(clear_of_walls(*m, def.tile) >= def.border - 1e-3, "{m}");
            for other in &now[i + 1..] {
                assert!(m.distance(*other) > 2.5 * def.tile, "{m} on {other}");
            }
        }
        if age == 0 {
            seen.extend(now);
        }
    }
    // Not the same places every time.
    seen.sort_by(|a, b| a.x.total_cmp(&b.x).then(a.y.total_cmp(&b.y)));
    seen.dedup();
    assert!(seen.len() > 25, "{}", seen.len());
}

#[test]
fn a_panel_warns_first_and_then_shocks_once() {
    let def = def();
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    next_wave(&mut app, 0);
    let at = lit(&app)[0];
    put(&mut app, e, at);
    for _ in 1..def.warn {
        step(&mut app);
        assert_eq!((lost(&app, e), state(&app, e)), (0, FighterState::Free));
    }
    step(&mut app);
    let damage = (def.damage as f32 * rules().damage_scale(1)).round() as i32;
    let stunned = FighterState::HitStun {
        remaining: def.stun,
    };
    assert_eq!((lost(&app, e), state(&app, e)), (damage, stunned));
    let told = shocks(&mut app);
    assert_eq!(told.len(), 1);
    assert_eq!((told[0].damage, told[0].holds), (damage, def.stun));
    assert_eq!(told[0].wall, None);
    for _ in 0..200 {
        step(&mut app);
    }
    assert_eq!(lost(&app, e), damage);
    assert_eq!(state(&app, e), FighterState::Free);
}

/// Somebody with this done to them the tick before the panel under them goes
/// off. What they lost, and what they do right after.
fn on_a_panel(prepare: impl Fn(&mut App, Entity)) -> (i32, FighterState) {
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    next_wave(&mut app, def().warn - 1);
    let at = lit(&app)[0];
    put(&mut app, e, at);
    prepare(&mut app, e);
    step(&mut app);
    (lost(&app, e), state(&app, e))
}

#[test]
fn a_guard_does_not_help_against_a_panel_but_leaving_the_floor_does() {
    let hit = |s| matches!(s, FighterState::HitStun { .. });
    let (lost, s) = on_a_panel(|app, e| {
        set(app, e, FighterState::Guard);
        input(app, e, Vec2::ZERO, 0.0, Buttons::GUARD);
    });
    assert!(lost > 0 && hit(s), "{lost} {s:?}");

    let in_the_air = |app: &mut App, e| {
        let mut body = app.world_mut().get_mut::<Body>(e).unwrap();
        (body.position.y, body.grounded) = (0.8, false);
    };
    assert_eq!(on_a_panel(in_the_air).0, 0);

    // A dodge goes through it, for as long as nothing hits you in one.
    let dodge = |frame| {
        move |app: &mut App, e| {
            let direction = Vec2::ZERO;
            set(app, e, FighterState::Dodge { frame, direction });
        }
    };
    let safe = RobotDef::load(ROBOT, &rules().archetypes).unwrap();
    let safe = safe.dodge.invuln_until;
    assert_eq!(on_a_panel(dodge(safe - 1)).0, 0);
    assert!(on_a_panel(dodge(safe)).0 > 0);
}

#[test]
fn a_panel_hurts_who_lies_on_it_but_not_who_gets_up() {
    let lying = FighterState::Knockdown {
        remaining: 30,
        lying: 5,
    };
    let (lost, s) = on_a_panel(|app, e| set(app, e, lying));
    assert!(lost > 0);
    let still = FighterState::Knockdown {
        remaining: 29,
        lying: 6,
    };
    assert_eq!(s, still, "neither longer nor shorter on the floor");
    let up = FighterState::GetUp { remaining: 10 };
    assert_eq!(on_a_panel(|app, e| set(app, e, up)).0, 0);
}

#[test]
fn a_panel_never_shortens_a_stun_and_counts_as_a_hit_of_the_combo() {
    let in_a_combo = |app: &mut App, e| {
        set(app, e, FighterState::HitStun { remaining: 60 });
        let combo = ComboTaken {
            hits: 4,
            wear: 4,
            ..default()
        };
        set(app, e, combo);
    };
    let (lost, s) = on_a_panel(in_a_combo);
    let damage = (def().damage as f32 * rules().damage_scale(5)).round() as i32;
    assert_eq!(lost, damage);
    assert_eq!(s, FighterState::HitStun { remaining: 59 });
    // The fifth hit of a combo stuns less than the first.
    let nearly_over = |app: &mut App, e| {
        in_a_combo(app, e);
        set(app, e, FighterState::HitStun { remaining: 5 });
    };
    let (_, s) = on_a_panel(nearly_over);
    let worn = (def().stun as f32 * (1.0 - rules().hitstun_decay * 4.0)).round();
    let remaining = worn as u16;
    assert_eq!(s, FighterState::HitStun { remaining });
}

#[test]
fn super_armour_takes_the_damage_and_goes_on() {
    let r = RobotDef::load(ROBOT, &rules().archetypes).unwrap();
    let power = r.moves.iter().position(|m| m.input == AttackInput::Power);
    let move_index = power.unwrap() as u8;
    let (lost, s) = on_a_panel(|app, e| {
        let strike = FighterState::Attack {
            move_index,
            frame: 5,
            hit_mask: 0,
            connected: false,
            chained: false,
            suspended: false,
            hit_frame: 0,
            struck: 0,
        };
        set(app, e, strike);
    });
    assert!(lost > 0);
    assert!(matches!(s, FighterState::Attack { frame: 6, .. }), "{s:?}");
}

#[test]
fn a_panel_ends_where_its_seven_hexagons_end() {
    let def = def();
    let corner = def.tile / 3f32.sqrt();
    // From the middle: through the sides of two hexagons, between two of them,
    // and up over the point of the first into the gap between the next two.
    for (way, end) in [
        (Vec2::X, 1.5 * def.tile),
        (Vec2::from_angle(PI / 3.0), 1.5 * def.tile),
        (Vec2::Y, 2.0 * corner),
        (Vec2::from_angle(PI / 6.0), 2.0 * corner),
    ] {
        for (far, hurts) in [(0.0, true), (end - 0.03, true), (end + 0.03, false)] {
            let (lost, _) = on_a_panel(|app, e| {
                let at = lit(app)[0] + way * far;
                put(app, e, at);
            });
            assert_eq!(lost > 0, hurts, "{way} {far}");
        }
    }
}

#[test]
fn a_panel_makes_no_difference_between_teams() {
    let mut app = app();
    let who = [0, 1, 2].map(|i| spawn(&mut app, i, i % 2, Vec3::X * i as f32 * 1.1, 0.0));
    next_wave(&mut app, def().warn - 1);
    let at = lit(&app)[0];
    for (i, e) in who.iter().enumerate() {
        put(&mut app, *e, at + Vec2::X * (i as f32 - 1.0) * 1.1);
    }
    step(&mut app);
    assert!(who.iter().all(|e| lost(&app, *e) > 0));
}

#[test]
fn a_panel_can_knock_out() {
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    next_wave(&mut app, def().warn - 1);
    let at = lit(&app)[0];
    put(&mut app, e, at);
    let health = Health {
        current: 10,
        ..get(&app, e)
    };
    set(&mut app, e, health);
    step(&mut app);
    assert!(matches!(state(&app, e), FighterState::KnockedOut { .. }));
    assert!(shocks(&mut app)[0].knocked_out);
}

#[test]
fn practice_has_no_panels_until_you_switch_them_on() {
    let mut app = headless_app(orbit());
    app.insert_resource(rules());
    spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    for _ in 0..def().every * 3 {
        step(&mut app);
        assert!(lit(&app).is_empty());
    }
    app.world_mut().resource_mut::<Panels>().on = true;
    next_wave(&mut app, 10);
    // Off again they are gone at once.
    app.world_mut().resource_mut::<Panels>().on = false;
    step(&mut app);
    assert!(lit(&app).is_empty());
}

#[test]
fn a_panel_starts_a_new_combo_on_somebody_who_can_act() {
    // Whatever they took before.
    let (lost, _) = on_a_panel(|app, e| {
        let combo = ComboTaken {
            hits: 6,
            wear: 6,
            ..default()
        };
        set(app, e, combo);
    });
    assert_eq!(lost, def().damage);
}

#[test]
fn whoever_is_out_gets_no_panel() {
    let mut app = app();
    let who = [0, 1, 2].map(|i| spawn(&mut app, i, i % 2, Vec3::X * i as f32 * 9.0, 0.0));
    for _ in 0..def().every {
        set(&mut app, who[1], FighterState::KnockedOut { ticks: 0 });
        step(&mut app);
    }
    assert_eq!(lit(&app).len(), 2);
}

#[test]
fn going_back_to_the_start_puts_the_panels_out() {
    let mut app = app();
    spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    next_wave(&mut app, 30);
    sim::rounds::back_to_start(app.world_mut());
    assert!(lit(&app).is_empty());
    // And the first wave takes its time again.
    for _ in 1..def().every {
        step(&mut app);
        assert!(lit(&app).is_empty());
    }
    step(&mut app);
    assert!(!lit(&app).is_empty());
}

// ---- in a match

fn a_match(per_side: u8, seed: u64, change: impl Fn(&mut MatchRules, &mut ArenaDef)) -> App {
    let (mut rules, mut arena) = (rules(), orbit());
    rules.mode = MatchMode::Rounds;
    change(&mut rules, &mut arena);
    let teams: Vec<_> = (0..per_side * 2).map(|i| Team(i / per_side)).collect();
    let places = arena.line_up(&teams);
    let mut app = headless_app(arena);
    app.insert_resource(rules);
    app.insert_resource(SimRng::new(seed));
    for (i, p) in places.iter().enumerate() {
        let r = RobotDef::load(ROBOT, &self::rules().archetypes).unwrap();
        let bundle = fighter_bundle(
            PlayerSlot(i as u8),
            teams[i],
            Arc::new(r),
            p.position(),
            p.yaw,
        );
        app.world_mut().spawn((bundle, Bot::default()));
    }
    for mut bot in app
        .world_mut()
        .query::<&mut Bot>()
        .iter_mut(app.world_mut())
    {
        bot.mode = sim::bot::BotMode::Fight;
    }
    app
}

fn phase(app: &App) -> Phase {
    app.world().resource::<MatchState>().phase
}

#[test]
fn panels_start_anew_every_round_and_rest_between_them() {
    let mut app = a_match(1, 7, |_, _| {});
    let mut since_fight = 0u32;
    let (mut waves, mut rounds) = (0, 0);
    let mut before = lit(&app);
    for _ in 0..60 * 200 {
        let fought = matches!(phase(&app), Phase::Fight { .. });
        step(&mut app);
        let now = lit(&app);
        if !fought {
            since_fight = 0;
            assert!(now.is_empty());
        } else {
            since_fight += 1;
            rounds += u32::from(since_fight == 1);
            if before.is_empty() && !now.is_empty() {
                assert_eq!(since_fight % def().every as u32, 0);
                waves += 1;
            }
        }
        before = now;
    }
    assert!(rounds >= 3 && waves >= 2 * rounds, "{rounds} {waves}");
}

#[test]
fn a_decided_round_shocks_nobody() {
    let mut app = a_match(1, 7, |_, _| {});
    while !matches!(phase(&app), Phase::Pause { .. }) {
        step(&mut app);
    }
    shocks(&mut app);
    // Both are thrown at the wall now.
    let who: Vec<Entity> = app
        .world_mut()
        .query_filtered::<Entity, With<Fighter>>()
        .iter(app.world())
        .collect();
    for (i, e) in who.iter().enumerate() {
        let flying = FighterState::Launched {
            full: true,
            floaty: false,
        };
        set(&mut app, *e, flying);
        set(&mut app, *e, ComboTaken::default());
        set(&mut app, *e, Tempo::default());
        let mut body = app.world_mut().get_mut::<Body>(*e).unwrap();
        body.position = Vec3::new(i as f32 * 4.0, 1.0, wall() - 1.6);
        (body.velocity, body.grounded) = (Vec3::new(0.0, 2.0, 12.0), false);
    }
    for _ in 0..60 {
        step(&mut app);
    }
    let bounced = |e: &Entity| get::<Body>(&app, *e).position.z < wall() - 1.6;
    assert!(who.iter().all(bounced));
    assert!(shocks(&mut app).is_empty());
}

#[test]
fn the_same_seed_gives_the_same_panels() {
    let waves = |seed| {
        let mut app = a_match(2, seed, |_, _| {});
        let mut all = Vec::new();
        for _ in 0..1200 {
            step(&mut app);
            all.push(lit(&app));
        }
        all
    };
    assert_eq!(waves(3), waves(3));
    assert_ne!(waves(3), waves(4));
}

/// How often one of these three gets bots in a minute and a half of 2 against 2.
fn bots_caught(notice: u16, by: &str) -> usize {
    let mut caught = 0;
    for seed in 1..=8 {
        let mut app = a_match(2, seed, |rules, arena| {
            rules.bots.panel_notice = notice;
            match by {
                "core" => arena.panels = None,
                "panels" => arena.core = None,
                _ => *arena = foundry(),
            }
        });
        for _ in 0..60 * 90 {
            step(&mut app);
            caught += shocks(&mut app).iter().filter(|s| s.wall.is_none()).count();
        }
    }
    caught
}

#[test]
fn bots_keep_off_floor_that_glows_if_they_can() {
    for by in ["panels", "core", "fire"] {
        let (seeing, blind) = (
            bots_caught(rules().bots.panel_notice, by),
            bots_caught(u16::MAX, by),
        );
        println!("{by}: caught {seeing} times, without looking {blind}");
        assert!(seeing * 5 < blind * 3, "{seeing} against {blind}");
        // Somebody in the middle of a combo has to stay.
        assert!(seeing > 0);
    }
}

/// Whether this spot, seen from the middle of a panel, is on it.
fn on_it(from_middle: Vec2) -> bool {
    let (t, h) = (def().tile, def().tile * 3f32.sqrt() / 2.0);
    let hexagons = [
        (0.0, 0.0),
        (t, 0.0),
        (-t, 0.0),
        (t / 2.0, h),
        (t / 2.0, -h),
        (-t / 2.0, h),
        (-t / 2.0, -h),
    ];
    hexagons.iter().any(|m| {
        let d = (from_middle - Vec2::from(*m)).abs();
        d.x.max(d.x / 2.0 + d.y * 3f32.sqrt() / 2.0) < t / 2.0
    })
}

/// A bot 4 m on one side of the only panel that glows, and somebody who only
/// stands there this far on the other side. Whether the bot steps on it before
/// it is over, and whether it strikes them later.
fn a_bot_and_a_panel(far: f32) -> (bool, bool) {
    let mut app = app();
    let mut calm = rules();
    calm.bots.skill_chance = 0;
    calm.bots.far_skill_chance = 0;
    app.insert_resource(calm);
    let bot = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    let other = spawn(&mut app, 1, 1, Vec3::X * 9.0, 0.0);
    next_wave(&mut app, rules().bots.panel_notice);
    let panel = lit(&app)[0];
    app.world_mut().resource_mut::<Panels>().lit = vec![panel];
    let mode = sim::bot::BotMode::Fight;
    set(&mut app, bot, Bot { mode, ..default() });
    put(&mut app, bot, panel - Vec2::X * 4.0);
    put(&mut app, other, panel + Vec2::X * far);
    let mut stepped_on = false;
    while !lit(&app).is_empty() {
        step(&mut app);
        let at = get::<Body>(&app, bot).position.xz();
        stepped_on |= on_it(at - panel);
    }
    let before = lost(&app, other);
    for _ in 0..120 {
        step(&mut app);
    }
    (stepped_on, lost(&app, other) > before)
}

#[test]
fn a_bot_walks_round_a_panel_on_its_way() {
    assert_eq!(a_bot_and_a_panel(4.0), (false, true));
}

#[test]
fn a_bot_waits_beside_a_panel_until_it_is_over() {
    assert_eq!(a_bot_and_a_panel(-1.0), (false, true));
}

// ---- the core

fn core() -> CoreDef {
    orbit().core.unwrap()
}

/// Practice in Orbit, with its core and without panels.
fn core_app() -> App {
    let mut app = app();
    app.world_mut().resource_mut::<Panels>().on = false;
    app.world_mut().resource_mut::<Core>().on = true;
    app
}

/// Ticks until it shocks, 0 while it does, None while it rests.
fn charge(app: &App) -> Option<u16> {
    let now = app.world().resource::<Core>();
    now.is_lit(&core()).then(|| now.warning(&core()))
}

/// Runs until this many ticks are left before it shocks.
fn until_left(app: &mut App, left: u16) {
    for _ in 0..core().first.max(core().every) + 1 {
        if charge(app) == Some(left) {
            return;
        }
        step(app);
    }
    panic!("it never charges");
}

/// What it has done to everybody by the time it rests again.
fn until_it_rests(app: &mut App) -> Vec<Shocked> {
    let mut all = shocks(app);
    while charge(app).is_some() {
        step(app);
        all.extend(shocks(app));
    }
    all
}

#[test]
fn the_core_rests_then_charges_and_then_shocks() {
    let mut app = core_app();
    let def = core();
    let ticks = def.first + 2 * def.every;
    let all: Vec<_> = (0..ticks)
        .map(|_| {
            step(&mut app);
            let rests_for = app.world().resource::<Core>().rests_for(&def);
            (charge(&app), rests_for)
        })
        .collect();
    for (tick, (now, rests_for)) in (1..).zip(all) {
        let since = if tick < def.first {
            u16::MAX
        } else {
            (tick - def.first) % def.every
        };
        let expected = (since < def.warn + def.live).then(|| def.warn.saturating_sub(since));
        assert_eq!(now, expected, "tick {tick}");
        // And it says beforehand when that will be.
        let next = match since {
            u16::MAX => def.first - tick,
            _ if expected.is_some() => 0,
            _ => def.every - since,
        };
        assert_eq!(rests_for, next, "tick {tick}");
    }
}

#[test]
fn the_core_shocks_everybody_on_it_once() {
    let mut app = core_app();
    let def = core();
    // In both teams, close to its edge all round, on this and on that side.
    let who: Vec<(Entity, bool)> = (0..10)
        .map(|i| {
            let inside = i % 2 == 0;
            let far = def.radius + if inside { -0.02 } else { 0.02 };
            let at = forward(i as f32 * 0.6) * far;
            (spawn(&mut app, i, i / 5, at, 0.0), inside)
        })
        .collect();
    until_left(&mut app, 1);
    assert!(who.iter().all(|(e, _)| lost(&app, *e) == 0));
    step(&mut app);
    for (e, inside) in &who {
        assert_eq!(lost(&app, *e), if *inside { def.damage } else { 0 });
        if *inside {
            assert!(
                matches!(state(&app, *e), FighterState::HitStun { remaining } if remaining == def.stun)
            );
        }
    }
    let all = until_it_rests(&mut app);
    assert_eq!(all.len(), 5);
    assert!(all.iter().all(|s| s.wall.is_none() && s.holds == def.stun));
    // And again the next time.
    until_left(&mut app, 0);
    assert_eq!(until_it_rests(&mut app).len(), 5);
}

#[test]
fn whoever_comes_onto_the_live_core_is_shocked_as_they_touch_it() {
    let mut app = core_app();
    let def = core();
    let walker = spawn(&mut app, 0, 0, Vec3::Z * (def.radius + 1.0), PI);
    let jumper = spawn(&mut app, 1, 0, Vec3::X * 2.0, 0.0);
    until_left(&mut app, 3);
    input(&mut app, walker, -Vec2::Y, PI, Buttons::NONE);
    // In the air as it goes off.
    let mut body = app.world_mut().get_mut::<Body>(jumper).unwrap();
    (body.velocity, body.grounded, body.position.y) = (Vec3::Y * 6.0, false, 0.5);
    let mut when = [None; 2];
    while charge(&app).is_some() {
        let before = [walker, jumper].map(|e| get::<Body>(&app, e));
        step(&mut app);
        for s in shocks(&mut app) {
            let i = s.slot.0 as usize;
            assert_eq!(when[i], None, "once each");
            when[i] = Some(before[i]);
        }
    }
    let [walker, jumper] = when.map(|b| b.expect("shocked"));
    assert!((walker.position.z - def.radius).abs() < 0.15, "{walker:?}");
    assert!(!jumper.grounded && jumper.position.y < 0.3, "{jumper:?}");
}

/// A quarter of a second to see it, and then nobody has to hurry.
#[test]
fn there_is_time_to_walk_off_the_core_from_its_very_middle() {
    for text in [ROBOT, include_str!("../../../assets/robots/vex.ron")] {
        let mut app = core_app();
        let r = RobotDef::load(text, &rules().archetypes).unwrap();
        let e = fighter_bundle(PlayerSlot(0), Team(0), Arc::new(r), Vec3::ZERO, 0.0);
        let e = app.world_mut().spawn(e).id();
        until_left(&mut app, core().warn - 15);
        input(&mut app, e, Vec2::X, 0.0, Buttons::NONE);
        let mut out_at = None;
        while charge(&app).unwrap() > 0 {
            step(&mut app);
            let far = get::<Body>(&app, e).position.length();
            if far > core().radius {
                out_at = out_at.or(charge(&app));
            }
        }
        assert!(out_at.is_some_and(|left| left >= 20), "{out_at:?}");
        assert!(until_it_rests(&mut app).is_empty());
    }
}

/// So nobody is ever shocked by both at once.
#[test]
fn panels_keep_off_the_core_while_it_is_lit() {
    let mut app = core_app();
    app.world_mut().resource_mut::<Panels>().on = true;
    for i in 0..10 {
        spawn(&mut app, i, i, forward(i as f32) * i as f32, 0.0);
    }
    let radius = core().radius;
    // Whether this panel lies on the core with any part of it.
    let on_core = |m: &Vec2| {
        (0..720).any(|i| {
            let spot = Vec2::from_angle(i as f32 * PI / 360.0) * (radius - 0.02);
            on_it(spot - *m)
        }) || m.length() < radius
    };
    let (mut before, mut waves, mut rests) = (Vec::new(), 0, 0);
    for _ in 0..12_000 {
        step(&mut app);
        let now = lit(&app);
        let came = before.is_empty() && !now.is_empty();
        if came && charge(&app).is_some() {
            waves += 1;
            assert!(!now.iter().any(on_core), "{now:?}");
        }
        rests += u32::from(came && charge(&app).is_none() && now.iter().any(on_core));
        // Those that were there before it charged are gone when it shocks.
        assert!(charge(&app) != Some(0) || !now.iter().any(on_core));
        before = now;
    }
    assert!(waves > 3 && rests > 10, "{waves} {rests}");
}

#[test]
fn practice_has_no_live_core_until_you_switch_it_on() {
    let mut app = core_app();
    app.world_mut().resource_mut::<Core>().on = false;
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    for _ in 0..core().first + core().every {
        step(&mut app);
        assert_eq!(charge(&app), None);
    }
    app.world_mut().resource_mut::<Core>().on = true;
    until_left(&mut app, 0);
    assert_eq!(until_it_rests(&mut app).len(), 1);
    // Off again in the middle of it, and back to the start: it rests.
    until_left(&mut app, 5);
    app.world_mut().resource_mut::<Core>().on = false;
    step(&mut app);
    assert_eq!(charge(&app), None);
    app.world_mut().resource_mut::<Core>().on = true;
    until_left(&mut app, 5);
    sim::rounds::back_to_start(app.world_mut());
    assert_eq!(charge(&app), None);
    let before = lost(&app, e);
    for _ in 1..core().first {
        step(&mut app);
        assert_eq!(charge(&app), None);
    }
    assert_eq!(lost(&app, e), before);
}

#[test]
fn the_core_starts_anew_every_round_and_rests_between_them() {
    // They stand there and wait for it, until the time is up.
    let mut app = a_match(1, 7, |rules, _| rules.rounds.fight_ticks = 1500);
    for mut bot in app
        .world_mut()
        .query::<&mut Bot>()
        .iter_mut(app.world_mut())
    {
        bot.mode = sim::bot::BotMode::Stand;
    }
    let (mut since_fight, mut charged) = (0u16, Vec::new());
    for _ in 0..1500 * 4 {
        let fought = matches!(phase(&app), Phase::Fight { .. });
        let before = charge(&app);
        step(&mut app);
        since_fight = if fought { since_fight + 1 } else { 0 };
        if before.is_none() && charge(&app).is_some() {
            charged.push(since_fight);
        }
        assert!(fought || charge(&app).is_none());
    }
    assert_eq!(charged, [core().first; 3]);
}

#[test]
fn a_core_has_to_rest_and_to_warn() {
    let with = |change: &dyn Fn(&mut CoreDef)| {
        let mut arena = orbit();
        change(arena.core.as_mut().unwrap());
        ArenaDef::from_ron(&ron::to_string(&arena).unwrap())
    };
    assert!(with(&|_| {}).is_ok());
    assert!(with(&|c| c.every = c.warn + c.live - 1).is_err());
    // A panel that comes up just before would still be there.
    assert!(with(&|c| c.warn = def().warn + def().live - 1).is_err());
    assert!(with(&|c| c.radius = 0.0).is_err());
}

/// Two bots of two teams at these places as the core begins to charge, one of
/// them only standing there if `stands`. Who was shocked, and whether they
/// fought while it was lit and in the ten seconds after it.
fn bots_and_core(places: [Vec3; 2], stands: bool) -> (Vec<u8>, bool, bool) {
    let mut app = core_app();
    let mut calm = rules();
    (calm.bots.skill_chance, calm.bots.far_skill_chance) = (0, 0);
    app.insert_resource(calm);
    until_left(&mut app, core().warn);
    for (i, at) in (0..).zip(places) {
        let e = spawn(&mut app, i, i, at, 0.0);
        if !stands || i == 0 {
            let mode = sim::bot::BotMode::Fight;
            set(&mut app, e, Bot { mode, ..default() });
        }
    }
    let hits = |app: &mut App| {
        let mut all = app.world_mut().resource_mut::<Messages<HitLanded>>();
        all.drain().count()
    };
    let mut shocked = Vec::new();
    let mut fought = 0;
    while charge(&app).is_some() {
        step(&mut app);
        shocked.extend(shocks(&mut app).iter().map(|s| s.slot.0));
        fought += hits(&mut app);
    }
    let mut later = 0;
    for _ in 0..600 {
        step(&mut app);
        later += hits(&mut app);
    }
    (shocked, fought > 0, later > 0)
}

#[test]
fn bots_walk_off_the_core_and_come_back_when_it_rests() {
    // Both in the middle of it: neither is caught.
    let middle = [Vec3::X * -2.0, Vec3::X * 2.0];
    let (shocked, _, later) = bots_and_core(middle, false);
    assert!(shocked.is_empty() && later, "{shocked:?}");
    // One waits at its edge for somebody who stays on it.
    let (shocked, fought, later) = bots_and_core([Vec3::X * -9.0, Vec3::ZERO], true);
    assert_eq!((shocked, fought, later), (vec![1], false, true));
}

#[test]
fn bots_go_round_the_core_to_each_other() {
    let across = [Vec3::X * -8.0, Vec3::new(8.0, 0.0, 1.0)];
    let (shocked, fought, _) = bots_and_core(across, false);
    assert!(shocked.is_empty() && fought, "{shocked:?} {fought}");
}

// ---- the fire

const FOUNDRY: &str = include_str!("../../../assets/arenas/foundry.ron");
const VEX: &str = include_str!("../../../assets/robots/vex.ron");

fn foundry() -> ArenaDef {
    static READ: LazyLock<ArenaDef> = LazyLock::new(|| ArenaDef::from_ron(FOUNDRY).unwrap());
    READ.clone()
}

fn fire() -> FireDef {
    foundry().fire.unwrap()
}

/// Practice in the Foundry, with its fire.
fn fire_app() -> App {
    let mut app = headless_app(foundry());
    app.insert_resource(rules());
    app.world_mut().resource_mut::<Fire>().on = true;
    app
}

/// Which arc burns or glows, and ticks until it burns, 0 while it does. None
/// while it rests.
fn burning(app: &App) -> Option<(u8, u16)> {
    let now = app.world().resource::<Fire>();
    now.is_lit(&fire()).then(|| (now.arc, now.warning(&fire())))
}

/// Runs until this many ticks are left before this arc burns.
fn until_burning(app: &mut App, arc: u8, left: u16) {
    for _ in 0..fire().first + fire().every * 5 {
        if burning(app) == Some((arc, left)) {
            return;
        }
        step(app);
    }
    panic!("arc {arc} never burns");
}

/// Everybody it has burned by the time it is out.
fn until_it_is_out(app: &mut App) -> Vec<Shocked> {
    let mut all = shocks(app);
    while burning(app).is_some() {
        step(app);
        all.extend(shocks(app));
    }
    all
}

/// On the floor, this far from the middle and this many degrees round, 0 = +Z.
fn round(far: f32, degrees: f32) -> Vec3 {
    let at = forward(degrees.to_radians()) * far;
    at + Vec3::Y * Ground::new(&foundry()).floor_at(at.xz())
}

/// The middle of this arc in degrees.
fn of_arc(arc: u8) -> f32 {
    45.0 + 90.0 * arc as f32
}

#[test]
fn one_arc_glows_then_burns_and_then_the_next_one_going_round() {
    let mut app = fire_app();
    let def = fire();
    let mut arcs = Vec::new();
    for tick in 1..def.first + 9 * def.every {
        step(&mut app);
        let now = *app.world().resource::<Fire>();
        let since = tick.checked_sub(def.first).map(|t| t % def.every);
        let lit = since.filter(|t| *t < def.warn + def.live);
        let left = lit.map(|t| def.warn.saturating_sub(t));
        assert_eq!(burning(&app).map(|b| b.1), left, "tick {tick}");
        // It says beforehand when that will be, and where.
        let next = match since {
            None => def.first - tick,
            _ if lit.is_some() => 0,
            Some(t) => def.every - t,
        };
        assert_eq!(now.rests_for(&def), next, "tick {tick}");
        if since == Some(0) {
            arcs.push(now.arc);
        }
        let going_on = tick < def.first || lit.is_some();
        let shown = arcs.last().map_or(now.arc, |arc| (arc + 1) % 4);
        assert!(going_on || now.arc == shown, "tick {tick}");
    }
    let first = arcs[0];
    assert!(arcs.len() == 9 && first < 4);
    assert!(arcs.iter().zip(0..).all(|(arc, i)| *arc == (first + i) % 4));
}

/// Worked out here once more: 0.8 m on both sides of the edge of the pit, and
/// nothing of it on the stairs.
#[test]
fn it_burns_the_ring_between_the_stairs_and_nothing_else() {
    let mut spots = Vec::new();
    for far in [3.0, 6.0, 7.15, 7.25, 7.9, 8.1, 8.75, 8.85, 11.0] {
        for i in 0..72 {
            spots.push((far, i as f32 * 5.0 + 0.4));
        }
    }
    for arc in 0..4 {
        let mut app = fire_app();
        until_burning(&mut app, arc, 1);
        let ready = *app.world().resource::<Fire>();
        let (mut wrong, mut burned) = (Vec::new(), 0);
        // Eight at a time all round, or they would push each other about.
        for some in 0..81 {
            app.insert_resource(ready);
            let who: Vec<_> = (0..)
                .zip(spots.iter().skip(some).step_by(81))
                .map(|(i, (far, turn))| {
                    let e = spawn(&mut app, i, i / 4, round(*far, *turn), 0.0);
                    (e, *far, *turn)
                })
                .collect();
            step(&mut app);
            for (e, far, turn) in who {
                let off = (turn - of_arc(arc) + 540.0).rem_euclid(360.0) - 180.0;
                let inside = off.abs() < 32.0 && (7.2..8.8).contains(&far);
                burned += u32::from(inside);
                if lost(&app, e) != if inside { fire().damage } else { 0 } {
                    wrong.push((far, turn));
                }
                app.world_mut().despawn(e);
            }
        }
        assert!(wrong.is_empty(), "arc {arc}: {wrong:?}");
        assert!(burned > 40, "{burned}");
    }
}

#[test]
fn the_stairs_never_burn() {
    let ground = Ground::new(&foundry());
    let mut app = fire_app();
    let stairs: Vec<_> = ground.parts.iter().flat_map(|p| &p.stairs).collect();
    assert_eq!(stairs.len(), 4);
    // Left and right on each of them, at the height where the grate ends.
    for (i, s) in (0..).zip(&stairs) {
        for (k, side) in (0..).zip([-1.45, 1.45]) {
            let at = s.top + s.down * 0.3 + s.down.perp() * side;
            let at = Vec3::new(at.x, ground.floor_at(at), at.y);
            spawn(&mut app, i * 2 + k, 0, at, 0.0);
        }
    }
    for _ in 0..fire().first + 4 * fire().every {
        step(&mut app);
        assert_eq!(shocks(&mut app), []);
    }
}

#[test]
fn fire_burns_everybody_in_it_once_whatever_their_team_and_guard() {
    let mut app = fire_app();
    let def = fire();
    // Above and below, two teams, two of them behind their guard.
    let who: Vec<Entity> = (0..6)
        .map(|i| {
            let far = if i % 2 == 0 { 7.5 } else { 8.5 };
            spawn(&mut app, i, i % 2, round(far, 25.0 + 8.0 * i as f32), 0.0)
        })
        .collect();
    for e in [who[2], who[3]] {
        input(&mut app, e, Vec2::ZERO, 0.0, Buttons::GUARD);
    }
    until_burning(&mut app, 0, 1);
    assert!(who.iter().all(|e| lost(&app, *e) == 0));
    step(&mut app);
    for e in &who {
        assert_eq!(lost(&app, *e), def.damage);
        assert_eq!(
            state(&app, *e),
            FighterState::HitStun {
                remaining: def.stun
            }
        );
    }
    let all = until_it_is_out(&mut app);
    assert_eq!(all.len(), 6, "once each");
    assert!(
        all.iter()
            .all(|s| s.burns && s.wall.is_none() && s.holds == def.stun)
    );
    // And again when it comes round.
    until_burning(&mut app, 0, 0);
    assert_eq!(until_it_is_out(&mut app).len(), 6);
}

/// Somebody who runs straight at the middle of a burning arc from this far out,
/// and presses this `before` metres from its edge. Whether they come out on the
/// other side, and whether it burned them.
fn run_through(text: &str, press: Buttons, before: f32) -> (bool, bool) {
    let mut app = fire_app();
    let r = Arc::new(RobotDef::load(text, &rules().archetypes).unwrap());
    until_burning(&mut app, 0, 0);
    let (from, to) = (round(11.5, 45.0), round(5.0, 45.0));
    let way = (to - from).xz().normalize();
    let bundle = fighter_bundle(PlayerSlot(0), Team(0), r, from, PI + PI / 4.0);
    let e = app.world_mut().spawn(bundle).id();
    for _ in 0..100 {
        let far = get::<Body>(&app, e).position.xz().length();
        let now = far < fire().to + before && press != Buttons::NONE;
        let press = if now { press } else { Buttons::NONE };
        input(&mut app, e, way, PI + PI / 4.0, press);
        step(&mut app);
    }
    assert!(burning(&app).is_some(), "it has to burn all the time");
    let through = get::<Body>(&app, e).position.xz().length() < fire().from;
    (through, !shocks(&mut app).is_empty())
}

#[test]
fn a_good_jump_goes_over_it_and_a_good_dodge_through_it() {
    for text in [ROBOT, VEX] {
        assert!(run_through(text, Buttons::NONE, 0.0).1, "walking");
        for (press, name) in [(Buttons::JUMP, "jump"), (Buttons::DODGE, "dodge")] {
            // In steps of a tenth of a metre: from where you can press.
            let good: Vec<f32> = (0..30)
                .map(|i| i as f32 * 0.1)
                .filter(|before| run_through(text, press, *before) == (true, false))
                .collect();
            println!("{name}: {good:?}");
            // Not anywhere, and not only on one tick.
            assert!((3..25).contains(&good.len()), "{name}: {good:?}");
        }
    }
}

/// Nobody jumps over it out of the pit: there you take the stairs, or wait.
#[test]
fn out_of_the_pit_no_jump_goes_over_it() {
    for text in [ROBOT, VEX] {
        for i in 0..40 {
            let mut app = fire_app();
            let r = Arc::new(RobotDef::load(text, &rules().archetypes).unwrap());
            until_burning(&mut app, 0, 0);
            let way = forward(PI / 4.0).xz();
            let from = round(4.0, 45.0);
            let bundle = fighter_bundle(PlayerSlot(0), Team(0), r, from, PI / 4.0);
            let e = app.world_mut().spawn(bundle).id();
            for tick in 0..90 {
                let press = if tick == i {
                    Buttons::JUMP
                } else {
                    Buttons::NONE
                };
                input(&mut app, e, way, PI / 4.0, press);
                step(&mut app);
            }
            assert!(!shocks(&mut app).is_empty(), "jumped on tick {i}");
        }
    }
}

/// Whoever is thrown through it low enough is burned and flies on as if nothing
/// had been there; higher up it does not reach them.
#[test]
fn thrown_through_it_they_take_the_damage_and_fly_on() {
    let fly = |high: f32, burns: bool| {
        let mut app = fire_app();
        app.world_mut().resource_mut::<Fire>().on = burns;
        if burns {
            until_burning(&mut app, 0, 0);
        }
        let way = forward(PI / 4.0);
        let e = spawn(&mut app, 0, 0, way * 10.0 + Vec3::Y * high, 0.0);
        let flying = FighterState::Launched {
            full: true,
            floaty: false,
        };
        set(&mut app, e, flying);
        let before = ComboTaken {
            hits: 2,
            damage: 300,
            ..default()
        };
        set(&mut app, e, before);
        let mut body = app.world_mut().get_mut::<Body>(e).unwrap();
        (body.velocity, body.grounded) = (way * -9.0 + Vec3::Y * 2.0, false);
        let mut way = Vec::new();
        for _ in 0..25 {
            step(&mut app);
            way.push(get::<Body>(&app, e));
        }
        (way, shocks(&mut app), get::<ComboTaken>(&app, e).hits)
    };
    let (way, burned, hits) = fly(0.5, true);
    assert_eq!(burned.len(), 1);
    assert_eq!((hits, burned[0].holds), (3, 0), "a hit of the combo");
    let scaled = fire().damage as f32 * rules().damage_scale(3);
    assert_eq!(burned[0].damage, scaled.round() as i32);
    assert_eq!(way, fly(0.5, false).0);
    assert_eq!(fly(1.6, true).1, []);
}

#[test]
fn lying_in_it_hurts_and_getting_up_does_not() {
    let lying = FighterState::Knockdown {
        remaining: 60,
        lying: 20,
    };
    for (now, burned) in [(lying, 1), (FighterState::GetUp { remaining: 200 }, 0)] {
        let mut app = fire_app();
        let e = spawn(&mut app, 0, 0, round(8.4, 45.0), 0.0);
        until_burning(&mut app, 0, 1);
        set(&mut app, e, now);
        step(&mut app);
        let all = shocks(&mut app);
        assert_eq!(all.len(), burned, "{now:?}");
        assert!(
            all.iter()
                .all(|s| s.holds == 0 && s.damage == fire().damage)
        );
        assert!(!matches!(state(&app, e), FighterState::HitStun { .. }));
    }
}

#[test]
fn practice_has_no_fire_until_you_switch_it_on() {
    let mut app = fire_app();
    app.world_mut().resource_mut::<Fire>().on = false;
    for _ in 0..fire().first + fire().every {
        step(&mut app);
        assert_eq!(burning(&app), None);
    }
    app.world_mut().resource_mut::<Fire>().on = true;
    until_burning(&mut app, 2, 5);
    // Off again in the middle of it, and back to the start: it is out.
    app.world_mut().resource_mut::<Fire>().on = false;
    step(&mut app);
    assert_eq!(burning(&app), None);
    app.world_mut().resource_mut::<Fire>().on = true;
    until_burning(&mut app, 1, 0);
    sim::rounds::back_to_start(app.world_mut());
    for _ in 1..fire().first {
        assert_eq!(burning(&app), None);
        step(&mut app);
    }
}

/// Every round it starts its time anew, and where it begins is up to chance.
#[test]
fn the_fire_starts_anew_every_round_and_rests_between_them() {
    let begins = |seed: u64| {
        let mut app = a_match(1, seed, |rules, arena| {
            *arena = foundry();
            rules.rounds.fight_ticks = 900;
        });
        let mut stand = app.world_mut().query::<&mut Bot>();
        for mut bot in stand.iter_mut(app.world_mut()) {
            bot.mode = sim::bot::BotMode::Stand;
        }
        let (mut since_fight, mut begun) = (0u16, Vec::new());
        for _ in 0..900 * 4 {
            let fought = matches!(phase(&app), Phase::Fight { .. });
            let before = burning(&app);
            step(&mut app);
            since_fight = if fought { since_fight + 1 } else { 0 };
            if let Some((arc, _)) = burning(&app).filter(|_| before.is_none()) {
                begun.push((since_fight, arc));
            }
            assert!(fought || burning(&app).is_none());
        }
        begun
    };
    let mut firsts = Vec::new();
    for seed in 1..=6 {
        let all = begins(seed);
        assert_eq!(all, begins(seed), "the same seed, the same fire");
        let first = |(since, arc): &(u16, u8)| (*since == fire().first).then_some(*arc);
        let rounds: Vec<u8> = all.iter().filter_map(first).collect();
        assert!(rounds.len() >= 3, "{all:?}");
        firsts.extend(rounds);
    }
    assert!((0..4).all(|arc| firsts.contains(&arc)), "{firsts:?}");
}

#[test]
fn a_fire_that_makes_no_sense_is_refused() {
    let with = |change: &dyn Fn(&mut FireDef)| {
        let mut arena = foundry();
        change(arena.fire.as_mut().unwrap());
        ArenaDef::from_ron(&ron::to_string(&arena).unwrap())
    };
    assert!(with(&|_| {}).is_ok());
    assert!(with(&|f| f.every = f.warn + f.live).is_err());
    assert!(with(&|f| f.to = f.from).is_err());
    assert!(with(&|f| f.from = 0.0).is_err());
    assert!(with(&|f| f.arcs = 0).is_err());
    assert!(with(&|f| f.wide = 91.0).is_err());
}

/// A bot and somebody who only stands there, or two bots, as they notice that an
/// arc glows.
#[derive(Debug, Default, PartialEq)]
struct AtFire {
    /// Of two bots only until one hit the other. Then they knock each other
    /// into it.
    burned: Vec<u8>,
    /// How far from the middle the first one was as it began to burn.
    far: f32,
    /// Whether the first one jumped while it was lit.
    jumped: bool,
    /// Whether the two got to each other on the same floor while it was lit, and
    /// whether they fought in the ten seconds after it.
    met: bool,
    later: bool,
}

fn bots_and_fire(places: [Vec3; 2], stands: bool, skills: u32) -> AtFire {
    let mut app = fire_app();
    let mut rules = rules();
    (rules.bots.skill_chance, rules.bots.far_skill_chance) = (skills, skills);
    until_burning(&mut app, 0, fire().warn - rules.bots.panel_notice);
    app.insert_resource(rules);
    let who = [0, 1].map(|i| spawn(&mut app, i, i, places[i as usize], 0.0));
    for e in &who[..if stands { 1 } else { 2 }] {
        let mode = sim::bot::BotMode::Fight;
        set(&mut app, *e, Bot { mode, ..default() });
    }
    let hit = |app: &mut App| {
        let mut all = app.world_mut().resource_mut::<Messages<HitLanded>>();
        all.drain().count() > 0
    };
    let (mut seen, mut fought) = (AtFire::default(), false);
    while burning(&app).is_some() {
        step(&mut app);
        let burned = shocks(&mut app);
        fought |= hit(&mut app);
        if !fought || stands {
            seen.burned.extend(burned.iter().map(|s| s.slot.0));
        }
        let [body, other] = who.map(|e| get::<Body>(&app, e));
        let apart = body.position - other.position;
        seen.met |= apart.length() < 2.0 && apart.y.abs() < 0.3;
        seen.jumped |= body.velocity.y > 2.0;
        if burning(&app) == Some((0, 0)) && seen.far == 0.0 {
            seen.far = body.position.xz().length();
        }
    }
    hit(&mut app);
    for _ in 0..600 {
        step(&mut app);
        seen.later |= hit(&mut app);
    }
    seen
}

#[test]
fn bots_walk_off_the_fire_and_wait_outside() {
    // Above and below, one against the other right across it.
    let seen = bots_and_fire([round(8.5, 45.0), round(7.5, 45.0)], false, 0);
    assert!(seen.burned.is_empty() && seen.later, "{seen:?}");
    // Neither goes in after somebody who stays in it, from both sides.
    for far in [11.0, 4.0] {
        let seen = bots_and_fire([round(far, 45.0), round(8.5, 45.0)], true, 0);
        assert!(seen.burned == [1] && seen.later, "from {far}: {seen:?}");
    }
    // Off it on the side they are on, not through all of it.
    let seen = bots_and_fire([round(8.6, 45.0), round(5.0, 45.0)], true, 0);
    assert!(seen.burned.is_empty() && seen.far > 8.8, "{seen:?}");
}

/// No dash and no leap through it, however much they like skills, only blades.
#[test]
fn bots_use_no_skill_that_takes_them_through_the_fire() {
    for (from, to) in [(9.2, 6.7), (6.7, 9.2), (9.6, 6.0), (6.0, 9.6)] {
        for turn in [45.0, 55.0, 35.0] {
            let seen = bots_and_fire([round(from, turn), round(to, turn)], true, 100);
            assert!(!seen.burned.contains(&0), "from {from} at {turn}: {seen:?}");
            assert!(seen.later, "from {from} at {turn}: {seen:?}");
        }
    }
}

/// While it burns they come to each other by the stairs beside it, and don't
/// stop in front of it, however close the other one is.
#[test]
fn bots_go_round_the_fire_to_each_other() {
    for (from, to) in [(10.5, 4.0), (4.0, 10.5), (9.1, 6.9), (6.9, 9.1)] {
        for turn in [45.0, 60.0, 30.0] {
            let seen = bots_and_fire([round(from, turn), round(to, turn)], true, 0);
            println!("from {from} at {turn}: {seen:?}");
            assert!(seen.burned.is_empty(), "from {from} at {turn}: {seen:?}");
            assert!(seen.met && !seen.jumped, "from {from} at {turn}: {seen:?}");
        }
    }
}
