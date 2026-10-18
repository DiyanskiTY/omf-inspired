//! Practice mode: the local player and one training dummy in one arena.
//! F1 hitboxes, F2 dummy behaviour, F3 reset positions, F4 refill health/stamina/armor.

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
        app.add_systems(Startup, setup_match)
            .add_systems(Update, hotkeys);
    }
}

pub const PLAYER: PlayerSlot = PlayerSlot(0);
pub const DUMMY: PlayerSlot = PlayerSlot(1);

fn setup_match(mut commands: Commands, content: Res<Content>) {
    commands.insert_resource(Arena(content.arena.clone()));
    let rules = content.rules.clone();
    commands.insert_resource(rules.clone());
    for (i, (slot, team)) in [(PLAYER, Team(0)), (DUMMY, Team(1))]
        .into_iter()
        .enumerate()
    {
        let spawn = content.arena.spawn_for(i);
        let mut e = commands.spawn(fighter_bundle(
            slot,
            team,
            content.robot.clone(),
            spawn.position(),
            spawn.yaw,
        ));
        if slot == DUMMY {
            e.insert(Bot::default());
        }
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
