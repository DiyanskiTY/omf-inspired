# Skills for Claude

A skill is a text file that Claude reads when a task fits. They sit in `.claude/skills/` and work for everyone who opens this project with Claude Code. Chosen on 28 December 2026; `level-design` and our `omf-new-arena` came on 31 December, `evaluating-gameplay-balance`, `audio-feel`, `ai-behavior-trees-utility-ai` and our `omf-new-mode` and `omf-sound` on 1 January 2027, for what comes after the stages.

**The project's rules win.** The outside skills are general advice. Where they disagree with [CLAUDE.md](../CLAUDE.md) or the docs, the project is right. The places where that happens are listed below.

## Our own
| skill | for |
|---|---|
| `omf-verify` | run the checks, start the game, look at a move in real pictures |
| `omf-new-move` | add, change, balance or redraw a move |
| `omf-new-fighter` | a new fighter, or Vex into 3D |
| `omf-new-arena` | a new arena, or another shape, size, hazard or look for one (finished with the Foundry, #106) |
| `omf-new-mode` | a new game mode, or another way to win (not used yet) |
| `omf-sound` | sounds and music: where they start, how they are tested, when the owner listens (not used yet) |

## From others (30)
| when you work on | skill | from |
|---|---|---|
| **Godot code** | `godot-gdscript`, `godot-gdscript-headless-testing` | gamedev-skills |
| | `godot-code-review`, `gdextension` (the Rust bridge) | GodotPrompter |
| **3D, moves, effects** | `godot-3d-essentials`, `godot-animation`, `godot-shaders`, `camera-systems` | gamedev-skills |
| | `particles-vfx` | GodotPrompter |
| **Arenas** | `level-design` | gamedev-skills |
| **How fights feel** | `game-feel` | gamedev-skills |
| | `action-feel`, `hitstun-recover` | open-game-skills |
| **HUD and controls** | `godot-ui-control`, `game-ui-ux`, `input-systems` (gamepad, key binding) | gamedev-skills |
| | `auditing-game-screen-readability` | agentic-gamedev-skills |
| **Sound** | `godot-audio`, `audio-design` | gamedev-skills |
| | `creating-godot-procedural-audio` (sounds made by code, so they are ours) | agentic-gamedev-skills |
| | `audio-feel` (which event gets which sound, layers of a blow, how many at once) | open-game-skills |
| **Bots** | `game-ai`, `ai-behavior-trees-utility-ai` (a bot that weighs two goals, such as the zone and an enemy, without dithering) | gamedev-skills |
| **Is a mode or fighter fair** | `evaluating-gameplay-balance` (bots with human limits, bots that ignore the goal, when a difference is only chance) | agentic-gamedev-skills |
| **Online play** | `netcode-feel` | open-game-skills |
| **Finding faults** | `diagnosing-bugs`, `tdd` | mattpocock/skills |
| | `localizing-game-state-divergence` (first tick at which a fight goes wrong) | agentic-gamedev-skills |
| **Speed and release** | `performance-optimization`, `godot-export` | gamedev-skills |

The next steps in [ROADMAP.md](ROADMAP.md) use them like this: arenas = `omf-new-arena`, `camera-systems` and `godot-3d-essentials`; effects = `particles-vfx` and `godot-shaders`; sound = `omf-sound` and the four sound skills; another mode = `omf-new-mode`, `ai-behavior-trees-utility-ai`, `evaluating-gameplay-balance` and `game-ui-ux`; a tank = `omf-new-fighter`; gamepad = `input-systems`; online = `netcode-feel`.

### Where our rules win
| a skill says | here |
|---|---|
| stop time with `Engine.time_scale` for hit stop (`game-feel`) | hit stop belongs to the rules (`crates/sim`). Godot shows `frozen` |
| let an animation switch the hitbox on (`godot-animation`) | the rules decide when a move hits; the clip follows |
| buffer presses, count combos or steer enemies in GDScript (`input-systems`, `game-ai`) | input buffer and bots live in `crates/sim`, with `SimRng` for chance |
| ask which test places to use first (`tdd`) | settled: rules in `crates/sim/tests/sim.rs`, client in `godot/tests/` |
| a tree of nodes in C# with a blackboard (`ai-behavior-trees-utility-ai`) | our bots are one Rust function that thinks every tick (`crates/sim/src/bot.rs`). Useful are scores from 0 to 1, a small bonus for what the bot is already doing, and a 0 that rules something out |
| signals for a HUD (`game-ui-ux`) | our HUD draws the state it gets each tick. That is fine |
| trails for particles (`particles-vfx`) | not available: we use the Compatibility renderer. Blade trails are our own |
| keys, gates, room graphs and a tension curve (`level-design`) | skip: an arena is one place for one fight. Useful are measuring the jump, building in grey first and landmarks |
| CSG boxes with collision for the grey version (`level-design`) | walls and floor are rules (`crates/sim/src/ground.rs`); Godot only draws them |
| score, survival time and a ratio between clever and dull play (`evaluating-gameplay-balance`) | made for small score games. Useful are bots with human limits, bots that ignore the goal, and pairs of runs with the same seed. What runs the fights is there already: `crates/sim/tests` |
| a `SOUND_DESIGN.md` in the game folder (`creating-godot-procedural-audio`), the skills `audio-buses` and `asset-runtime` (`audio-feel`) | `docs/SOUND.md` once there is sound; buses are in `godot-audio` and `audio-design` |
| C#, Unity, Unreal, 2D parts | skip |

## Safety
Outside skills are instructions for a program with access to this computer, so they get the same care as code.

- **Real danger:** in December 2026 fake copies of popular skills on skills.sh told Claude to run a script that stole passwords, cookies and wallets on Windows. [Notice from Vercel, who run skills.sh](https://vercel.com/kb/bulletin/security-bulletin-malicious-agent-skills-listed-on-skills-sh).
- **What was done here:** downloaded from the authors' own repositories, not through the skills.sh installer. Every installed text and script was read, and searched for hidden characters, downloads and commands. The files are unchanged copies; two small setup files for another program were left out. They stay as they are: nothing updates by itself.
- **To add or update one:** take it from the author's repository, read every file, compare with the copy here, note it below. Never run an installer a skill asks for. Several skills bring small scripts. They run only when needed.

| source | version | licence |
|---|---|---|
| [gamedev-skills/awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills) | 07bce98, 28 Dec 2026; `level-design` and `ai-behavior-trees-utility-ai` 1963ef1, 31 Dec 2026 | Apache 2.0 |
| [jame581/GodotPrompter](https://github.com/jame581/GodotPrompter) | c44b1fe, 26 Dec 2026 | MIT |
| [abagames/agentic-gamedev-skills](https://github.com/abagames/agentic-gamedev-skills) | 85d072d, 19 Dec 2026; `evaluating-gameplay-balance` 2c1ea34, 31 Dec 2026 | MIT |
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
| combat design and balance skills, but for the one above | about score games and enemies in levels, or empty phrases |
| `fighting-design`, `throw-tech`, `hyper-armor`, `balance-design`, `group-tactics`, `squad-tactics`, `target-priority` from open-game-skills (1 Jan, read in full) | a page of general rules each that ours already keep. `throw-tech` is worth another look if the tank gets a grab |
| `gating-intent-legibility` (1 Jan, only its main file read) | tests with many separate helpers whether a stranger can tell from pictures what to do. Worth another look before strangers play; until then the owner sees it faster |
| `spawn-wave`, `game-state-flow`, `hud-feedback`, `hazard-volume` from open-game-skills (1 Jan, read in full) | a page of general rules each that our own guide and `game-ui-ux` already cover |
| a skill for game modes such as holding a zone (1 Jan) | none found in the five sources or by a web search, so we wrote `omf-new-mode` |
| `handoff` | saves outside the project; [STATUS.md](STATUS.md) does this job |
| antigravity collections (over 13,000 skills) | copies of others, mixed quality |
| **`buruviqis88/agent-skills-kit`** | **do not install.** High in the search, but matches the fake copies above, and its repository is already gone |
| `godot-plugin` from the Godot forum | its repository no longer exists. A new one under that name should not be trusted |
| `impeccable-levels`, `game-visuals`, the Pagespool level plugin (31 Dec) | levels to explore, realistic light instead of our flat style, and work that runs through another company's service |
| the Reddit thread | could not be opened from here |

## Tools beside the skills
- **Godot MCP server:** already connected on the owner's computer. Lets Claude start the game, press keys and take pictures. No editor plugin is needed.
- Already installed for all projects on this computer: `codebase-design`, `domain-modeling` (keeps [GLOSSARY.md](../GLOSSARY.md)), `grilling`, `improve`, `improve-codebase-architecture`, `thermo-nuclear-code-quality-review`.
