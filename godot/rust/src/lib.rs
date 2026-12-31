//! Runs the combat rules (`crates/sim`) inside Godot.
//!
//! Godot owns the window, the devices, the drawing and the sound. This class
//! owns the match: Godot hands it one [`PlayerInput`] per fighter per tick,
//! calls [`SimHost::tick`] at 60 Hz and draws what [`SimHost::fighters`]
//! returns. No rule lives here.

use std::path::Path;
use std::sync::Arc;

use bevy::app::App;
use bevy::ecs::message::Messages;
use bevy::ecs::prelude::{Entity, IntoScheduleConfigs, Query, Res, ResMut, Resource, With};
use bevy::math::Vec2;
use bevy::utils::default;
use godot::prelude::*;
use sim::bot::{Bot, BotMode};
use sim::{
    ArenaDef, AttackInput, Body, Buttons, CombatNote, ComboFocus, ComboTaken, ControlInput,
    Empowered, FighterState, Health, HitLanded, MatchRules, Meters, NoteKind, PlayerInput,
    PlayerSlot, Projectile, Robot, RobotDef, RosterDef, SimSchedule, SimSet, Team, Tempo,
    active_hitbox, fighter_bundle,
};

struct OmfExtension;

#[gdextension]
unsafe impl ExtensionLibrary for OmfExtension {}

/// Inputs handed over by Godot for the next tick, sorted by slot.
#[derive(Resource, Default)]
struct HostInputs(Vec<(PlayerSlot, PlayerInput)>);

/// The Godot side is an input producer like any other (keyboard, bot, network).
fn apply_host_inputs(
    inputs: Res<HostInputs>,
    mut fighters: Query<(&PlayerSlot, &mut ControlInput)>,
) {
    for (slot, mut control) in &mut fighters {
        if let Some((_, input)) = inputs.0.iter().find(|(s, _)| s == slot) {
            control.set(*input);
        }
    }
}

/// Clear presses once the sim has seen them, keep movement and aim.
fn forget_inputs(mut inputs: ResMut<HostInputs>) {
    inputs.0.clear();
}

/// Everything read from the `assets/` folder.
struct Content {
    roster: Vec<Arc<RobotDef>>,
    arena: ArenaDef,
    rules: MatchRules,
}

impl Content {
    fn load(dir: &Path, arena: &str) -> Result<Self, String> {
        let read = |rel: &str| {
            let p = dir.join(rel);
            std::fs::read_to_string(&p).map_err(|e| format!("{}: {e}", p.display()))
        };
        let rules = MatchRules::from_ron(&read("rules/combat.ron")?)?;
        let list = RosterDef::from_ron(&read("robots/roster.ron")?)
            .map_err(|e| format!("robots/roster.ron: {e}"))?;
        let mut roster = Vec::new();
        for entry in &list.characters {
            let robot = RobotDef::load(&read(&entry.robot)?, &rules.archetypes)
                .map_err(|e| format!("{}: {e}", entry.robot))?;
            roster.push(Arc::new(robot));
        }
        let arena = ArenaDef::from_ron(&read(&format!("arenas/{arena}.ron"))?)
            .map_err(|e| format!("arenas/{arena}.ron: {e}"))?;
        Ok(Self {
            roster,
            arena,
            rules,
        })
    }
}

/// Builds the match app: slot 0 takes input from Godot, every other fighter
/// is a training dummy on the other team.
fn build_match(content: &Content, robot_ids: &[String]) -> Result<App, String> {
    let mut app = sim::headless_app(content.arena.clone());
    app.insert_resource(content.rules.clone())
        .init_resource::<HostInputs>()
        .add_systems(
            SimSchedule,
            (apply_host_inputs, forget_inputs)
                .chain()
                .in_set(SimSet::Input),
        );
    for (i, id) in robot_ids.iter().enumerate() {
        let robot = content
            .roster
            .iter()
            .find(|r| r.id == *id)
            .ok_or_else(|| format!("no robot called {id} in robots/roster.ron"))?
            .clone();
        let spawn = content.arena.spawn_for(i);
        let slot = PlayerSlot(i as u8);
        let team = Team(u8::from(i > 0));
        let bundle = fighter_bundle(slot, team, robot, spawn.position(), spawn.yaw);
        let mut fighter = app.world_mut().spawn(bundle);
        if i > 0 {
            fighter.insert(Bot::default());
        }
    }
    Ok(app)
}

