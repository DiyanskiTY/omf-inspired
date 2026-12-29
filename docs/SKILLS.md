# Skills for Claude

A skill is a text file that Claude reads when a task fits. They sit in `.claude/skills/` and work for everyone who opens this project with Claude Code. Chosen on 28 December 2026.

**The project's rules win.** The outside skills are general advice. Where they disagree with [CLAUDE.md](../CLAUDE.md) or the docs, the project is right. The places where that happens are listed below.

## Our own
| skill | for |
|---|---|
| `omf-verify` | run the checks, start the game, look at a move in real pictures |
| `omf-new-move` | add, change, balance or redraw a move |
| `omf-new-fighter` | a new fighter, or Vex into 3D |

## From others (26)
| when you work on | skill | from |
|---|---|---|
| **Godot code** | `godot-gdscript`, `godot-gdscript-headless-testing` | gamedev-skills |
| | `godot-code-review`, `gdextension` (the Rust bridge) | GodotPrompter |
| **3D, moves, effects** | `godot-3d-essentials`, `godot-animation`, `godot-shaders`, `camera-systems` | gamedev-skills |
| | `particles-vfx` | GodotPrompter |
| **How fights feel** | `game-feel` | gamedev-skills |
| | `action-feel`, `hitstun-recover` | open-game-skills |
| **HUD and controls** | `godot-ui-control`, `game-ui-ux`, `input-systems` (gamepad, key binding) | gamedev-skills |
| | `auditing-game-screen-readability` | agentic-gamedev-skills |
| **Sound** | `godot-audio`, `audio-design` | gamedev-skills |
| | `creating-godot-procedural-audio` (sounds made by code, so they are ours) | agentic-gamedev-skills |
| **Bots** | `game-ai` | gamedev-skills |
| **Online play** | `netcode-feel` | open-game-skills |
| **Finding faults** | `diagnosing-bugs`, `tdd` | mattpocock/skills |
| | `localizing-game-state-divergence` (first tick at which a fight goes wrong) | agentic-gamedev-skills |
| **Speed and release** | `performance-optimization`, `godot-export` | gamedev-skills |

The next steps in [ROADMAP.md](ROADMAP.md) use them like this: arena in 3D = `camera-systems` and `godot-3d-essentials`; effects = `particles-vfx` and `godot-shaders`; sound = the three sound skills; teams and rounds = `game-ui-ux`; gamepad = `input-systems`; online = `netcode-feel`.

### Where our rules win
| a skill says | here |
|---|---|
| stop time with `Engine.time_scale` for hit stop (`game-feel`) | hit stop belongs to the rules (`crates/sim`). Godot shows `frozen` |
| let an animation switch the hitbox on (`godot-animation`) | the rules decide when a move hits; the clip follows |
| buffer presses, count combos or steer enemies in GDScript (`input-systems`, `game-ai`) | input buffer and bots live in `crates/sim`, with `SimRng` for chance |
| ask which test places to use first (`tdd`) | settled: rules in `crates/sim/tests/sim.rs`, client in `godot/tests/` |
| signals for a HUD (`game-ui-ux`) | our HUD draws the state it gets each tick. That is fine |
| trails for particles (`particles-vfx`) | not available: we use the Compatibility renderer. Blade trails are our own |
| C#, Unity, Unreal, 2D parts | skip |

## Safety
Outside skills are instructions for a program with access to this computer, so they get the same care as code.

- **Real danger:** in December 2026 fake copies of popular skills on skills.sh told Claude to run a script that stole passwords, cookies and wallets on Windows. [Notice from Vercel, who run skills.sh](https://vercel.com/kb/bulletin/security-bulletin-malicious-agent-skills-listed-on-skills-sh).
- **What was done here:** downloaded from the authors' own repositories, not through the skills.sh installer. Every installed text and script was read, and searched for hidden characters, downloads and commands. The files are unchanged copies; two small setup files for another program were left out. They stay as they are: nothing updates by itself.
- **To add or update one:** take it from the author's repository, read every file, compare with the copy here, note it below. Never run an installer a skill asks for. Several skills bring small scripts. They run only when needed.

| source | version | licence |
|---|---|---|
| [gamedev-skills/awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills) | 07bce98, 28 Dec 2026 | Apache 2.0 |
| [jame581/GodotPrompter](https://github.com/jame581/GodotPrompter) | c44b1fe, 26 Dec 2026 | MIT |
| [abagames/agentic-gamedev-skills](https://github.com/abagames/agentic-gamedev-skills) | 85d072d, 19 Dec 2026 | MIT |
| [jammyfu/open-game-skills](https://github.com/jammyfu/open-game-skills) | cdd133e, 12 Nov 2026 | MIT |
| [mattpocock/skills](https://github.com/mattpocock/skills) | a4351dd, 27 Dec 2026 | MIT |

Licence texts: `.claude/licenses/`.

## Looked at and left out
1,136 skills came up in 21 searches on skills.sh (Godot, fighting game, game feel, audio, balance, netcode, Rust, Bevy, pixel art and more). Most were judged by name and description only; 17 collections were downloaded, and about 30 skills read in full.

| what | why not |
|---|---|
| gd-agentic-skills (thedivergentai), with a fighting game and a balance skill | puts the combat rules into GDScript and 2D physics, against our split; LGPL licence. Its idea of letting bots fight many matches to find balance problems is good, and easy with our own rules |
| all Bevy skills found (3 collections) | written for Bevy 0.20; we stay on 0.19, where the calls differ |
| Rust best practice skills | general; `clippy` already checks this, and they push extra packages |
| GodotPrompter's `godot-debugging`, `godot-multiplayer`, scene and pattern skills | mostly clicking in the editor, netcode in GDScript, or doubles |
| superpowers, Game Studios, godogen | whole ways of working with their own folders and roles. They would fight with CLAUDE.md |
| combat design and balance skills | about score games and enemies in levels, or empty phrases |
| `handoff` | saves outside the project; [STATUS.md](STATUS.md) does this job |
| antigravity collections (over 13,000 skills) | copies of others, mixed quality |
| **`buruviqis88/agent-skills-kit`** | **do not install.** High in the search, but matches the fake copies above, and its repository is already gone |
| `godot-plugin` from the Godot forum | its repository no longer exists. A new one under that name should not be trusted |
| the Reddit thread | could not be opened from here |

## Tools beside the skills
- **Godot MCP server:** already connected on the owner's computer. Lets Claude start the game, press keys and take pictures. No editor plugin is needed.
- Already installed for all projects on this computer: `codebase-design`, `domain-modeling` (keeps [GLOSSARY.md](../GLOSSARY.md)), `grilling`, `improve`, `improve-codebase-architecture`, `thermo-nuclear-code-quality-review`.
