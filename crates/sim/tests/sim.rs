//! Headless tests: scripted inputs for N ticks give expected results.

use std::sync::Arc;

use bevy::prelude::*;
use sim::bot::{Bot, BotMode};
use sim::*;

const ROBOT: &str = include_str!("../../../assets/robots/striker.ron");
const ARENA: &str = include_str!("../../../assets/arenas/practice_bay.ron");
const ORBIT: &str = include_str!("../../../assets/arenas/orbit.ron");
const RULES: &str = include_str!("../../../assets/rules/combat.ron");

/// No combo may take more than this share of a fighter's total durability
/// (health + armor). A full combo is meant to be about a third of a tank.
const COMBO_DAMAGE_CEILING: f32 = 0.45;

fn ceiling() -> i32 {
    let r = robot();
    ((r.max_health + r.max_armor) as f32 * COMBO_DAMAGE_CEILING) as i32
}

/// Damage the Striker deals with a move's base damage, as the n-th combo hit.
fn dealt(base: i32, hit: u16) -> i32 {
    let rules = MatchRules::from_ron(RULES).unwrap();
    (base as f32 * rules.damage_scale(hit) * rules.archetype_damage(robot().archetype)).round()
        as i32
}

fn robot() -> Arc<RobotDef> {
    let rules = MatchRules::from_ron(RULES).expect("rules parse");
    Arc::new(RobotDef::load(ROBOT, &rules.archetypes).expect("robot parses"))
}

fn mv(id: &str) -> MoveDef {
    let r = robot();
    r.moves[r.move_index(id).unwrap()].clone()
}

fn app() -> App {
    let mut app = headless_app(ArenaDef::from_ron(ARENA).expect("arena parses"));
    let mut rules = MatchRules::from_ron(RULES).expect("rules parse");
    rules.refill = false;
    app.insert_resource(rules);
    app
}

fn spawn(app: &mut App, slot: u8, team: u8, pos: Vec3, yaw: f32) -> Entity {
    // Most tests use a robot without armor so damage numbers are easy to
    // check; armor has its own test.
    let mut r = (*robot()).clone();
    r.max_armor = 0;
    spawn_robot(app, slot, team, pos, yaw, Arc::new(r))
}

fn spawn_robot(app: &mut App, slot: u8, team: u8, pos: Vec3, yaw: f32, r: Arc<RobotDef>) -> Entity {
    app.world_mut()
        .spawn(fighter_bundle(PlayerSlot(slot), Team(team), r, pos, yaw))
        .id()
}

/// Input that keeps aiming along `yaw`.
fn input(app: &mut App, e: Entity, dir: Vec2, yaw: f32, b: Buttons) {
    app.world_mut()
        .get_mut::<ControlInput>(e)
        .unwrap()
        .set(PlayerInput::new(dir, yaw, b));
}

fn body(app: &App, e: Entity) -> Body {
    *app.world().get::<Body>(e).unwrap()
}

fn state(app: &App, e: Entity) -> FighterState {
    *app.world().get::<FighterState>(e).unwrap()
}

fn health(app: &App, e: Entity) -> i32 {
    app.world().get::<Health>(e).unwrap().current
}

fn drain_hits(app: &mut App) -> Vec<HitLanded> {
    app.world_mut()
        .resource_mut::<Messages<HitLanded>>()
        .drain()
        .collect()
}

fn run(app: &mut App, ticks: u32) {
    for _ in 0..ticks {
        step(app);
    }
}

/// Press `b` for one tick (aiming along `yaw`), then release.
fn tap(app: &mut App, e: Entity, yaw: f32, b: Buttons) {
    input(app, e, Vec2::ZERO, yaw, b);
    step(app);
    input(app, e, Vec2::ZERO, yaw, Buttons::NONE);
}

const PI: f32 = std::f32::consts::PI;

/// Attacker at the origin aiming +Z (yaw 0), defender in reach facing it.
fn duel(defender_team: u8) -> (App, Entity, Entity) {
    let mut app = app();
    let a = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    let d = spawn(&mut app, 1, defender_team, Vec3::new(0.0, 0.0, 1.5), PI);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
    (app, a, d)
}

#[test]
fn content_files_are_valid() {
    let r = robot();
    assert!(r.find_move(AttackInput::Light, None, false).is_some());
    assert!(
        r.find_move(AttackInput::Heavy, Some("slash1"), false)
            .is_some()
    );
    let a = ArenaDef::from_ron(ARENA).unwrap();
    assert!(a.spawns.len() >= 2);
}

#[test]
fn arenas_all_load_and_stop_you_at_their_own_walls() {
    let folder = format!("{}/../../assets/arenas", env!("CARGO_MANIFEST_DIR"));
    let mut sizes = Vec::new();
    for file in std::fs::read_dir(folder).unwrap() {
        let path = file.unwrap().path();
        let arena = ArenaDef::from_ron(&std::fs::read_to_string(&path).unwrap()).unwrap();
        assert_eq!(path.file_stem().unwrap().to_str().unwrap(), arena.id);
        let (hx, hz) = arena.half_extents;
        for s in &arena.spawns {
            let p = s.position();
            assert!(p.x.abs() < hx - 1.0 && p.z.abs() < hz - 1.0, "{}", arena.id);
        }
        sizes.push((arena.id.clone(), hx * 2.0));
        let mut app = headless_app(arena);
        let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
        input(&mut app, e, Vec2::Y, 0.0, Buttons::NONE);
        run(&mut app, (hz / robot().walk_speed * 60.0) as u32 + 60);
        let limit = hz - robot().radius;
        assert!((body(&app, e).position.z - limit).abs() < 1e-3);
    }
    sizes.sort_by(|a, b| a.0.cmp(&b.0));
    let expected = [("orbit".into(), 60.0), ("practice_bay".into(), 30.0)];
    assert_eq!(sizes, expected);
}

#[test]
fn walking_for_one_second_covers_walk_speed_and_faces_aim() {
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    // Strafe right (+X) while aiming forward (+Z).
    input(&mut app, e, Vec2::X, 0.0, Buttons::NONE);
    run(&mut app, 60);
    let b = body(&app, e);
    assert!(
        (b.position.x - robot().walk_speed).abs() < 0.05,
        "x = {}",
        b.position.x
    );
    assert!(b.facing.abs() < 1e-3, "kept facing the aim while strafing");
}

#[test]
fn turning_follows_the_mouse_aim() {
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    input(&mut app, e, Vec2::ZERO, PI / 2.0, Buttons::NONE);
    run(&mut app, 30);
    assert!((body(&app, e).facing - PI / 2.0).abs() < 1e-3);
}

#[test]
fn backpedal_is_slower() {
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    input(&mut app, e, Vec2::new(0.0, -1.0), 0.0, Buttons::NONE);
    run(&mut app, 60);
    let r = robot();
    assert!((body(&app, e).position.z + r.walk_speed * r.backpedal).abs() < 0.05);
}

#[test]
fn ten_idle_fighters_tick_cleanly() {
    let mut app = app();
    let mut ids = Vec::new();
    for i in 0..10u8 {
        let pos = Vec3::new(-12.0 + i as f32 * 2.6, 0.0, 0.0);
        ids.push((spawn(&mut app, i, i % 2, pos, 0.0), pos));
    }
    run(&mut app, 600);
    for (e, pos) in ids {
        assert_eq!(body(&app, e).position, pos);
    }
    assert_eq!(app.world().resource::<SimTick>().0, 600);
}

#[test]
fn jump_leaves_and_returns_to_the_ground() {
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    tap(&mut app, e, 0.0, Buttons::JUMP);
    assert!(!body(&app, e).grounded);
    let r = robot();
    let expected = (2.0 * r.jump_velocity / r.gravity * 60.0).round() as i32;
    let mut ticks = 1;
    while !body(&app, e).grounded {
        step(&mut app);
        ticks += 1;
        assert!(ticks < 200, "never landed");
    }
    assert!(
        (ticks - expected).abs() <= 2,
        "airtime {ticks}, expected ~{expected}"
    );
}

#[test]
fn fighters_stay_inside_the_arena_and_apart() {
    let mut app = app();
    let a = spawn(&mut app, 0, 0, Vec3::new(0.0, 0.0, -3.0), 0.0);
    let b = spawn(&mut app, 1, 1, Vec3::new(0.0, 0.0, 3.0), PI);
    input(&mut app, a, Vec2::Y, 0.0, Buttons::NONE);
    run(&mut app, 120);
    let d = body(&app, a).position.distance(body(&app, b).position);
    assert!(d >= 2.0 * robot().radius - 1e-3, "overlap: {d}");
    input(&mut app, a, Vec2::new(1.0, 1.0), 0.0, Buttons::NONE);
    run(&mut app, 600);
    let limit = 15.0 - robot().radius;
    let p = body(&app, a).position;
    assert!(p.x <= limit + 1e-4 && p.z <= limit + 1e-4);
}

#[test]
fn light_hits_on_its_first_active_tick_for_its_damage() {
    let (mut app, a, d) = duel(1);
    let slash = mv("slash1");
    tap(&mut app, a, 0.0, Buttons::LIGHT); // tick 0
    run(&mut app, 40);
    let hits = drain_hits(&mut app);
    assert_eq!(hits.len(), 1, "exactly one hit per move instance");
    assert_eq!(hits[0].tick, slash.startup as u64);
    assert_eq!(hits[0].damage, dealt(slash.damage, 1));
    assert_eq!(health(&app, d), robot().max_health - dealt(slash.damage, 1));
}

#[test]
fn attacks_go_where_you_aim() {
    let (mut app, a, _d) = duel(1);
    // Aim away from the defender: the slash whiffs.
    tap(&mut app, a, PI, Buttons::LIGHT);
    run(&mut app, 40);
    assert!(drain_hits(&mut app).is_empty());
}

#[test]
fn same_team_takes_no_damage() {
    let (mut app, a, d) = duel(0);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 40);
    assert!(drain_hits(&mut app).is_empty());
    assert_eq!(health(&app, d), robot().max_health);
}

/// Press `b` every `every` ticks for `ticks` ticks; returns hits.
fn mash(app: &mut App, a: Entity, b: Buttons, every: u32, ticks: u32) -> Vec<HitLanded> {
    let mut hits = Vec::new();
    for t in 0..ticks {
        let pressed = if t % every == 0 { b } else { Buttons::NONE };
        input(app, a, Vec2::ZERO, 0.0, pressed);
        step(app);
        hits.extend(drain_hits(app));
    }
    hits
}

#[test]
fn light_string_is_four_hits() {
    let (mut app, a, _d) = duel(1);
    let hits = mash(&mut app, a, Buttons::LIGHT, 4, 110);
    let ids: Vec<_> = hits.iter().map(|h| h.move_id.as_str()).collect();
    assert_eq!(
        ids,
        ["slash1", "slash2", "spinning_cut", "heavy_finisher"],
        "{hits:?}"
    );
    assert_eq!(hits[3].combo_hits, 4, "all four hits combo");
    // Even mashed, hits land about 17-22 frames apart (readable swings).
    for w in hits.windows(2) {
        let gap = w[1].tick - w[0].tick;
        assert!((15..=26).contains(&gap), "gap {gap}: {hits:?}");
    }
}

#[test]
fn light_heavy_launches() {
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 8);
    tap(&mut app, a, 0.0, Buttons::HEAVY);
    let mut launched = false;
    for _ in 0..40 {
        step(&mut app);
        launched |= matches!(state(&app, d), FighterState::Launched { .. });
    }
    let ids: Vec<_> = drain_hits(&mut app)
        .into_iter()
        .map(|h| h.move_id)
        .collect();
    assert_eq!(ids, ["slash1", "rising_cut"]);
    assert!(launched);
}

#[test]
fn launcher_then_air_attacks_juggle() {
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 8);
    tap(&mut app, a, 0.0, Buttons::HEAVY);
    // Wait for the launch, then jump after the defender and hit in the air.
    while !matches!(state(&app, d), FighterState::Launched { .. }) {
        step(&mut app);
    }
    while !matches!(state(&app, a), FighterState::Free) {
        step(&mut app);
    }
    tap(&mut app, a, 0.0, Buttons::JUMP);
    run(&mut app, 4);
    let hits = mash(&mut app, a, Buttons::LIGHT, 5, 40);
    let air: Vec<_> = hits
        .iter()
        .filter(|h| h.move_id.starts_with("air"))
        .collect();
    assert!(!air.is_empty(), "air attacks connected: {hits:?}");
    assert!(
        air.iter().all(|h| h.combo_hits >= 3),
        "juggle continues the combo"
    );
}

#[test]
fn spamming_cannot_lock_a_defender_forever() {
    // Mash every pattern at every rhythm for 10 s; the defender must get a
    // chance to act (be Free) at some point in every second-long window.
    for pattern in [
        Buttons::LIGHT,
        Buttons::HEAVY,
        Buttons::LIGHT | Buttons::HEAVY,
    ] {
        for every in [1, 3, 5, 8] {
            let (mut app, a, d) = duel(1);
            let mut free_streak_gap = 0;
            let mut worst_gap = 0;
            let mut worst_combo = 0;
            for t in 0..600u32 {
                // Alternate L and R when both are in the pattern.
                let b = if pattern == (Buttons::LIGHT | Buttons::HEAVY) {
                    if (t / every) % 2 == 0 {
                        Buttons::LIGHT
                    } else {
                        Buttons::HEAVY
                    }
                } else {
                    pattern
                };
                let pressed = if t % every == 0 { b } else { Buttons::NONE };
                input(&mut app, a, Vec2::ZERO, 0.0, pressed);
                // Keep the attacker on top of the defender.
                let (pa, pd) = (body(&app, a).position, body(&app, d).position);
                if pa.distance(pd) > 1.6 {
                    let dir = Vec2::new(pd.x - pa.x, pd.z - pa.z).normalize();
                    input(&mut app, a, dir, 0.0, pressed);
                }
                step(&mut app);
                for h in drain_hits(&mut app) {
                    worst_combo = worst_combo.max(h.combo_damage);
                }
                if matches!(
                    state(&app, d),
                    FighterState::Free | FighterState::GetUp { .. }
                ) {
                    free_streak_gap = 0;
                } else {
                    free_streak_gap += 1;
                    worst_gap = worst_gap.max(free_streak_gap);
                }
            }
            assert!(
                worst_gap < 240,
                "defender locked for {worst_gap} ticks mashing {pattern:?} every {every}"
            );
            let ceiling = ceiling();
            assert!(
                worst_combo <= ceiling,
                "combo did {worst_combo} damage mashing {pattern:?} every {every}"
            );
        }
    }
}

#[test]
fn guard_blocks_light_attacks_and_costs_stamina() {
    let (mut app, a, d) = duel(1);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::GUARD);
    step(&mut app);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 30);
    let hits = drain_hits(&mut app);
    assert_eq!(hits.len(), 1);
    assert!(hits[0].blocked);
    assert_eq!(health(&app, d), robot().max_health);
    assert!(app.world().get::<Meters>(d).unwrap().stamina < robot().max_stamina as f32);
}

#[test]
fn guard_does_not_cover_the_back() {
    let (mut app, a, d) = duel(1);
    // Defender guards facing away from the attacker.
    input(&mut app, d, Vec2::ZERO, 0.0, Buttons::GUARD);
    run(&mut app, 20);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 30);
    let hits = drain_hits(&mut app);
    assert!(!hits[0].blocked);
    assert!(health(&app, d) < robot().max_health);
}

/// Guarding costs you your feet: no running, no creeping, only turning.
#[test]
fn guarding_keeps_you_on_the_spot() {
    for (name, r) in [("striker", robot()), ("vex", vex())] {
        for stick in [Vec2::X, Vec2::NEG_X, Vec2::Y, Vec2::NEG_Y] {
            let mut app = app();
            let e = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, r.clone());
            // Out of a full run, with the stick still held.
            input(&mut app, e, stick, 0.0, Buttons::NONE);
            run(&mut app, 20);
            let from = body(&app, e).position;
            assert!(from.length() > 1.0, "{name} was running");
            input(&mut app, e, stick, 1.0, Buttons::GUARD);
            run(&mut app, 60);
            assert_eq!(state(&app, e), FighterState::Guard);
            let b = body(&app, e);
            assert!(
                b.position.distance(from) < 0.001,
                "{name} went {:.2} m while guarding",
                b.position.distance(from)
            );
            assert!(
                (b.facing - 1.0).abs() < 0.01,
                "{name} still turns to the aim"
            );
            // Letting go gives the feet back.
            input(&mut app, e, stick, 1.0, Buttons::NONE);
            run(&mut app, 20);
            assert!(body(&app, e).position.distance(from) > 1.0);
        }
    }
}

/// Only guarding stops you: holding a power attack you can still walk, very
/// slowly and equally fast for both fighters.
#[test]
fn charging_holds_you_on_the_spot() {
    // Holding heavy, and Striker's skills with a hold version. Even out of a
    // run and with the stick held, you only turn to the aim.
    for (name, r, button) in [
        ("striker R", robot(), Buttons::HEAVY),
        ("striker Q", robot(), Buttons::SKILL1),
        ("vex R", vex(), Buttons::HEAVY),
    ] {
        for stick in [Vec2::X, Vec2::NEG_X, Vec2::Y, Vec2::NEG_Y] {
            let mut app = app();
            let e = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, r.clone());
            input(&mut app, e, stick, 0.0, Buttons::NONE);
            run(&mut app, 15);
            let from = body(&app, e).position;
            assert!(from.length() > 0.5, "{name} was running");
            input(&mut app, e, stick, 0.5, button);
            run(&mut app, 10);
            let charging = state(&app, e);
            assert!(
                matches!(
                    charging,
                    FighterState::Charging { .. } | FighterState::SkillCharging { .. }
                ),
                "{name} {charging:?}"
            );
            let went = body(&app, e).position.distance(from);
            assert!(went < 0.001, "{name} went {went:.2} m");
            assert!((body(&app, e).facing - 0.5).abs() < 0.01, "{name} turns");
        }
    }
}

#[test]
fn power_attack_breaks_guard() {
    let (mut app, a, d) = duel(1);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::GUARD);
    step(&mut app);
    // Hold heavy past the charge threshold.
    input(&mut app, a, Vec2::ZERO, 0.0, Buttons::HEAVY);
    run(&mut app, robot().charge_ticks as u32 + 2);
    input(&mut app, a, Vec2::ZERO, 0.0, Buttons::NONE);
    run(&mut app, 30);
    let hits = drain_hits(&mut app);
    assert_eq!(hits.len(), 1, "{hits:?}");
    assert_eq!(hits[0].move_id, "breaker");
    assert!(hits[0].guard_broken && !hits[0].blocked);
    let _ = d;
}

#[test]
fn tapping_heavy_is_the_overhead() {
    let (mut app, a, _d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::HEAVY);
    run(&mut app, 40);
    assert_eq!(drain_hits(&mut app)[0].move_id, "heavy_slash");
}

#[test]
fn armor_soaks_damage_before_health_and_does_not_regenerate() {
    let mut app = app();
    let a = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    let d = spawn_robot(&mut app, 1, 1, Vec3::new(0.0, 0.0, 1.5), PI, robot());
    input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
    let r = robot();
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 30);
    let slash = mv("slash1");
    let m = *app.world().get::<Meters>(d).unwrap();
    assert_eq!(health(&app, d), r.max_health, "armor took it");
    assert!((m.armor - (r.max_armor - dealt(slash.damage, 1)) as f32).abs() < 1.0);
    // Break through the armor: damage spills into health.
    app.world_mut().get_mut::<Meters>(d).unwrap().armor = 10.0;
    run(&mut app, 30);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 30);
    assert_eq!(
        health(&app, d),
        r.max_health - (dealt(slash.damage, 1) - 10)
    );
    // No regeneration.
    run(&mut app, 600);
    assert_eq!(app.world().get::<Meters>(d).unwrap().armor, 0.0);
}

#[test]
fn super_armor_absorbs_a_light_hit() {
    let (mut app, a, d) = duel(1);
    // Defender starts a power attack; attacker jabs into its armour.
    input(&mut app, d, Vec2::ZERO, PI, Buttons::HEAVY);
    run(&mut app, robot().charge_ticks as u32 + 2);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 12);
    let hits = drain_hits(&mut app);
    let jab = hits
        .iter()
        .find(|h| h.attacker == PlayerSlot(0))
        .expect("jab landed");
    assert!(jab.armored);
    assert!(
        matches!(state(&app, d), FighterState::Attack { .. }),
        "kept attacking"
    );
}

#[test]
fn dodge_is_invulnerable_and_costs_stamina() {
    let (mut app, a, d) = duel(1);
    // Dodge into the attacker (body push keeps them in reach); the slash's
    // active frames fall inside the invulnerable frames.
    input(&mut app, d, Vec2::new(0.0, -1.0), PI, Buttons::DODGE);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
    run(&mut app, 30);
    let s = mv("slash1");
    assert!(s.startup + s.active <= robot().dodge.invuln_until);
    assert!(drain_hits(&mut app).is_empty(), "dodging fighter was hit");
    let m = app.world().get::<Meters>(d).unwrap();
    assert!(m.stamina < m.max_stamina);
}

#[test]
fn no_stamina_no_dodge() {
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    app.world_mut().get_mut::<Meters>(e).unwrap().stamina = 5.0;
    app.world_mut().get_mut::<Meters>(e).unwrap().stamina_delay = 200;
    input(&mut app, e, Vec2::X, 0.0, Buttons::DODGE);
    step(&mut app);
    assert_eq!(state(&app, e), FighterState::Free);
}

#[test]
fn sweep_knocks_down_then_fighter_gets_up() {
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 8);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 6);
    tap(&mut app, a, 0.0, Buttons::HEAVY);
    let mut saw_knockdown = false;
    for _ in 0..300 {
        step(&mut app);
        saw_knockdown |= matches!(state(&app, d), FighterState::Knockdown { .. });
    }
    let ids: Vec<_> = drain_hits(&mut app)
        .into_iter()
        .map(|h| h.move_id)
        .collect();
    assert!(ids.contains(&"sweep".to_string()), "{ids:?}");
    assert!(saw_knockdown);
    assert_eq!(state(&app, d), FighterState::Free);
}

