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
use bevy::ecs::prelude::{IntoScheduleConfigs, Query, Res, ResMut, Resource};
use bevy::math::Vec2;
use bevy::utils::default;
use godot::prelude::*;
use sim::bot::{Bot, BotMode, drive_bots};
use sim::{
    Arena, ArenaDef, AttackInput, Body, Buttons, CombatNote, ComboFocus, ComboTaken, ControlInput,
    Core, Empowered, FighterState, Fire, Ground, Health, HitLanded, MatchMode, MatchRules,
    MatchState, Meters, NoteKind, Panels, Phase, PlayerInput, PlayerSlot, Projectile, Robot,
    RobotDef, RosterDef, Shocked, SimRng, SimSchedule, SimSet, Team, Tempo, Zone, ZoneTeam,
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

/// Every arena in this folder, in order of its id.
fn all_arenas(folder: &Path) -> Result<Vec<ArenaDef>, String> {
    let mut all = Vec::new();
    for file in std::fs::read_dir(folder).map_err(|e| e.to_string())? {
        let path = file.map_err(|e| e.to_string())?.path();
        if path.extension().is_none_or(|e| e != "ron") {
            continue;
        }
        let text = std::fs::read_to_string(&path).map_err(|e| e.to_string())?;
        match ArenaDef::from_ron(&text) {
            Ok(arena) => all.push(arena),
            Err(e) => godot_error!("{}: {e}", path.display()),
        }
    }
    all.sort_by(|a, b| a.id.cmp(&b.id));
    Ok(all)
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

/// Builds the match app: slot 0 takes input from Godot, every other fighter is
/// a bot. With one entry in `teams` for each fighter it is a match, in rounds or
/// in zone mode; without any it is practice, everybody else on the other team.
fn build_match(
    content: &Content,
    robot_ids: &[String],
    teams: &[Team],
    mode: &str,
) -> Result<App, String> {
    let mode = match mode {
        _ if teams.is_empty() => MatchMode::Practice,
        "rounds" => MatchMode::Rounds,
        "zone" if content.arena.zones.is_none() => {
            return Err(format!("no zones in arenas/{}.ron", content.arena.id));
        }
        "zone" => MatchMode::Zone,
        other => return Err(format!("no mode called {other}")),
    };
    if !teams.is_empty() && teams.len() != robot_ids.len() {
        return Err(format!(
            "{} fighters but {} teams",
            robot_ids.len(),
            teams.len()
        ));
    }
    let line_up = content.arena.line_up(teams);
    let mut app = sim::headless_app(content.arena.clone());
    app.insert_resource(content.rules.clone())
        .init_resource::<HostInputs>()
        .add_systems(
            SimSchedule,
            (apply_host_inputs, forget_inputs)
                .chain()
                .in_set(SimSet::Input)
                // Handed over for a bot, it counts instead of what the bot does.
                .after(drive_bots),
        );
    app.world_mut().resource_mut::<MatchRules>().mode = mode;
    for (i, id) in robot_ids.iter().enumerate() {
        let robot = content
            .roster
            .iter()
            .find(|r| r.id == *id)
            .ok_or_else(|| format!("no robot called {id} in robots/roster.ron"))?
            .clone();
        let spawn = line_up.get(i).copied();
        let spawn = spawn.unwrap_or_else(|| content.arena.spawn_for(i));
        let slot = PlayerSlot(i as u8);
        let team = teams.get(i).copied().unwrap_or(Team(u8::from(i > 0)));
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
    /// Walls and floors of the arena, known before the first tick.
    ground: Ground,
    app: Option<App>,
    base: Base<Node>,
}

#[godot_api]
impl SimHost {
    /// Every arena there is, in order of its id: `id`, `name`, `about` (a line
    /// for whoever chooses one), `size` (metres in x and z) and `zones` (whether
    /// zone mode can be played there). A file that is not right is reported and
    /// left out.
    #[func]
    fn arenas(&self, assets_dir: GString) -> Array<VarDictionary> {
        let mut out = Array::new();
        match all_arenas(&Path::new(&assets_dir.to_string()).join("arenas")) {
            Ok(arenas) => {
                for arena in arenas {
                    let mut d = VarDictionary::new();
                    d.set("id", arena.id.as_str());
                    d.set("name", arena.name.as_str());
                    d.set("about", arena.about.as_str());
                    let (x, z) = arena.half_extents;
                    d.set("size", Vector2::new(x * 2.0, z * 2.0));
                    d.set("zones", arena.zones.is_some());
                    out.push(&d);
                }
            }
            Err(e) => godot_error!("arenas: {e}"),
        }
        out
    }

    /// Load the data files and start a match. `robots` lists the robot id for
    /// each slot; slot 0 is the local fighter. `arena` is a file in
    /// `assets/arenas`. With `teams`, one number for each slot, it is a match,
    /// without it practice. `seed` decides everything that is left to chance, 0 =
    /// always the same. `mode` of a match: "rounds" or "zone". Returns "" or what
    /// went wrong.
    #[func]
    fn start(
        &mut self,
        assets_dir: GString,
        robots: PackedStringArray,
        #[opt(default = "practice_bay")] arena: GString,
        #[opt(default = &PackedInt32Array::new())] teams: PackedInt32Array,
        #[opt(default = 0)] seed: i64,
        #[opt(default = "rounds")] mode: GString,
    ) -> GString {
        let ids: Vec<String> = robots.as_slice().iter().map(|s| s.to_string()).collect();
        let teams: Vec<Team> = teams.as_slice().iter().map(|t| Team(*t as u8)).collect();
        let dir = assets_dir.to_string();
        let result = Content::load(Path::new(&dir), &arena.to_string()).and_then(|content| {
            let mut app = build_match(&content, &ids, &teams, &mode.to_string())?;
            if seed != 0 {
                app.insert_resource(SimRng::new(seed as u64));
            }
            Ok((content, app))
        });
        match result {
            Ok((content, app)) => {
                self.ground = Ground::new(&content.arena);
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
        let rules = world.resource::<MatchRules>();
        let comes_back = (rules.mode == MatchMode::Zone).then_some(rules.zone.back_ticks);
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
            // Just back after a knockout: ticks nobody can hit them yet.
            d.set("safe", meters.safe as i64);
            // Out: ticks until they are back, 0 = never by themselves.
            let back_in = match (state, comes_back) {
                (FighterState::KnockedOut { ticks }, Some(all)) => all.saturating_sub(*ticks),
                _ => 0,
            };
            d.set("back_in", back_in as i64);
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

    /// How the match stands: `mode` (practice, rounds, zone), `phase`
    /// ("practice", or countdown, fight, pause, over), `left` (ticks of it),
    /// `clock` (ticks the fight can still last, 0 once it is decided), `round`,
    /// `to_win` (rounds, or points in zone mode), `wins` (rounds won by each of
    /// `teams`), `points` (the same in zone mode, otherwise empty),
    /// `round_won_by` and `winners` (teams; more than one = a draw) and `time_up`
    /// (the clock decided the last round).
    #[func]
    fn match_state(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(app) = &self.app else { return d };
        let state = app.world().resource::<MatchState>();
        let rules = app.world().resource::<MatchRules>();
        let zone = app.world().resource::<Zone>();
        let (mode, whole, to_win) = match rules.mode {
            MatchMode::Practice => ("practice", 0, 0),
            MatchMode::Rounds => (
                "rounds",
                rules.rounds.fight_ticks,
                rules.rounds.to_win.into(),
            ),
            MatchMode::Zone => ("zone", rules.zone.fight_ticks, zone.to_win),
        };
        let (phase, left, clock) = match state.phase {
            _ if rules.mode == MatchMode::Practice => ("practice", 0, 0),
            Phase::Countdown { left } => ("countdown", left, whole),
            Phase::Fight { left } => ("fight", left, left),
            Phase::Pause { left } => ("pause", left, 0),
            Phase::Over => ("over", 0, 0),
        };
        let numbers = |of: &[Team]| -> PackedInt32Array { of.iter().map(|t| t.0 as i32).collect() };
        let (teams, wins): (Vec<Team>, Vec<i32>) =
            state.wins.iter().map(|(t, won)| (*t, *won as i32)).unzip();
        let points: PackedInt32Array = zone.teams.iter().map(|t| t.points() as i32).collect();
        d.set("mode", mode);
        d.set("phase", phase);
        d.set("left", left as i64);
        d.set("clock", clock as i64);
        d.set("round", state.round as i64);
        d.set("to_win", to_win as i64);
        d.set("teams", &numbers(&teams));
        d.set("wins", &PackedInt32Array::from(wins));
        d.set("points", &points);
        d.set("round_won_by", &numbers(&state.round_won_by));
        d.set("winners", &numbers(&state.winners()));
        d.set("time_up", state.time_up);
        d
    }

    /// The ring of zone mode: `at` (its middle, x and z), `name`, `radius`,
    /// `holds` (the team that scores now, -1 = nobody), `inside` (how many of
    /// each team are in it, in the order of `teams` of `match_state`), `left`
    /// (ticks until it moves), and once everybody may know it `next_at` and
    /// `next_name`. Empty in any other mode.
    #[func]
    fn zone(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(app) = &self.app else { return d };
        let world = app.world();
        let (zone, arena) = (world.resource::<Zone>(), world.resource::<Arena>());
        let in_zone_mode = world.resource::<MatchRules>().mode == MatchMode::Zone;
        let Some(def) = arena.0.zones.as_ref().filter(|_| in_zone_mode) else {
            return d;
        };
        let middle = |place: usize| {
            let at = def.middle(place);
            Vector2::new(at.x, at.y)
        };
        let inside = |t: &ZoneTeam| t.inside as i32;
        d.set("at", middle(zone.at));
        d.set("name", def.places[zone.at].name.as_str());
        d.set("radius", def.radius);
        d.set("holds", zone.holds.map_or(-1, |t| t.0 as i64));
        let inside: PackedInt32Array = zone.teams.iter().map(inside).collect();
        d.set("inside", &inside);
        d.set("left", zone.left as i64);
        if let Some(next) = zone.next {
            d.set("next_at", middle(next));
            d.set("next_name", def.places[next].name.as_str());
        }
        d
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

    /// The panels in the floor: `lit` = the middles (x, z) of those that glow
    /// or shock now, `left` = ticks until they shock, 0 while they do, `warn` =
    /// ticks they glow before that, `live` = ticks they shock, `tile` = from side
    /// to side of one of the seven hexagons of each. Empty if this arena has none.
    #[func]
    fn panels(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(world) = self.app.as_ref().map(|app| app.world()) else {
            return d;
        };
        if let Some(def) = world.resource::<Arena>().0.panels {
            let panels = world.resource::<Panels>();
            let lit: PackedVector2Array =
                panels.lit.iter().map(|m| Vector2::new(m.x, m.y)).collect();
            d.set("lit", &lit);
            d.set("left", panels.warning(&def) as i64);
            d.set("warn", def.warn as i64);
            d.set("live", def.live as i64);
            d.set("tile", def.tile);
        }
        d
    }

    /// The core, the disc in the middle of the arena: `lit` = whether it charges
    /// or shocks now, `left` = ticks until it shocks, 0 while it does, `warn` and
    /// `live` = ticks it does the one and the other, `next` = ticks until it
    /// charges, 0 while it is lit, `radius` = how far it reaches. Empty if this
    /// arena has none.
    #[func]
    fn core(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(world) = self.app.as_ref().map(|app| app.world()) else {
            return d;
        };
        if let Some(def) = world.resource::<Arena>().0.core {
            let core = world.resource::<Core>();
            d.set("lit", core.is_lit(&def));
            d.set("left", core.warning(&def) as i64);
            d.set("warn", def.warn as i64);
            d.set("live", def.live as i64);
            d.set("next", core.rests_for(&def) as i64);
            d.set("radius", def.radius);
        }
        d
    }

    /// The ring in the floor that burns, one arc of it at a time: `lit` = whether
    /// one glows or burns now, `arc` = which one, or the next one while it rests,
    /// `left` = ticks until it burns, 0 while it does, `warn` and `live` = ticks it
    /// does the one and the other, `next` = ticks until an arc glows, 0 while one
    /// is lit, `from` and `to` = the edges of the ring (m from the middle), `high` =
    /// feet above this are safe, `wide` = how wide an arc is and `middles` = the way
    /// to the middle of each (radians, 0 = +z). Empty if this arena has none.
    #[func]
    fn fire(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(world) = self.app.as_ref().map(|app| app.world()) else {
            return d;
        };
        if let Some(def) = world.resource::<Arena>().0.fire {
            let fire = world.resource::<Fire>();
            let middles: PackedFloat32Array = (0..def.arcs).map(|arc| def.middle(arc)).collect();
            d.set("lit", fire.is_lit(&def));
            d.set("arc", fire.arc as i64);
            d.set("left", fire.warning(&def) as i64);
            d.set("warn", def.warn as i64);
            d.set("live", def.live as i64);
            d.set("next", fire.rests_for(&def) as i64);
            d.set("from", def.from);
            d.set("to", def.to);
            d.set("high", def.high);
            d.set("wide", def.wide.to_radians());
            d.set("middles", &middles);
        }
        d
    }

    /// Whether the walls of this arena have a wire on them that shocks.
    #[func]
    fn arena_wired(&self) -> bool {
        let arena = self.app.as_ref().map(|app| app.world().resource::<Arena>());
        arena.is_some_and(|a| a.0.wire.is_some())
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
            // Super armour: they took it and went on.
            d.set("armored", h.armored);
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
        let shocks: Vec<Shocked> = world.resource_mut::<Messages<Shocked>>().drain().collect();
        for s in shocks {
            let mut d = VarDictionary::new();
            d.set("kind", "shock");
            d.set("slot", s.slot.0 as i64);
            d.set("damage", s.damage as i64);
            d.set("position", vec3(s.position));
            d.set("holds", s.holds as i64);
            d.set("wall", s.wall.map_or(-1, |wall| wall as i64));
            d.set("burns", s.burns);
            d.set("knocked_out", s.knocked_out);
            out.push(&d);
        }
        let perfect: Vec<sim::PerfectCancel> = world
            .resource_mut::<Messages<sim::PerfectCancel>>()
            .drain()
            .collect();
        let mut bodies = world.query::<(&PlayerSlot, &Body)>();
        for c in perfect {
            let at = bodies.iter(world).find(|(slot, _)| **slot == c.slot);
            let mut d = VarDictionary::new();
            d.set("kind", "note");
            d.set("slot", c.slot.0 as i64);
            d.set(
                "position",
                vec3(at.map(|(_, b)| b.position).unwrap_or_default()),
            );
            d.set("note", "Perfect cancel");
            out.push(&d);
        }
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

    /// Practice: panels in the floor, the core and the fire, which glow first and
    /// then hurt (off at the start of a match). Rounds always have them, if the
    /// arena does.
    #[func]
    fn set_panels(&mut self, on: bool) {
        if let Some(app) = &mut self.app {
            app.world_mut().resource_mut::<Panels>().on = on;
            app.world_mut().resource_mut::<Core>().on = on;
            app.world_mut().resource_mut::<Fire>().on = on;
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

    /// Put everyone back at the start with full bars.
    #[func]
    fn reset(&mut self) {
        if let Some(app) = &mut self.app {
            sim::back_to_start(app.world_mut());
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

    /// The walls, going round: `out` = the way out through each (x, z),
    /// `from_middle` = metres from the middle to it, `length` = metres.
    #[func]
    fn arena_walls(&self) -> Array<VarDictionary> {
        let mut out = Array::new();
        for wall in &self.ground.walls {
            let mut d = VarDictionary::new();
            d.set("out", Vector2::new(wall.out.x, wall.out.y));
            d.set("from_middle", wall.from_middle);
            d.set("length", wall.length);
            out.push(&d);
        }
        out
    }

    /// What is higher or lower than the rest of the floor, the uppermost last:
    /// `corners` going round (x, z), `height` in metres and `stairs`, each with
    /// `corners` (left and right of the upper end, right and left of the lower
    /// one), `high` and `low`. Nothing where the floor is flat.
    #[func]
    fn arena_parts(&self) -> Array<VarDictionary> {
        let corners = |points: &[Vec2]| -> PackedVector2Array {
            points.iter().map(|p| Vector2::new(p.x, p.y)).collect()
        };
        let mut out = Array::new();
        for part in &self.ground.parts {
            let mut stairs: Array<VarDictionary> = Array::new();
            for s in &part.stairs {
                let mut d = VarDictionary::new();
                d.set("corners", &corners(&s.corners()));
                d.set("high", s.high);
                d.set("low", s.low);
                stairs.push(&d);
            }
            let mut d = VarDictionary::new();
            d.set("corners", &corners(&part.corners()));
            d.set("height", part.height);
            d.set("stairs", &stairs);
            out.push(&d);
        }
        out
    }

    /// How high the floor is here (x, z). Stairs are an even slope.
    #[func]
    fn floor_at(&self, at: Vector2) -> f32 {
        self.ground.floor_at(Vec2::new(at.x, at.y))
    }
}