fn state_name(state: &FighterState) -> &'static str {
    match state {
        FighterState::Free => "free",
        FighterState::Guard => "guard",
        FighterState::Charging { .. } => "charging",
        FighterState::Attack { .. } => "attack",
        FighterState::SkillCharging { .. } => "skill_charging",
        FighterState::Pursuit { .. } => "pursuit",
        FighterState::Dodge { .. } => "dodge",
        FighterState::FloorRoll { .. } => "floor_roll",
        FighterState::BlockStun { .. } => "block_stun",
        FighterState::GuardBroken { .. } => "guard_broken",
        FighterState::HitStun { .. } => "hit_stun",
        FighterState::Launched { .. } => "launched",
        FighterState::Knockdown { .. } => "knockdown",
        FighterState::GetUp { .. } => "get_up",
        FighterState::Burst { .. } => "burst",
        FighterState::KnockedOut { .. } => "knocked_out",
    }
}

/// Ticks counted up (dodge, burst...) or left (stuns) in the current state.
fn state_ticks(state: &FighterState) -> u16 {
    match *state {
        FighterState::Charging { ticks }
        | FighterState::SkillCharging { ticks, .. }
        | FighterState::KnockedOut { ticks } => ticks,
        FighterState::Attack { frame, .. }
        | FighterState::Pursuit { frame, .. }
        | FighterState::Dodge { frame, .. }
        | FighterState::FloorRoll { frame, .. }
        | FighterState::Burst { frame } => frame,
        FighterState::BlockStun { remaining }
        | FighterState::GuardBroken { remaining }
        | FighterState::HitStun { remaining }
        | FighterState::Knockdown { remaining, .. }
        | FighterState::GetUp { remaining } => remaining,
        FighterState::Free | FighterState::Guard | FighterState::Launched { .. } => 0,
    }
}

fn input_name(input: AttackInput) -> &'static str {
    match input {
        AttackInput::Light => "light",
        AttackInput::Heavy => "heavy",
        AttackInput::Power => "power",
        AttackInput::Skill1 => "skill1",
        AttackInput::Skill2 => "skill2",
        AttackInput::Skill3 => "skill3",
        AttackInput::Skill4 => "skill4",
    }
}

fn vec3(v: bevy::math::Vec3) -> Vector3 {
    Vector3::new(v.x, v.y, v.z)
}

#[derive(GodotClass)]
#[class(base=Node, init)]
struct SimHost {
    content: Option<Content>,
    app: Option<App>,
    base: Base<Node>,
}

#[godot_api]
impl SimHost {
    /// Load the data files and start a match. `robots` lists the robot id for
    /// each slot; slot 0 is the local fighter. `arena` is a file in
    /// `assets/arenas`. Returns "" or what went wrong.
    #[func]
    fn start(
        &mut self,
        assets_dir: GString,
        robots: PackedStringArray,
        #[opt(default = "practice_bay")] arena: GString,
    ) -> GString {
        let ids: Vec<String> = robots.as_slice().iter().map(|s| s.to_string()).collect();
        let dir = assets_dir.to_string();
        let result = Content::load(Path::new(&dir), &arena.to_string()).and_then(|content| {
            let app = build_match(&content, &ids)?;
            Ok((content, app))
        });
        match result {
            Ok((content, app)) => {
                self.content = Some(content);
                self.app = Some(app);
                GString::new()
            }
            Err(e) => GString::from(e.as_str()),
        }
    }

    /// Input for one fighter for the next tick. `direction` is world space
    /// (x, z), `aim_yaw` is radians with forward = (sin, cos), `buttons` is
    /// the `Buttons` bitmask.
    #[func]
    fn set_input(&mut self, slot: i64, direction: Vector2, aim_yaw: f32, buttons: i64) {
        let Some(app) = &mut self.app else { return };
        let slot = PlayerSlot(slot as u8);
        let input = PlayerInput::new(
            Vec2::new(direction.x, direction.y),
            aim_yaw,
            Buttons(buttons as u16),
        );
        let mut inputs = app.world_mut().resource_mut::<HostInputs>();
        inputs.0.retain(|(s, _)| *s != slot);
        inputs.0.push((slot, input));
        inputs.0.sort_by_key(|(s, _)| *s);
    }

