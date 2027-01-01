---
name: omf-sound
description: >
  Plans and builds sound and music for this arena fighter: hits, blocks, swings, skills, steps,
  hazards, the announcer's words, the menu, the crowd, volume. Use for any new or changed sound,
  a mix that is too loud, too thin or too busy, or when a hit has no weight. Says where sounds
  come from, what they must tell you, how to test them, and where the owner has to listen.
---

# Add or change a sound

Written before the first sound was made: correct it with what that one teaches.

**Claude can't hear.** A test can prove that a sound is played, when, how loud and how long. Whether it is good, only the owner can say. Never write "sounds good".

1. **Brief, then ask.** Which events get a sound, what each should feel like (steel, fist, stone, electricity, fire), and what you have to *hear* because you may not see it: an attack from off screen, a power attack being charged, a panel or the fire about to go off, guard broken, "Fight". Striker is a blade, Vex is fists and light. Then make three versions of one hit and one block as files the owner can play. **Wait for their choice** before making the rest.
2. **Made by us.** Sounds come out of a tool, like the floors and the figures: `tools/sounds/` in Python with `numpy`, same input same file, into `godot/sounds/`. Nothing from the original games, nothing downloaded without asking and a line in [docs/ASSETS.md](../../../docs/ASSETS.md). How to build a sound out of waves and noise: `creating-godot-procedural-audio`; layers of a blow (contact, weight, material, tail): `audio-feel`.
3. **Where they start.** One script next to `fight_effects.gd`, called from the same places in `main_3d.gd`:
   - events of `SimHost.take_events()`: hit (`blocked`, `heavy`, `counter`, `guard_broken`, `knocked_out`, `inside`, `body`), shock (`wall`, `burns`), note ("Perfect dodge", "Break out", "Tech", bounces);
   - what is no event is seen by comparing a fighter before and after the tick, as `fight_effects.on_tick` does: a swing that goes off (`frame` passes `startup`), dash, jump, landing, a skill, Overdrive;
   - `match_state()` for countdown, "Fight", round won, time running out; `panels()`, `core()`, `fire()` for what glows.

   Something missing? It is added in `crates/sim` and passed on by the bridge, never guessed in GDScript.
4. **Only presentation.** A sound never decides or delays anything. Small differences in pitch use Godot's own chance, never `SimRng`. Hit stop is in the events already. The menu and the move list pause the scene tree: fight sounds stop with it, sounds of the menu need `PROCESS_MODE_ALWAYS`. Loops (wire, core, fire, Overdrive) end with a new round, F3, another stage and the end of a match.
5. **Ten fighters at once.** A limit for each kind of sound, and a rule for who goes first: what you do and what is done to you before what others do to each other. One swing that hits three enemies is one blow, not three times as loud. Where you hear from is the fighter you watch, not the camera 8 m behind; try both and let the owner listen.
6. **Loudness** in one place: buses for hits, arena, crowd, menu and music, and a slider for all and for music in the menu (`godot-audio`, `audio-design`). Music comes last and steps back for a knockout.
7. **Tests.** The tools: no clipping, no silence, the length it should have, light quieter than heavy. The game, without a window (Godot's Dummy driver keeps time): every event starts its one sound, a block never sounds like a hit, nothing plays twice, never more voices than allowed in a 5v5, nothing left a second after a new match. Put it into `tools/check.ps1`, `ci.yml` and CLAUDE.md. `speed.gd` before and after.
8. **Let the owner listen** in the real game: one fight against one bot, then a 5v5, with and without music.
9. **Docs.** What every sound means goes into a new `docs/SOUND.md` (not `SOUND_DESIGN.md` in the game folder, as one of the outside skills wants), plus STATUS, ASSETS, GDD ("Look and sound"), and DECISIONS for what the owner decided.

Checking: `omf-verify`.