/// Knocked down by L L R; the attacker stands still. Runs until the floor.
fn floored(d_robot: Arc<RobotDef>) -> (App, Entity, Entity) {
    let mut app = app();
    let a = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    let d = spawn_robot(&mut app, 1, 1, Vec3::Z * 1.5, PI, d_robot);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
    for (b, wait) in [
        (Buttons::LIGHT, 17),
        (Buttons::LIGHT, 17),
        (Buttons::HEAVY, 0),
    ] {
        tap(&mut app, a, 0.0, b);
        run(&mut app, wait);
    }
    for _ in 0..90 {
        if matches!(state(&app, d), FighterState::Knockdown { .. }) {
            drain_hits(&mut app);
            return (app, a, d);
        }
        step(&mut app);
    }
    panic!("never knocked down: {:?}", state(&app, d));
}

fn rolls(s: FighterState) -> bool {
    matches!(s, FighterState::FloorRoll { .. })
}

#[test]
fn shift_on_the_floor_rolls_away_for_free() {
    for r in [robot(), vex()] {
        // Pressed the moment they land, a little later, and just before they
        // would get up by themselves.
        for press in [0u16, 11, 12, 30, r.knockdown_ticks - 2] {
            let (mut app, a, d) = floored(r.clone());
            let roll = r.floor_roll;
            // Not even with an empty bar.
            app.world_mut().get_mut::<Meters>(d).unwrap().stamina = 0.0;
            run(&mut app, press as u32);
            let from = body(&app, d).position;
            tap(&mut app, d, PI, Buttons::DODGE);
            let mut waited = 1;
            while !rolls(state(&app, d)) {
                step(&mut app);
                waited += 1;
                assert!(waited < 20, "{} after {press}: no roll", r.id);
            }
            // An early press waits until the roll is possible.
            assert_eq!(press + waited, roll.after.max(press + 1), "{}", r.id);
            let mut ticks = 0;
            while rolls(state(&app, d)) {
                ticks += 1;
                let safe = state(&app, d).is_invulnerable(&r);
                assert_eq!(safe, ticks <= roll.invuln_until, "{} tick {ticks}", r.id);
                step(&mut app);
            }
            assert_eq!(ticks, roll.ticks + roll.recovery);
            assert_eq!(state(&app, d), FighterState::Free);
            let gone = body(&app, d).position - from;
            // Away from whoever knocked them down.
            assert!(gone.z > 3.5 && gone.x.abs() < 0.3, "{}: {gone}", r.id);
            assert!(body(&app, a).position.distance(body(&app, d).position) > 4.5);
            // Nothing was spent: the bar only went up, without a pause.
            let m = *app.world().get::<Meters>(d).unwrap();
            let earned = r.stamina_regen * (press + waited + ticks) as f32 / 60.0;
            assert!(
                (m.stamina - earned).abs() < 1.0,
                "{} of {earned}",
                m.stamina
            );
        }
    }
}

#[test]
fn a_floor_roll_goes_where_you_push_it() {
    for (x, z) in [(1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.7, 0.7)] {
        let (mut app, _, d) = floored(robot());
        run(&mut app, 15);
        let from = body(&app, d).position;
        let way = Vec2::new(x, z);
        // Aims somewhere else meanwhile, and comes up facing that.
        input(&mut app, d, way, PI / 2.0, Buttons::DODGE);
        run(&mut app, 30);
        let gone = (body(&app, d).position - from).xz();
        assert!(gone.dot(way.normalize()) > 3.5, "{way}: {gone}");
        assert!(gone.perp_dot(way.normalize()).abs() < 0.3, "{way}: {gone}");
        assert!(angle_diff(body(&app, d).facing, PI / 2.0).abs() < 0.05);
    }
}

#[test]
fn a_floor_roll_without_a_direction_flees_the_closest_enemy() {
    // Looking away from them, with another enemy further off on the other side.
    // Closer still: somebody of your own team, and an enemy who is knocked out.
    let (mut app, a, d) = floored(robot());
    let at = body(&app, d).position;
    spawn(&mut app, 2, 0, at + Vec3::Z * 6.0, PI);
    spawn(&mut app, 3, 1, at + Vec3::new(-0.9, 0.0, -1.1), 0.0);
    let out = spawn(&mut app, 4, 0, at + Vec3::Z * 1.4, PI);
    app.world_mut().get_mut::<Health>(out).unwrap().current = 0;
    *app.world_mut().get_mut::<FighterState>(out).unwrap() = FighterState::KnockedOut { ticks: 0 };
    app.world_mut().get_mut::<Body>(d).unwrap().facing = 0.0;
    app.world_mut().get_mut::<Body>(a).unwrap().position = at + Vec3::NEG_X * 1.5;
    run(&mut app, 14);
    tap(&mut app, d, 0.0, Buttons::DODGE);
    run(&mut app, 24);
    let gone = body(&app, d).position - at;
    assert!(gone.x > 3.5 && gone.z.abs() < 0.3, "{gone}");
}

/// The defender lies at `at` with enemies around, presses Shift and maybe a
/// direction. Returns the way they went.
fn rolled_from(r: &Arc<RobotDef>, at: Vec3, enemies: &[Vec3], push: Vec2) -> Vec3 {
    let (mut app, a, d) = floored(r.clone());
    app.world_mut().get_mut::<Body>(d).unwrap().position = at;
    app.world_mut().get_mut::<Body>(a).unwrap().position = enemies[0];
    for (i, e) in enemies.iter().enumerate().skip(1) {
        spawn(&mut app, i as u8 + 1, 0, *e, 0.0);
    }
    run(&mut app, 14);
    let from = body(&app, d).position;
    input(&mut app, d, push, PI, Buttons::DODGE);
    step(&mut app);
    assert!(rolls(state(&app, d)));
    run(&mut app, r.floor_roll.ticks as u32 + 2);
    body(&app, d).position - from
}

#[test]
fn a_floor_roll_without_a_direction_goes_along_a_wall_behind_you() {
    let half = ArenaDef::from_ron(ARENA).unwrap().half_extents.1;
    for r in [robot(), vex()] {
        let edge = half - r.radius;
        for wall in [Vec3::X, Vec3::NEG_X, Vec3::Z, Vec3::NEG_Z] {
            let side = wall.cross(Vec3::Y);
            for gap in [0.0, 1.0, 2.0] {
                let at = wall * (edge - gap);
                // Right in front, and a little to each side: then the other way.
                for off in [0.0, 0.5, -0.5] {
                    let foe = at - wall * 1.5 + side * off;
                    let gone = rolled_from(&r, at, &[foe], Vec2::ZERO);
                    let along = gone.dot(side);
                    let hint = format!("{} {gap} m from {wall}, {off}: {gone}", r.id);
                    assert!(along.abs() > 3.5, "{hint}");
                    assert!(along * off <= 0.0, "{hint}");
                    assert!((at + gone).distance(foe) > 4.0, "{hint}");
                }
                // Another enemy waits on one side: to the other one.
                for off in [4.0, -4.0] {
                    let foes = [at - wall * 1.5, at + side * off];
                    let along = rolled_from(&r, at, &foes, Vec2::ZERO).dot(side);
                    assert!(along * off < 0.0 && along.abs() > 3.5, "{along} from {off}");
                }
            }
            // Room enough: straight away from the closest, as anywhere else,
            // also with somebody else over there.
            let at = wall * (edge - 4.2);
            let foes = [at - wall * 1.5, at + wall * 4.0 + side * 2.0];
            let gone = rolled_from(&r, at, &foes, Vec2::ZERO);
            assert!(gone.dot(wall) > 3.5, "{} {wall}: {gone}", r.id);
            // Whoever pushes into the wall gets the wall.
            let (at, push) = (wall * edge, wall.xz());
            let gone = rolled_from(&r, at, &[at - wall * 1.5], push);
            assert!(gone.length() < 0.3, "{} {wall}: {gone}", r.id);
        }
        // In a corner, cut off across it or along one of its walls.
        let at = Vec3::new(edge, 0.0, edge);
        for foe in [Vec3::new(1.1, 0.0, 1.1), Vec3::X * 1.5, Vec3::Z * 1.5] {
            let gone = rolled_from(&r, at, &[at - foe], Vec2::ZERO);
            assert!(gone.length() > 3.5, "{} {foe}: {gone}", r.id);
            assert!(
                (at + gone).distance(at - foe) > 2.9,
                "{} {foe}: {gone}",
                r.id
            );
        }
    }
}

#[test]
fn a_floor_roll_with_no_enemy_left_takes_the_free_way_out_of_a_corner() {
    let (mut app, a, d) = floored(robot());
    let edge = ArenaDef::from_ron(ARENA).unwrap().half_extents.1 - robot().radius;
    app.world_mut().get_mut::<Health>(a).unwrap().current = 0;
    *app.world_mut().get_mut::<FighterState>(a).unwrap() = FighterState::KnockedOut { ticks: 0 };
    for corner in [Vec3::new(1.0, 0.0, 1.0), Vec3::new(-1.0, 0.0, -1.0)] {
        let mut body_d = app.world_mut().get_mut::<Body>(d).unwrap();
        body_d.position = corner * edge;
        // On his back, head towards the corner.
        body_d.facing = (-corner.x).atan2(-corner.z);
        *app.world_mut().get_mut::<FighterState>(d).unwrap() = FighterState::Knockdown {
            remaining: 30,
            lying: robot().floor_roll.after,
        };
        tap(&mut app, d, 0.0, Buttons::DODGE);
        run(&mut app, 30);
        let gone = body(&app, d).position.distance(corner * edge);
        assert!(gone > 3.5, "{corner}: {gone}");
    }
}

#[test]
fn a_bot_with_its_back_to_a_wall_rolls_clear_of_it() {
    let edge = ArenaDef::from_ron(ARENA).unwrap().half_extents.1 - robot().radius;
    for seed in 0..60 {
        let (mut app, a, d) = floored(robot());
        app.insert_resource(SimRng::new(seed * 77 + 5));
        app.world_mut()
            .resource_mut::<MatchRules>()
            .bots
            .floor_roll_chance = 100;
        let bot = Bot {
            mode: BotMode::Fight,
            ..default()
        };
        app.world_mut().entity_mut(d).insert(bot);
        app.world_mut().get_mut::<Body>(d).unwrap().position = Vec3::Z * edge;
        app.world_mut().get_mut::<Body>(a).unwrap().position = Vec3::Z * (edge - 1.5);
        while !rolls(state(&app, d)) {
            step(&mut app);
        }
        let from = body(&app, d).position;
        run(&mut app, robot().floor_roll.ticks as u32);
        let gone = body(&app, d).position.distance(from);
        assert!(gone > 2.3, "seed {seed}: {gone}");
    }
}

#[test]
fn no_roll_before_the_floor_and_none_while_getting_up_or_knocked_out() {
    let (mut app, _, d) = floored(robot());
    run(&mut app, robot().knockdown_ticks as u32 + 2);
    assert!(matches!(state(&app, d), FighterState::GetUp { .. }));
    for _ in 0..40 {
        tap(&mut app, d, PI, Buttons::NONE);
        // Getting up can't be cut short; once up, Shift is a dodge again.
        let b = if matches!(state(&app, d), FighterState::GetUp { .. }) {
            Buttons::DODGE
        } else {
            Buttons::NONE
        };
        tap(&mut app, d, PI, b);
        assert!(!rolls(state(&app, d)));
        assert!(!matches!(state(&app, d), FighterState::Dodge { .. }));
    }
    let (mut app, _, d) = floored(robot());
    app.world_mut().get_mut::<Health>(d).unwrap().current = 0;
    *app.world_mut().get_mut::<FighterState>(d).unwrap() = FighterState::KnockedOut { ticks: 0 };
    for _ in 0..30 {
        tap(&mut app, d, PI, Buttons::DODGE);
        step(&mut app);
        assert!(!rolls(state(&app, d)));
    }
}

#[test]
fn a_floor_roll_gets_away_but_can_be_caught_at_its_end() {
    // Striking right on top of them: the roll slips out, and it is no perfect
    // dodge, which would freeze the attacker for free.
    let slash = mv("slash1");
    for early in 0..=slash.startup as u32 + 2 {
        let (mut app, a, d) = floored(robot());
        let at = body(&app, d).position;
        app.world_mut().get_mut::<Body>(a).unwrap().position = at + Vec3::NEG_Z * 1.2;
        run(&mut app, 45 - early);
        tap(&mut app, a, 0.0, Buttons::LIGHT);
        run(&mut app, early);
        tap(&mut app, d, PI, Buttons::DODGE);
        run(&mut app, 30);
        assert!(drain_hits(&mut app).is_empty(), "{early}");
        assert!(notes(&mut app).is_empty(), "{early}");
    }
    // Somebody who waits where it ends hits them before they can act.
    let (mut app, a, d) = floored(robot());
    let at = body(&app, d).position;
    run(&mut app, 14);
    tap(&mut app, d, PI, Buttons::DODGE);
    app.world_mut().get_mut::<Body>(a).unwrap().position = at + Vec3::Z * 5.3;
    let roll = robot().floor_roll;
    run(&mut app, (roll.ticks - slash.startup) as u32);
    tap(&mut app, a, PI, Buttons::LIGHT);
    for _ in 0..roll.recovery + slash.startup {
        if !rolls(state(&app, d)) {
            break;
        }
        step(&mut app);
    }
    assert_eq!(drain_hits(&mut app).len(), 1);
    assert!(matches!(state(&app, d), FighterState::HitStun { .. }));
}

#[test]
fn practice_refills_after_a_combo() {
    let (mut app, a, d) = duel(1);
    app.world_mut().resource_mut::<MatchRules>().refill = true;
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    let mut lowest = i32::MAX;
    for _ in 0..60 {
        step(&mut app);
        lowest = lowest.min(health(&app, d));
    }
    assert!(lowest < robot().max_health);
    assert_eq!(health(&app, d), robot().max_health);
}

#[test]
fn locked_bars_stay_full_while_hits_land_as_always() {
    let mut app = app();
    let a = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    let d = spawn_robot(&mut app, 1, 1, Vec3::new(0.0, 0.0, 1.5), PI, robot());
    input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
    let lock = |app: &mut App, on: bool| {
        let mut both = app
            .world_mut()
            .query::<(&PlayerSlot, &mut Health, &mut Meters)>();
        for (slot, mut health, mut meters) in both.iter_mut(app.world_mut()) {
            if slot.0 == 1 {
                health.lock(on, &mut meters);
            }
        }
    };
    let slash = |app: &mut App| {
        tap(app, a, 0.0, Buttons::LIGHT);
        run(app, 60);
        drain_hits(app)
    };
    let full = meters(&app, d).max_armor;
    assert_eq!(slash(&mut app).len(), 1);
    assert!(meters(&app, d).armor < full, "unlocked: it stays lost");

    lock(&mut app, true);
    assert_eq!(meters(&app, d).armor, full, "locking fills the bars");
    let hits = slash(&mut app);
    assert_eq!(hits[0].damage, dealt(mv("slash1").damage, 1));
    assert_eq!(meters(&app, d).armor, full);
    // Not even the last bit of health can go.
    app.world_mut().get_mut::<Health>(d).unwrap().current = 1;
    app.world_mut().get_mut::<Meters>(d).unwrap().armor = 0.0;
    assert!(!slash(&mut app)[0].knocked_out);
    assert_eq!(health(&app, d), 1);

    lock(&mut app, false);
    slash(&mut app);
    assert!(meters(&app, d).armor < full);
}

#[test]
fn knockout_then_revive_in_practice() {
    let (mut app, a, d) = duel(1);
    app.world_mut().get_mut::<Health>(d).unwrap().current = 10;
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    let mut knocked_out = false;
    for _ in 0..400 {
        step(&mut app);
        knocked_out |= matches!(state(&app, d), FighterState::KnockedOut { .. });
    }
    assert!(knocked_out);
    assert_eq!(health(&app, d), robot().max_health);
}

#[test]
fn whoever_comes_back_has_armor_again_too() {
    let (mut app, a, d) = duel(1);
    app.world_mut().get_mut::<Health>(d).unwrap().current = 10;
    app.world_mut().get_mut::<Meters>(d).unwrap().max_armor = 900.0;
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 400);
    assert_eq!(state(&app, d), FighterState::Free);
    assert_eq!(meters(&app, d).armor, 900.0);
}

/// Where everybody starts in the arena of the 3D game.
#[test]
fn orbit_has_a_good_starting_place_for_ten() {
    let arena = ArenaDef::from_ron(ORBIT).unwrap();
    assert!(arena.spawns.len() >= 10);
    let me = arena.spawns[0].position();
    for (i, s) in arena.spawns.iter().enumerate().skip(1) {
        let at = s.position();
        assert!(at.distance(me) > 5.0, "{i} starts next to the first");
        assert!(at.z > me.z, "{i} starts behind the first");
        let to_me = yaw_towards(at, me).unwrap();
        let limit = if i < 4 { 1.0 } else { 0.01 };
        assert!(angle_diff(s.yaw, to_me).abs() < limit, "{i} looks away");
        for other in &arena.spawns[..i] {
            assert!(at.distance(other.position()) > 3.0, "{i} is too close");
        }
    }
}

/// Where everybody ends up, and how often somebody was hit.
fn run_bot_fight(seed: u64, ticks: u32) -> (Vec<(Vec3, i32)>, usize) {
    let mut app = app();
    app.insert_resource(SimRng::new(seed));
    let mut ids = Vec::new();
    for i in 0..4u8 {
        let e = spawn(
            &mut app,
            i,
            i % 2,
            Vec3::new(i as f32 * 3.0 - 4.5, 0.0, 0.0),
            0.0,
        );
        app.world_mut().entity_mut(e).insert(Bot {
            mode: BotMode::Fight,
            ..default()
        });
        ids.push(e);
    }
    let mut hits = 0;
    for _ in 0..ticks {
        step(&mut app);
        hits += drain_hits(&mut app).len();
    }
    let end = ids
        .iter()
        .map(|e| (body(&app, *e).position, health(&app, *e)))
        .collect();
    (end, hits)
}

#[test]
fn seeded_bot_fights_reproduce_exactly() {
    let a = run_bot_fight(42, 3000);
    let b = run_bot_fight(42, 3000);
    assert_eq!(a, b);
    // Counted over the whole fight: whoever is knocked out comes back full.
    assert!(a.1 > 100, "the bots fought: {} hits", a.1);
}

/// Ground skills a bot can use, without the dash that hits nothing.
fn striking_skills(r: &RobotDef) -> Vec<&MoveDef> {
    r.moves
        .iter()
        .filter(|m| m.input.skill_index().is_some() && !m.air && !m.no_hit)
        .collect()
}

#[test]
fn a_skill_hits_as_far_away_as_bots_think() {
    for r in [robot(), vex()] {
        for m in striking_skills(&r) {
            let hits_at = |gap: f32| {
                let mut app = app();
                let from = Vec3::Z * -8.0;
                let a = spawn_robot(&mut app, 0, 0, from, 0.0, r.clone());
                let at = from + Vec3::Z * (gap + robot().radius);
                spawn(&mut app, 1, 1, at, PI);
                let i = m.input.skill_index().unwrap();
                let mut meters = app.world_mut().get_mut::<Meters>(a).unwrap();
                if m.overdrive_finisher {
                    meters.overdrive = 100;
                }
                if m.empowered != Empowered::No {
                    (meters.glow, meters.lit_by) = (100, i as u8);
                }
                let key = [
                    Buttons::SKILL1,
                    Buttons::SKILL2,
                    Buttons::SKILL3,
                    Buttons::SKILL4,
                ][i];
                input(&mut app, a, Vec2::ZERO, 0.0, key);
                run(&mut app, if m.held { 20 } else { 1 });
                input(&mut app, a, Vec2::ZERO, 0.0, Buttons::NONE);
                run(&mut app, 120);
                let hits = drain_hits(&mut app);
                assert!(hits.iter().all(|h| h.move_id == m.id), "{hits:?}");
                !hits.is_empty()
            };
            // A flying blade is gone before the last step of its way.
            let less = if m.projectile.is_some() { 0.5 } else { 0.1 };
            assert!(hits_at(m.reach() - less), "{} is shorter", m.id);
            // One that rises can hit a bit further on its way up.
            let more = if m.vertical.is_some() { 1.0 } else { 0.15 };
            assert!(!hits_at(m.reach() + more), "{} is longer", m.id);
        }
    }
}

/// Lets one bot fight a Striker who does `foe`. Per move id: how often it was
/// used, and how many of these hit.
fn bot_uses(
    r: Arc<RobotDef>,
    bots: BotRules,
    foe: BotMode,
    minutes: u32,
) -> std::collections::BTreeMap<String, (u32, u32)> {
    let mut app = app();
    app.world_mut().resource_mut::<MatchRules>().refill = true;
    app.world_mut().resource_mut::<MatchRules>().bots = bots;
    let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, r.clone());
    let d = spawn(&mut app, 1, 1, Vec3::Z * 6.0, PI);
    for (e, mode) in [(a, BotMode::Fight), (d, foe)] {
        app.world_mut()
            .entity_mut(e)
            .insert(Bot { mode, ..default() });
    }
    let mut uses = std::collections::BTreeMap::<String, (u32, u32)>::new();
    let mut hit = false;
    for _ in 0..minutes * 3600 {
        step(&mut app);
        if let FighterState::Attack {
            move_index,
            frame,
            connected,
            ..
        } = state(&app, a)
        {
            let count = uses
                .entry(r.moves[move_index as usize].id.clone())
                .or_default();
            if frame == 1 {
                count.0 += 1;
                hit = false;
            }
            if connected && !hit {
                count.1 += 1;
                hit = true;
            }
        }
    }
    uses
}

#[test]
fn bots_that_fight_back_use_every_skill_and_seldom_miss() {
    for r in [robot(), vex()] {
        // Against somebody who fights, too. (The flying blade: next test.)
        let uses = bot_uses(r.clone(), rules().bots, BotMode::Fight, 6);
        for m in r.moves.iter().filter(|m| m.input.skill_index().is_some()) {
            if m.projectile.is_none() || m.air {
                // They never jump, so they never use the versions for the air.
                assert_eq!(uses.contains_key(&m.id), !m.air, "{}: {uses:?}", m.id);
            }
        }
        // Somebody who stands still gets hit nearly every time.
        let uses = bot_uses(r.clone(), rules().bots, BotMode::Stand, 6);
        for m in striking_skills(&r) {
            // The flying blade hits by itself, not as part of the attack, and
            // nobody dashes at an enemy who is close already (next test).
            if m.projectile.is_none() && m.empowered != Empowered::Again {
                let (n, hits) = uses[&m.id];
                assert!(hits * 10 >= n * 8, "{} missed: {hits} of {n}", m.id);
            }
        }
    }
}