    /// Advance the match by one tick (call at 60 Hz).
    #[func]
    fn tick(&mut self) {
        if let Some(app) = &mut self.app {
            sim::step(app);
        }
    }

    /// One dictionary per fighter, in slot order.
    #[func]
    fn fighters(&mut self) -> Array<VarDictionary> {
        let mut out = Array::new();
        let Some(app) = &mut self.app else { return out };
        let world = app.world_mut();
        let mut query = world.query::<(
            &PlayerSlot,
            &Team,
            &Robot,
            &Body,
            &FighterState,
            &Health,
            &Meters,
            &ComboTaken,
            &Tempo,
            &ComboFocus,
        )>();
        let mut rows: Vec<_> = query.iter(world).collect();
        rows.sort_by_key(|r| *r.0);
        for (slot, team, robot, body, state, health, meters, combo, tempo, focus) in rows {
            let robot = &robot.0;
            let mut d = VarDictionary::new();
            let current = state.current_move(robot);
            d.set("slot", slot.0 as i64);
            d.set("team", team.0 as i64);
            d.set("robot", robot.id.as_str());
            d.set("name", robot.name.as_str());
            d.set("position", vec3(body.position));
            d.set("prev_position", vec3(body.prev_position));
            d.set("velocity", vec3(body.velocity));
            d.set("facing", body.facing);
            d.set("grounded", body.grounded);
            d.set("state", state_name(state));
            d.set("ticks", state_ticks(state) as i64);
            d.set("move", current.map_or("", |(m, _)| m.id.as_str()));
            d.set("frame", current.map_or(0, |(_, f)| f as i64));
            // For drawing a swing: its timing and, while it can hit, where.
            d.set("startup", current.map_or(0, |(m, _)| m.startup as i64));
            d.set("active", current.map_or(0, |(m, _)| m.active as i64));
            d.set("recovery", current.map_or(0, |(m, _)| m.recovery as i64));
            let (hit_at, hit_radius) =
                active_hitbox(body, state, robot).unwrap_or((body.position, 0.0));
            d.set("hit_at", vec3(hit_at));
            d.set("hit_radius", hit_radius);
            d.set("invulnerable", state.is_invulnerable(robot));
            d.set("radius", robot.radius);
            d.set("height", robot.height);
            d.set("frozen", tempo.hitstop > 0);
            d.set(
                "health",
                health.current.max(0) as f32 / health.max.max(1) as f32,
            );
            d.set("armor", meters.armor / meters.max_armor.max(1.0));
            d.set("locked", health.locked);
            d.set("stamina", meters.stamina / meters.max_stamina.max(1.0));
            d.set("overdrive", meters.overdrive as i64);
            let cooldowns: PackedInt32Array = meters.cooldowns.iter().map(|c| *c as i32).collect();
            d.set("cooldowns", &cooldowns);
            d.set("glow", meters.glow as i64);
            // Ticks their legs are still slow, waiting while they can't act.
            d.set("slowed", meters.slowed as i64);
            // The same for jammed arms, which use no skills.
            d.set("jammed", meters.jammed as i64);
            // Flying so hard that their body hits their own team.
            d.set("hurled", combo.hurled.is_some());
            // 1 for each key that gives a special version of its skill now.
            let empowered: PackedInt32Array = (0..4)
                .map(|i| {
                    let found = meters.skill(robot, i, !body.grounded, false);
                    found.is_some_and(|m| robot.moves[m].is_special()) as i32
                })
                .collect();
            d.set("empowered", &empowered);
            d.set("combo_hits", combo.hits as i64);
            d.set("combo_damage", combo.damage as i64);
            // Who their own combo is on, -1 = nobody.
            d.set("combo_target", focus.target.map_or(-1, |s| s.0 as i64));
            out.push(&d);
        }
        out
    }

