---
name: omf-verify
description: >
  Runs, checks and photographs this arena fighter. Use after any change to crates/sim, godot/,
  assets/ or tools/, before saying something works, when asked to run or start the game, or to
  see how a move, the camera or the HUD looks.
---

# Check the game

Say "it works" only for what one of these proves. Everything else is listed as not checked.

## 1. All checks

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools/check.ps1
```

About two minutes when little changed, several minutes after a clean build. `-Only rules` or `-Only godot` runs half. Output of each check: `target/check/<name>.log`.

| check | proves | does not prove |
|---|---|---|
| rules tests | frame data, combos, damage limits, no infinites, same seed = same fight | that Godot shows it |
| godot 3D test | camera, the arena never in its way, combos that hold with the view turned away, keys and mouse by simulated events, combos through the real rules | how it feels by hand |
| godot hazard test | wire, panels and core are drawn where the rules shock, a shocked fighter looks like it, the K key, both floors in a match | that they are fair or fun |
| godot heights test | raised and sunken floors, steps and stairs are drawn where the rules have them; feet, rings, effects, aim line and camera go up and down with them | that a stage with heights is fun |
| godot foundry test | the Foundry is painted for its pit and its fire, the fire that is drawn is the one that burns, metal and ladle tell which arc is next, a jump goes over it | that the fire is fair or fun |
| godot match test | the menu by keys and mouse, a 1v1 won and lost, a 3v3 in which you go out and watch, time up, score and words clear of the bars, practice as before | that a match is fun, or fair with people in it |
| godot sound test, sound files | every blow, skill, block, fall, bounce and knockout starts its sounds on its tick, once; yours go first; nothing is cut off, a bigger blow is louder, deeper and longer | that it sounds good: only the owner can hear |
| godot body sound test | steps, dashes, jumps, what is broken or lit and the flying blade are heard on their tick, once; turning with the mouse and holding a blow back are silent; a cry only from whoever is hit, at the first and every tenth hit, and seldom, with the voice that is chosen; steps never take anything from a blow | that a cry or a step fits, or gets on nobody's nerves |
| godot stage sound test | a warning only when what glows is under you or a step away, once; the floor going off, shocks, burns, wire, horn, ring, crowd and menu on their tick, once; a cheer after every knockout, never two on top of each other; nothing in practice or the grey stages that does not belong there | that a horn or a cheer fits |
| godot music test | each painted stage has its piece, it goes round and goes on through rounds, F3 and menus, sinks when you leave, makes way for heavy blows and knockouts of yours, grey stages are silent | that the music fits or does not get boring |
| godot figure test | each drawn move has the length the rules give it, blade in front while it hits, whoever a blade passes through in front is hit, feet on the floor | that it looks good |
| godot 2D test | the older 2D version still plays | anything in 3D |

"bridge build" fails with "access denied" when the game or the Godot editor is open: ask the owner to close it. Never stop a program you did not start.

## 2. Look at it

Tests alone once missed a sliding run, so anything visible gets looked at in real game pictures.

```
godot --path godot --fixed-fps 60 -s res://tests/look.gd -- "lmb lmb q"
```

Saves one sheet with a picture every 3 ticks to `target/look/`, and prints the tick, move and enemy state of each picture. Presses: `lmb rmb q e r f shift space ctrl`, `q*20` holds, a number waits. Options: `--robot=vex --enemy=vex --front --far --every=2`, `--go=w` (or a, s, d) to hold a direction, for runs and dashes, and to see someone get hit `--foe` (the enemy, from your camera) or `--hurt` (from behind the enemy, as if it happened to you), with `--bots=Guard` when they should block. `--beside=60` puts the enemy to the side of your aim, `--off=90` looks away from them after the first hit, `--follow` switches on that combos follow the enemy (T), `--enemy=striker,vex` brings several, `--row` puts one of their team 5 m behind the enemy. `godot` here is `Godot_v4.8-stable_win64_console.exe` from the `GODOT` variable or the default in `godot/play.bat`.

Judge the sheet as a player would: can you tell what the move is from behind, does the blade leave the body's outline, does the wind-up show, does the enemy react the right way.

For menus, the HUD or live play, use the Godot MCP tools: `run_project` (project `godot`, scene `main_3d.tscn`, `background: true`), `simulate_input`, `take_screenshot`, `get_debug_output`, `stop_project`. Bots fight back, press F2 until they stand still. Watch values with paths like `/root/Main:ticks`. Always call `stop_project`, then check that `git diff godot/project.godot` shows nothing new.

After a change to a figure's shape, cloth or shaders, or to anything drawn for every fighter, measure ten of them: `godot --path godot -s res://tests/speed.gd` (50 seconds). Compare with the numbers in `docs/STATUS.md` line by line, never across different lines.

## 3. Report

Say what was checked, what was only looked at, and what nobody has tried yet (usually: how it feels by hand). Update [docs/STATUS.md](../../../docs/STATUS.md) with the same three groups.
