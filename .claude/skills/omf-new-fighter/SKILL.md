---
name: omf-new-fighter
description: >
  Plans and builds a new playable fighter for this arena fighter, or brings an existing one
  (Vex) into 3D. Use for a new character, robot, faction, kit or roster entry. Covers the brief,
  data files, tests, figure and docs in order.
---

# Add a fighter

Work in this order and stop for the owner where it says so. Each step can be played before the next one starts.

1. **Brief, then ask.** One page: galaxy, one-line fantasy, archetype (Tank, Zoner, Rushdown), what they are good and bad at, strings, four skills, two or three routes, look. Check it against [docs/GDD.md](../../../docs/GDD.md): what does this fighter do that nobody else does? Own names and designs only, nothing taken from One Must Fall or ArcheBlade. **Wait for the OK.**
2. **Data.** Copy the closest robot in `assets/robots/`, change the id, archetype and moves. Fields: [docs/DATA.md](../../../docs/DATA.md). Add an entry in `assets/robots/roster.ron` and trials in `assets/trials/<id>.ron` (the tests need both). Health and armor come from the archetype; leave them out.
3. **Old client.** `model` and `<id>_anims.ron` are only for `crates/game`, but `roster_characters_all_load` and the animation test expect them for robots they list. Point `model` at an existing one and borrow its clips. The first test also lists the roster by name: add the new id.
4. **Tests** in `crates/sim/tests/sim.rs`, like the `vex_*` ones: every string and branch, every route by name, each special rule, and no infinite.
5. **Play it grey.** A robot without a figure is drawn as a grey stand-in, so it can be played right away. F8 in `godot/scripts/main_3d.gd` only switches between Striker and Vex: let it go through the new one too. `look.gd` takes `--robot=<id>`. **Let the owner play before drawing anything.**
6. **Look, then ask.** Moves described in `docs/MOVES.md`, marked as a proposal, plus one picture of the figure standing. **Wait for the OK.**
7. **Figure.** Shape and colours in `tools/sprites/<id>_look.py` (two palettes, one per team), poses for every move and state in `<id>_moves.py`, guard and reactions in `<id>_hurt.py`, then `tools/figures/export.py`: add the fighter to `WHO`, `PALETTES`, `LOOK`, `JUMPS` and `HURT`. Add the id to `ROBOTS` in `godot/tests/figure_test.gd`. Style rules: [docs/ART.md](../../../docs/ART.md).
8. **Sound.** `godot/sounds/fighters/<id>.json`: what the body is made of and the size of every move that is not light, and the sound of each skill, whose cry it has (`voice`), and what of it meets the floor in a dodge or roll (`touches`); a cry is four recipes in `tools/sounds/bodies.py`, first and tenth hit for each of the two voices the player can choose (machine and throat, #120), heard only when hit and seldom (#119); a new kind of body is a recipe in `tools/sounds/blows.py` ([docs/SOUND.md](../../../docs/SOUND.md), skill `omf-sound`). `sound_test.gd` and `body_sound_test.gd` say what is missing.
9. **Docs.** SPEC (table and routes), GDD (roster), STATUS, DECISIONS for what the owner decided.

Vex went through all of this and is the example to copy. Last step for a new figure: ten of them at once with `godot/tests/speed.gd` (add the id to its lists), compared with the numbers in `docs/STATUS.md`.

Single moves: follow `omf-new-move`. Checking: `omf-verify`.