#[test]
fn a_vex_bot_goes_from_her_dash_into_every_other_skill() {
    let mut app = app();
    let r = vex();
    let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, r.clone());
    let d = spawn(&mut app, 1, 1, Vec3::Z * 5.0, PI);
    // What followed the dash: how often, and how many of these hit.
    let mut next = std::collections::BTreeMap::<String, (u32, u32)>::new();
    for _ in 0..200 {
        for (e, at, yaw) in [(a, Vec3::ZERO, 0.0), (d, Vec3::Z * 5.0, PI)] {
            app.world_mut().entity_mut(e).insert((
                Body::at(at, yaw),
                FighterState::Free,
                Meters::for_robot(&r),
            ));
        }
        app.world_mut().entity_mut(a).insert(Bot {
            mode: BotMode::Fight,
            skill_clock: rules().bots.skill_every, // opens with a skill
            ..default()
        });
        let mut before = String::new();
        for _ in 0..60 {
            step(&mut app);
            let now = move_id(&app, a, &r);
            if before == "v_phase" && now != before {
                drain_hits(&mut app);
                run(&mut app, 16);
                let hit = drain_hits(&mut app).iter().any(|h| h.move_id == now);
                let count = next.entry(now).or_default();
                *count = (count.0 + 1, count.1 + hit as u32);
                break;
            }
            before = now;
        }
    }
    for skill in ["v_stab", "v_palm", "v_blade", "v_overdrive"] {
        let (n, hits) = next.get(skill).copied().unwrap_or_default();
        assert!(n >= 5 && hits * 10 >= n * 9, "{skill}: {next:?}");
    }
    // Half of the time it goes on with a string, as before.
    let strings = next.get("v_jab").map_or(0, |c| c.0);
    let all: u32 = next.values().map(|c| c.0).sum();
    assert!(strings * 4 >= all && strings * 4 <= all * 3, "{next:?}");
}

#[test]
fn bots_throw_the_flying_blade_at_whoever_keeps_away() {
    let mut app = app();
    app.world_mut().resource_mut::<MatchRules>().refill = true;
    let a = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    let d = spawn(&mut app, 1, 1, Vec3::Z * 8.0, PI);
    app.world_mut().entity_mut(a).insert(Bot {
        mode: BotMode::Fight,
        ..default()
    });
    let mut thrown = std::collections::BTreeMap::<bool, u32>::new();
    let (mut hits, mut close) = (0, 0);
    for t in 0..6 * 3600 {
        // Runs round and round the arena.
        let way = Vec2::from_angle(t as f32 * 0.012);
        input(&mut app, d, way, 0.0, Buttons::NONE);
        step(&mut app);
        if let FighterState::Attack {
            move_index,
            frame: 1,
            ..
        } = state(&app, a)
        {
            let m = &robot().moves[move_index as usize];
            if m.projectile.is_some() {
                let gap = body(&app, a).position.distance(body(&app, d).position);
                let comboed = app.world().get::<ComboTaken>(d).unwrap().hits > 0;
                close += (gap < 1.5 && !comboed) as u32;
                *thrown.entry(m.held).or_default() += 1;
            }
        }
        let blades = ["sonic_blade", "sonic_blade_charged"];
        hits += drain_hits(&mut app)
            .iter()
            .filter(|h| blades.contains(&h.move_id.as_str()))
            .count();
    }
    // Both versions, never close up unless it ends a combo, and somebody who
    // runs on gets hit now and then.
    assert!(
        thrown.len() == 2 && thrown.values().sum::<u32>() >= 12,
        "{thrown:?}"
    );
    assert!(hits >= 3, "{hits} hits of {thrown:?}");
    assert_eq!(close, 0, "of {thrown:?}");
}

#[test]
fn a_vex_bot_slips_past_attacks_with_her_dash() {
    let mut app = app();
    let r = vex();
    let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, r.clone());
    let d = spawn(&mut app, 1, 1, Vec3::Z * 1.5, PI);
    app.world_mut().entity_mut(a).insert(Bot {
        mode: BotMode::Fight,
        cooldown: 60_000, // she attacks nobody by herself
        ..default()
    });
    let (mut dashes, mut caught) = (0, 0);
    for _ in 0..40 {
        for (e, at, yaw) in [(a, Vec3::ZERO, 0.0), (d, Vec3::Z * 1.5, PI)] {
            app.world_mut().entity_mut(e).insert((
                Body::at(at, yaw),
                FighterState::Free,
                Meters::for_robot(&vex()),
            ));
            let mut bot = app.world_mut().get_mut::<Bot>(a).unwrap();
            (bot.cooldown, bot.guard_ticks, bot.string_left) = (60_000, 0, 0);
        }
        drain_hits(&mut app);
        tap(&mut app, d, PI, Buttons::LIGHT);
        let mut dashed = false;
        for _ in 0..20 {
            step(&mut app);
            let s = state(&app, a);
            dashed |= s.current_move(&r).is_some_and(|(m, _)| m.id == "v_phase");
        }
        dashes += dashed as u32;
        let hit = drain_hits(&mut app).iter().any(|h| h.defender.0 == 0);
        caught += (dashed && hit) as u32;
        run(&mut app, 60);
    }
    assert!(dashes >= 8, "dashed {dashes} times of 40");
    assert_eq!(caught, 0, "of {dashes} dashes");
}

#[test]
fn bots_roll_away_on_the_floor_as_often_as_the_rules_say() {
    for (chance, least, most) in [(0, 0, 0), (50, 60, 140), (100, 200, 200)] {
        let mut rolled = 0;
        for seed in 0..200 {
            let (mut app, a, d) = floored(robot());
            app.insert_resource(SimRng::new(seed * 77 + 5));
            app.world_mut()
                .resource_mut::<MatchRules>()
                .bots
                .floor_roll_chance = chance;
            app.world_mut().entity_mut(d).insert(Bot {
                mode: BotMode::Fight,
                ..default()
            });
            let before = body(&app, a).position.distance(body(&app, d).position);
            while state(&app, d) != FighterState::Free {
                step(&mut app);
                if let FighterState::FloorRoll { frame, .. } = state(&app, d) {
                    rolled += (frame == 1) as u32;
                    if frame == robot().floor_roll.ticks {
                        let now = body(&app, a).position.distance(body(&app, d).position);
                        assert!(now > before + 2.0, "away from the enemy: {before} {now}");
                    }
                }
            }
        }
        assert!(
            (least..=most).contains(&rolled),
            "{chance}%: {rolled} of 200"
        );
    }
}

#[test]
fn how_often_bots_use_skills_is_in_the_rules_file() {
    let never = BotRules {
        skill_chance: 0,
        far_skill_chance: 0,
        string_skill_chance: 0,
        ..rules().bots
    };
    let r = robot();
    let uses = bot_uses(r.clone(), never, BotMode::Fight, 1);
    assert!(uses.values().map(|u| u.0).sum::<u32>() > 20, "still fights");
    for m in striking_skills(&r) {
        assert!(!uses.contains_key(&m.id), "used {}", m.id);
    }
}

#[test]
fn input_quantization_round_trips() {
    let i = PlayerInput::new(Vec2::X, -PI / 2.0, Buttons::JUMP | Buttons::LIGHT);
    assert_eq!(i.move_x, 127);
    assert!(i.buttons.contains(Buttons::JUMP));
    assert!((i.aim() + PI / 2.0).abs() < 1e-3);
}

#[test]
fn combo_damage_scales_down() {
    let (mut app, a, _d) = duel(1);
    let hits = mash(&mut app, a, Buttons::LIGHT, 4, 70);
    let dmg: Vec<_> = hits.iter().take(3).map(|h| h.damage).collect();
    let expected: Vec<_> = ["slash1", "slash2", "spinning_cut"]
        .iter()
        .enumerate()
        .map(|(i, id)| dealt(mv(id).damage, i as u16 + 1))
        .collect();
    assert_eq!(dmg, expected);
    assert!(dmg[2] < mv("spinning_cut").damage, "third hit is scaled");
}

/// Launch, then jump after the defender and mash air attacks at `every`.
fn launch_and_juggle(every: u32, air_button: Buttons) -> (Vec<HitLanded>, FighterState) {
    let (mut app, a, d) = duel(1);
    let mut hits = Vec::new();
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 8);
    tap(&mut app, a, 0.0, Buttons::HEAVY);
    while !matches!(state(&app, d), FighterState::Launched { .. }) {
        step(&mut app);
    }
    while !matches!(state(&app, a), FighterState::Free) {
        step(&mut app);
    }
    hits.extend(drain_hits(&mut app));
    tap(&mut app, a, 0.0, Buttons::JUMP);
    for t in 0..120u32 {
        let pressed = if t % every == 0 {
            air_button
        } else {
            Buttons::NONE
        };
        // Chase the defender so reach is never the limit.
        let (pa, pd) = (body(&app, a).position, body(&app, d).position);
        let dir = Vec2::new(pd.x - pa.x, pd.z - pa.z);
        let dir = if dir.length() > 1.4 {
            dir.normalize()
        } else {
            Vec2::ZERO
        };
        input(&mut app, a, dir, 0.0, pressed);
        // Jump again whenever back on the ground, to try to restart the juggle.
        if body(&app, a).grounded && t % 2 == 1 {
            input(&mut app, a, dir, 0.0, Buttons::JUMP);
        }
        step(&mut app);
        hits.extend(drain_hits(&mut app));
    }
    (hits, state(&app, d))
}

#[test]
fn juggles_stop_at_the_air_hit_limit() {
    let rules = MatchRules::from_ron(RULES).unwrap();
    for every in [1, 2, 4, 6] {
        for button in [
            Buttons::LIGHT,
            Buttons::HEAVY,
            Buttons::LIGHT | Buttons::HEAVY,
        ] {
            let (hits, _) = launch_and_juggle(every, button);
            // Air hits within the launcher's combo.
            let combo: Vec<_> = hits
                .iter()
                .take_while(|h| h.combo_hits > 1 || h.move_id == "slash1")
                .collect();
            let air = combo
                .iter()
                .filter(|h| h.move_id.starts_with("air") || h.move_id == "dive")
                .count();
            assert!(
                air <= rules.max_air_hits as usize,
                "{air} air hits mashing {button:?} every {every}: {hits:?}"
            );
            if let Some(last) = combo.last().filter(|_| air == rules.max_air_hits as usize) {
                assert!(
                    last.combo_end,
                    "the limit-reaching hit is flagged COMBO END"
                );
            }
        }
    }
}

#[test]
fn reaching_the_limit_forces_a_hard_knockdown() {
    let (hits, _) = launch_and_juggle(4, Buttons::LIGHT);
    let end = hits.iter().position(|h| h.combo_end);
    assert!(end.is_some(), "air string reached the limit: {hits:?}");
}

#[test]
fn each_juggle_hit_lifts_less() {
    let rules = MatchRules::from_ron(RULES).unwrap();
    let lifts: Vec<_> = (1..=rules.max_air_hits)
        .map(|n| rules.juggle_lift_for(n))
        .collect();
    assert!(lifts.windows(2).all(|w| w[1] < w[0]), "{lifts:?}");
    assert!(
        lifts[0] < mv("rising_cut").knockback.up,
        "air hits never beat the launcher"
    );
}

#[test]
fn rules_file_matches_code_defaults() {
    let file = MatchRules::from_ron(RULES).unwrap();
    let code = MatchRules::default();
    assert_eq!(file.max_air_hits, code.max_air_hits);
    assert_eq!(file.damage_scaling, code.damage_scaling);
    assert_eq!(file.juggle_lift, code.juggle_lift);
    assert_eq!(file.bots, code.bots);
    assert_eq!(file.burst_knockdown, code.burst_knockdown);
    assert_eq!(file.whiff_delay, code.whiff_delay);
}

fn jump_apex() -> f32 {
    let r = robot();
    r.jump_velocity * r.jump_velocity / (2.0 * r.gravity)
}

#[test]
fn air_attacks_never_make_you_float() {
    // Jump, then press L every `every` ticks (on time, late, and anything
    // in between). You must never rise above a plain jump and must land
    // when a plain jump would (air attacks follow the jump arc).
    let r = robot();
    let airtime = 2.0 * r.jump_velocity / r.gravity * 60.0;
    for every in 1..=30u32 {
        for button in [
            Buttons::LIGHT,
            Buttons::HEAVY,
            Buttons::LIGHT | Buttons::HEAVY,
        ] {
            let mut app = app();
            let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
            tap(&mut app, e, 0.0, Buttons::JUMP);
            let mut max_y: f32 = 0.0;
            let mut ticks = 1u32;
            while !body(&app, e).grounded {
                let pressed = if ticks.is_multiple_of(every) {
                    button
                } else {
                    Buttons::NONE
                };
                input(&mut app, e, Vec2::ZERO, 0.0, pressed);
                step(&mut app);
                max_y = max_y.max(body(&app, e).position.y);
                ticks += 1;
                assert!(
                    ticks < 400,
                    "stuck in the air pressing {button:?} every {every}"
                );
            }
            assert!(
                max_y <= jump_apex() + 0.02,
                "rose to {max_y} pressing {button:?} every {every}"
            );
            // Air attacks follow the jump arc: land when a plain jump would.
            assert!(
                (ticks as f32) <= airtime + 3.0,
                "floated {ticks} ticks (plain jump ~{airtime}) pressing {button:?} every {every}"
            );
        }
    }
}

#[test]
fn late_air_presses_do_nothing_and_you_keep_falling() {
    let mut app = app();
    // Start high up so there is time for two separate presses.
    let e = spawn(&mut app, 0, 0, Vec3::new(0.0, 8.0, 0.0), 0.0);
    step(&mut app);
    tap(&mut app, e, 0.0, Buttons::LIGHT); // single air1
    run(&mut app, mv("air1").total_ticks() as u32 + 2);
    let v0 = body(&app, e).velocity.y;
    tap(&mut app, e, 0.0, Buttons::LIGHT); // late: ignored
    run(&mut app, 4);
    assert_eq!(state(&app, e), FighterState::Free, "no second air attack");
    let v1 = body(&app, e).velocity.y;
    let expected = robot().gravity * 5.0 / 60.0;
    assert!(
        (v0 - v1 - expected).abs() < 0.05,
        "normal gravity: {v0} -> {v1}"
    );
}

#[test]
fn chained_air_attacks_fall_at_normal_gravity() {
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    tap(&mut app, e, 0.0, Buttons::JUMP);
    tap(&mut app, e, 0.0, Buttons::LIGHT); // air1
    run(&mut app, 4);
    tap(&mut app, e, 0.0, Buttons::LIGHT); // buffered -> chained air2
    while !matches!(state(&app, e), FighterState::Attack { chained: true, .. }) {
        step(&mut app);
        assert!(!body(&app, e).grounded, "landed before the chain");
    }
    let v0 = body(&app, e).velocity.y;
    run(&mut app, 4);
    let v1 = body(&app, e).velocity.y;
    let full = robot().gravity * 4.0 / 60.0;
    assert!(
        (v0 - v1 - full).abs() < 0.05,
        "normal gravity: {v0} -> {v1}"
    );
}

#[test]
fn air_heavy_is_the_cross_slash() {
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    tap(&mut app, e, 0.0, Buttons::JUMP);
    run(&mut app, 12);
    tap(&mut app, e, 0.0, Buttons::HEAVY);
    let r = robot();
    let (m, _) = state(&app, e).current_move(&r).expect("attacking");
    assert_eq!(m.id, "cross_slash");
}

#[test]
fn air_l_l_and_l_r_fit_in_one_jump() {
    // Jump, press L, then the 2nd press at a relaxed rhythm: both air hits
    // come out before landing. L L and L R are the only air strings.
    for (second, ender) in [(Buttons::LIGHT, "air2"), (Buttons::HEAVY, "cross_slash_a")] {
        for every in [8u32, 12, 16] {
            let mut app = app();
            let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
            tap(&mut app, e, 0.0, Buttons::JUMP);
            run(&mut app, 2);
            let mut seen: Vec<String> = Vec::new();
            let mut t = 0u32;
            while !body(&app, e).grounded {
                let pressed = match t {
                    0 => Buttons::LIGHT,
                    _ if t.is_multiple_of(every) => second,
                    _ => Buttons::NONE,
                };
                input(&mut app, e, Vec2::ZERO, 0.0, pressed);
                step(&mut app);
                if let Some((m, _)) = state(&app, e).current_move(&robot())
                    && seen.last() != Some(&m.id)
                {
                    seen.push(m.id.clone());
                }
                t += 1;
                assert!(t < 400);
            }
            assert_eq!(seen, ["air1", ender], "pressing every {every}");
        }
    }
    let r = robot();
    assert!(
        r.find_move(AttackInput::Light, Some("air2"), true)
            .is_none()
    );
    assert!(
        r.find_move(AttackInput::Heavy, Some("air2"), true)
            .is_none()
    );
}

#[test]
fn one_air_attack_string_per_jump() {
    for second in [Buttons::LIGHT, Buttons::HEAVY] {
        let mut app = app();
        let e = spawn(&mut app, 0, 0, Vec3::new(0.0, 8.0, 0.0), 0.0);
        step(&mut app);
        tap(&mut app, e, 0.0, Buttons::LIGHT);
        assert!(matches!(state(&app, e), FighterState::Attack { .. }));
        run(&mut app, mv("air1").total_ticks() as u32 + 2);
        tap(&mut app, e, 0.0, second);
        assert_eq!(
            state(&app, e),
            FighterState::Free,
            "{second:?} after the string ended"
        );
    }
}

#[test]
fn air_attacks_follow_the_jump_arc() {
    // Run forward, jump, attack in the air: you land as far away as a
    // plain running jump would take you.
    let land_x = |attack: bool| {
        let mut app = app();
        let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
        input(&mut app, e, Vec2::Y, 0.0, Buttons::NONE);
        run(&mut app, 10);
        input(&mut app, e, Vec2::Y, 0.0, Buttons::JUMP);
        step(&mut app);
        let z0 = body(&app, e).position.z;
        run(&mut app, 3);
        let b = if attack {
            Buttons::LIGHT
        } else {
            Buttons::NONE
        };
        input(&mut app, e, Vec2::ZERO, 0.0, b);
        step(&mut app);
        input(&mut app, e, Vec2::ZERO, 0.0, Buttons::NONE);
        if attack {
            assert!(matches!(state(&app, e), FighterState::Attack { .. }));
        }
        while !body(&app, e).grounded {
            step(&mut app);
        }
        body(&app, e).position.z - z0
    };
    let (plain, attacking) = (land_x(false), land_x(true));
    assert!(attacking > 1.0, "{attacking}");
    assert!(
        attacking >= plain * 0.9,
        "attacking {attacking} vs plain {plain}"
    );
}

#[test]
fn air_attack_steering_is_small_and_one_way() {
    let r = robot();
    let cap = r.walk_speed * r.air_attack_steer;
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    tap(&mut app, e, 0.0, Buttons::JUMP);
    run(&mut app, 3);
    // The attack comes out right away (no waiting for the top of the jump).
    tap(&mut app, e, 0.0, Buttons::LIGHT);
    assert!(matches!(state(&app, e), FighterState::Attack { .. }));
    // Push left (+X): only a little sideways speed.
    let mut max_left: f32 = 0.0;
    for _ in 0..12 {
        input(&mut app, e, Vec2::X, 0.0, Buttons::NONE);
        step(&mut app);
        max_left = max_left.max(body(&app, e).velocity.x);
    }
    assert!(
        max_left > 0.0 && max_left <= cap + 1e-3,
        "{max_left} vs cap {cap}"
    );
    // Then push right: never moves right.
    for _ in 0..12 {
        input(&mut app, e, -Vec2::X, 0.0, Buttons::NONE);
        step(&mut app);
        assert!(
            body(&app, e).velocity.x >= 0.0,
            "{}",
            body(&app, e).velocity.x
        );
    }
    // Plain air movement (not attacking) is unchanged.
    while !body(&app, e).grounded {
        step(&mut app);
    }
    run(&mut app, 30);
    input(&mut app, e, -Vec2::X, 0.0, Buttons::JUMP);
    step(&mut app);
    run(&mut app, 10);
    assert!(
        body(&app, e).velocity.x < -cap,
        "{}",
        body(&app, e).velocity.x
    );
}

#[test]
fn q_tap_launches_and_q_hold_is_the_rising_spin() {
    // Tap: one quick rising slash that launches.
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::SKILL1);
    run(&mut app, 40);
    let hits = drain_hits(&mut app);
    assert_eq!(hits.len(), 1, "{hits:?}");
    assert_eq!(hits[0].move_id, "rising_blade");
    let _ = d;

    // Hold: three-hit rising spin that carries them up.
    let (mut app, a, d) = duel(1);
    input(&mut app, a, Vec2::ZERO, 0.0, Buttons::SKILL1);
    run(&mut app, robot().skill_hold_ticks as u32 + 2);
    input(&mut app, a, Vec2::ZERO, 0.0, Buttons::NONE);
    let mut max_d_y: f32 = 0.0;
    let mut hits = Vec::new();
    for _ in 0..80 {
        step(&mut app);
        max_d_y = max_d_y.max(body(&app, d).position.y);
        hits.extend(drain_hits(&mut app));
    }
    let ids: Vec<_> = hits.iter().map(|h| h.move_id.as_str()).collect();
    assert_eq!(ids, ["rising_spin"; 3], "{hits:?}");
    assert!(max_d_y > 1.0, "defender carried up: {max_d_y}");
}

#[test]
fn skill_works_in_the_air_and_has_a_cooldown() {
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    tap(&mut app, e, 0.0, Buttons::JUMP);
    run(&mut app, 10);
    tap(&mut app, e, 0.0, Buttons::SKILL1);
    step(&mut app); // tap = released next tick
    let skill = mv("rising_blade");
    assert!(
        matches!(state(&app, e), FighterState::Attack { .. }),
        "used in the air"
    );
    // Wait until it ends, then try again: still on cooldown.
    run(&mut app, skill.total_ticks() as u32 + 30);
    tap(&mut app, e, 0.0, Buttons::SKILL1);
    step(&mut app);
    assert!(
        !matches!(state(&app, e), FighterState::Attack { .. }),
        "on cooldown"
    );
    run(&mut app, skill.cooldown as u32);
    tap(&mut app, e, 0.0, Buttons::SKILL1);
    step(&mut app);
    assert!(
        matches!(state(&app, e), FighterState::Attack { .. }),
        "ready again"
    );
}

