//! Practice HUD (ArcheBlade-style layout): player armor + health bottom
//! left, skills + stamina bottom right, enemy bars top right, crosshair,
//! combo counter, settings and controls help.

use bevy::prelude::*;
use sim::bot::Bot;
use sim::{
    CombatNote, Health, HitLanded, MatchRules, Meters, NoteKind, PerfectCancel, PlayerSlot, Robot,
};

use crate::content::Content;
use crate::controls::{LocalPlayer, MouseCaptured};
use crate::debug_draw::DebugDraw;
use crate::practice::{DUMMY, PLAYER, Picks, bot_mode_label};

pub struct HudPlugin;

impl Plugin for HudPlugin {
    fn build(&self, app: &mut App) {
        app.init_resource::<ComboDisplay>()
            .add_systems(Startup, spawn_hud)
            .add_systems(
                Update,
                (
                    update_bars,
                    update_meters,
                    update_skills,
                    track_combo,
                    update_texts,
                    toggle_help,
                    help_text.run_if(resource_changed::<Picks>),
                ),
            );
    }
}

#[derive(Component)]
struct HealthFill(PlayerSlot);

#[derive(Component)]
struct HealthTrail {
    slot: PlayerSlot,
    shown: f32,
}

#[derive(Component)]
struct HealthLabel(PlayerSlot);

#[derive(Component)]
struct StaminaFill;

/// Fill of an armor bar for a fighter.
#[derive(Component)]
struct ArmorFill(PlayerSlot);

/// Skill slot box (index 0..4 = Q, E, R, F).
#[derive(Component)]
struct SkillSlot(usize);