    /// Projectiles in flight.
    #[func]
    fn projectiles(&mut self) -> Array<VarDictionary> {
        let mut out = Array::new();
        let Some(app) = &mut self.app else { return out };
        let world = app.world_mut();
        let mut query = world.query::<&Projectile>();
        for p in query.iter(world) {
            let mut d = VarDictionary::new();
            d.set("owner", p.owner.0 as i64);
            d.set("team", p.team.0 as i64);
            d.set("position", vec3(p.position));
            d.set("prev_position", vec3(p.prev_position));
            d.set("velocity", vec3(p.velocity));
            d.set("radius", p.radius);
            d.set("ticks_left", p.ticks_left as i64);
            out.push(&d);
        }
        out
    }

    /// Hits and notable moments since the last call, oldest first.
    #[func]
    fn take_events(&mut self) -> Array<VarDictionary> {
        let mut out = Array::new();
        let Some(app) = &mut self.app else { return out };
        let world = app.world_mut();
        let hits: Vec<HitLanded> = world
            .resource_mut::<Messages<HitLanded>>()
            .drain()
            .collect();
        for h in hits {
            let mut d = VarDictionary::new();
            d.set("kind", "hit");
            d.set("attacker", h.attacker.0 as i64);
            d.set("defender", h.defender.0 as i64);
            d.set("move", h.move_id.as_str());
            d.set("damage", h.damage as i64);
            d.set("position", vec3(h.position));
            d.set("blocked", h.blocked);
            d.set("heavy", h.heavy);
            d.set("counter", h.counter);
            d.set("combo_end", h.combo_end);
            d.set("guard_broken", h.guard_broken);
            d.set("knocked_out", h.knocked_out);
            d.set("inside", h.inside);
            // Hit by the body of this fighter, whom the attacker threw. -1 = no.
            d.set("body", h.body.map_or(-1, |s| s.0 as i64));
            out.push(&d);
        }
        let notes: Vec<CombatNote> = world
            .resource_mut::<Messages<CombatNote>>()
            .drain()
            .collect();
        let burst_radius = world.resource::<MatchRules>().burst_radius;
        for n in notes {
            let mut d = VarDictionary::new();
            if n.kind == NoteKind::Burst {
                d.set("reach", burst_radius);
            }
            d.set("kind", "note");
            d.set("slot", n.slot.0 as i64);
            d.set("position", vec3(n.position));
            d.set(
                "note",
                match n.kind {
                    NoteKind::PerfectDodge => "Perfect dodge",
                    NoteKind::Burst => "Break out",
                    NoteKind::Tech => "Tech",
                    NoteKind::WallBounce => "Wall bounce",
                    NoteKind::GroundBounce => "Floor bounce",
                },
            );
            out.push(&d);
        }
        world
            .resource_mut::<Messages<sim::PerfectCancel>>()
            .drain()
            .for_each(drop);
        out
    }

    /// Give every dummy the behaviour with this label ("Stand", "Fight
    /// back"...). False if there is none.
    #[func]
    fn set_dummy_mode(&mut self, label: GString) -> bool {
        let label = label.to_string();
        let (Some(app), Some(mode)) = (
            &mut self.app,
            BotMode::ALL.into_iter().find(|m| m.label() == label),
        ) else {
            return false;
        };
        let world = app.world_mut();
        let mut query = world.query::<&mut Bot>();
        for mut bot in query.iter_mut(world) {
            *bot = Bot { mode, ..default() };
        }
        true
    }

    /// Next behaviour for every dummy; returns its label.
    #[func]
    fn next_dummy_mode(&mut self) -> GString {
        let mut label = BotMode::default().label();
        if let Some(app) = &mut self.app {
            let world = app.world_mut();
            let mut query = world.query::<&mut Bot>();
            for mut bot in query.iter_mut(world) {
                bot.mode = bot.mode.next();
                bot.cooldown = 0;
                label = bot.mode.label();
            }
        }
        GString::from(label)
    }

    /// Practice: skills are ready again at once, for everyone in the match.
    #[func]
    fn set_instant_cooldowns(&mut self, on: bool) {
        if let Some(app) = &mut self.app {
            app.world_mut()
                .resource_mut::<MatchRules>()
                .instant_cooldowns = on;
        }
    }

