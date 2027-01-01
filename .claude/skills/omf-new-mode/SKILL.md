---
name: omf-new-mode
description: >
  Plans and builds a new game mode for this arena fighter, or changes how a match is won. Use for
  deathmatch, capture or hold a zone, coming back after a knockout, everybody against everybody,
  score limits, round rules, or when matches are decided too early or people wait too long.
  Covers the brief, rules, bots, tests, menu, drawing and docs in order.
---

# Add or change a game mode

Written before the first mode besides rounds (#95) was built: correct it with what that one teaches.

Work in this order and stop for the owner where it says so. Each step can be played before the next one starts.

1. **Brief, then ask.** One page: what wins, what ends it, what happens after a knockout, for how many, in which stages, how long it lasts, and **what it changes about a fight that rounds don't do**. Start from what is measured in [docs/STATUS.md](../../../docs/STATUS.md): who loses the first fighter loses the round in 86% of the 3v3, the first one out waits 7 to 11 seconds, and bots mostly fight where they meet: 2 to 5% of their hits land within 6 m of a wall in Orbit (#107), 87 to 95% in the pit of the Foundry (#105). **Wait for the OK.**
2. **Rules** live in `crates/sim/src/rounds.rs` (`MatchState`, `Phase`, `match_flow`, `back_to_start`), the numbers next to `rounds` in `assets/rules/combat.ron`, tagged TODO(tune). Look at every place that asks for `MatchMode`: some ask "is it practice?" and fit a new mode as they are (hazards, `fighting`), `match_flow` asks "is it rounds?" and does not. Count `Team`s, never "yours and theirs", and sort by `PlayerSlot`. Say what happens when two teams get there on the same tick, and when the time is up.
3. **Coming back in the middle of a fight** is new: today a knockout in a match lasts until the next round, and `back_to_start` puts everybody back at once. Decide and test: how long it takes, where (away from enemies, on the floor that is there, not on something that burns), how long nobody can hit you, and that bars, cooldowns, glow, slowed legs and jammed arms start fresh. Waiting for somebody at the place they come back to must not pay.
4. **A place that counts** (a zone): where it lies comes from the arena's file or is worked out from `Ground`, and it has to work on every floor height and next to every hazard of the stages it is for. What moves is announced before it moves, like a panel. Chance only through `SimRng`.
5. **Bots** go to the closest enemy and know no goal (`drive_bots`, `fight` in `bot.rs`). Without bots that play for the goal nobody can try the mode. How often they do is a number in `bots` of `combat.ron`. Weighing the goal against an enemy close by: scores from 0 to 1 and a small bonus for what they are already doing (`ai-behavior-trees-utility-ai`), or they turn back and forth between the two.
6. **Tests** in `crates/sim/tests/`, like `rounds.rs`: won, lost, drawn, time up, nobody acts or is hurt outside of the fight, everything fresh after coming back, 1v1 to 5v5 and three teams, the same seed gives the same match, and **rounds and practice are exactly as before**. Break each new rule once on purpose and see a test fail.
7. **Measure it** with `bot_match` and `table_of_bot_matches` in `rounds.rs`, 200 matches of each size in every stage: how long, does the side matter, how often does the team win that was ahead halfway, where do the hits land. Then let three kinds of bots play each other: one who ignores the goal and only fights, one who only sits on the goal and guards, one who does both. The third has to win; if not, the mode is not about its goal (`evaluating-gameplay-balance`, "objective-ignoring policies"). Do this **before** the brief too, in a copy of `crates/sim` outside the project: it takes minutes, and for the zone ([docs/ZONE.md](../../../docs/ZONE.md)) it turned the scoring rule round, because "only while you are alone in it" paid for guarding. Say that these are bots, not people.
8. **Play it plain.** `SimHost.start` picks the mode by `teams` alone and needs to be told which one; `match_state()` hands over the score ([docs/BRIDGE.md](../../../docs/BRIDGE.md)). In Godot: a button in `match_menu.gd`, `start_rounds` in `main_3d.gd`, score in `hud.gd`. The zone as a plain ring on the floor. **Let the owner play before anything is painted.**
9. **Draw it.** [docs/ART.md](../../../docs/ART.md): dimmer than attacks, and a colour nothing else uses there (yellow and blue are panels and core, orange is heat in the Foundry). Whoever looks the other way needs an arrow to it. It follows the floor up and down like `floor_panels.gd`.
10. **Check.** `match_test.gd` (menu by keys and mouse, one match won and one lost, score and words clear of the bars), pictures of a 5v5 at the goal, `speed.gd` with ten fighters. New tests go into `tools/check.ps1`, `ci.yml` and CLAUDE.md.
11. **Docs.** SPEC (Match), DATA, BRIDGE, GDD (Modes), GLOSSARY, STATUS, and DECISIONS for what the owner decided.

Checking: `omf-verify`. Menu and score: `game-ui-ux`. Can you see at a glance what to do: `auditing-game-screen-readability`.