#[test]
fn skill_extends_a_full_air_combo() {
    // L R launch, jump, air L L, then Q (after landing) still connects, and
    // damage stays within the ceiling.
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 8);
    tap(&mut app, a, 0.0, Buttons::HEAVY);
    while !matches!(state(&app, d), FighterState::Launched { .. }) {
        step(&mut app);
    }
    while !matches!(state(&app, a), FighterState::Free) {
        step(&mut app);
    }
    tap(&mut app, a, 0.0, Buttons::JUMP);
    // Juggled targets hang at the top: start the air string high in the jump.
    run(&mut app, 10);
    let mut hits = drain_hits(&mut app);
    let mut q_held = 0;
    for t in 0..170u32 {
        let string_done = hits.iter().any(|h| h.move_id == "air2");
        // Tap Q (Rising Blade) once back on the ground.
        let pressed = if string_done && body(&app, a).grounded && q_held < 1 {
            q_held += 1;
            Buttons::SKILL1
        } else if !string_done && t.is_multiple_of(10) {
            Buttons::LIGHT
        } else {
            Buttons::NONE
        };
        // Chase the defender so reach is never the limit.
        let (pa, pd) = (body(&app, a).position, body(&app, d).position);
        let dir = Vec2::new(pd.x - pa.x, pd.z - pa.z);
        let dir = if dir.length() > 1.3 {
            dir.normalize()
        } else {
            Vec2::ZERO
        };
        input(&mut app, a, dir, 0.0, pressed);
        step(&mut app);
        hits.extend(drain_hits(&mut app));
    }
    let ids: Vec<_> = hits.iter().map(|h| h.move_id.as_str()).collect();
    assert_eq!(
        ids,
        ["slash1", "rising_cut", "air1", "air2", "rising_blade"],
        "{hits:?}"
    );
    assert_eq!(hits.last().unwrap().combo_hits, 5);
    let total = hits.last().unwrap().combo_damage;
    assert!(total <= ceiling(), "{total}");
}

#[test]
fn archetypes_set_health_and_armor() {
    let rules = MatchRules::from_ron(RULES).unwrap();
    let r = robot();
    assert_eq!(r.archetype, Archetype::Rushdown);
    assert_eq!((r.max_health, r.max_armor), (1550, 900));
    let tank = rules
        .archetypes
        .iter()
        .find(|a| a.archetype == Archetype::Tank)
        .unwrap();
    assert_eq!((tank.health, tank.armor), (1950, 1300));
    let zoner = rules
        .archetypes
        .iter()
        .find(|a| a.archetype == Archetype::Zoner)
        .unwrap();
    assert_eq!((zoner.health, zoner.armor), (1650, 850));
}

#[test]
fn back_hits_deal_bonus_damage() {
    let mut app = app();
    let a = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    // Defender faces away from the attacker.
    let d = spawn(&mut app, 1, 1, Vec3::new(0.0, 0.0, 1.5), 0.0);
    input(&mut app, d, Vec2::ZERO, 0.0, Buttons::NONE);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 30);
    let hits = drain_hits(&mut app);
    let rules = MatchRules::from_ron(RULES).unwrap();
    assert!(hits[0].from_behind);
    let expected =
        (dealt(mv("slash1").damage, 1) as f32 * rules.back_hit_multiplier).round() as i32;
    assert!(
        (hits[0].damage - expected).abs() <= 1,
        "{} vs {expected}",
        hits[0].damage
    );
}

/// Perform a combo route against a dummy: each step is pressed once the
/// previous one has landed (or, for Shift, once the pursuit has arrived).
/// `(button, hold_ticks)`; aims at the defender every tick.
fn run_route(steps: &[(Buttons, u32)]) -> Vec<HitLanded> {
    run_route_slow(steps, 0)
}

/// Like `run_route`, but each press comes `reaction` ticks after it could.
fn run_route_slow(steps: &[(Buttons, u32)], reaction: u32) -> Vec<HitLanded> {
    run_route_with(robot(), steps, reaction)
}

/// `run_route_slow` with any robot as the attacker (the dummy is a Striker).
fn run_route_with(r: Arc<RobotDef>, steps: &[(Buttons, u32)], reaction: u32) -> Vec<HitLanded> {
    let hands = Hands {
        reaction,
        ..Hands::default()
    };
    run_route_by(r, steps, hands)
}

/// Where the player's mouse points, in degrees to the left of the enemy.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Mouse {
    /// It goes with the enemy, always this far off.
    Off(f32),
    /// On them for the first hit, then turned this far away and left there.
    Leaves(f32),
}

/// The player who plays a route against a dummy that only stands there.
#[derive(Clone)]
struct Hands {
    /// Ticks from when a press could come to when it does.
    reaction: u32,
    mouse: Mouse,
    /// The mouse goes to where the enemy was this many ticks ago.
    late: usize,
    /// Walks after the enemy.
    walks: bool,
    /// Combos follow the enemy (T).
    follow: bool,
    metres: f32,
    enemy: Arc<RobotDef>,
}

impl Default for Hands {
    fn default() -> Self {
        Self {
            reaction: 0,
            mouse: Mouse::Off(0.0),
            late: 0,
            walks: true,
            follow: false,
            metres: 1.5,
            enemy: robot(),
        }
    }
}

fn run_route_by(r: Arc<RobotDef>, steps: &[(Buttons, u32)], hands: Hands) -> Vec<HitLanded> {
    let mut still = None;
    let mut seen = Vec::new();
    let mut app = app();
    let mut no_armor = (*r).clone();
    no_armor.max_armor = 0;
    let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, Arc::new(no_armor));
    app.world_mut()
        .entity_mut(a)
        .insert(ComboFocus::new(hands.follow));
    let at = Vec3::Z * hands.metres;
    let d = spawn_robot(&mut app, 1, 1, at, PI, hands.enemy);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
    let mut ready_for = 0;
    let mut hits: Vec<HitLanded> = Vec::new();
    let mut i = 0;
    let mut holding = 0;
    let mut hits_at_press = 0;
    let mut wait: u32 = 0;
    let mut pursuit_seen = false;
    for _ in 0..600u32 {
        let (pa, pd) = (body(&app, a).position, body(&app, d).position);
        let yaw = yaw_towards(pa, pd).unwrap_or(0.0);
        if let Mouse::Leaves(off) = hands.mouse
            && still.is_none()
            && !hits.is_empty()
        {
            still = Some(yaw + off.to_radians());
        }
        let mut pressed = Buttons::NONE;
        if holding > 0 {
            holding -= 1;
            pressed = steps[i - 1].0;
        } else if i < steps.len() && wait == 0 {
            let prev_done = if i == 0 {
                true
            } else if steps[i - 1].0 == Buttons::JUMP {
                // A jump (cancel) is done once the attacker is airborne.
                !body(&app, a).grounded
            } else if steps[i - 1].0 == Buttons::DODGE {
                let now = matches!(state(&app, a), FighterState::Pursuit { .. });
                pursuit_seen |= now;
                pursuit_seen && !now
            } else {
                // Landed (or was a move with no hit, like a dash), and the
                // attacker can act on the next press.
                let cur = state(&app, a);
                let ready = cur
                    .current_move(&r)
                    .is_none_or(|(m, f)| m.in_recovery(f) || m.can_chain(f));
                let no_hit = cur.current_move(&r).is_some_and(|(m, _)| m.no_hit);
                (hits.len() > hits_at_press || no_hit) && ready
            };
            ready_for = if prev_done { ready_for + 1 } else { 0 };
            if prev_done && ready_for > hands.reaction {
                ready_for = 0;
                pressed = steps[i].0;
                holding = steps[i].1.saturating_sub(1);
                hits_at_press = hits.len();
                i += 1;
                wait = 2;
            }
        }
        wait = wait.saturating_sub(1);
        let flat = Vec2::new(pd.x - pa.x, pd.z - pa.z);
        let dir = if hands.walks && flat.length() > 1.4 && body(&app, a).grounded {
            flat.normalize()
        } else {
            Vec2::ZERO
        };
        seen.push(yaw);
        let aim = match hands.mouse {
            Mouse::Off(off) => seen[(seen.len() - 1).saturating_sub(hands.late)] + off.to_radians(),
            Mouse::Leaves(_) => still.unwrap_or(yaw),
        };
        input(&mut app, a, dir, aim, pressed);
        step(&mut app);
        hits.extend(
            drain_hits(&mut app)
                .into_iter()
                .filter(|h| h.attacker == PlayerSlot(0)),
        );
    }
    hits
}

const L: (Buttons, u32) = (Buttons::LIGHT, 1);
const R: (Buttons, u32) = (Buttons::HEAVY, 1);
const Q: (Buttons, u32) = (Buttons::SKILL1, 1);
const E: (Buttons, u32) = (Buttons::SKILL2, 1);
const F: (Buttons, u32) = (Buttons::SKILL4, 1);
const SHIFT: (Buttons, u32) = (Buttons::DODGE, 1);

fn ids(hits: &[HitLanded]) -> Vec<&str> {
    hits.iter().map(|h| h.move_id.as_str()).collect()
}

fn tank_durability() -> f32 {
    let rules = MatchRules::from_ron(RULES).unwrap();
    let t = rules
        .archetypes
        .iter()
        .find(|a| a.archetype == Archetype::Tank)
        .unwrap();
    (t.health + t.armor) as f32
}

#[test]
fn route_1_launcher_basic() {
    // L L Q, Shift, air L, R
    let hits = run_route(&[L, L, Q, SHIFT, L, R]);
    assert_eq!(
        ids(&hits),
        ["slash1", "slash2", "rising_blade", "air1", "cross_slash_a"],
        "{hits:?}"
    );
}

#[test]
fn route_2_razor_chase_is_about_a_third_of_a_tank() {
    // L L Q, Shift (pursuit), air L, E, R
    let hits = run_route(&[L, L, Q, SHIFT, L, E, R]);
    let got = ids(&hits);
    assert_eq!(
        &got[..4],
        ["slash1", "slash2", "rising_blade", "air1"],
        "{hits:?}"
    );
    assert!(
        got.iter().filter(|m| **m == "razor_spin_air").count() >= 2,
        "{got:?}"
    );
    // Air E carries Striker down through them; R finishes from wherever he is.
    assert!(
        ["cross_slash", "heavy_slash"].contains(got.last().unwrap()),
        "{got:?}"
    );
    let total = hits.last().unwrap().combo_damage;
    let combos = tank_durability() / total as f32;
    println!("route 2: {total} dmg, {combos:.2} combos per tank");
    assert!(
        (2.6..=3.8).contains(&combos),
        "{combos:.2} combos to kill a tank ({total})"
    );
    assert!(total <= ceiling(), "{total}");
}

#[test]
fn route_4_blade_storm_finish() {
    // L L Q, Shift, air L, E, F
    let hits = run_route(&[L, L, Q, SHIFT, L, E, F]);
    let got = ids(&hits);
    let storm = got.iter().filter(|m| **m == "blade_storm").count();
    assert!(storm >= 6, "blade storm connects: {got:?}");
    let total = hits.last().unwrap().combo_damage;
    let combos = tank_durability() / total as f32;
    println!("route 4: {total} dmg, {combos:.2} combos per tank");
    assert!(
        (2.0..=3.0).contains(&combos),
        "{combos:.2} ultimate combos to kill a tank ({total})"
    );
}

#[test]
fn pursuit_dashes_up_to_a_launched_target() {
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::SKILL1);
    while drain_hits(&mut app).is_empty() {
        step(&mut app);
    }
    run(&mut app, 4);
    // Pressed during hit stop: remembered, the dash starts when it can.
    tap(&mut app, a, 0.0, Buttons::DODGE);
    for _ in 0..20 {
        if matches!(state(&app, a), FighterState::Pursuit { .. }) {
            break;
        }
        step(&mut app);
    }
    assert!(matches!(state(&app, a), FighterState::Pursuit { .. }));
    for _ in 0..30 {
        step(&mut app);
        if !matches!(state(&app, a), FighterState::Pursuit { .. }) {
            break;
        }
    }
    let gap = body(&app, a).position.distance(body(&app, d).position);
    assert!(!body(&app, a).grounded, "in the air with the target");
    assert!(gap < 2.0, "arrived next to the target: {gap}");
}

#[test]
fn sonic_blade_hits_at_range_and_can_be_blocked() {
    let mut app = app();
    let a = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    let d = spawn(&mut app, 1, 1, Vec3::new(0.0, 0.0, 7.0), PI);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
    tap(&mut app, a, 0.0, Buttons::SKILL3);
    run(&mut app, 40);
    let hits = drain_hits(&mut app);
    assert_eq!(ids(&hits), ["sonic_blade"], "{hits:?}");
    assert!(!hits[0].blocked);

    let mut app2 = crate::app();
    let a = spawn(&mut app2, 0, 0, Vec3::ZERO, 0.0);
    let d = spawn(&mut app2, 1, 1, Vec3::new(0.0, 0.0, 7.0), PI);
    input(&mut app2, d, Vec2::ZERO, PI, Buttons::GUARD);
    step(&mut app2);
    tap(&mut app2, a, 0.0, Buttons::SKILL3);
    run(&mut app2, 40);
    let hits = drain_hits(&mut app2);
    assert!(hits[0].blocked, "guarded from the front");
    let _ = d;
}

#[test]
fn iaido_perfect_cancel_starts_the_next_move_faster() {
    let (mut app, a, _d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    // Press L again right after the hit lands (inside the perfect window).
    while drain_hits(&mut app).is_empty() {
        step(&mut app);
    }
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    let mut perfect = false;
    for _ in 0..12 {
        step(&mut app);
        perfect |= app
            .world_mut()
            .resource_mut::<Messages<PerfectCancel>>()
            .drain()
            .count()
            > 0;
    }
    assert!(perfect, "perfect cancel");
}

#[test]
fn instant_cooldowns_make_every_skill_ready_again_at_once() {
    assert!(!rules().instant_cooldowns, "off unless switched on");
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    let switch = |app: &mut App, on: bool| {
        let mut rules = app.world_mut().resource_mut::<MatchRules>();
        rules.instant_cooldowns = on;
    };
    let use_ultimate = |app: &mut App| {
        tap(app, e, 0.0, Buttons::SKILL4);
        step(app);
        let used = matches!(state(app, e), FighterState::Attack { .. });
        run(app, mv("blade_storm").total_ticks() as u32 + 30);
        used
    };
    assert!(use_ultimate(&mut app));
    assert!(!use_ultimate(&mut app), "normally on cooldown");
    // Switching it on also ends a cooldown that is already running.
    switch(&mut app, true);
    step(&mut app);
    assert!(use_ultimate(&mut app), "ready as soon as it is switched on");
    assert!(use_ultimate(&mut app), "and again right after using it");
    // Switched off, the next use costs the normal cooldown again.
    switch(&mut app, false);
    assert!(use_ultimate(&mut app));
    assert!(!use_ultimate(&mut app), "back to normal");
}

#[test]
fn ultimate_has_a_long_cooldown() {
    let f = mv("blade_storm");
    assert!(f.cooldown >= 1800, "ultimate cooldown {} ticks", f.cooldown);
}

#[test]
fn getting_hit_does_not_turn_you() {
    let mut app = app();
    let a = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    // Defender faces away; hit from behind.
    let d = spawn(&mut app, 1, 1, Vec3::new(0.0, 0.0, 1.5), 0.0);
    input(&mut app, d, Vec2::ZERO, 0.0, Buttons::NONE);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 30);
    assert_eq!(drain_hits(&mut app).len(), 1);
    assert!(body(&app, d).facing.abs() < 1e-3, "still facing away");
}

#[test]
fn back_bonus_only_on_the_opener() {
    let mut app = app();
    let a = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    let d = spawn(&mut app, 1, 1, Vec3::new(0.0, 0.0, 1.5), 0.0);
    input(&mut app, d, Vec2::ZERO, 0.0, Buttons::NONE);
    let hits = mash(&mut app, a, Buttons::LIGHT, 4, 36);
    assert!(hits.iter().all(|h| h.from_behind));
    assert_eq!(
        hits[1].damage,
        dealt(mv("slash2").damage, 2),
        "no bonus after the opener"
    );
}

#[test]
fn q_launch_floats_for_over_a_second() {
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::SKILL1);
    while drain_hits(&mut app).is_empty() {
        step(&mut app);
    }
    let mut air = 0;
    let mut peak: f32 = 0.0;
    while !body(&app, d).grounded && air < 300 {
        step(&mut app);
        air += 1;
        peak = peak.max(body(&app, d).position.y);
    }
    assert!(air >= 60, "airtime {air} ticks");
    assert!(peak < 2.0, "peak {peak} m");
}

#[test]
fn route_2_works_with_human_reaction_times() {
    // Each press 12 ticks (1/5 s) after the earliest possible moment.
    let hits = run_route_slow(&[L, L, Q, SHIFT, L, E, R], 12);
    let got = ids(&hits);
    assert!(got.contains(&"air1"), "{got:?}");
    // Late presses land you first: E and R then come out from the ground,
    // still in the same combo.
    assert!(got.iter().any(|m| m.starts_with("razor_spin")), "{got:?}");
    assert!(
        ["cross_slash", "heavy_slash"].contains(got.last().unwrap()),
        "{got:?}"
    );
    assert_eq!(
        hits.last().unwrap().combo_hits as usize,
        hits.len(),
        "{got:?}"
    );
}

#[test]
fn rising_cut_falls_into_reach_of_ground_slashes() {
    // L R launch, then L L L from the ground as soon as you can act, or a
    // little later: the target drops back into reach (not a floaty launch).
    for delay in [0, 6, 12] {
        let (mut app, a, d) = duel(1);
        tap(&mut app, a, 0.0, Buttons::LIGHT);
        run(&mut app, 8);
        tap(&mut app, a, 0.0, Buttons::HEAVY);
        while !matches!(state(&app, a), FighterState::Free) {
            step(&mut app);
        }
        drain_hits(&mut app);
        run(&mut app, delay);
        let mut hits = Vec::new();
        for t in 0..60u32 {
            let b = if t.is_multiple_of(10) {
                Buttons::LIGHT
            } else {
                Buttons::NONE
            };
            let (pa, pd) = (body(&app, a).position, body(&app, d).position);
            let yaw = yaw_towards(pa, pd).unwrap_or(0.0);
            input(&mut app, a, Vec2::ZERO, yaw, b);
            step(&mut app);
            hits.extend(drain_hits(&mut app));
        }
        let got = ids(&hits);
        assert!(got.len() >= 2, "delay {delay}: {got:?}");
    }
}

#[test]
fn only_floaty_launchers_float() {
    let airtime = |button: Buttons, pre: bool| {
        let (mut app, a, d) = duel(1);
        if pre {
            tap(&mut app, a, 0.0, Buttons::LIGHT);
            run(&mut app, 8);
        }
        tap(&mut app, a, 0.0, button);
        while !matches!(state(&app, d), FighterState::Launched { .. }) {
            step(&mut app);
        }
        let mut n = 0;
        while !body(&app, d).grounded {
            step(&mut app);
            n += 1;
        }
        n
    };
    let rising_cut = airtime(Buttons::HEAVY, true);
    let rising_blade = airtime(Buttons::SKILL1, false);
    // (Both include the launch hit's hit stop.)
    assert!(rising_cut < 60, "L R airtime {rising_cut}");
    assert!(rising_blade >= 65, "Q airtime {rising_blade}");
}

// ---------------------------------------------------------------------------
// Feel and depth mechanics
// ---------------------------------------------------------------------------

fn notes(app: &mut App) -> Vec<CombatNote> {
    app.world_mut()
        .resource_mut::<Messages<CombatNote>>()
        .drain()
        .collect()
}

fn rules() -> MatchRules {
    MatchRules::from_ron(RULES).unwrap()
}

fn attack_frame(app: &App, e: Entity) -> Option<u16> {
    match state(app, e) {
        FighterState::Attack { frame, .. } => Some(frame),
        _ => None,
    }
}

#[test]
fn a_hit_freezes_both_fighters_briefly() {
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    while drain_hits(&mut app).is_empty() {
        step(&mut app);
    }
    let frame = attack_frame(&app, a).unwrap();
    let d_pos = body(&app, d).position;
    run(&mut app, rules().hitstop_light as u32);
    assert_eq!(attack_frame(&app, a), Some(frame), "attacker frozen");
    assert_eq!(body(&app, d).position, d_pos, "defender frozen");
    run(&mut app, 2);
    assert!(attack_frame(&app, a).unwrap() > frame, "then it goes on");
}

#[test]
fn an_early_press_is_remembered_until_the_string_can_continue() {
    let (mut app, a, _d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    step(&mut app);
    // Second press on frame 3, long before slash1's chain window opens
    // (frame 9, after hit stop) and more than the 8-tick buffer before it.
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 40);
    let got: Vec<_> = drain_hits(&mut app)
        .into_iter()
        .map(|h| h.move_id)
        .collect();
    assert_eq!(got, ["slash1", "slash2"]);
}

#[test]
fn ground_attacks_reach_a_higher_airborne_target() {
    let (mut app, a, d) = duel(1);
    {
        let mut b = app.world_mut().get_mut::<Body>(d).unwrap();
        b.position.y = 1.9;
        b.grounded = false;
    }
    *app.world_mut().get_mut::<FighterState>(d).unwrap() = FighterState::Launched {
        full: false,
        floaty: true,
    };
    // Keep them up there.
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    for _ in 0..10 {
        {
            let mut b = app.world_mut().get_mut::<Body>(d).unwrap();
            b.position.y = 1.9;
            b.velocity = Vec3::ZERO;
        }
        step(&mut app);
    }
    assert_eq!(drain_hits(&mut app).len(), 1);
}

#[test]
fn burst_breaks_a_combo_and_knocks_the_attacker_down() {
    let (mut app, a, d) = burst(Vec3::ZERO);
    assert!(
        matches!(state(&app, d), FighterState::Burst { .. }),
        "{:?}",
        state(&app, d)
    );
    assert!(notes(&mut app).iter().any(|n| n.kind == NoteKind::Burst));
    run(&mut app, 30);
    assert!(
        matches!(state(&app, a), FighterState::Knockdown { .. }),
        "attacker on the floor: {:?}",
        state(&app, a)
    );
    // Too far away to be hit before they are up, unless you go after them.
    let apart = body(&app, a).position.distance(body(&app, d).position);
    assert!(apart > 4.0, "{apart}");
    assert!(
        matches!(state(&app, d), FighterState::Free),
        "whoever broke out can act first: {:?}",
        state(&app, d)
    );
}

/// Three hits land and the defender breaks out; the attacker stood at `at`.
fn burst(at: Vec3) -> (App, Entity, Entity) {
    let mut app = app();
    let a = spawn(&mut app, 0, 0, at, 0.0);
    let d = spawn(&mut app, 1, 1, at + Vec3::Z * 1.5, PI);
    for _ in 0..3 {
        tap(&mut app, a, 0.0, Buttons::LIGHT);
        run(&mut app, 18);
    }
    let taken = app.world().get::<ComboTaken>(d).unwrap().hits;
    assert!(taken >= 3, "three hits in: {taken}");
    tap(&mut app, d, PI, Buttons::GUARD);
    run(&mut app, 1);
    (app, a, d)
}

