//! Finds the `assets/` folder and loads content definitions from it.

use std::path::{Path, PathBuf};
use std::sync::Arc;

use bevy::prelude::*;
use sim::{AnimSetDef, ArenaDef, MatchRules, RobotDef, RosterDef, TrialDef};

#[derive(Resource, Clone)]
pub struct Content {
    /// Playable characters, in roster order (`robots/roster.ron`).
    pub roster: Vec<Character>,
    pub arena: ArenaDef,
    pub rules: MatchRules,
    /// Absolute path of the `assets/` folder (also used by Bevy's asset server).
    pub assets_dir: PathBuf,
}

/// One playable character and its client-side extras.
#[derive(Clone)]
pub struct Character {
    pub robot: Arc<RobotDef>,
    /// The robot's animation set, if it names one.
    pub anims: Option<Arc<AnimSetDef>>,
    pub trials: Vec<TrialDef>,
    /// The character's lines of the controls help.
    pub help: String,
}

impl Content {
    pub fn load() -> Result<Self, String> {
        let dir = assets_dir().ok_or_else(|| {
            "could not find the assets folder (set OMF_ASSETS to its path)".to_string()
        })?;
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
            let anims = match &robot.animations {
                Some(path) => Some(Arc::new(
                    AnimSetDef::from_ron(&read(path)?).map_err(|e| format!("{path}: {e}"))?,
                )),
                None => None,
            };
            // Trials are optional: a broken file only costs the trials.
            let trials = match &entry.trials {
                Some(path) => read(path)
                    .and_then(|t| TrialDef::list_from_ron(&t))
                    .unwrap_or_else(|e| {
                        warn!("no combo trials ({path}): {e}");
                        Vec::new()
                    }),
                None => Vec::new(),
            };
            roster.push(Character {
                robot: Arc::new(robot),
                anims,
                trials,
                help: entry.help.clone(),
            });
        }
        Ok(Self {
            roster,
            arena: ArenaDef::from_ron(&read("arenas/practice_bay.ron")?)?,
            rules,
            assets_dir: dir.canonicalize().unwrap_or(dir.clone()),
        })
    }
}

impl Content {
    /// The roster entry for a robot id (the first one if it is unknown).
    pub fn character(&self, robot_id: &str) -> &Character {
        self.roster
            .iter()
            .find(|c| c.robot.id == robot_id)
            .unwrap_or(&self.roster[0])
    }
}

fn assets_dir() -> Option<PathBuf> {
    let mut candidates: Vec<PathBuf> = Vec::new();
    if let Ok(p) = std::env::var("OMF_ASSETS") {
        candidates.push(p.into());
    }
    candidates.push("assets".into());
    if let Ok(exe) = std::env::current_exe()
        && let Some(dir) = exe.parent()
    {
        candidates.push(dir.join("assets"));
    }
    candidates.push(Path::new(env!("CARGO_MANIFEST_DIR")).join("../../assets"));
    candidates.into_iter().find(|p| p.join("robots").is_dir())
}
