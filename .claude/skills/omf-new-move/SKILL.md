---
name: omf-new-move
description: >
  Adds, changes, rebalances or redraws a move, skill, string or combo route of a fighter in this
  arena fighter. Use for frame data, damage, cooldowns, hitboxes, launchers, a new attack or
  special, or when a move looks wrong. Covers rules data, tests, drawing and docs in order.
---

# Add or change a move

Rules first, looks second. A redraw never touches timing, reach or damage; a balance change never waits for art.

## Before starting
- Read the fighter's section in [docs/SPEC.md](../../../docs/SPEC.md) and the move's line in [docs/MOVES.md](../../../docs/MOVES.md).
- Changing something in `docs/COMPATIBILITY.md` or going against `docs/DECISIONS.md`: ask the owner first.
- New look: describe it in one or two plain sentences and get an OK before drawing a whole set.

## Rules
1. **Test first** in `crates/sim/tests/sim.rs`. For combos use `run_route(&[L, L, Q])` (`run_route_with` for another robot) and compare `ids(&hits)`; for one property copy the nearest existing test. Watch it fail.
2. **Data** in `assets/robots/<robot>.ron`, one `MoveDef`. All fields: [docs/DATA.md](../../../docs/DATA.md). Numbers are first guesses: tag new ones `TODO(tune)`.
   - A move is active on ticks `startup + 1` to `startup + active`; tick 1 is the press.
   - `after` names the move it follows, and that move needs `chain_from`. Two moves can't share the same input, `after`, air, held and overdrive setting.
   - Only add a new field to `MoveDef` when no existing one can express it. Make it optional so other robots stay the same.
3. **Old client:** every move needs a line in `assets/robots/<robot>_anims.ron`, or the test `animation_set_uses_real_moves_and_clips` fails. Borrow the clip of a similar move.
4. **Balance.** These tests must stay green without loosening them: `spamming_cannot_lock_a_defender_forever`, `juggles_stop_at_the_air_hit_limit`, the route tests, `looping_the_string_is_worth_less_than_before`. If one must change, that is the owner's decision. Everyday route: about a third of a tank (health + armor); nothing over 45%.
5. **Measure** a change of numbers before and after; the tests only tell you that a limit holds. Long tests are switched off in the normal run:
   - `cargo test -p sim --test sim -- --ignored --nocapture --test-threads=1 no_order`: hardest and longest combo of every order of presses, also at walls, steps, core and fire (about 6 minutes).
   - `cargo test -p sim --test defence -- --ignored --nocapture`: is defending still worth it (15 seconds).
   - Bots, one fighter against the other, sides by turns, at least 200 matches (`bot_match` in `rounds.rs` shows how).

   For "before", copy the project at the last commit into the scratchpad. Give each copy its own `CARGO_TARGET_DIR`: with a shared one cargo runs the old program for both, and everything looks unchanged.

## Looks (3D)
Striker: an entry in `tools/sprites/striker_moves.py`, a list of poses at ticks after the press. `n=(startup, active, recovery)` must equal the `.ron`. Vex: the same in `vex_moves.py`, starting from `READY`; `strikes=` names the limb that hits. Her skills are in `vex_skills.py`, guard and reactions of both in `striker_hurt.py` and `vex_hurt.py`. Her look and the plan for each move: `docs/MOVES.md`.

```
python tools/figures/export.py striker
godot --headless --path godot --import
godot --headless --path godot -s res://tests/figure_test.gd
```

`-- vex` after the last one tests one fighter only. Use Python 3.13 with numpy and pillow. Exporting an unchanged figure gives the same files again, so any difference comes from your change.

Then look at it, as in the `omf-verify` skill: once hitting, once with `--far`, once with `--front`. The five rules for every move are at the top of `docs/MOVES.md`.

## Sound
A new strike is light, or heavy if the rules call it that. If it should weigh more or less, add it to `godot/sounds/fighters/<robot>.json` (0 light, 1 medium, 2 heavy, 3 crushing). A skill also needs a line in `skills` there: which sound, as it starts, as it lets go or with its last blow; the ones that exist are in `tools/sounds/moments.py`. `sound_test.gd` plays every move and has a list of the skills too.

## Finish
- `docs/SPEC.md` table (numbers), `docs/MOVES.md` (what you see), `docs/STATUS.md`; a `docs/DECISIONS.md` entry when the owner decided something.
- `name` and `about` in its `MoveDef`: the move list on P shows them, and a test wants both.
- Help text in `assets/robots/roster.ron` and trials in `assets/trials/<robot>.ron` when buttons or routes changed.
- Run everything in `omf-verify`.