#[test]
fn whoever_is_thrown_by_a_burst_can_tech_roll() {
    let (mut app, a, _) = burst(Vec3::ZERO);
    let mut teched = false;
    for t in 0..40 {
        let b = if t % 4 == 0 {
            Buttons::DODGE
        } else {
            Buttons::NONE
        };
        input(&mut app, a, Vec2::ZERO, 0.0, b);
        step(&mut app);
        teched |= notes(&mut app).iter().any(|n| n.kind == NoteKind::Tech);
        assert!(!matches!(state(&app, a), FighterState::Knockdown { .. }));
    }
    assert!(teched);
}

#[test]
fn a_burst_next_to_a_wall_gives_no_free_combo() {
    // The attacker has the wall 1 m behind them: they stay down there.
    let half = ArenaDef::from_ron(ARENA).unwrap().half_extents.1;
    let (mut app, a, d) = burst(Vec3::NEG_Z * (half - 1.0));
    for _ in 0..40 {
        step(&mut app);
        assert!(
            !notes(&mut app)
                .iter()
                .any(|n| n.kind == NoteKind::WallBounce)
        );
    }
    assert!(matches!(state(&app, a), FighterState::Knockdown { .. }));
    // Later on the wall throws them back again as always: L L L L.
    run(&mut app, 120);
    for (e, from_wall, yaw) in [(a, 2.0, 0.0), (d, 3.5, PI)] {
        let at = Vec3::NEG_Z * (half - from_wall);
        app.world_mut().entity_mut(e).insert(Body::at(at, yaw));
    }
    let mut bounced = 0;
    for t in 0..120u32 {
        let b = if t.is_multiple_of(18) && t < 80 {
            Buttons::LIGHT
        } else {
            Buttons::NONE
        };
        input(&mut app, d, Vec2::ZERO, PI, b);
        step(&mut app);
        let notes = notes(&mut app);
        bounced += (notes.iter())
            .filter(|n| n.kind == NoteKind::WallBounce)
            .count();
    }
    assert_eq!(bounced, 1);
}

#[test]
fn a_missed_swing_delays_the_next_of_the_string() {
    // Ticks between the first and the second attack while mashing L.
    let gap = |distance: f32, guards: bool| {
        let mut app = app();
        let a = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
        let d = spawn(&mut app, 1, 1, Vec3::Z * distance, PI);
        if guards {
            input(&mut app, d, Vec2::ZERO, PI, Buttons::GUARD);
        }
        let mut frames = 0;
        for t in 0..60 {
            let b = if t % 4 == 0 {
                Buttons::LIGHT
            } else {
                Buttons::NONE
            };
            input(&mut app, a, Vec2::ZERO, 0.0, b);
            step(&mut app);
            match state(&app, a).current_move(&robot()) {
                Some((m, frame)) if m.id == "slash1" => frames = frame,
                Some((m, _)) if m.id == "slash2" => return frames,
                _ => {}
            }
        }
        panic!("no second attack");
    };
    let hit = gap(1.5, false);
    assert_eq!(gap(1.5, true), hit, "blocked: the same rhythm");
    assert_eq!(gap(8.0, false), hit + rules().whiff_delay, "missed: later");
    assert!(rules().whiff_delay > 0);
}

#[test]
fn a_blocked_skill_does_not_flow_on_but_a_clean_one_does() {
    // Vex's Arm Blade, then L as soon as it goes.
    let follows = |guards: bool| {
        let mut app = app();
        let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, vex());
        let d = spawn(&mut app, 1, 1, Vec3::Z * 1.8, PI);
        if guards {
            input(&mut app, d, Vec2::ZERO, PI, Buttons::GUARD);
        }
        run(&mut app, 2);
        tap(&mut app, a, 0.0, Buttons::SKILL3);
        let blade = vex().moves[vex().move_index("v_blade").unwrap()].total_ticks() as u32;
        let mut hits = Vec::new();
        let mut early = false;
        for t in 0..blade - 2 {
            let b = if t % 4 == 0 {
                Buttons::LIGHT
            } else {
                Buttons::NONE
            };
            input(&mut app, a, Vec2::ZERO, 0.0, b);
            step(&mut app);
            hits.extend(drain_hits(&mut app));
            early |= state(&app, a)
                .current_move(&vex())
                .is_some_and(|(m, _)| m.id == "v_jab");
        }
        assert_eq!(hits[0].blocked, guards);
        early
    };
    assert!(follows(false));
    assert!(!follows(true));
}

#[test]
fn a_blocked_attack_can_still_be_cancelled_into_a_dodge_or_a_jump() {
    for (button, chain) in [(Buttons::DODGE, false), (Buttons::JUMP, true)] {
        let (mut app, a, d) = duel(1);
        input(&mut app, d, Vec2::ZERO, PI, Buttons::GUARD);
        run(&mut app, 2);
        tap(&mut app, a, 0.0, Buttons::LIGHT);
        run(&mut app, if chain { 18 } else { 12 });
        tap(&mut app, a, 0.0, button);
        run(&mut app, 2);
        assert!(drain_hits(&mut app)[0].blocked);
        let s = state(&app, a);
        let out = matches!(s, FighterState::Dodge { .. }) || !body(&app, a).grounded;
        assert!(out, "{button:?}: {s:?}");
    }
}

#[test]
fn burst_needs_hits_and_stamina() {
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 8);
    tap(&mut app, d, PI, Buttons::GUARD);
    assert!(
        !matches!(state(&app, d), FighterState::Burst { .. }),
        "one hit is not enough"
    );
}

#[test]
fn tech_roll_on_landing_skips_the_knockdown() {
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 8);
    tap(&mut app, a, 0.0, Buttons::HEAVY);
    while !matches!(state(&app, d), FighterState::Launched { .. }) {
        step(&mut app);
    }
    // Press dodge as they come down.
    let mut teched = false;
    for _ in 0..120 {
        let b = body(&app, d);
        let press = b.velocity.y < 0.0 && b.position.y < 0.4;
        input(
            &mut app,
            d,
            Vec2::ZERO,
            PI,
            if press { Buttons::DODGE } else { Buttons::NONE },
        );
        step(&mut app);
        input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
        step(&mut app);
        teched |= notes(&mut app).iter().any(|n| n.kind == NoteKind::Tech);
        assert!(
            !matches!(state(&app, d), FighterState::Knockdown { .. }),
            "no knockdown"
        );
        if teched {
            break;
        }
    }
    assert!(teched);
}

#[test]
fn hitting_an_attack_in_its_startup_is_a_counter_hit() {
    let (mut app, a, d) = duel(1);
    // Defender starts a slow heavy (startup 14); attacker's slash lands first.
    input(&mut app, d, Vec2::ZERO, PI, Buttons::HEAVY);
    step(&mut app);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 8);
    let hits = drain_hits(&mut app);
    let h = hits
        .iter()
        .find(|h| h.attacker == PlayerSlot(0))
        .expect("hit");
    assert!(h.counter, "{h:?}");
    assert_eq!(
        h.damage,
        (dealt(mv("slash1").damage, 1) as f32 * rules().counter_damage).round() as i32
    );
}

#[test]
fn a_guard_blocks_the_same_however_late_it_goes_up() {
    // There is no parry (#79): good timing neither saves stamina nor stuns
    // the attacker, so tapping guard is never better than holding it.
    for ticks_before in 1..=20u32 {
        let (mut app, a, d) = duel(1);
        let cut = mv("slash1");
        let lands_on = 20 + cut.startup as u32;
        for t in 0..=lands_on {
            let up = t + ticks_before > lands_on;
            let guard = if up { Buttons::GUARD } else { Buttons::NONE };
            input(&mut app, d, Vec2::ZERO, PI, guard);
            let press = if t == 20 {
                Buttons::LIGHT
            } else {
                Buttons::NONE
            };
            input(&mut app, a, Vec2::ZERO, 0.0, press);
            step(&mut app);
        }
        let hits = drain_hits(&mut app);
        assert_eq!(hits.len(), 1, "{ticks_before} ticks before: {hits:?}");
        assert!(hits[0].blocked && hits[0].damage == 0, "{hits:?}");
        let m = app.world().get::<Meters>(d).unwrap();
        let cost = cut.damage as f32 * robot().guard.stamina_per_damage;
        let spent = m.max_stamina - m.stamina;
        assert!((spent - cost).abs() < 0.01, "{ticks_before}: {spent}");
        assert!(matches!(state(&app, d), FighterState::BlockStun { .. }));
        assert!(
            matches!(state(&app, a), FighterState::Attack { .. }),
            "{ticks_before} ticks before: the attacker goes on with the cut"
        );
    }
}

#[test]
fn a_perfect_dodge_freezes_the_attacker_and_rewards_a_fast_counter() {
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    // Dodge sideways so the slash's active frames hit dodge frames 1-6.
    run(&mut app, 4);
    input(&mut app, d, Vec2::X, PI, Buttons::DODGE);
    step(&mut app);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
    let mut perfect = false;
    for _ in 0..8 {
        step(&mut app);
        perfect |= notes(&mut app)
            .iter()
            .any(|n| n.kind == NoteKind::PerfectDodge);
    }
    assert!(perfect, "perfect dodge");
    assert!(
        app.world().get::<Tempo>(a).unwrap().hitstop > 0,
        "attacker frozen"
    );
    assert!(app.world().get::<Tempo>(d).unwrap().counter_window > 0);
    run(&mut app, 30);
    assert!(
        drain_hits(&mut app).is_empty(),
        "the dodged slash never lands"
    );
}

#[test]
fn a_connected_attack_can_be_dodge_cancelled_for_extra_stamina() {
    let (mut app, a, _d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    while drain_hits(&mut app).is_empty() {
        step(&mut app);
    }
    let before = app.world().get::<Meters>(a).unwrap().stamina;
    tap(&mut app, a, 0.0, Buttons::DODGE);
    for _ in 0..rules().hitstop_light + 2 {
        if matches!(state(&app, a), FighterState::Dodge { .. }) {
            break;
        }
        step(&mut app);
    }
    assert!(
        matches!(state(&app, a), FighterState::Dodge { .. }),
        "{:?}",
        state(&app, a)
    );
    let spent = before - app.world().get::<Meters>(a).unwrap().stamina;
    let cost = robot().dodge.stamina_cost as f32 + rules().dodge_cancel_stamina;
    assert!((spent - cost).abs() < 0.5, "spent {spent}");
}

#[test]
fn knocked_into_a_wall_bounces_back_once() {
    // Near the +Z wall (half extent 15): L L L L ends with a big push.
    let mut app = app();
    let a = spawn(&mut app, 0, 0, Vec3::new(0.0, 0.0, 11.5), 0.0);
    let d = spawn(&mut app, 1, 1, Vec3::new(0.0, 0.0, 13.0), PI);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
    let mut bounced = 0;
    for t in 0..120u32 {
        let b = if t.is_multiple_of(18) && t < 80 {
            Buttons::LIGHT
        } else {
            Buttons::NONE
        };
        input(&mut app, a, Vec2::ZERO, 0.0, b);
        step(&mut app);
        bounced += notes(&mut app)
            .iter()
            .filter(|n| n.kind == NoteKind::WallBounce)
            .count();
    }
    assert_eq!(bounced, 1);
    let _ = d;
}

#[test]
fn an_air_cross_slash_spikes_into_a_floor_bounce() {
    // L R launch, jump, air L then R (cross slash): they bounce off the
    // floor instead of being knocked down.
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 8);
    tap(&mut app, a, 0.0, Buttons::HEAVY);
    while !matches!(state(&app, a), FighterState::Free) {
        step(&mut app);
    }
    tap(&mut app, a, 0.0, Buttons::JUMP);
    run(&mut app, 8);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 12);
    tap(&mut app, a, 0.0, Buttons::HEAVY);
    let mut bounced = false;
    let mut hits = Vec::new();
    let mut pressed = false;
    for _ in 0..90 {
        // After the bounce, follow up from the ground (the "Spike bounce" trial).
        let b = if bounced && !pressed && body(&app, a).grounded {
            pressed = true;
            Buttons::LIGHT
        } else {
            Buttons::NONE
        };
        let (pa, pd) = (body(&app, a).position, body(&app, d).position);
        input(
            &mut app,
            a,
            Vec2::ZERO,
            yaw_towards(pa, pd).unwrap_or(0.0),
            b,
        );
        step(&mut app);
        bounced |= notes(&mut app)
            .iter()
            .any(|n| n.kind == NoteKind::GroundBounce);
        hits.extend(drain_hits(&mut app));
    }
    let ids = ids(&hits);
    assert!(ids.iter().any(|m| m.starts_with("cross_slash")), "{ids:?}");
    assert!(bounced, "{ids:?}");
    let last = hits.last().unwrap();
    assert_eq!(
        last.move_id, "slash1",
        "ground follow-up after the bounce: {ids:?}"
    );
    assert!(last.combo_hits >= 5, "same combo: {ids:?}");
}

#[test]
fn trial_file_parses_and_names_real_moves() {
    for (r, text) in [
        (robot(), include_str!("../../../assets/trials/striker.ron")),
        (vex(), include_str!("../../../assets/trials/vex.ron")),
    ] {
        let trials = TrialDef::list_from_ron(text).unwrap();
        assert!(trials.len() >= 5);
        for t in &trials {
            for st in &t.steps {
                for m in &st.moves {
                    assert!(
                        r.moves.iter().any(|x| &x.id == m),
                        "{}: unknown move {m}",
                        t.name
                    );
                }
            }
        }
    }
}

#[test]
fn roster_characters_all_load() {
    let assets = format!("{}/../../assets", env!("CARGO_MANIFEST_DIR"));
    let read = |rel: &str| std::fs::read_to_string(format!("{assets}/{rel}")).unwrap();
    let roster = sim::RosterDef::from_ron(&read("robots/roster.ron")).unwrap();
    let rules = MatchRules::from_ron(RULES).unwrap();
    let mut ids = Vec::new();
    for c in &roster.characters {
        let r = RobotDef::load(&read(&c.robot), &rules.archetypes).unwrap();
        let set = AnimSetDef::from_ron(&read(r.animations.as_deref().unwrap())).unwrap();
        check_anim_set(&r, &set);
        TrialDef::list_from_ron(&read(c.trials.as_deref().unwrap())).unwrap();
        assert!(!c.help.is_empty());
        ids.push(r.id);
    }
    assert_eq!(ids, ["striker", "vex"]);
}

#[test]
fn every_move_can_be_shown_in_the_move_list() {
    let assets = format!("{}/../../assets", env!("CARGO_MANIFEST_DIR"));
    let read = |rel: &str| std::fs::read_to_string(format!("{assets}/{rel}")).unwrap();
    let rules = MatchRules::from_ron(RULES).unwrap();
    for c in &sim::RosterDef::from_ron(&read("robots/roster.ron"))
        .unwrap()
        .characters
    {
        let r = RobotDef::load(&read(&c.robot), &rules.archetypes).unwrap();
        for m in &r.moves {
            assert!(!m.name.is_empty() && !m.about.is_empty(), "{}", m.id);
            // Following the listed presses from the start leads to this move.
            let presses = r.presses(m);
            assert_eq!(presses.last(), Some(&m.input), "{}", m.id);
            if m.input.skill_index().is_none() {
                let mut at: Option<usize> = None;
                for input in presses {
                    let from = at.map(|i| r.moves[i].id.as_str());
                    at = r.find_move(input, from, m.air);
                }
                assert_eq!(at.map(|i| &r.moves[i].id), Some(&m.id));
            }
        }
    }

    use AttackInput::{Heavy, Light};
    let r = robot();
    assert_eq!(r.presses(&mv("sweep")), [Light, Light, Heavy]);
    // One hit, and several hits with a stronger last one, for a Rushdown.
    assert_eq!(rules.move_damage(r.archetype, &mv("slash1")), dealt(140, 1));
    assert_eq!(
        rules.move_damage(r.archetype, &mv("rising_spin")),
        2 * dealt(80, 1) + dealt(140, 1)
    );
}

#[test]
fn recorded_inputs_play_back_relative_to_the_opponent() {
    use sim::bot::RelativeInput;
    // Recorded facing +Z toward the opponent: walk forward, aim 0.3 right.
    let rec = RelativeInput::record(
        &PlayerInput::new(Vec2::new(0.0, 1.0), 0.3, Buttons::LIGHT),
        0.0,
    );
    // Played back facing -X (yaw -90 degrees): forward is now -X.
    let out = rec.play(-PI / 2.0);
    assert!(
        (out.direction() - Vec2::new(-1.0, 0.0)).length() < 0.02,
        "{:?}",
        out.direction()
    );
    assert!((out.aim() - (-PI / 2.0 + 0.3)).abs() < 0.01);
    assert_eq!(out.buttons, Buttons::LIGHT);
}

#[test]
fn escape_dummy_bursts_out_of_a_long_combo() {
    let (mut app, a, d) = duel(1);
    app.world_mut().entity_mut(d).insert(Bot {
        mode: BotMode::Escape,
        ..default()
    });
    let mut burst = false;
    for t in 0..120u32 {
        let b = if t.is_multiple_of(10) {
            Buttons::LIGHT
        } else {
            Buttons::NONE
        };
        input(&mut app, a, Vec2::ZERO, 0.0, b);
        step(&mut app);
        burst |= notes(&mut app).iter().any(|n| n.kind == NoteKind::Burst);
    }
    assert!(burst);
}

#[test]
fn mashing_while_being_hit_does_not_fire_the_moment_you_recover() {
    let (mut app, a, d) = duel(1);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    let mut prev = state(&app, d);
    let mut was_hit = false;
    for t in 0..90u32 {
        // Once hit, the defender mashes light every other tick.
        let b = if was_hit && t.is_multiple_of(2) {
            Buttons::LIGHT
        } else {
            Buttons::NONE
        };
        input(&mut app, d, Vec2::ZERO, PI, b);
        step(&mut app);
        let now = state(&app, d);
        was_hit |= now.is_reeling();
        if matches!(now, FighterState::Attack { .. })
            && !matches!(prev, FighterState::Attack { .. })
        {
            assert!(was_hit);
            assert_eq!(
                prev,
                FighterState::Free,
                "a fresh press after recovering, not a mashed one"
            );
            return;
        }
        prev = now;
    }
    panic!("defender never attacked");
}

#[test]
fn a_press_early_in_a_string_ender_does_not_fire_after_it() {
    let (mut app, a, _d) = duel(1);
    for _ in 0..3 {
        tap(&mut app, a, 0.0, Buttons::LIGHT);
        run(&mut app, 18);
    }
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    // Wait until the ender (heavy_finisher) is running, then press early
    // in its recovery.
    let r = robot();
    while !state(&app, a)
        .current_move(&r)
        .is_some_and(|(m, f)| m.id == "heavy_finisher" && (17..=20).contains(&f))
    {
        step(&mut app);
    }
    let (m, _) = state(&app, a)
        .current_move(&robot())
        .map(|(m, f)| (m.id.clone(), f))
        .unwrap();
    assert_eq!(m, "heavy_finisher");
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    for _ in 0..60 {
        step(&mut app);
        if let Some((m, _)) = state(&app, a)
            .current_move(&robot())
            .map(|(m, f)| (m.id.clone(), f))
        {
            assert_eq!(m, "heavy_finisher", "nothing comes out after the ender");
        }
    }
}

#[test]
fn dodge_covers_over_four_metres() {
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    input(&mut app, e, Vec2::X, 0.0, Buttons::DODGE);
    step(&mut app);
    input(&mut app, e, Vec2::ZERO, 0.0, Buttons::NONE);
    run(&mut app, 40);
    assert!(
        body(&app, e).position.x > 4.0,
        "{}",
        body(&app, e).position.x
    );
}

/// Defender holds guard; attacker repeats full L L L L strings.
fn block_strings(strings: u32) -> (App, Entity, bool) {
    let (mut app, a, d) = duel(1);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::GUARD);
    run(&mut app, 20);
    let mut broken = false;
    for _ in 0..strings {
        for t in 0..80u32 {
            let b = if t.is_multiple_of(9) && t < 36 {
                Buttons::LIGHT
            } else {
                Buttons::NONE
            };
            let (pa, pd) = (body(&app, a).position, body(&app, d).position);
            let flat = Vec2::new(pd.x - pa.x, pd.z - pa.z);
            let dir = if flat.length() > 1.6 {
                flat.normalize()
            } else {
                Vec2::ZERO
            };
            input(&mut app, a, dir, yaw_towards(pa, pd).unwrap_or(0.0), b);
            step(&mut app);
            broken |= drain_hits(&mut app).iter().any(|h| h.guard_broken);
        }
    }
    (app, d, broken)
}

#[test]
fn blocking_a_full_string_costs_about_a_third_of_stamina() {
    let (app, d, broken) = block_strings(1);
    assert!(!broken);
    let m = app.world().get::<Meters>(d).unwrap();
    let spent = m.max_stamina - m.stamina;
    assert!((20.0..=45.0).contains(&spent), "spent {spent}");
}

#[test]
fn constant_pressure_still_breaks_guard() {
    let (_, _, broken_early) = block_strings(2);
    assert!(!broken_early, "two strings must not break guard");
    let (_, _, broken) = block_strings(6);
    assert!(broken, "six strings in a row break guard");
}

#[test]
fn animation_set_uses_real_moves_and_clips() {
    let sets = [
        (
            robot(),
            include_str!("../../../assets/robots/striker_anims.ron"),
        ),
        (vex(), include_str!("../../../assets/robots/vex_anims.ron")),
    ];
    for (r, text) in sets {
        check_anim_set(&r, &AnimSetDef::from_ron(text).unwrap());
    }
}

fn check_anim_set(r: &RobotDef, set: &AnimSetDef) {
    for id in set.moves.keys() {
        assert!(r.moves.iter().any(|m| &m.id == id), "unknown move {id}");
    }
    for m in &r.moves {
        assert!(set.moves.contains_key(&m.id), "move {} has no clip", m.id);
    }
    // Every clip named must be in the robot's model file.
    let model = r.model.as_deref().expect("robot has a model");
    let glb = std::fs::read(format!(
        "{}/../../assets/{model}",
        env!("CARGO_MANIFEST_DIR")
    ))
    .unwrap();
    let len = u32::from_le_bytes(glb[12..16].try_into().unwrap()) as usize;
    let json = std::str::from_utf8(&glb[20..20 + len]).unwrap();
    let anims = &json[json.find("\"animations\"").expect("model has animations")..];
    for def in set.moves.values().chain(set.states.values()) {
        assert!(
            anims.contains(&format!("\"name\":\"{}\"", def.clip)),
            "{}: clip {} not in model",
            r.id,
            def.clip
        );
        if let (Some(hit), Some(end)) = (def.hit, def.end) {
            assert!(
                def.start <= hit && hit <= end,
                "{}: start <= hit <= end",
                def.clip
            );
        }
    }
}

