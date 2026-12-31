//! What the arena does to fighters: the wire on its walls, the panels in its
//! floor (DECISIONS #97).

use std::sync::Arc;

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
    ArenaDef::from_ron(ORBIT).unwrap()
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
    while lit(app).is_empty() {
        step(app);
    }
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
    assert!(s.wire && s.slot == PlayerSlot(1) && !s.knocked_out);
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

#[test]
fn every_wave_has_a_panel_near_each_fighter() {
    let def = def();
    let mut app = app();
    let places = [
        Vec2::ZERO,
        Vec2::new(1.0, 2.0),
        Vec2::splat(wall() - 1.0),
        Vec2::new(-20.0, 3.0),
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
            let to_wall = wall() - m.abs().max_element() - 1.5 * def.tile;
            assert!(to_wall >= def.border - 1e-3, "{to_wall}");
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
    assert!(!told[0].wire);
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

/// How often panels shock bots in a minute and a half of 2 against 2.
fn bots_caught(notice: u16) -> usize {
    let mut caught = 0;
    for seed in 1..=8 {
        let mut app = a_match(2, seed, |rules, _| rules.bots.panel_notice = notice);
        for _ in 0..60 * 90 {
            step(&mut app);
            caught += shocks(&mut app).iter().filter(|s| !s.wire).count();
        }
    }
    caught
}

#[test]
fn bots_keep_off_panels_that_glow_if_they_can() {
    let (seeing, blind) = (
        bots_caught(rules().bots.panel_notice),
        bots_caught(u16::MAX),
    );
    println!("caught {seeing} times, without looking {blind}");
    assert!(seeing * 5 < blind * 3, "{seeing} against {blind}");
    // Somebody in the middle of a combo has to stay.
    assert!(seeing > 0);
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
