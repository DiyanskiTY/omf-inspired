# CLAUDE.md
Project: from-scratch rewrite of One Must Fall: Battlegrounds in Rust + Bevy 0.19. Gameplay follows the original; art, audio and names are our own placeholders until Track R loads the original's from the player's own copy.
Layout: crates/sim (headless gameplay rules; no rendering, devices or sockets), crates/game (client). net/ and server/ arrive at M4. Content data in assets/. See @docs/ARCHITECTURE.md
Commands: cargo run (game); cargo fmt --all; cargo clippy --workspace --all-targets -- -D warnings; cargo test --workspace
Bevy: 0.19 only. APIs change every release and model memory of older versions is unreliable. Before using an API, check the source in ~/.cargo/registry (bevy_*-0.19.x) or docs.rs for that exact version. Never bump dependency versions; ask first.
Rules:
- Never write player1/player2. Use PlayerSlot and Team. Everything works for 2 to 10 fighters.
- Every control source (keyboard, gamepad, bot, network, replay) produces PlayerInput in SimSet::Input. Never read devices inside sim/. Network messages are plain serializable structs with no Bevy Entity IDs.
- Sim advances only in SimSchedule (run from FixedUpdate at 60 Hz). No wall-clock time, no unseeded randomness (use SimRng), no HashMap iteration order in sim/. Sort by PlayerSlot when order matters.
- Gameplay numbers live in data files under assets/. Values not yet measured against the original are marked TODO(measure); provisional values are allowed only with that tag. Never change anything listed in docs/COMPATIBILITY.md without asking.
- In-match phases are sim data (FighterState, MatchRules), not Bevy States. States are for app flow only.
- Clean-room: original game content (art, audio, text, code) never goes into the repo, test fixtures, builds or prompts. File listings, sizes and short header excerpts are fine for format notes, written in our own words in docs/formats/.
- Ask before adding a dependency. Keep diffs small. Explain architecture changes before making them. Add or update tests with every behaviour change. Never claim a feature works unless a test proves it or its limits are documented.
Specs: @docs/SPEC.md. Compatibility: @docs/COMPATIBILITY.md. Status: @docs/STATUS.md. Bevy notes: @docs/engine-reference/bevy-0.19.md. Decisions: @docs/DECISIONS.md (do not relitigate without asking).