#[test]
fn a_skill_gives_the_juggle_a_fresh_air_count() {
    // L R launch, E (skill) on the airborne target, then a full L L L L:
    // all four land and only the 4th ends the juggle.
    let hits = run_route(&[L, R, E, L, L, L, L]);
    let got = ids(&hits);
    let tail: Vec<_> = got.iter().rev().take(4).rev().copied().collect();
    assert_eq!(
        tail,
        ["slash1", "slash2", "spinning_cut", "heavy_finisher"],
        "{got:?}"
    );
    let ends: Vec<_> = hits
        .iter()
        .filter(|h| h.combo_end)
        .map(|h| h.move_id.as_str())
        .collect();
    assert_eq!(ends, ["heavy_finisher"], "{got:?}");
}

#[test]
fn long_combos_scale_down_hard() {
    // Everyday routes ~ a third of a tank; spending Q, E and F together
    // stays well under half (late hits scale down hard).
    let pct = |steps: &[(Buttons, u32)]| {
        let hits = run_route(steps);
        hits.last().unwrap().combo_damage as f32 / tank_durability()
    };
    let everyday = pct(&[L, R, E, L, L, L, L]);
    assert!((0.28..=0.38).contains(&everyday), "{everyday:.2}");
    let all_in = pct(&[L, R, E, L, L, L, L, Q, SHIFT, L, L, F]);
    assert!(all_in < 0.44, "{all_in:.2}");
    let longest = pct(&[L, R, E, L, L, L, L, Q, SHIFT, L, L, L, F]);
    assert!(longest < 0.44, "{longest:.2}");
}

#[test]
fn repeating_a_move_in_one_combo_does_less() {
    // L R, E, L L L L: slash1 opens and comes back in the string. Its 2nd
    // use is cut by the repeat penalty; E's four hits are one use (no cut).
    let rules = MatchRules::from_ron(RULES).unwrap();
    let hits = run_route(&[L, R, E, L, L, L, L]);
    let base = mv("slash1").damage;
    let slashes: Vec<_> = hits.iter().filter(|h| h.move_id == "slash1").collect();
    assert_eq!(slashes.len(), 2, "{:?}", ids(&hits));
    let second = slashes[1];
    let full = dealt(base, second.combo_hits);
    let (cut, _) = rules.repeat_scale(2);
    assert!(cut < 1.0);
    assert_eq!(
        second.damage,
        (full as f32 * cut).round() as i32,
        "{second:?}"
    );
    for h in hits.iter().filter(|h| h.move_id == "razor_spin") {
        assert!(
            h.damage >= dealt(mv("razor_spin").damage, h.combo_hits) - 1,
            "{h:?}"
        );
    }
}

#[test]
fn looping_the_string_is_worth_less_than_before() {
    // L R, E, L L L L, Q, L L L L repeats the whole string: under 40% of a
    // tank (it was 46% before the repeat penalty and late-hit nerf).
    let hits = run_route(&[L, R, E, L, L, L, L, Q, L, L, L, L]);
    let got = ids(&hits);
    assert_eq!(
        got.iter().filter(|m| **m == "heavy_finisher").count(),
        2,
        "{got:?}"
    );
    let pct = hits.last().unwrap().combo_damage as f32 / tank_durability();
    assert!(pct < 0.4, "{pct:.3}");
}

#[test]
fn jump_cancel_a_launcher_into_an_air_string() {
    // L R, Space (cancels rising cut's recovery), air L L, then land and
    // keep going with a ground L: one combo.
    let hits = run_route_slow(&[L, R, (Buttons::JUMP, 1), L, L, L], 8);
    assert_eq!(
        ids(&hits),
        ["slash1", "rising_cut", "air1", "air2", "slash1"],
        "{hits:?}"
    );
    assert_eq!(hits.last().unwrap().combo_hits, 5);
}

#[test]
fn jump_cancel_needs_a_hit_and_the_chain_window() {
    let slash = mv("slash1");
    let ticks_to_leave = |app: &mut App, a: Entity| {
        tap(app, a, 0.0, Buttons::LIGHT);
        run(app, 2);
        tap(app, a, 0.0, Buttons::JUMP);
        (3..60u16).find(|_| {
            run(app, 1);
            !body(app, a).grounded
        })
    };
    // On hit: Space early in the move waits for the chain window, then jumps.
    let (mut duo, a, _d) = duel(1);
    let left = ticks_to_leave(&mut duo, a).expect("jump-cancelled");
    assert!(
        (slash.chain_from..slash.chain_from + 3).contains(&left),
        "left the ground on frame {left}"
    );
    // Whiff: no cancel; the light plays out to the end first.
    let mut solo = app();
    let a = spawn(&mut solo, 0, 0, Vec3::ZERO, 0.0);
    let total = slash.startup + slash.active + slash.recovery;
    if let Some(left) = ticks_to_leave(&mut solo, a) {
        assert!(left > total, "left the ground on frame {left}");
    }
}

#[test]
fn stamina_comes_back_steadily_even_in_practice() {
    // Practice refill is on, but stamina is never topped up instantly: after
    // a dodge it waits, then regenerates at the robot's pace.
    let r = robot();
    let rules = MatchRules::from_ron(RULES).unwrap();
    assert!(rules.refill);
    let mut app = app();
    let e = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    let stamina = |app: &App| app.world().get::<Meters>(e).unwrap().stamina;
    let full = stamina(&app);
    // Four dodges back to back use the whole bar; a fifth doesn't come out.
    let per = r.dodge.ticks + r.dodge.recovery + 2;
    for _ in 0..4 {
        input(&mut app, e, Vec2::X, 0.0, Buttons::DODGE);
        step(&mut app);
        input(&mut app, e, Vec2::X, 0.0, Buttons::NONE);
        run(&mut app, per as u32);
    }
    input(&mut app, e, Vec2::X, 0.0, Buttons::DODGE);
    step(&mut app);
    assert!(
        !matches!(state(&app, e), FighterState::Dodge { .. }),
        "5th dodge with {} stamina",
        stamina(&app)
    );
    input(&mut app, e, Vec2::ZERO, 0.0, Buttons::NONE);
    // Two seconds later it is still far from full, and it climbs at the
    // robot's steady rate (per second).
    run(&mut app, 120);
    let s1 = stamina(&app);
    run(&mut app, 60);
    let s2 = stamina(&app);
    assert!(s2 < full * 0.6, "not refilled: {s2}");
    assert!((s2 - s1 - r.stamina_regen).abs() < 0.5, "{s1} -> {s2}");
}

// ---------------------------------------------------------------------------
// Vex (second character): kit mechanics and the routes she is built around.

const VEX: &str = include_str!("../../../assets/robots/vex.ron");
const RS: (Buttons, u32) = (Buttons::SKILL3, 1);

fn vex() -> Arc<RobotDef> {
    let rules = MatchRules::from_ron(RULES).unwrap();
    Arc::new(RobotDef::load(VEX, &rules.archetypes).expect("vex parses"))
}

/// Vex at the origin facing +Z, a Striker dummy in reach facing her.
fn vex_duel() -> (App, Entity, Entity) {
    let mut app = app();
    let mut v = (*vex()).clone();
    v.max_armor = 0;
    let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, Arc::new(v));
    let d = spawn(&mut app, 1, 1, Vec3::new(0.0, 0.0, 1.4), PI);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
    (app, a, d)
}

fn meters(app: &App, e: Entity) -> Meters {
    *app.world().get::<Meters>(e).unwrap()
}

#[test]
fn vex_route_a_light_string_is_jab_elbow_kick() {
    let hits = run_route_with(vex(), &[L, L, L], 0);
    assert_eq!(ids(&hits), ["v_jab", "v_elbow", "v_kick"], "{hits:?}");
    assert_eq!(hits.last().unwrap().combo_hits, 3);
}

#[test]
fn vex_heavy_branches_follow_the_string() {
    for (route, last) in [
        (vec![L, R], "v_body"),
        (vec![L, L, R], "v_knee"),
        (vec![L, L, L, R], "v_heel"),
        (vec![R, R], "v_heavy2"),
    ] {
        let hits = run_route_with(vex(), &route, 0);
        let got = ids(&hits);
        assert_eq!(*got.last().unwrap(), last, "{got:?}");
        assert_eq!(
            hits.last().unwrap().combo_hits as usize,
            got.len(),
            "{got:?}"
        );
    }
}

#[test]
fn vex_route_b_knee_launch_then_arm_blade() {
    let hits = run_route_with(vex(), &[L, L, R, RS], 0);
    let got = ids(&hits);
    assert_eq!(got[..3], ["v_jab", "v_elbow", "v_knee"], "{got:?}");
    assert!(got[3].starts_with("v_blade"), "{got:?}");
    assert_eq!(
        hits.last().unwrap().combo_hits as usize,
        got.len(),
        "{got:?}"
    );
}

#[test]
fn vex_route_d_dash_cancel_then_heavy() {
    // L L, Q toward them (cancels the elbow on hit), R out of the dash.
    let hits = run_route_with(vex(), &[L, L, Q, R], 0);
    let got = ids(&hits);
    assert_eq!(got, ["v_jab", "v_elbow", "v_heavy"], "{got:?}");
}

#[test]
fn vex_route_e_ends_in_overdrive() {
    let rules = MatchRules::from_ron(RULES).unwrap();
    let hits = run_route_with(vex(), &[L, L, R, RS, F], 0);
    let got = ids(&hits);
    assert_eq!(*got.last().unwrap(), "v_overdrive", "{got:?}");
    assert_eq!(
        hits.last().unwrap().combo_hits as usize,
        got.len(),
        "{got:?}"
    );
    let pct = hits.last().unwrap().combo_damage as f32 / tank_durability();
    assert!(pct < 0.4, "{pct:.2}");
    let _ = rules;
}

#[test]
fn vex_route_c_perfect_dodge_jab_palm_heavy() {
    // A Striker slashes; Vex dodges into its active frames (perfect), then
    // L, E, R. The perfect dodge gives 10 SP back.
    let (mut app, a, d) = vex_duel();
    tap(&mut app, d, PI, Buttons::LIGHT);
    run(&mut app, 3);
    input(&mut app, a, Vec2::X, 0.0, Buttons::DODGE);
    step(&mut app);
    input(&mut app, a, Vec2::ZERO, 0.0, Buttons::NONE);
    let mut perfect = false;
    for _ in 0..8 {
        step(&mut app);
        perfect |= notes(&mut app)
            .iter()
            .any(|n| n.kind == NoteKind::PerfectDodge);
    }
    assert!(perfect, "perfect dodge");
    let r = vex();
    let sp = meters(&app, a).stamina;
    assert!(
        (sp - (r.max_stamina as f32 - r.dodge.stamina_cost as f32 + r.dodge.perfect_refund)).abs()
            < 1.0,
        "refund: {sp}"
    );
    // Wait out the dodge, step back into reach, then L, E, R.
    while !matches!(state(&app, a), FighterState::Free) {
        step(&mut app);
    }
    drain_hits(&mut app);
    let mut hits = Vec::new();
    let mut presses = [Buttons::LIGHT, Buttons::SKILL2, Buttons::HEAVY]
        .into_iter()
        .peekable();
    let mut wait: u32 = 0;
    for _ in 0..200 {
        let (pa, pd) = (body(&app, a).position, body(&app, d).position);
        let yaw = yaw_towards(pa, pd).unwrap_or(0.0);
        let flat = Vec2::new(pd.x - pa.x, pd.z - pa.z);
        let dir = if flat.length() > 1.3 {
            flat.normalize()
        } else {
            Vec2::ZERO
        };
        let cur = state(&app, a);
        let ready = cur
            .current_move(&r)
            .is_none_or(|(m, f)| m.in_recovery(f) || m.can_chain(f));
        let b = if wait == 0 && ready && flat.length() <= 1.4 && presses.peek().is_some() {
            wait = 4;
            presses.next().unwrap()
        } else {
            Buttons::NONE
        };
        wait = wait.saturating_sub(1);
        input(&mut app, a, dir, yaw, b);
        step(&mut app);
        hits.extend(
            drain_hits(&mut app)
                .into_iter()
                .filter(|h| h.attacker == PlayerSlot(0)),
        );
    }
    assert_eq!(ids(&hits), ["v_jab", "v_palm", "v_heavy"], "{hits:?}");
}

#[test]
fn vex_skills_cancel_her_strings_only_on_hit() {
    // Whiffed jab (nobody there): Q at its chain window does nothing.
    let mut app = app();
    let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, vex());
    let jab = vex().moves[vex().move_index("v_jab").unwrap()].clone();
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, jab.chain_from as u32);
    tap(&mut app, a, 0.0, Buttons::SKILL1);
    let r = vex();
    for _ in 0..6 {
        if let Some((m, _)) = state(&app, a).current_move(&r) {
            assert_ne!(m.id, "v_phase", "no free cancel on a whiff");
        }
        step(&mut app);
    }
    // The kick never cancels into a skill, hit or not.
    assert_eq!(
        r.moves[r.move_index("v_kick").unwrap()].skill_cancel,
        SkillCancel::Never
    );
}

#[test]
fn vex_dash_follows_the_movement_keys_is_invulnerable_and_costs_sp() {
    let r = vex();
    let dash = r.moves[r.move_index("v_phase").unwrap()].clone();
    let mut w = app();
    let a = spawn_robot(&mut w, 0, 0, Vec3::ZERO, 0.0, r.clone());
    // Aim forward (+Z), hold right (-X): the dash goes right, not forward.
    input(&mut w, a, -Vec2::X, 0.0, Buttons::SKILL1);
    step(&mut w);
    input(&mut w, a, -Vec2::X, 0.0, Buttons::NONE);
    assert!(state(&w, a).is_invulnerable(&r), "invulnerable at once");
    run(&mut w, dash.startup as u32 + dash.active as u32);
    let p = body(&w, a).position;
    assert!(p.x < -2.0 && p.z.abs() < 0.5, "dashed right: {p}");
    assert!(!state(&w, a).is_invulnerable(&r));
    let m = meters(&w, a);
    assert!(
        (m.max_stamina - m.stamina - dash.stamina_cost).abs() < 0.5,
        "{}",
        m.stamina
    );
    // Out of SP: no dash.
    let mut app2 = app();
    let b = spawn_robot(&mut app2, 0, 0, Vec3::ZERO, 0.0, r.clone());
    app2.world_mut().get_mut::<Meters>(b).unwrap().stamina = 10.0;
    tap(&mut app2, b, 0.0, Buttons::SKILL1);
    assert!(
        state(&app2, b).current_move(&r).is_none(),
        "{:?}",
        state(&app2, b)
    );
}

#[test]
fn vex_palm_breaks_through_super_armor() {
    for (button, interrupted) in [(Buttons::LIGHT, false), (Buttons::SKILL2, true)] {
        let (mut app, a, d) = vex_duel();
        // The Striker dummy starts its armoured power attack.
        input(&mut app, d, Vec2::ZERO, PI, Buttons::HEAVY);
        run(&mut app, robot().charge_ticks as u32 + 2);
        input(&mut app, d, Vec2::ZERO, PI, Buttons::NONE);
        tap(&mut app, a, 0.0, button);
        let mut hit = None;
        for _ in 0..14 {
            step(&mut app);
            if let Some(h) = drain_hits(&mut app)
                .into_iter()
                .find(|h| h.attacker == PlayerSlot(0))
            {
                hit = Some(h);
                break;
            }
        }
        let h = hit.expect("landed");
        assert_eq!(h.armored, !interrupted, "{button:?}");
        assert_eq!(
            matches!(state(&app, d), FighterState::HitStun { .. }),
            interrupted,
            "{button:?}: {:?}",
            state(&app, d)
        );
    }
}

/// Vex holds heavy for `ticks` against a guarding dummy this far ahead.
fn vex_holds_heavy(ticks: u32, distance: f32) -> Vec<HitLanded> {
    let mut app = app();
    let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, vex());
    let d = spawn(&mut app, 1, 1, Vec3::new(0.0, 0.0, distance), PI);
    input(&mut app, d, Vec2::ZERO, PI, Buttons::GUARD);
    input(&mut app, a, Vec2::ZERO, 0.0, Buttons::HEAVY);
    run(&mut app, ticks);
    input(&mut app, a, Vec2::ZERO, 0.0, Buttons::NONE);
    run(&mut app, 60);
    drain_hits(&mut app)
}

#[test]
fn vex_full_hold_is_a_long_palm_that_breaks_guard() {
    let full = vex().charge_ticks as u32 + 2;
    let hits = vex_holds_heavy(full, 1.5);
    assert_eq!(ids(&hits), ["v_reach"], "{hits:?}");
    assert!(hits[0].guard_broken && !hits[0].blocked);

    // Let go early: the elbow, and a guard stops it.
    let hits = vex_holds_heavy(full - 4, 1.5);
    assert_eq!(ids(&hits), ["v_heavy"], "{hits:?}");
    assert!(hits[0].blocked && !hits[0].guard_broken);

    // It reaches where her elbow doesn't.
    assert_eq!(ids(&vex_holds_heavy(full, 4.4)), ["v_reach"]);
    assert!(vex_holds_heavy(2, 4.4).is_empty(), "the elbow is short");
}

#[test]
fn vex_overdrive_speeds_recovery_cheapens_dodges_and_unlocks_the_finisher() {
    let r = vex();
    let total = |app: &mut App, a: Entity| {
        tap(app, a, 0.0, Buttons::LIGHT);
        let mut n = 1;
        while matches!(state(app, a), FighterState::Attack { .. }) {
            step(app);
            n += 1;
        }
        n
    };
    let mut app = app();
    let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, r.clone());
    run(&mut app, 2);
    let normal = total(&mut app, a);
    // F: the opening strike starts overdrive.
    tap(&mut app, a, 0.0, Buttons::SKILL4);
    assert!(meters(&app, a).overdrive > 0);
    while matches!(state(&app, a), FighterState::Attack { .. }) {
        step(&mut app);
    }
    let fast = total(&mut app, a);
    let jab = &r.moves[r.move_index("v_jab").unwrap()];
    assert!(
        fast + jab.recovery as u32 / 3 <= normal + 1,
        "normal {normal}, overdrive {fast}"
    );
    // Dodges cost half.
    let before = meters(&app, a).stamina;
    tap(&mut app, a, 0.0, Buttons::DODGE);
    let spent = before - meters(&app, a).stamina;
    assert!(
        (spent - r.dodge.stamina_cost as f32 * 0.5).abs() < 0.5,
        "{spent}"
    );
    while !matches!(state(&app, a), FighterState::Free) {
        step(&mut app);
    }
    // F again (still on cooldown): the finisher, which ends overdrive.
    assert!(meters(&app, a).cooldowns[3] > 0);
    tap(&mut app, a, 0.0, Buttons::SKILL4);
    let (m, _) = state(&app, a).current_move(&r).expect("finisher");
    assert_eq!(m.id, "v_od_finisher");
    assert_eq!(meters(&app, a).overdrive, 0);
    while matches!(state(&app, a), FighterState::Attack { .. }) {
        step(&mut app);
    }
    // And a third F does nothing until the cooldown is over.
    tap(&mut app, a, 0.0, Buttons::SKILL4);
    assert!(state(&app, a).current_move(&r).is_none());
}

// ---------------------------------------------------------------------------
// Vex's glow (#83): a skill lights it, and while it burns the next one is
// empowered. Q goes into every skill, and Q again is the stab.

/// The move somebody is in, or "".
fn move_id(app: &App, e: Entity, r: &RobotDef) -> String {
    state(app, e)
        .current_move(r)
        .map_or(String::new(), |(m, _)| m.id.clone())
}

/// Lets somebody finish what they are doing.
fn until_free(app: &mut App, e: Entity) {
    while state(app, e) != FighterState::Free {
        step(app);
    }
}

/// Vex alone in the arena, ready to act.
fn vex_alone() -> (App, Entity, Arc<RobotDef>) {
    let mut app = app();
    let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, vex());
    run(&mut app, 2);
    (app, a, vex())
}

#[test]
fn vex_dash_goes_into_every_skill_as_soon_as_into_a_strike() {
    // The next move, and ticks after Q in which it started.
    let after_dash = |button: Buttons, wait: u32| {
        let (mut app, a, r) = vex_alone();
        tap(&mut app, a, 0.0, Buttons::SKILL1);
        run(&mut app, wait);
        tap(&mut app, a, 0.0, button);
        let mut ticks = wait + 1;
        while move_id(&app, a, &r) == "v_phase" {
            step(&mut app);
            ticks += 1;
        }
        (move_id(&app, a, &r), ticks)
    };
    let dash = vex().moves[vex().move_index("v_phase").unwrap()].clone();
    let end = (dash.startup + dash.active) as u32;
    // Nobody is hit, and an early press waits.
    for wait in [1, 5, 11] {
        assert_eq!(
            after_dash(Buttons::LIGHT, wait),
            ("v_jab".to_string(), end),
            "pressed after {wait}"
        );
        for (button, id) in [
            (Buttons::SKILL1, "v_stab"),
            (Buttons::SKILL2, "v_palm"),
            (Buttons::SKILL3, "v_blade"),
            (Buttons::SKILL4, "v_overdrive"),
        ] {
            assert_eq!(
                after_dash(button, wait),
                (id.to_string(), end),
                "pressed after {wait}"
            );
        }
    }
}

