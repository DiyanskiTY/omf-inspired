# omf-inspired

A 3D arena fighter for 1v1 up to 5v5, seen from a raised camera behind your fighter. Aim with the mouse, fight with strings, launchers, guard, dodge and four skills. Inspired by One Must Fall: Battlegrounds and ArcheBlade, with our own fighters, moves, art and code. The name is a placeholder.

**Today:** matches in rounds from 1v1 to 5v5, you and bots against bots, and practice against up to nine of them. Two fighters, Striker and Vex, and four stages to choose from: Orbit, the Foundry, small and round with a pit and fire at its edge, and two plain grey ones, the small Practice Bay and Step Yard with a platform, a pit and stairs. Fight, stages and crowd can be heard, Orbit and the Foundry have music ("Demonic Overture" by [Tom Feldmann](https://tomfeldmann.itch.io), CC BY 4.0, and "GIGA METAL" by Loyalty Freak Music, both cut to go round), and how loud is set in the menu. No gamepad, no online play yet. What is proved and what is not: [docs/STATUS.md](docs/STATUS.md).

## Play (Windows)
Double-click `godot/play_3d.bat`. You need Rust and Godot 4.8, see [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md). The first start takes several minutes.

| | |
|---|---|
| move, aim | WASD, mouse |
| light, heavy | left button, right button (hold = power attack) |
| guard, dodge, jump | Ctrl, Shift, Space |
| skills | Q E R F (tap or hold) |
| menu: match or practice | M |
| help, move list | H, P |
| only in practice: | |
| how many bots, what they do | 0 to 9, F2 |
| reset, change fighter | F3, F8 |
| lock your health, the bots' health | L, B |
| skills without waiting | N |
| shock floor (panels and core) | K |

To try with Striker: L L L L. L R launches. L L Q, then Shift, left button in the air, E, R. Guard or dodge just before a hit lands to turn it around.

## How it is built
Godot draws the game and reads the keys. All rules are Rust code that runs without any screen, 60 steps a second, the same result every time. The numbers are in text files.

```
keys, mouse, bots -> crates/sim (rules) <- assets/*.ron (numbers)
                          |
                     godot/rust (bridge)
                          |
                     godot/ (picture, camera, HUD)
```

## Documents
| to know | read |
|---|---|
| what the game is and wants to be | [GDD](docs/GDD.md) |
| exact rules and numbers | [SPEC](docs/SPEC.md) |
| what each move looks like | [MOVES](docs/MOVES.md) |
| the look: colours, figures, effects | [ART](docs/ART.md) |
| what you hear and what it means | [SOUND](docs/SOUND.md) |
| our words for things | [GLOSSARY](GLOSSARY.md) |
| what works, what is next | [STATUS](docs/STATUS.md), [ROADMAP](docs/ROADMAP.md) |
| what was decided and why | [DECISIONS](docs/DECISIONS.md), [COMPATIBILITY](docs/COMPATIBILITY.md) |
| setup, checks, pictures, troubleshooting | [DEVELOPMENT](docs/DEVELOPMENT.md) |
| how the parts fit together | [ARCHITECTURE](docs/ARCHITECTURE.md), [BRIDGE](docs/BRIDGE.md) |
| every setting in the data files | [DATA](docs/DATA.md) |
| what Claude brings along | [CLAUDE.md](CLAUDE.md), [SKILLS](docs/SKILLS.md) |
| sources and licences | [ASSETS](docs/ASSETS.md) |

Older documents, kept for reference: [the Bevy client](crates/game/README.md), [its models](docs/asset-contract.md), [measurements from recordings](docs/reference-notes.md), [Bevy 0.19 notes](docs/engine-reference/bevy-0.19.md), [first additions list](docs/MODERNIZATION.md), [handover before the 3D decision](handover/HANDOVER.md).
