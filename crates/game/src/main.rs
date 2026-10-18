//! The client: rendering, input devices, camera, HUD. Gameplay rules live
//! in the `sim` crate; this crate only feeds it input and draws its state.

// Bevy queries are routinely "complex types"; Bevy itself recommends this allow.
#![allow(clippy::type_complexity)]

mod arena_view;
mod camera;
mod content;
mod controls;
mod debug_draw;
mod fx;
mod hud;
mod practice;
mod robot_view;
mod training;

use bevy::prelude::*;
use bevy::window::WindowResolution;
use sim::{SimPlugin, SimSchedule, TICK_HZ};

fn main() {
    let content = content::Content::load().unwrap_or_else(|e| {
        eprintln!("Failed to load game content: {e}");
        std::process::exit(1);
    });

    App::new()
        .add_plugins(
            DefaultPlugins
                .set(AssetPlugin {
                    file_path: content.assets_dir.to_string_lossy().into_owned(),
                    ..default()
                })
                .set(WindowPlugin {
                    primary_window: Some(Window {
                        // Project folder name; pick a real working title before any release.
                        title: "omf-inspired - Practice".into(),
                        resolution: WindowResolution::new(1600, 900),
                        // Fullscreen by default; F11 toggles. Set OMF_WINDOWED=1 to start windowed.
                        mode: if std::env::var_os("OMF_WINDOWED").is_some() {
                            bevy::window::WindowMode::Windowed
                        } else {
                            bevy::window::WindowMode::BorderlessFullscreen(
                                bevy::window::MonitorSelection::Current,
                            )
                        },
                        ..default()
                    }),
                    ..default()
                }),
        )
        .insert_resource(content)
        .insert_resource(Time::<Fixed>::from_hz(TICK_HZ))
        .add_plugins(SimPlugin)
        .add_systems(FixedUpdate, run_sim)
        .add_plugins((
            controls::ControlsPlugin,
            camera::CameraPlugin,
            arena_view::ArenaViewPlugin,
            robot_view::RobotViewPlugin,
            fx::FxPlugin,
            debug_draw::DebugDrawPlugin,
            hud::HudPlugin,
            practice::PracticePlugin,
            training::TrainingPlugin,
        ))
        .run();
}

/// One fixed step of the game = one sim tick.
fn run_sim(world: &mut World) {
    world.run_schedule(SimSchedule);
}