#[test]
fn every_skill_lights_the_glow_and_strikes_do_not() {
    for b in [Buttons::LIGHT, Buttons::HEAVY, Buttons::DODGE] {
        let (mut app, a, _) = vex_alone();
        tap(&mut app, a, 0.0, b);
        until_free(&mut app, a);
        assert_eq!(meters(&app, a).glow, 0, "{b:?}");
    }
    for (i, b) in [
        Buttons::SKILL1,
        Buttons::SKILL2,
        Buttons::SKILL3,
        Buttons::SKILL4,
    ]
    .into_iter()
    .enumerate()
    {
        let (mut app, a, r) = vex_alone();
        tap(&mut app, a, 0.0, b);
        let m = meters(&app, a);
        assert_eq!((m.glow, m.lit_by as usize), (r.glow_ticks - 1, i));
        // A strike leaves it alone, and it goes out by itself.
        until_free(&mut app, a);
        tap(&mut app, a, 0.0, Buttons::LIGHT);
        let left = meters(&app, a).glow as u32;
        assert!(left > 100, "{b:?}: {left}");
        run(&mut app, left - 1);
        assert_eq!(meters(&app, a).glow, 1);
        step(&mut app);
        assert_eq!(meters(&app, a).glow, 0);
    }
    // Striker has nothing like it.
    let mut app = app();
    let s = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    tap(&mut app, s, 0.0, Buttons::SKILL2);
    assert!(matches!(state(&app, s), FighterState::Attack { .. }));
    assert_eq!(meters(&app, s).glow, 0);
}

#[test]
fn q_again_is_the_stab_once_for_each_dash() {
    let (mut app, a, r) = vex_alone();
    let press = |app: &mut App, b: Buttons| {
        tap(app, a, 0.0, b);
        let id = move_id(app, a, &r);
        let m = meters(app, a);
        until_free(app, a);
        (id, m)
    };
    let (id, m) = press(&mut app, Buttons::SKILL1);
    assert_eq!(id, "v_phase");
    let (sp, cooldown) = (m.stamina, m.cooldowns[0]);
    // Still on cooldown, but her hair glows from Q: the stab. It costs no SP,
    // starts the cooldown anew and puts the glow out.
    let (id, m) = press(&mut app, Buttons::SKILL1);
    assert_eq!((id.as_str(), m.glow), ("v_stab", 0));
    assert!(m.cooldowns[0] == cooldown && m.stamina >= sp, "{m:?}");
    assert_eq!(press(&mut app, Buttons::SKILL1).0, "", "one for each dash");
    // Lit by another skill: Q is on cooldown, so nothing...
    let (id, m) = press(&mut app, Buttons::SKILL2);
    assert_eq!((id.as_str(), m.lit_by), ("v_palm", 1));
    assert_eq!(press(&mut app, Buttons::SKILL1).0, "");
    // ...and once it is ready, the dash first and then the stab.
    let left = meters(&app, a).cooldowns[0] as u32;
    run(&mut app, left);
    let (id, _) = press(&mut app, Buttons::SKILL3);
    assert_eq!(id, "v_blade");
    assert!(meters(&app, a).glow > 0);
    assert_eq!(press(&mut app, Buttons::SKILL1).0, "v_phase");
    assert_eq!(press(&mut app, Buttons::SKILL1).0, "v_stab");

    // Too late: the glow is out.
    let (mut app, a, r) = vex_alone();
    tap(&mut app, a, 0.0, Buttons::SKILL1);
    run(&mut app, r.glow_ticks as u32);
    tap(&mut app, a, 0.0, Buttons::SKILL1);
    assert_eq!(move_id(&app, a, &r), "");
}

#[test]
fn the_overdrive_finisher_puts_the_glow_out() {
    let (mut app, a, r) = vex_alone();
    tap(&mut app, a, 0.0, Buttons::SKILL4);
    until_free(&mut app, a);
    tap(&mut app, a, 0.0, Buttons::SKILL4);
    assert_eq!(move_id(&app, a, &r), "v_od_finisher");
    assert_eq!((meters(&app, a).glow, meters(&app, a).overdrive), (0, 0));
}

/// No robot has one of these yet: a skill whose empowered version takes its
/// place while she glows, as any skill can light it.
#[test]
fn a_glowing_skill_takes_the_place_of_the_normal_one() {
    let mut r = (*vex()).clone();
    let mut palm = r.moves[r.move_index("v_palm").unwrap()].clone();
    palm.id = "v_palm_glowing".into();
    palm.empowered = Empowered::Glowing;
    r.moves.push(palm);
    let mut blade = r.moves[r.move_index("v_blade").unwrap()].clone();
    blade.id = "v_blade_glowing".into();
    blade.empowered = Empowered::Glowing;
    r.moves.push(blade);
    r.validate().unwrap();
    let r = Arc::new(r);
    let mut app = app();
    let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, r.clone());
    let press = |app: &mut App, b: Buttons| {
        tap(app, a, 0.0, b);
        let id = move_id(app, a, &r);
        until_free(app, a);
        id
    };
    // Normal, empowered, normal: it uses the glow up, and its cooldown counts.
    assert_eq!(press(&mut app, Buttons::SKILL1), "v_phase");
    assert_eq!(press(&mut app, Buttons::SKILL2), "v_palm_glowing");
    assert_eq!(meters(&app, a).glow, 0);
    assert_eq!(press(&mut app, Buttons::SKILL3), "v_blade");
    assert_eq!(press(&mut app, Buttons::SKILL2), "", "on cooldown");
    // In the air the version for the air comes first, glowing or not.
    let m = &mut app.world_mut().get_mut::<Meters>(a).unwrap();
    m.cooldowns = [0; 4];
    m.glow = 200;
    tap(&mut app, a, 0.0, Buttons::JUMP);
    run(&mut app, 5);
    assert_eq!(press(&mut app, Buttons::SKILL3), "v_blade_air");
    // In Overdrive she glows all the time.
    let m = &mut app.world_mut().get_mut::<Meters>(a).unwrap();
    m.cooldowns = [0; 4];
    m.glow = 0;
    m.overdrive = 300;
    assert_eq!(press(&mut app, Buttons::SKILL2), "v_palm_glowing");
    assert_eq!(press(&mut app, Buttons::SKILL3), "v_blade_glowing");
}

#[test]
fn an_empowered_move_needs_a_glow_and_a_normal_version() {
    let broken = |change: &dyn Fn(&mut RobotDef)| {
        let mut r = (*vex()).clone();
        change(&mut r);
        r.validate().unwrap_err()
    };
    let e = broken(&|r| r.glow_ticks = 0);
    assert!(e.contains("glow_ticks"), "{e}");
    let e = broken(&|r| r.moves.retain(|m| m.id != "v_phase"));
    assert!(e.contains("v_stab"), "{e}");
    let e = broken(&|r| {
        let i = r.move_index("v_heavy").unwrap();
        r.moves[i].empowered = Empowered::Again;
    });
    assert!(e.contains("v_heavy"), "{e}");
}

/// Every hit of the route lands, and all of them in one combo.
fn is_one_combo(steps: &[(Buttons, u32)], reaction: u32, want: &[&str]) {
    let hits = run_route_with(vex(), steps, reaction);
    assert_eq!(ids(&hits), want, "reaction {reaction}");
    let counts: Vec<_> = hits.iter().map(|h| h.combo_hits as usize).collect();
    assert_eq!(
        counts,
        (1..=want.len()).collect::<Vec<_>>(),
        "{want:?}, reaction {reaction}"
    );
}

#[test]
fn vex_dash_carries_a_combo_into_her_skills() {
    for reaction in [0, 2] {
        is_one_combo(&[L, R, Q, Q], reaction, &["v_jab", "v_body", "v_stab"]);
        is_one_combo(&[L, R, Q, E], reaction, &["v_jab", "v_body", "v_palm"]);
        is_one_combo(
            &[L, R, Q, Q, L, L, R, RS],
            reaction,
            &[
                "v_jab", "v_body", "v_stab", "v_jab", "v_elbow", "v_knee", "v_blade",
            ],
        );
    }
}

/// When a player presses the next button of a combo.
#[derive(Clone, Copy, Debug)]
enum Rhythm {
    /// Once, this many ticks after the last hit (or after the dash began).
    After(u32),
    /// Over and over, this many ticks apart, until the move comes out.
    Mash(u32),
}

/// Vex presses these one after the other at somebody who only stands there.
fn vex_presses(keys: &[Buttons], rhythm: Rhythm) -> Vec<HitLanded> {
    let r = vex();
    let (mut app, a, d) = vex_duel();
    let mut hits = Vec::new();
    // Moves begun so far, the last one and its frame, ticks since it began or
    // since the last hit.
    let (mut begun, mut last, mut since) = (0, None, 0);
    for t in 0..300 {
        let now = state(&app, a);
        let done = matches!(
            now,
            FighterState::Attack {
                connected: true,
                ..
            }
        ) || now.current_move(&r).is_some_and(|(m, _)| m.no_hit);
        let go = match rhythm {
            _ if begun == 0 => true,
            Rhythm::After(ticks) => done && since == ticks,
            Rhythm::Mash(every) => t % every == 0,
        };
        let pressed = keys.get(begun).filter(|_| go).copied();
        let to = body(&app, d).position - body(&app, a).position;
        let walk = if to.xz().length() > 1.4 {
            to.xz().normalize()
        } else {
            Vec2::ZERO
        };
        let yaw = yaw_towards(Vec3::ZERO, to).unwrap_or(0.0);
        input(&mut app, a, walk, yaw, pressed.unwrap_or(Buttons::NONE));
        step(&mut app);
        since += 1;
        let now = state(&app, a)
            .current_move(&r)
            .map(|(m, f)| (m.id.clone(), f));
        if let Some((id, frame)) = &now
            && last.as_ref().is_none_or(|(i, f)| i != id || frame < f)
        {
            begun += 1;
            since = 0;
        }
        last = now;
        let landed = drain_hits(&mut app);
        if !landed.is_empty() {
            since = 0;
        }
        hits.extend(landed);
    }
    hits
}

/// By the fifth and sixth hit the stun is a third shorter. Her elbow and front
/// kick have to stun long enough even then, and not only for somebody who
/// presses each button on the very tick (#87).
#[test]
fn vex_goes_on_with_a_whole_string_after_twin_blades() {
    use Buttons as B;
    let (l, h, q, blade) = (B::LIGHT, B::HEAVY, B::SKILL1, B::SKILL3);
    let after = [0, 3, 6, 8].map(Rhythm::After);
    let mash = [2, 3, 5, 7].map(Rhythm::Mash);
    let routes: [(&[Buttons], &[&str]); 3] = [
        (
            &[l, h, q, q, l, l, l, h],
            &[
                "v_jab", "v_body", "v_stab", "v_jab", "v_elbow", "v_kick", "v_heel",
            ],
        ),
        (
            &[l, h, q, q, l, l, h, blade],
            &[
                "v_jab", "v_body", "v_stab", "v_jab", "v_elbow", "v_knee", "v_blade",
            ],
        ),
        (
            &[l, h, q, l, l, l, h],
            &["v_jab", "v_body", "v_jab", "v_elbow", "v_kick", "v_heel"],
        ),
    ];
    let mut dropped = Vec::new();
    for (keys, want) in routes {
        for rhythm in after.into_iter().chain(mash) {
            let hits = vex_presses(keys, rhythm);
            let counts: Vec<_> = hits.iter().map(|h| h.combo_hits as usize).collect();
            if ids(&hits) != want || counts != (1..=want.len()).collect::<Vec<_>>() {
                dropped.push(format!("{rhythm:?}: {:?} {counts:?}", ids(&hits)));
            }
        }
    }
    assert!(dropped.is_empty(), "{dropped:#?}");
}

#[test]
fn her_dash_stops_at_the_enemy_of_the_combo_and_passes_everybody_else() {
    // Where she ends up: metres past the enemy (less than 0 = in front).
    let past = |opener: &[Buttons], side: f32| {
        let (mut app, a, d) = vex_duel();
        for b in opener {
            tap(&mut app, a, 0.0, *b);
            run(&mut app, 17);
        }
        let to = body(&app, d).position - body(&app, a).position;
        assert!(to.length() < 2.0, "{to}");
        let way = Vec2::from_angle(side.to_radians()).rotate(to.xz().normalize());
        input(&mut app, a, way, 0.0, Buttons::SKILL1);
        step(&mut app);
        assert_eq!(move_id(&app, a, &vex()), "v_phase");
        run(&mut app, 13);
        let (a, d) = (body(&app, a).position, body(&app, d).position);
        (a - d).xz().dot(to.xz().normalize())
    };
    let body_blow = [Buttons::LIGHT, Buttons::HEAVY];
    for side in [-35.0, -15.0, 0.0, 15.0, 35.0] {
        let m = past(&body_blow, side);
        assert!(m < -0.8, "{side} degrees off: {m}");
    }
    // Round them, if that is where you push.
    for side in [-75.0, 75.0] {
        assert!(past(&body_blow, side) > -0.8, "{side}");
    }
    // Nobody hit: she slips past, as always.
    assert!(past(&[], 20.0) > 0.0);
}

/// Everything about a fight that changes, to try different presses from here.
type Moment = (
    [(Body, FighterState, Meters, Health); 2],
    [(ControlInput, Tempo, ComboTaken, LastHit, ComboFocus); 2],
    SimTick,
);

fn remember(app: &App, who: [Entity; 2]) -> Moment {
    let w = app.world();
    (
        who.map(|e| {
            let e = w.entity(e);
            (
                *e.get().unwrap(),
                *e.get().unwrap(),
                *e.get().unwrap(),
                *e.get().unwrap(),
            )
        }),
        who.map(|e| {
            let e = w.entity(e);
            (
                e.get::<ControlInput>().unwrap().clone(),
                *e.get().unwrap(),
                *e.get().unwrap(),
                *e.get().unwrap(),
                *e.get().unwrap(),
            )
        }),
        *w.resource(),
    )
}

fn go_back(app: &mut App, who: [Entity; 2], (a, b, tick): Moment) {
    for (e, (a, b)) in who.into_iter().zip(a.into_iter().zip(b)) {
        app.world_mut().entity_mut(e).insert(a).insert(b);
    }
    app.insert_resource(tick);
    drain_hits(app);
}

/// Tries every button after every hit, each as early as it comes out, as long
/// as it stays one combo.
struct Search {
    app: App,
    who: [Entity; 2],
    r: Arc<RobotDef>,
    keys: Vec<Buttons>,
    skip: u16,
    found: Found,
}

#[derive(Default)]
struct Found {
    tried: u32,
    /// The combo with the most damage, and the one that held them longest
    /// (ticks).
    hardest: (i32, Vec<String>),
    longest: (u32, Vec<String>),
}

impl Search {
    /// All ways to go on from here with the combo `so_far` of `ticks`.
    fn go_on(&mut self, so_far: &mut Vec<String>, ticks: u32) {
        assert!(so_far.len() < 40, "goes on for ever: {so_far:?}");
        let here = remember(&self.app, self.who);
        for key in self.keys.clone() {
            if key == Buttons::JUMP && so_far.last().is_none_or(|m| m == "jump") {
                continue;
            }
            go_back(&mut self.app, self.who, here.clone());
            self.begin(&[key], so_far, ticks);
        }
    }

    /// These presses, and from there everything.
    fn begin(&mut self, keys: &[Buttons], so_far: &mut Vec<String>, ticks: u32) {
        let [key, rest @ ..] = keys else {
            return self.go_on(so_far, ticks);
        };
        self.found.tried += 1;
        let Some((id, took)) = self.press(*key) else {
            return;
        };
        so_far.push(id);
        let ticks = ticks + took;
        let damage = self.combo().damage;
        if damage > self.found.hardest.0 {
            self.found.hardest = (damage, so_far.clone());
        }
        if damage > 0 && ticks > self.found.longest.0 {
            self.found.longest = (ticks, so_far.clone());
        }
        self.begin(rest, so_far, ticks);
        so_far.pop();
    }

    fn combo(&self) -> ComboTaken {
        *self.app.world().get(self.who[1]).unwrap()
    }

    /// Presses a button and waits until the next one makes sense. The move
    /// that came out and how long it took; None if there was none, or if it
    /// did not carry the combo on.
    fn press(&mut self, key: Buttons) -> Option<(String, u32)> {
        let [a, d] = self.who;
        let hits = self.combo().hits;
        let before = state(&self.app, a);
        let mut started = None;
        for t in 0..90 {
            let to = body(&self.app, d).position - body(&self.app, a).position;
            let way = if to.xz().length() > 1.3 {
                to.xz().normalize()
            } else {
                Vec2::ZERO
            };
            let pressed = if t == 0 { key } else { Buttons::NONE };
            let app = &mut self.app;
            let grounded = body(app, a).grounded;
            input(app, a, way, to.x.atan2(to.z), pressed);
            step(app);
            let now = state(app, a);
            let took_off = grounded && !body(app, a).grounded;
            let combo = self.combo();
            if combo.hits < hits {
                return None; // they got out
            }
            if key == Buttons::JUMP {
                if took_off {
                    return Some(("jump".into(), t + 1));
                }
                continue;
            }
            let current = now.current_move(&self.r);
            if started.is_none()
                && let Some((m, frame)) = current
                && frame <= 1 + self.skip
                && (now, frame) != (before, 0)
            {
                started = Some((m.id.clone(), m.no_hit));
            }
            let ready = current.is_none_or(|(m, f)| m.in_recovery(f) || m.can_chain(f));
            match &started {
                Some((id, no_hit)) if ready => {
                    let goes_on = combo.hits > hits || *no_hit;
                    return goes_on.then(|| (id.clone(), t + 1));
                }
                None if t > 30 => return None, // the button does nothing now
                _ => {}
            }
        }
        None
    }
}

/// Searches with these keys on several threads, from the first hit on somebody
/// who stands there, in the open or with a wall right `behind` them.
fn search(r: &Arc<RobotDef>, keys: &[Buttons], behind: bool) -> Found {
    let start = || {
        let mut app = app();
        let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, r.clone());
        let d = spawn_robot(&mut app, 1, 1, Vec3::Z * 1.4, PI, robot());
        if behind {
            for (e, z) in [(a, 12.9), (d, 14.3)] {
                app.world_mut().get_mut::<Body>(e).unwrap().position.z = z;
            }
        }
        Search {
            app,
            who: [a, d],
            r: r.clone(),
            keys: keys.to_vec(),
            skip: rules().perfect_startup_skip,
            found: Found::default(),
        }
    };
    // One job for each way to begin.
    let jobs: Vec<[Buttons; 2]> = keys
        .iter()
        .flat_map(|a| keys.iter().map(|b| [*a, *b]))
        .filter(|[a, _]| *a != Buttons::JUMP)
        .collect();
    let next = std::sync::atomic::AtomicUsize::new(0);
    let threads = std::thread::available_parallelism().map_or(1, |n| n.get() / 2);
    let all: Vec<Found> = std::thread::scope(|s| {
        let work = || {
            let mut search = start();
            let fresh = remember(&search.app, search.who);
            while let Some(job) = jobs.get(next.fetch_add(1, std::sync::atomic::Ordering::Relaxed))
            {
                go_back(&mut search.app, search.who, fresh.clone());
                search.begin(job, &mut Vec::new(), 0);
            }
            search.found
        };
        let all: Vec<_> = (0..threads.max(1)).map(|_| s.spawn(work)).collect();
        all.into_iter().map(|t| t.join().unwrap()).collect()
    });
    let mut best = Found::default();
    for f in all {
        best.tried += f.tried;
        best.hardest = best.hardest.max(f.hardest);
        best.longest = best.longest.max(f.longest);
    }
    best
}

const HER_KEYS: [Buttons; 5] = [
    Buttons::LIGHT,
    Buttons::HEAVY,
    Buttons::SKILL1,
    Buttons::SKILL2,
    Buttons::SKILL3,
];

/// Every order of these keys ends, and in time.
fn no_order_is_endless(keys: &[Buttons], wall: bool, tried: u32, damage: f32, ticks: u32) {
    let found = search(&vex(), keys, wall);
    let part = found.hardest.0 as f32 / tank_durability();
    println!("{} orders tried", found.tried);
    println!("{part:.3} of a tank: {:?}", found.hardest);
    println!("ticks they can't act: {:?}", found.longest);
    assert!(found.tried > tried, "{}", found.tried);
    assert!(part <= damage, "{part}: {:?}", found.hardest);
    assert!(found.longest.0 < ticks, "{:?}", found.longest);
}

#[test]
fn no_order_of_her_strikes_and_skills_is_endless() {
    for wall in [false, true] {
        no_order_is_endless(&HER_KEYS, wall, 10_000, COMBO_DAMAGE_CEILING, 300);
    }
}

// Many more orders: `cargo test -p sim -- --ignored no_order`. With F the
// hardest was over the ceiling before she had the stab: 45.7% of a tank.
#[test]
#[ignore = "takes half a minute"]
fn no_order_with_overdrive_is_endless() {
    let keys = [&HER_KEYS[..], &[Buttons::SKILL4]].concat();
    no_order_is_endless(&keys, false, 1_000_000, 0.5, 420);
}

#[test]
#[ignore = "takes ten seconds"]
fn no_order_with_jumps_is_endless() {
    // Light, heavy and Q only. With E too it takes seven minutes: tried once,
    // 43% of a tank and 391 ticks at most.
    let keys = [&HER_KEYS[..3], &[Buttons::JUMP]].concat();
    no_order_is_endless(&keys, false, 50_000, COMBO_DAMAGE_CEILING, 420);
}

#[test]
fn mashing_her_strikes_and_skills_locks_nobody() {
    use Buttons as B;
    let all = [
        B::LIGHT,
        B::SKILL1,
        B::HEAVY,
        B::SKILL2,
        B::SKILL3,
        B::SKILL4,
    ];
    for pattern in [
        &all[..1],
        &all[..2],
        &all[..4],
        &all[1..],
        &all,
        &[B::SKILL1],
    ] {
        for every in [2, 3, 5, 8] {
            let mut app = app();
            let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, vex());
            let d = spawn(&mut app, 1, 1, Vec3::Z * 1.5, PI);
            let (mut stuck, mut worst, mut damage) = (0, 0, 0);
            for t in 0..900 {
                let to = body(&app, d).position - body(&app, a).position;
                let way = if to.length() > 1.6 {
                    to.xz().normalize()
                } else {
                    Vec2::ZERO
                };
                let press = if t % every == 0 {
                    pattern[t / every % pattern.len()]
                } else {
                    B::NONE
                };
                input(&mut app, a, way, to.x.atan2(to.z), press);
                step(&mut app);
                let mut out = matches!(
                    state(&app, d),
                    FighterState::Free | FighterState::GetUp { .. }
                );
                for h in drain_hits(&mut app) {
                    damage = damage.max(h.combo_damage);
                    // A new combo: before this hit they could have guarded.
                    out |= h.combo_hits == 1;
                }
                stuck = if out { 0 } else { stuck + 1 };
                worst = worst.max(stuck);
            }
            assert!(
                worst < 300 && damage <= ceiling(),
                "{pattern:?} every {every}: {worst} ticks, {damage} damage"
            );
        }
    }
}

