//! Practice mode: the local player and one training dummy in one arena.
//! F1 hitboxes, F2 dummy behaviour, F3 reset positions, F4 refill health/armor,
//! F8 / F9 change the player's / the dummy's character.

use bevy::prelude::*;
use sim::bot::{Bot, BotMode};
use sim::{
    Arena, Body, ComboTaken, ControlInput, FighterState, Health, MatchRules, Meters, PlayerSlot,
    Robot, Team, fighter_bundle,
};

use crate::content::Content;
use crate::debug_draw::DebugDraw;

pub struct PracticePlugin;

impl Plugin for PracticePlugin {
    fn build(&self, app: &mut App) {
        app.init_resource::<Picks>()
            .add_systems(Startup, setup_match)
            .add_systems(Update, (hotkeys, switch_characters));
    }
}

pub const PLAYER: PlayerSlot = PlayerSlot(0);
pub const DUMMY: PlayerSlot = PlayerSlot(1);
const SLOTS: [(PlayerSlot, Team); 2] = [(PLAYER, Team(0)), (DUMMY, Team(1))];

/// Roster index of the character in each practice slot (player, dummy).
#[derive(Resource, Default)]
pub struct Picks(pub [usize; 2]);

fn setup_match(mut commands: Commands, content: Res<Content>, mut picks: ResMut<Picks>) {
    // OMF_FIGHTERS=vex,striker starts with those robot ids (player, dummy).
    if let Ok(list) = std::env::var("OMF_FIGHTERS") {
        for (i, id) in list.split(',').take(2).enumerate() {
            if let Some(n) = content.roster.iter().position(|c| c.robot.id == id.trim()) {
                picks.0[i] = n;
            }
        }
    }
    commands.insert_resource(Arena(content.arena.clone()));
    let rules = content.rules.clone();
    commands.insert_resource(rules.clone());
    for (i, (slot, team)) in SLOTS.into_iter().enumerate() {
        spawn_fighter(
            &mut commands,
            &content,
            i,
            slot,
            team,
            picks.0[i],
            Bot::default(),
        );
    }
}

fn spawn_fighter(
    commands: &mut Commands,
    content: &Content,
    i: usize,
    slot: PlayerSlot,
    team: Team,
    pick: usize,
    bot: Bot,
) {
    let spawn = content.arena.spawn_for(i);
    let robot = content.roster[pick % content.roster.len()].robot.clone();
    let mut e = commands.spawn(fighter_bundle(
        slot,
        team,
        robot,
        spawn.position(),
        spawn.yaw,
    ));
    if slot == DUMMY {
        e.insert(bot);
    }
}

/// F8 / F9: the next character from the roster for the player / the dummy.
/// The fighter is replaced by a fresh one at its spawn point (the dummy keeps
/// its behaviour and recording).
fn switch_characters(
    mut commands: Commands,
    keys: Res<ButtonInput<KeyCode>>,
    content: Res<Content>,
    mut picks: ResMut<Picks>,
    fighters: Query<(Entity, &PlayerSlot, Option<&Bot>)>,
) {
    for (i, key) in [KeyCode::F8, KeyCode::F9].into_iter().enumerate() {
        if !keys.just_pressed(key) || content.roster.len() < 2 {
            continue;
        }
        let (slot, team) = SLOTS[i];
        picks.0[i] = (picks.0[i] + 1) % content.roster.len();
        let mut bot = Bot::default();
        for (e, s, b) in &fighters {
            if *s == slot {
                if let Some(b) = b {
                    bot = b.clone();
                }
                commands.entity(e).despawn();
            }
        }
        spawn_fighter(&mut commands, &content, i, slot, team, picks.0[i], bot);
    }
}

/// Practice commands. These act on sim data directly, which is fine for a
/// local practice session; a networked match would send them as commands.
fn hotkeys(
    keys: Res<ButtonInput<KeyCode>>,
    mut debug: ResMut<DebugDraw>,
    mut rules: ResMut<MatchRules>,
    mut bots: Query<&mut Bot>,
    mut fighters: Query<(
        &PlayerSlot,
        &mut Body,
        &mut FighterState,
        &mut Health,
        &mut ControlInput,
        &mut ComboTaken,
        &mut Meters,
        &Robot,
    )>,
    arena: Res<Arena>,
) {
    if keys.just_pressed(KeyCode::F1) {
        debug.hitboxes = !debug.hitboxes;
    }
    if keys.just_pressed(KeyCode::F2) {
        for mut bot in &mut bots {
            bot.mode = bot.mode.next();
            bot.cooldown = 0;
        }
    }
    if keys.just_pressed(KeyCode::F4) {
        rules.refill = !rules.refill;
    }
    if keys.just_pressed(KeyCode::F3) {
        for (slot, mut body, mut state, mut health, mut input, mut combo, mut meters, robot) in
            &mut fighters
        {
            let spawn = arena.0.spawn_for(slot.0 as usize);
            *body = Body::at(spawn.position(), spawn.yaw);
            *state = FighterState::Free;
            health.current = health.max;
            *input = ControlInput::default();
            *combo = ComboTaken::default();
            *meters = Meters::for_robot(&robot.0);
        }
    }
}

pub fn bot_mode_label(mode: BotMode) -> &'static str {
    mode.label()
}