#[derive(Component)]
struct SkillText(usize, &'static str);

#[derive(Component)]
struct ComboText;

#[derive(Component)]
struct SettingsText;

#[derive(Component)]
struct HelpPanel;

#[derive(Resource, Default)]
struct ComboDisplay {
    hits: u16,
    damage: i32,
    last_damage: i32,
    last_note: &'static str,
    age: f32,
    perfect_age: f32,
}

/// Controls help shared by every character; the character's own lines come
/// from the roster (`assets/robots/roster.ron`).
const HELP: &str = "\
MOVE / AIM    WASD + mouse (Esc frees the mouse, click to capture, F11 fullscreen)
JUMP          Space
GUARD         Ctrl (hold)  blocks from the front, costs stamina
DODGE         Shift        roll; after a launch: dash up after them (pursuit)
TIMING        press the next attack right as a hit lands = PERFECT (faster follow-up)
DEFENCE       guard right before a hit = PARRY   dodge right before a hit = PERFECT DODGE
              Ctrl while being comboed (3+ hits, 50 stamina) = BREAK OUT
              Shift as you hit the floor after a launch = TECH ROLL
OFFENCE       hit their startup = COUNTER   Shift after a hit lands = dodge-cancel
              Space after a hit lands = jump-cancel   same move twice in a combo = less damage
              knock them into a wall / spike them with air attacks = BOUNCE (combo goes on)

F1 hitboxes   F2 dummy   F3 reset   F4 refill   F5 record   F6 replay   F7 trials
F8 your character   F9 dummy's character   H help";

const STAMINA_COLOR: Color = Color::srgb(0.95, 0.85, 0.25);
const ARMOR_COLOR: Color = Color::srgb(0.25, 0.6, 1.0);

fn spawn_hud(mut commands: Commands) {
    let font = |size: f32| TextFont::from_font_size(size);

    // Enemy (dummy): top right.
    commands
        .spawn(Node {
            position_type: PositionType::Absolute,
            top: px(18),
            right: px(24),
            width: percent(36),
            ..default()
        })
        .with_children(|p| {
            health_block(p, DUMMY, true, 18.0, 6.0, Color::srgb(1.0, 0.4, 0.2));
        });

    // Player: bottom left — blue armor above green health.
    commands
        .spawn(Node {
            position_type: PositionType::Absolute,
            bottom: px(22),
            left: px(24),
            width: percent(32),
            ..default()
        })
        .with_children(|p| {
            health_block(p, PLAYER, false, 24.0, 12.0, Color::srgb(0.2, 0.85, 0.3));
        });

    // Bottom right: the 4 skills on top of the yellow stamina bar.
    commands
        .spawn(Node {
            position_type: PositionType::Absolute,
            bottom: px(22),
            right: px(24),
            width: percent(30),
            flex_direction: FlexDirection::Column,
            align_items: AlignItems::FlexEnd,
            row_gap: px(8),
            ..default()
        })
        .with_children(|col| {
            col.spawn(Node {
                column_gap: px(8),
                ..default()
            })
            .with_children(|row| {
                for (i, key) in ["Q", "E", "R", "F"].into_iter().enumerate() {
                    row.spawn((
                        SkillSlot(i),
                        Node {
                            width: px(56),
                            height: px(56),
                            border: UiRect::all(px(2)),
                            justify_content: JustifyContent::Center,
                            align_items: AlignItems::Center,
                            ..default()
                        },
                        BackgroundColor(Color::srgba(0.05, 0.06, 0.09, 0.7)),
                        BorderColor::all(Color::srgba(0.6, 0.65, 0.75, 0.6)),
                    ))
                    .with_children(|slot| {
                        slot.spawn((
                            SkillText(i, key),
                            Text::new(key),
                            font(16.0),
                            TextColor(Color::srgba(0.7, 0.75, 0.85, 0.6)),
                        ));
                    });
                }
            });
            col.spawn((
                Node {
                    width: percent(100),
                    height: px(18),
                    border: UiRect::all(px(2)),
                    ..default()
                },
                BackgroundColor(Color::srgba(0.0, 0.0, 0.0, 0.6)),
                BorderColor::all(Color::srgb(0.6, 0.6, 0.65)),
            ))
            .with_children(|bar| {
                bar.spawn((
                    Node {
                        width: percent(100),
                        height: percent(100),
                        ..default()
                    },
                    BackgroundColor(STAMINA_COLOR),
                    StaminaFill,
                ));
            });
        });

    // Crosshair at screen centre.
    commands
        .spawn(Node {
            position_type: PositionType::Absolute,
            width: percent(100),
            height: percent(100),
            justify_content: JustifyContent::Center,
            align_items: AlignItems::Center,
            ..default()
        })
        .with_children(|c| {
            c.spawn((
                Node {
                    width: px(16),
                    height: px(16),
                    border: UiRect::all(px(2)),
                    border_radius: BorderRadius::MAX,
                    ..default()
                },
                BorderColor::all(Color::srgba(1.0, 1.0, 1.0, 0.75)),
            ));
        });

    // Combo counter, right of centre.
    commands.spawn((
        Node {
            position_type: PositionType::Absolute,
            top: percent(28),
            right: percent(12),
            ..default()
        },
        Text::new(""),
        font(34.0),
        TextColor(Color::srgb(1.0, 0.85, 0.3)),
        TextLayout::justify(Justify::Right),
        ComboText,
    ));

    // Practice settings, top right under the dummy bar.
    commands.spawn((
        Node {
            position_type: PositionType::Absolute,
            top: px(74),
            right: px(24),
            ..default()
        },
        Text::new(""),
        font(15.0),
        TextColor(Color::srgb(0.75, 0.8, 0.9)),
        TextLayout::justify(Justify::Right),
        SettingsText,
    ));

    // Controls help, bottom left.
    commands.spawn((
        Node {
            position_type: PositionType::Absolute,
            top: px(18),
            left: px(24),
            padding: UiRect::all(px(10)),
            ..default()
        },
        BackgroundColor(Color::srgba(0.0, 0.0, 0.0, 0.45)),
        Text::new(""),
        font(13.0),
        TextColor(Color::srgb(0.8, 0.82, 0.88)),
        HelpPanel,
    ));
}

/// Name label, armor bar and health bar (with damage trail) for one fighter.
fn health_block(
    p: &mut ChildSpawnerCommands,
    slot: PlayerSlot,
    align_end: bool,
    health_h: f32,
    armor_h: f32,
    health_color: Color,
) {
    p.spawn(Node {
        width: percent(100),
        flex_direction: FlexDirection::Column,
        align_items: if align_end {
            AlignItems::FlexEnd
        } else {
            AlignItems::FlexStart
        },
        row_gap: px(4),
        ..default()
    })
    .with_children(|col| {
        col.spawn((
            Text::new(""),
            TextFont::from_font_size(18.0),
            TextColor(Color::srgb(0.9, 0.92, 1.0)),
            HealthLabel(slot),
        ));
        let side = move |mut n: Node| {
            n.position_type = PositionType::Absolute;
            n.top = px(0);
            n.bottom = px(0);
            if align_end {
                n.right = px(0);
            } else {
                n.left = px(0);
            }
            n
        };
        // Armor (blue) above health.
        col.spawn((
            Node {
                width: percent(100),
                height: px(armor_h),
                ..default()
            },
            BackgroundColor(Color::srgba(0.0, 0.0, 0.0, 0.55)),
        ))
        .with_children(|bar| {
            bar.spawn((
                side(Node {
                    width: percent(100),
                    ..default()
                }),
                BackgroundColor(ARMOR_COLOR),
                ArmorFill(slot),
            ));
        });
        col.spawn((
            Node {
                width: percent(100),
                height: px(health_h),
                border: UiRect::all(px(2)),
                ..default()
            },
            BackgroundColor(Color::srgba(0.0, 0.0, 0.0, 0.6)),
            BorderColor::all(Color::srgb(0.6, 0.6, 0.65)),
        ))
        .with_children(|bar| {
            bar.spawn((
                side(Node {
                    width: percent(100),
                    ..default()
                }),
                BackgroundColor(Color::srgb(1.0, 0.95, 0.85)),
                HealthTrail { slot, shown: 1.0 },
            ));
            bar.spawn((
                side(Node {
                    width: percent(100),
                    ..default()
                }),
                BackgroundColor(health_color),
                HealthFill(slot),
            ));
        });
    });
}

fn update_bars(
    fighters: Query<(&PlayerSlot, &Health, &Robot)>,
    mut fills: Query<(&HealthFill, &mut Node), Without<HealthTrail>>,
    mut trails: Query<(&mut HealthTrail, &mut Node), Without<HealthFill>>,
    mut labels: Query<(&HealthLabel, &mut Text)>,
    local: Res<LocalPlayer>,
    time: Res<Time>,
) {
    let frac = |slot: PlayerSlot| {
        fighters
            .iter()
            .find(|(s, _, _)| **s == slot)
            .map(|(_, h, _)| h.current as f32 / h.max.max(1) as f32)
    };
    for (fill, mut node) in &mut fills {
        if let Some(f) = frac(fill.0) {
            node.width = percent(f * 100.0);
        }
    }
    for (mut trail, mut node) in &mut trails {
        if let Some(f) = frac(trail.slot) {
            // The white trail lags behind so you can read how much a combo did.
            trail.shown = if f > trail.shown {
                f
            } else {
                trail.shown + (f - trail.shown) * (1.0 - (-3.0 * time.delta_secs()).exp())
            };
            node.width = percent(trail.shown * 100.0);
        }
    }
    for (label, mut text) in &mut labels {
        if let Some((_, h, robot)) = fighters.iter().find(|(s, _, _)| **s == label.0) {
            let who = if label.0 == local.0 { "YOU" } else { "DUMMY" };
            text.0 = format!("{who} - {}   {}/{}", robot.0.name, h.current, h.max);
        }
    }
}

fn update_meters(
    fighters: Query<(&PlayerSlot, &Meters)>,
    local: Res<LocalPlayer>,
    mut stamina: Query<&mut Node, (With<StaminaFill>, Without<ArmorFill>)>,
    mut armor: Query<(&ArmorFill, &mut Node), Without<StaminaFill>>,
) {
    for (fill, mut node) in &mut armor {
        if let Some((_, m)) = fighters.iter().find(|(s, _)| **s == fill.0) {
            node.width = percent(m.armor / m.max_armor.max(1.0) * 100.0);
        }
    }
    let Some((_, m)) = fighters.iter().find(|(s, _)| **s == local.0) else {
        return;
    };
    for mut node in &mut stamina {
        node.width = percent(m.stamina / m.max_stamina.max(1.0) * 100.0);
    }
}

fn update_skills(
    fighters: Query<(&PlayerSlot, &Meters, &Robot)>,
    local: Res<LocalPlayer>,
    mut slots: Query<(&SkillSlot, &mut BorderColor, &mut BackgroundColor)>,
    mut texts: Query<(&SkillText, &mut Text, &mut TextColor)>,
) {
    let Some((_, m, robot)) = fighters.iter().find(|(s, _, _)| **s == local.0) else {
        return;
    };
    let has = |i: usize| {
        robot
            .0
            .moves
            .iter()
            .any(|mv| mv.input.skill_index() == Some(i))
    };
    for (slot, mut border, mut bg) in &mut slots {
        let ready = has(slot.0) && m.cooldowns[slot.0] == 0;
        *border = BorderColor::all(if ready {
            Color::srgb(1.0, 0.75, 0.3)
        } else {
            Color::srgba(0.6, 0.65, 0.75, 0.6)
        });
        bg.0 = if has(slot.0) && !ready {
            Color::srgba(0.0, 0.0, 0.0, 0.85)
        } else {
            Color::srgba(0.05, 0.06, 0.09, 0.7)
        };
    }
    // During overdrive the finisher's slot shows the time left, in red.
    let finisher = (m.overdrive > 0)
        .then(|| {
            robot
                .0
                .moves
                .iter()
                .find(|mv| mv.overdrive_finisher)
                .and_then(|mv| mv.input.skill_index())
        })
        .flatten();
    for (t, mut text, mut color) in &mut texts {
        let cd = m.cooldowns[t.0];
        if finisher == Some(t.0) {
            text.0 = format!("{} {:.0}", t.1, (m.overdrive as f32 / 60.0).ceil());
            color.0 = Color::srgb(1.0, 0.35, 0.3);
            continue;
        }
        text.0 = if cd > 0 {
            format!("{:.0}", (cd as f32 / 60.0).ceil())
        } else {
            t.1.to_string()
        };
        color.0 = if has(t.0) {
            Color::srgb(1.0, 0.95, 0.85)
        } else {
            Color::srgba(0.7, 0.75, 0.85, 0.5)
        };
    }
}

fn track_combo(
    mut hits: MessageReader<HitLanded>,
    mut notes: MessageReader<CombatNote>,
    mut perfects: MessageReader<PerfectCancel>,
    local: Res<LocalPlayer>,
    mut combo: ResMut<ComboDisplay>,
    time: Res<Time>,
) {
    combo.age += time.delta_secs();
    combo.perfect_age += time.delta_secs();
    if perfects.read().any(|p| p.slot == local.0) {
        combo.perfect_age = 0.0;
        combo.last_note = "PERFECT";
        combo.age = 0.0;
    }
    for hit in hits.read() {
        if hit.attacker == local.0 {
            combo.hits = hit.combo_hits;
            combo.damage = hit.combo_damage;
            combo.last_damage = hit.damage;
            combo.last_note = if hit.parried {
                "PARRIED"
            } else if hit.counter {
                "COUNTER"
            } else if hit.combo_end {
                "COMBO END"
            } else if hit.guard_broken {
                "GUARD BREAK"
            } else if hit.blocked {
                "BLOCKED"
            } else if hit.from_behind {
                "BACK HIT"
            } else if hit.armored {
                "ARMOURED"
            } else if combo.perfect_age < 0.4 {
                "PERFECT"
            } else {
                ""
            };
            combo.age = 0.0;
        }
    }
    for n in notes.read() {
        let mine = n.slot == local.0;
        let text = match (n.kind, mine) {
            (NoteKind::Parry, true) => "PARRY!",
            (NoteKind::PerfectDodge, true) => "PERFECT DODGE",
            (NoteKind::Burst, true) => "BREAK OUT!",
            (NoteKind::Burst, false) => "THEY BROKE OUT",
            (NoteKind::Tech, false) => "TECH ROLL",
            (NoteKind::WallBounce, false) => "WALL BOUNCE",
            (NoteKind::GroundBounce, false) => "GROUND BOUNCE",
            _ => continue,
        };
        combo.last_note = text;
        combo.age = 0.0;
    }
}

#[allow(clippy::too_many_arguments)] // Bevy system parameters
fn update_texts(
    combo: Res<ComboDisplay>,
    mut combo_text: Query<(&mut Text, &mut TextColor), (With<ComboText>, Without<SettingsText>)>,
    mut settings_text: Query<&mut Text, (With<SettingsText>, Without<ComboText>)>,
    bots: Query<&Bot>,
    rules: Res<MatchRules>,
    debug: Res<DebugDraw>,
    captured: Res<MouseCaptured>,
    fighters: Query<(&PlayerSlot, &Robot)>,
) {
    if let Ok((mut text, mut color)) = combo_text.single_mut() {
        let visible = combo.age < 2.0 && (combo.hits > 0 || !combo.last_note.is_empty());
        let note = if combo.last_note.is_empty() {
            String::new()
        } else {
            format!("{}\n", combo.last_note)
        };
        text.0 = if !visible {
            String::new()
        } else if combo.last_note == "BLOCKED" {
            note
        } else if combo.hits > 1 {
            format!("{note}{} HITS\n{} damage", combo.hits, combo.damage)
        } else {
            format!("{note}{} damage", combo.last_damage)
        };
        let fade = (1.0 - (combo.age - 1.2).max(0.0) / 0.8).clamp(0.0, 1.0);
        color.0 = Color::srgba(1.0, 0.85, 0.3, fade);
    }
    if let Ok(mut text) = settings_text.single_mut() {
        let mode = bots
            .iter()
            .next()
            .map(|b| bot_mode_label(b.mode))
            .unwrap_or("-");
        let on = |b: bool| if b { "on" } else { "off" };
        let name = |slot: PlayerSlot| {
            fighters
                .iter()
                .find(|(s, _)| **s == slot)
                .map_or("-", |(_, r)| r.0.name.as_str())
        };
        text.0 = format!(
            "PRACTICE\nYou: {}  [F8]\nDummy fighter: {}  [F9]\nDummy: {mode}  [F2]\nRefill: {}  [F4]\nHitboxes: {}  [F1]\nReset  [F3]\nRecord / replay  [F5 / F6]\nCombo trials  [F7]{}",
            name(PLAYER),
            name(DUMMY),
            on(rules.refill),
            on(debug.hitboxes),
            if captured.0 {
                ""
            } else {
                "\n\nClick the window to capture the mouse"
            }
        );
    }
}

/// The player's character's moves, then the shared controls.
fn help_text(
    content: Res<Content>,
    picks: Res<Picks>,
    mut help: Query<&mut Text, With<HelpPanel>>,
) {
    let character = &content.roster[picks.0[0] % content.roster.len()];
    for mut text in &mut help {
        text.0 = format!("{}\n{HELP}", character.help);
    }
}

fn toggle_help(keys: Res<ButtonInput<KeyCode>>, mut help: Query<&mut Visibility, With<HelpPanel>>) {
    if keys.just_pressed(KeyCode::KeyH) {
        for mut v in &mut help {
            *v = match *v {
                Visibility::Hidden => Visibility::Inherited,
                _ => Visibility::Hidden,
            };
        }
    }
}