#[test]
fn a_blocked_stab_leaves_her_open() {
    let (mut app, a, d) = vex_duel();
    input(&mut app, d, Vec2::ZERO, PI, Buttons::GUARD);
    app.world_mut().get_mut::<Meters>(a).unwrap().glow = 100; // Q lit it
    run(&mut app, 2);
    tap(&mut app, a, 0.0, Buttons::SKILL1);
    assert_eq!(move_id(&app, a, &vex()), "v_stab");
    let mut open = 0;
    let mut blocked = false;
    while state(&app, a) != FighterState::Free {
        // Neither a strike nor a skill gets her out of it.
        tap(&mut app, a, 0.0, Buttons::LIGHT | Buttons::SKILL2);
        blocked |= drain_hits(&mut app).iter().any(|h| h.blocked);
        let over = blocked && state(&app, d) == FighterState::Guard;
        open += u32::from(over && move_id(&app, a, &vex()) == "v_stab");
        if move_id(&app, a, &vex()) != "v_stab" {
            break;
        }
    }
    assert!(blocked);
    // Long enough for the slowest first strike of anybody.
    assert!((14..20).contains(&open), "{open} ticks");
}

// ---- Combos that stay on the enemy, hits as wide as they look (#76) ----

/// `degrees` to the side of +Z as seen from the origin, `metres` away.
fn around(degrees: f32, metres: f32) -> Vec3 {
    forward(degrees.to_radians()) * metres
}

/// Attacker at the origin aiming +Z whose combos follow the enemy (T), one
/// enemy at each (degrees, metres).
fn surrounded(at: &[(f32, f32)]) -> (App, Entity, Vec<Entity>) {
    let mut app = app();
    let a = spawn(&mut app, 0, 0, Vec3::ZERO, 0.0);
    app.world_mut().entity_mut(a).insert(ComboFocus::new(true));
    let mut foes = Vec::new();
    for (i, (degrees, metres)) in at.iter().enumerate() {
        let back = degrees.to_radians() + PI;
        let d = spawn(&mut app, i as u8 + 1, 1, around(*degrees, *metres), back);
        input(&mut app, d, Vec2::ZERO, back, Buttons::NONE);
        foes.push(d);
    }
    (app, a, foes)
}

/// Put `e` where it stands `degrees` and `metres` from `from`, and hold it
/// in this state.
fn place(app: &mut App, from: Entity, e: Entity, degrees: f32, metres: f32, s: FighterState) {
    let origin = body(app, from).position;
    let mut b = app.world_mut().get_mut::<Body>(e).unwrap();
    b.position = origin + around(degrees, metres);
    b.velocity = Vec3::ZERO;
    *app.world_mut().get_mut::<FighterState>(e).unwrap() = s;
}

const REELING: FighterState = FighterState::HitStun { remaining: 60 };

fn degrees_off(app: &App, e: Entity, want: f32) -> f32 {
    angle_diff(body(app, e).facing, want.to_radians())
        .abs()
        .to_degrees()
}

/// L lands on whoever stands straight ahead; afterwards the attacker is free.
fn opened(at: &[(f32, f32)]) -> (App, Entity, Vec<Entity>) {
    let (mut app, a, foes) = surrounded(at);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    while attack_frame(&app, a).is_some() {
        step(&mut app);
    }
    assert!(!drain_hits(&mut app).is_empty(), "the first hit landed");
    (app, a, foes)
}

type Route = (&'static str, Arc<RobotDef>, Vec<(Buttons, u32)>);

/// The hits are wide enough to combo with your own aim (T off, as at the
/// start): the mouse goes with the enemy a quarter of a second late and points
/// past them on top of that, to either side.
#[test]
fn combos_hold_with_your_own_aim() {
    let jump = (Buttons::JUMP, 1);
    let (s, v) = (robot(), vex());
    // On the ground first, then in the air. The number: degrees past them.
    let routes: [(Route, f32); 27] = [
        (("Striker L L L L", s.clone(), vec![L, L, L, L]), 40.0),
        (("Striker L L R", s.clone(), vec![L, L, R]), 40.0),
        (
            (
                "Striker L L L E L L L L",
                s.clone(),
                vec![L, L, L, E, L, L, L, L],
            ),
            40.0,
        ),
        (("Vex L L L", v.clone(), vec![L, L, L]), 40.0),
        (("Vex L L L R", v.clone(), vec![L, L, L, R]), 40.0),
        (("Vex L R E R", v.clone(), vec![L, R, E, R]), 40.0),
        (("Vex L L E L L L", v.clone(), vec![L, L, E, L, L, L]), 40.0),
        (("Vex R R", v.clone(), vec![R, R]), 30.0),
        (("Striker L R", s.clone(), vec![L, R]), 40.0),
        (
            ("Striker L R jump L L", s.clone(), vec![L, R, jump, L, L]),
            40.0,
        ),
        (
            (
                "Striker L R E L L L L",
                s.clone(),
                vec![L, R, E, L, L, L, L],
            ),
            40.0,
        ),
        (
            (
                "Striker L L Q L L L L",
                s.clone(),
                vec![L, L, Q, L, L, L, L],
            ),
            40.0,
        ),
        (
            (
                "Striker L L Q Shift L E R",
                s.clone(),
                vec![L, L, Q, SHIFT, L, E, R],
            ),
            40.0,
        ),
        (("Vex L L R R(skill)", v.clone(), vec![L, L, R, RS]), 40.0),
        (("Vex L L R E", v.clone(), vec![L, L, R, E]), 40.0),
        (
            ("Vex L L R jump L L", v.clone(), vec![L, L, R, jump, L, L]),
            40.0,
        ),
        // Out of her dash, which stops at the enemy of the combo.
        (("Vex L L Q R", v.clone(), vec![L, L, Q, R]), 30.0),
        (("Vex L R Q R", v.clone(), vec![L, R, Q, R]), 30.0),
        (("Vex L R Q Q", v.clone(), vec![L, R, Q, Q]), 30.0),
        (("Vex L R Q E", v.clone(), vec![L, R, Q, E]), 30.0),
        (("Vex L R Q R(skill)", v.clone(), vec![L, R, Q, RS]), 30.0),
        (
            (
                "Vex L R Q Q L L R R(skill)",
                v.clone(),
                vec![L, R, Q, Q, L, L, R, RS],
            ),
            30.0,
        ),
        (
            (
                "Vex L R Q Q L L L R",
                v.clone(),
                vec![L, R, Q, Q, L, L, L, R],
            ),
            25.0,
        ),
        (("Vex L L R Q Q", v.clone(), vec![L, L, R, Q, Q]), 25.0),
        (("Vex L R Q F", v.clone(), vec![L, R, Q, F]), 20.0),
        // Two that carry you past the enemy when you aim past them, so the
        // next hit comes from too far or with them behind you. Wider hits
        // don't change that.
        (
            (
                "Striker L L Q Shift L E F",
                s.clone(),
                vec![L, L, Q, SHIFT, L, E, F],
            ),
            15.0,
        ),
        (
            ("Vex L L R R(skill) F", v.clone(), vec![L, L, R, RS, F]),
            5.0,
        ),
    ];
    let mut dropped = Vec::new();
    for ((name, r, steps), most) in routes {
        for (metres, reaction) in [(1.3, 0), (1.3, 5), (1.7, 0), (1.7, 5)] {
            let play = |off: f32, late: usize| {
                let hands = Hands {
                    reaction,
                    mouse: Mouse::Off(off),
                    late,
                    metres,
                    ..Hands::default()
                };
                run_route_by(r.clone(), &steps, hands)
            };
            let combo = |hits: &[HitLanded]| hits.iter().map(|h| h.combo_hits).max();
            let want = play(0.0, 0);
            for off in [-1.0, -0.5, 0.0, 0.5, 1.0].map(|part| part * most) {
                let got = play(off, 15);
                if ids(&got) != ids(&want) || combo(&got) != combo(&want) {
                    dropped.push(format!(
                        "{name}, {metres} m, {off} past them: {:?}",
                        ids(&got)
                    ));
                }
            }
        }
    }
    assert!(dropped.is_empty(), "{dropped:#?}");
}

#[test]
fn combos_stay_on_the_enemy_wherever_you_look() {
    let routes: [Route; 9] = [
        ("Striker L L L L", robot(), vec![L, L, L, L]),
        (
            "Striker L L Q Shift L R",
            robot(),
            vec![L, L, Q, SHIFT, L, R],
        ),
        (
            "Striker L L Q Shift L E R",
            robot(),
            vec![L, L, Q, SHIFT, L, E, R],
        ),
        (
            "Striker L L Q Shift L E F",
            robot(),
            vec![L, L, Q, SHIFT, L, E, F],
        ),
        ("Striker L R E L L L L", robot(), vec![L, R, E, L, L, L, L]),
        ("Vex L L L", vex(), vec![L, L, L]),
        ("Vex L L R R(skill)", vex(), vec![L, L, R, RS]),
        ("Vex L L Q R", vex(), vec![L, L, Q, R]),
        ("Vex L L R R(skill) F", vex(), vec![L, L, R, RS, F]),
    ];
    let mut dropped = Vec::new();
    for (name, r, steps) in routes {
        let want = run_route_with(r.clone(), &steps, 0);
        let combo = |hits: &[HitLanded]| hits.iter().map(|h| h.combo_hits).max().unwrap_or(0);
        let mut line = format!("{name:28} {} hits;", want.len());
        for off in [-180.0, -90.0, -45.0, 0.0, 45.0, 90.0] {
            let hands = Hands {
                mouse: Mouse::Leaves(off),
                follow: true,
                ..Hands::default()
            };
            let got = run_route_by(r.clone(), &steps, hands);
            line += &format!(" {off}: {}", got.len());
            if ids(&got) != ids(&want) || combo(&got) != combo(&want) {
                dropped.push(format!("{name}, view {off} off: {:?}", ids(&got)));
            }
        }
        // Distance is the player's own job; this only shows what it costs.
        let stands = Hands {
            mouse: Mouse::Leaves(45.0),
            follow: true,
            walks: false,
            ..Hands::default()
        };
        let stands = run_route_by(r.clone(), &steps, stands);
        println!("{line}; 45 off and never walking: {}", stands.len());
    }
    assert!(dropped.is_empty(), "{dropped:#?}");
}

#[test]
fn an_enemy_walking_into_the_aim_does_not_take_over_the_combo() {
    let (mut app, a, foes) = opened(&[(0.0, 1.5), (180.0, 3.0)]);
    // They drifted 50 degrees aside and somebody else stands in the aim now.
    place(&mut app, a, foes[0], 50.0, 1.6, REELING);
    place(&mut app, a, foes[1], 0.0, 1.6, FighterState::Free);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    assert!(
        degrees_off(&app, a, 50.0) < 2.0,
        "{}",
        body(&app, a).facing.to_degrees()
    );
}

#[test]
fn turning_the_mouse_to_another_enemy_takes_the_combo_there() {
    let (mut app, a, foes) = opened(&[(0.0, 1.5), (180.0, 3.0)]);
    place(&mut app, a, foes[0], 50.0, 1.6, REELING);
    place(&mut app, a, foes[1], -60.0, 1.8, FighterState::Free);
    let at_them = -50f32.to_radians();
    tap(&mut app, a, at_them, Buttons::LIGHT);
    assert!(degrees_off(&app, a, -50.0) < 2.0, "strikes where you aim");
    // In the middle of the swing it stays so, whatever the mouse does.
    place(&mut app, a, foes[0], 50.0, 1.6, REELING);
    input(&mut app, a, Vec2::ZERO, at_them, Buttons::NONE);
    run(&mut app, 3);
    assert!(
        degrees_off(&app, a, -50.0) < 2.0,
        "and goes through with it"
    );
}

#[test]
fn a_mouse_turned_to_nobody_leaves_the_combo_where_it_is() {
    let (mut app, a, foes) = opened(&[(0.0, 1.5), (180.0, 8.0)]);
    place(&mut app, a, foes[0], 50.0, 1.6, REELING);
    // Somebody is there, but far out of the fight.
    place(&mut app, a, foes[1], -60.0, 8.0, FighterState::Free);
    tap(&mut app, a, -60f32.to_radians(), Buttons::LIGHT);
    assert!(degrees_off(&app, a, 50.0) < 2.0);
}

#[test]
fn guarding_in_a_combo_faces_where_you_really_aim() {
    let (mut app, a, foes) = opened(&[(0.0, 1.5)]);
    for _ in 0..15 {
        place(&mut app, a, foes[0], 0.0, 1.6, REELING);
        input(&mut app, a, Vec2::ZERO, PI / 2.0, Buttons::GUARD);
        step(&mut app);
    }
    assert!(state(&app, a).is_guarding());
    assert!(degrees_off(&app, a, 90.0) < 2.0);
}

#[test]
fn no_combo_help_on_the_floor_far_away_or_after_a_blocked_hit() {
    let down = FighterState::Knockdown {
        remaining: 60,
        lying: 0,
    };
    for (what, metres, s) in [
        ("recovered", 1.6, FighterState::Free),
        ("on the floor", 1.6, down),
        ("far away", 7.0, REELING),
    ] {
        let (mut app, a, foes) = opened(&[(0.0, 1.5)]);
        place(&mut app, a, foes[0], 60.0, metres, s);
        tap(&mut app, a, 0.0, Buttons::LIGHT);
        assert!(degrees_off(&app, a, 0.0) < 2.0, "{what}");
    }
    let (mut app, a, foes) = surrounded(&[(0.0, 1.5)]);
    input(&mut app, foes[0], Vec2::ZERO, PI, Buttons::GUARD);
    run(&mut app, 20);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    run(&mut app, 12);
    assert!(drain_hits(&mut app)[0].blocked);
    let mut b = app.world_mut().get_mut::<Body>(foes[0]).unwrap();
    b.position = around(60.0, 1.6);
    while attack_frame(&app, a).is_some() {
        step(&mut app);
    }
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    assert!(degrees_off(&app, a, 0.0) < 2.0, "a blocked hit");
}

#[test]
fn switched_off_every_attack_goes_where_you_aim() {
    let (mut app, a, foes) = opened(&[(0.0, 1.5)]);
    *app.world_mut().get_mut::<ComboFocus>(a).unwrap() = ComboFocus::new(false);
    place(&mut app, a, foes[0], 60.0, 1.6, REELING);
    tap(&mut app, a, 0.0, Buttons::LIGHT);
    assert!(degrees_off(&app, a, 0.0) < 2.0);
}

#[test]
fn only_a_swing_on_its_way_follows_an_enemy_who_recovers() {
    for (what, s, follows) in [
        ("standing again", FighterState::Free, true),
        ("guarding", FighterState::Guard, true),
        (
            "dodging",
            FighterState::Dodge {
                frame: 1,
                direction: Vec2::Y,
            },
            false,
        ),
    ] {
        let (mut app, a, foes) = opened(&[(0.0, 1.5)]);
        place(&mut app, a, foes[0], 60.0, 1.6, REELING);
        tap(&mut app, a, 0.0, Buttons::LIGHT);
        // They get away in the middle of it.
        run(&mut app, 2);
        for _ in 0..3 {
            place(&mut app, a, foes[0], 60.0, 1.6, s);
            step(&mut app);
        }
        let off = degrees_off(&app, a, 60.0);
        assert_eq!(off < 2.0, follows, "{what}: {off} degrees off");
        // The next one is up to the player again.
        while attack_frame(&app, a).is_some() {
            place(&mut app, a, foes[0], 60.0, 5.5, FighterState::Free);
            step(&mut app);
        }
        place(&mut app, a, foes[0], 60.0, 1.6, FighterState::Free);
        tap(&mut app, a, 0.0, Buttons::LIGHT);
        assert!(degrees_off(&app, a, 0.0) < 2.0, "{what}: the next attack");
    }
}

#[test]
fn a_flying_blade_goes_to_a_comboed_enemy_far_away() {
    let (mut app, a, foes) = opened(&[(0.0, 1.5)]);
    place(&mut app, a, foes[0], 40.0, 9.0, REELING);
    tap(&mut app, a, 0.0, Buttons::SKILL3);
    for _ in 0..45 {
        step(&mut app);
        if matches!(state(&app, foes[0]), FighterState::HitStun { .. }) {
            app.world_mut().get_mut::<Body>(foes[0]).unwrap().velocity = Vec3::ZERO;
        }
    }
    assert_eq!(ids(&drain_hits(&mut app)), ["sonic_blade"]);
}

#[test]
fn pursuit_goes_to_the_enemy_of_the_combo() {
    // Q throws both up; the one straight ahead is the combo, although the
    // other one (higher slot) was hit last. Without the follow (T) you can
    // still pick the other one with the mouse.
    let other = 55f32.to_radians();
    for (follow, aim, slot) in [(true, 0.0, 1), (false, 0.0, 1), (false, other, 2)] {
        let (mut app, a, _) = surrounded(&[(0.0, 1.4), (55.0, 1.4)]);
        *app.world_mut().get_mut::<ComboFocus>(a).unwrap() = ComboFocus::new(follow);
        tap(&mut app, a, 0.0, Buttons::SKILL1);
        run(&mut app, 12);
        assert_eq!(drain_hits(&mut app).len(), 2, "both hit");
        tap(&mut app, a, aim, Buttons::DODGE);
        let mut went = None;
        for _ in 0..20 {
            if let FighterState::Pursuit { target, .. } = state(&app, a) {
                went = went.or(Some(target));
            }
            step(&mut app);
        }
        assert_eq!(went, Some(PlayerSlot(slot)), "follow {follow}, aim {aim}");
    }
}

/// Does this opener hit somebody standing there?
fn hits_at(r: &Arc<RobotDef>, button: Buttons, degrees: f32, metres: f32) -> bool {
    let mut app = app();
    let a = spawn_robot(&mut app, 0, 0, Vec3::ZERO, 0.0, r.clone());
    spawn(&mut app, 1, 1, around(degrees, metres), PI);
    tap(&mut app, a, 0.0, button);
    run(&mut app, 45);
    !drain_hits(&mut app).is_empty()
}

#[test]
fn a_swing_hits_to_the_side_but_not_further_ahead() {
    for (r, button, wide, not) in [
        (robot(), Buttons::LIGHT, 70.0, 150.0),
        // Seen from where she starts: she steps past people beside her.
        (vex(), Buttons::SKILL3, 45.0, 150.0),
        (vex(), Buttons::LIGHT, 45.0, 90.0),
    ] {
        for side in [-1.0, 1.0] {
            assert!(hits_at(&r, button, wide * side, 1.6), "{} {wide}", r.id);
            assert!(!hits_at(&r, button, not * side, 1.6), "{} {not}", r.id);
        }
        // Straight ahead it reaches exactly as far as a swing with no width.
        let mut thin = (*r).clone();
        for m in &mut thin.moves {
            m.hitbox.arc = 0.0;
        }
        let thin = Arc::new(thin);
        let reach = |r: &Arc<RobotDef>| {
            (0..100)
                .map(|i| 1.3 + i as f32 * 0.02)
                .take_while(|d| hits_at(r, button, 0.0, *d))
                .last()
                .unwrap()
        };
        assert_eq!(reach(&r), reach(&thin), "{}", r.id);
    }
    assert!(
        hits_at(&robot(), Buttons::SKILL2, 180.0, 1.4),
        "E goes round"
    );
}

#[test]
fn a_swing_hits_everyone_in_front_and_counts_for_each() {
    let at = [(-60.0, 1.5), (0.0, 1.5), (60.0, 1.5)];
    let (mut app, a, foes) = surrounded(&at);
    let base = mv("slash1").damage;
    for use_count in 1..=2u8 {
        for (e, (degrees, metres)) in foes.iter().zip(at) {
            let s = if use_count == 1 {
                FighterState::Free
            } else {
                REELING
            };
            place(&mut app, a, *e, degrees, metres, s);
        }
        tap(&mut app, a, 0.0, Buttons::LIGHT);
        while attack_frame(&app, a).is_some() {
            for e in &foes {
                if state(&app, *e).is_reeling() {
                    *app.world_mut().get_mut::<FighterState>(*e).unwrap() = REELING;
                }
            }
            step(&mut app);
        }
        let hits = drain_hits(&mut app);
        let mut who: Vec<_> = hits.iter().map(|h| h.defender.0).collect();
        who.sort();
        assert_eq!(who, [1, 2, 3], "use {use_count}");
        let (cut, _) = rules().repeat_scale(use_count);
        for h in &hits {
            assert_eq!(h.combo_hits, use_count as u16);
            let want = (dealt(base, use_count as u16) as f32 * cut).round() as i32;
            assert!((h.damage - want).abs() <= 1, "use {use_count}: {h:?}");
        }
    }
}

#[test]
fn mashing_against_three_locks_none_of_them() {
    for pattern in [
        [Buttons::LIGHT, Buttons::LIGHT],
        [Buttons::HEAVY, Buttons::HEAVY],
        [Buttons::LIGHT, Buttons::HEAVY],
    ] {
        for (every, follow) in [1, 3, 5, 8]
            .into_iter()
            .flat_map(|e| [(e, true), (e, false)])
        {
            let (mut app, a, foes) = surrounded(&[(-50.0, 1.6), (0.0, 1.6), (50.0, 1.6)]);
            *app.world_mut().get_mut::<ComboFocus>(a).unwrap() = ComboFocus::new(follow);
            let mut gaps = [(0, 0); 3];
            let mut worst_combo = 0;
            for t in 0..600u32 {
                let b = if t % every == 0 {
                    pattern[(t / every % 2) as usize]
                } else {
                    Buttons::NONE
                };
                // Stay close to the one in the middle.
                let (pa, pd) = (body(&app, a).position, body(&app, foes[1]).position);
                let way = Vec2::new(pd.x - pa.x, pd.z - pa.z);
                let dir = if way.length() > 1.6 {
                    way.normalize()
                } else {
                    Vec2::ZERO
                };
                input(&mut app, a, dir, way.x.atan2(way.y), b);
                step(&mut app);
                for h in drain_hits(&mut app) {
                    worst_combo = worst_combo.max(h.combo_damage);
                }
                for (e, (now, worst)) in foes.iter().zip(&mut gaps) {
                    let free = matches!(
                        state(&app, *e),
                        FighterState::Free | FighterState::GetUp { .. }
                    );
                    *now = if free { 0 } else { *now + 1 };
                    *worst = (*worst).max(*now);
                }
            }
            for (_, worst) in gaps {
                assert!(
                    worst < 240,
                    "locked {worst} ticks, {pattern:?} every {every}"
                );
            }
            assert!(
                worst_combo <= ceiling(),
                "{worst_combo}, {pattern:?} every {every}"
            );
        }
    }
}
