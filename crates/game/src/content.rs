//! Finds the `assets/` folder and loads content definitions from it.

use std::path::{Path, PathBuf};
use std::sync::Arc;

use bevy::prelude::*;
use sim::{AnimSetDef, ArenaDef, MatchRules, RobotDef};

#[derive(Resource, Clone)]
pub struct Content {
    pub robot: Arc<RobotDef>,
    pub arena: ArenaDef,
    pub rules: MatchRules,
    /// Absolute path of the `assets/` folder (also used by Bevy's asset server).
    pub assets_dir: PathBuf,
    /// The robot's animation set, if it names one (client only).
    pub anims: Option<Arc<AnimSetDef>>,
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
        let robot = RobotDef::load(&read("robots/striker.ron")?, &rules.archetypes)?;
        let anims = match &robot.animations {
            Some(path) => Some(Arc::new(
                AnimSetDef::from_ron(&read(path)?).map_err(|e| format!("{path}: {e}"))?,
            )),
            None => None,
        };
        Ok(Self {
            robot: Arc::new(robot),
            anims,
            arena: ArenaDef::from_ron(&read("arenas/practice_bay.ron")?)?,
            rules,
            assets_dir: dir.canonicalize().unwrap_or(dir.clone()),
        })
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