    /// Practice: hits land as always, but take nothing from this fighter.
    /// Locking also fills health and armor.
    #[func]
    fn set_bars_locked(&mut self, slot: i64, on: bool) {
        if let Some(app) = &mut self.app {
            let world = app.world_mut();
            let mut query = world.query::<(&PlayerSlot, &mut Health, &mut Meters)>();
            for (s, mut health, mut meters) in query.iter_mut(world) {
                if i64::from(s.0) == slot {
                    health.lock(on, &mut meters);
                }
            }
        }
    }

    /// Whether this fighter's attacks turn to the enemy they are comboing
    /// (off at the start of a match).
    #[func]
    fn set_combo_follow(&mut self, slot: i64, on: bool) {
        if let Some(app) = &mut self.app {
            let world = app.world_mut();
            let mut query = world.query::<(&PlayerSlot, &mut ComboFocus)>();
            for (s, mut focus) in query.iter_mut(world) {
                if s.0 as i64 == slot {
                    focus.on = on;
                }
            }
        }
    }

    /// Practice: health and armor come back whenever a fighter is idle (on at
    /// the start). Off = what a hit takes stays gone until a knockout.
    #[func]
    fn set_refill(&mut self, on: bool) {
        if let Some(app) = &mut self.app {
            app.world_mut().resource_mut::<MatchRules>().refill = on;
        }
    }

    /// Put everyone back at their spawn point with full bars.
    #[func]
    fn reset(&mut self) {
        let (Some(app), Some(content)) = (&mut self.app, &self.content) else {
            return;
        };
        let world = app.world_mut();
        let mut query = world
            .query_filtered::<(Entity, &PlayerSlot, &Robot, &Health, &ComboFocus), With<Body>>();
        let rows: Vec<_> = query
            .iter(world)
            .map(|(e, s, r, h, f)| (e, s.0, r.0.clone(), h.locked, f.on))
            .collect();
        for (entity, slot, robot, locked, follow) in rows {
            let spawn = content.arena.spawn_for(slot as usize);
            world.entity_mut(entity).insert((
                Body::at(spawn.position(), spawn.yaw),
                FighterState::Free,
                Health {
                    locked,
                    ..Health::full(robot.max_health)
                },
                Meters::for_robot(&robot),
                ControlInput::default(),
                ComboTaken::default(),
                ComboFocus::new(follow),
                Tempo::default(),
            ));
        }
    }

    /// What the move list shows of a robot: `name`, `pursuit` (has the leap
    /// after a launch) and `moves` in the order of its data file. Empty if
    /// there is no such robot.
    #[func]
    fn move_list(&self, robot: GString) -> VarDictionary {
        let mut out = VarDictionary::new();
        let id = robot.to_string();
        let Some(content) = &self.content else {
            return out;
        };
        let Some(robot) = content.roster.iter().find(|r| r.id == id) else {
            return out;
        };
        let mut moves: Array<VarDictionary> = Array::new();
        for m in &robot.moves {
            let presses: PackedStringArray = robot
                .presses(m)
                .into_iter()
                .map(|input| GString::from(input_name(input)))
                .collect();
            let mut d = VarDictionary::new();
            d.set("id", m.id.as_str());
            d.set("name", m.name.as_str());
            d.set("about", m.about.as_str());
            d.set("presses", &presses);
            d.set("skill", m.input.skill_index().is_some());
            d.set("air", m.air);
            d.set("held", m.held);
            d.set("again", m.skips_cooldown());
            d.set("glowing", m.empowered == Empowered::Glowing);
            d.set(
                "damage",
                content.rules.move_damage(robot.archetype, m) as i64,
            );
            d.set("cooldown", m.cooldown as i64);
            moves.push(&d);
        }
        out.set("name", robot.name.as_str());
        out.set("pursuit", robot.pursuit.is_some());
        out.set("moves", &moves);
        out
    }

    /// Half the arena's size in metres (x, z).
    #[func]
    fn arena_half_extents(&self) -> Vector2 {
        self.content.as_ref().map_or(Vector2::new(15.0, 15.0), |c| {
            Vector2::new(c.arena.half_extents.0, c.arena.half_extents.1)
        })
    }
}
