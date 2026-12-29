# Handover, 28 December 2026

> **Old.** Written before the owner chose the raised 3D camera. The open question below is answered in `docs/DECISIONS.md` #53. Go on from `docs/STATUS.md` and `docs/ROADMAP.md`. Still useful here: the camera measurements and the notes on other games.

For a new session: read this file and `docs/STATUS.md` first, then `docs/DECISIONS.md` #48 to #52. Then ask the owner the open questions below. **Do not build anything before Q1 is answered.**

## Where things stand
- **The game is now a 2D pixel-sprite arena fighter in Godot 4.8** (`godot/`): one fighter against a training dummy. The combat rules are still the Rust code in `crates/sim`, loaded as a plugin.
- The old 3D Bevy version (`crates/game`) is still there and gets no new work.
- The owner built it on Windows on 26 December and committed it as `1d60640 godot version and sprites`. **He has not yet said how it feels to play.** Ask.
- Start the game: double-click `godot/play.bat`.
- **Since then he has been looking at a 3D camera instead of the 2D view. That is not decided.** All of it was pictures, one clip and questions. Nothing in the game was changed for it.

## The open decision: 2D view or raised 3D camera
The owner wants 1v1, 3v3 and 5v5, arena hazards, and modes like deathmatch, capture the point, and knockout (you die, you stay dead that round). He asked for the best 3D camera for that.

**What I recommended:** a raised camera behind the fighter.
- 8 m back, looking down 25 degrees, 55 degree vertical field of view.
- 1v1: moves in to about 6.5 m and 20 degrees. Big fights: eases back to about 9.5 m and 28 degrees as more enemies get near.
- The mouse turns it. No forced lock-on. The view sits slightly to one side so the fighter does not cover the target.
- Red arrows for enemies off screen. Hazards light up the floor before they hit.
- Knockout: a dead player watches a living teammate or a high view.

Look at `pictures/camera-comparison-5v5.png`: the same 5v5 moment from three cameras.

**Measured in the 30 x 30 m arena, 5v5, random positions** (`camera-tools/measure.py`; estimates, not playtests):

| | Close, 4.2 m | Raised, 8 m | High, 12 m |
|---|---|---|---|
| A second attacker 2 to 5 m away is on screen | 52% | 97% | 100% |
| Your body hides an enemy straight ahead | 81% | 39% | 12% |
| Your fighter's height on screen | 50% | 19% | 12% |

### Questions the owner has not answered yet
1. **Direction:** does the raised 3D camera replace the 2D view? Suggested: yes, if he likes the middle picture. Test its speed in Godot before drawing any more moves.
2. **Aiming:** free mouse aim, or lock onto one enemy? Suggested: free aim, optional lock for 1v1.
3. **Hazards:** which kinds? Suggested: mostly floor and moving ones (electric panels, fire vents, a passing train). Tall walls block the camera.
4. **Players:** online with one player per screen, or split-screen too? Suggested: one per screen.

## What to do next
**If he picks the raised 3D camera:**
1. Record it in `docs/DECISIONS.md`. It replaces #49 and changes #48.
2. Speed test first, in a separate Godot scene: draw the jointed figures live in the pixel style (low-resolution view, no sprite sheets) and check ten fighters at 60 frames per second. This is untested and the biggest risk. My own tool needs about 2 seconds per frame.
3. If it is fast enough: rebuild the arena in perspective, then rework moves that go away from the camera (jabs and elbows are hidden by her back).
4. My guess for the whole change was 3 to 4 hours of Claude's work, made for the close camera. The raised one should need less detail.

**If he stays with 2D:** follow the "Next" list in `docs/STATUS.md`. First his feedback from playing, then the 16 moves that still borrow another move's animation, then a real 1v1 with rounds and a bot.

## What the owner has decided
- Keep from the old game: the arena, the fighters' kits, and how they fight (strings, guard, juggles). Old models and animations are placeholders: looks and moves come only from `docs/SPEC.md`.
- Serious pixel art, not cartoonish. Think old Naruto handheld fighters, but more detailed. He approved this style and Vex's colours.
- Vex is a female robot with long hair. Alita is the feel, not a copy.
- Godot for the client, Rust for the rules. Eight directions for the 2D sprites.
- He needs to see incoming enemies.
- He did not want 3D models because of the work. The 3D pictures use the same figures the sprites are made from, so he would not have to make any models.

## Working with him
- Plain language, short answers, pictures over long text. He likes numbered questions with a suggested answer.
- When he says "just a question", change nothing in the project.
- Commit only when he asks. Ask before adding a dependency, and before editing CLAUDE.md or `docs/COMPATIBILITY.md`.
- Still open: CLAUDE.md, ARCHITECTURE.md and COMPATIBILITY.md describe the old Bevy game. I offered to update them; he has not answered.

## What I found about the 3D view
- The pixel style carries over well, but backs and hair need more detail up close. `camera-tools/rig.py` has a more detailed Vex.
- Ready-made sprite sheets do not suit a close camera: about 12 hours to generate and nearly 3 GB for two fighters, against about 40 minutes for the 2D ones. So fighters would be drawn live.
- From directly behind, her body hides her own attacks. The dash past the Sonic Blade and the launch looked best.
- In the clip the camera is turned a little to the side, or she would cover Striker.

## Other games I checked
- **ArcheBlade**, the closest match: free-for-all, team deathmatch, capture points, and elimination with one life per round (first team to four rounds). Some maps had trains that kill at once. I found no details about its camera. https://mmohuts.com/review/archeblade and https://rawg.io/games/archeblade?page=2
- **Dissidia NT** (3v3): critics disliked the lock-on camera with three targets. https://www.pressreader.com/australia/edge/20180301/281526521538198 and https://www.fandom.com/articles/dissidia-nt-beta-impressions-different-kind-ridiculous
- **Anarchy Reigns** (up to 16 players): the camera and lock-on could not keep up. https://www.thesixthaxis.com/2013/01/18/anarchy-reigns-review-xbox-360-ps3/
- **Power Stone 2** (4 players): zooms out to fit everyone, so you can lose your own fighter. https://www.gamerevolution.com/review/340259-power-stone-2-review-2
- **Bleeding Edge** (4v4): third-person brawler with some capture points next to traps. https://destructoid.com/?p=257115

DECISIONS #9 still applies: do not open or use the ArcheBlade source folder on his PC.

## The conversation in order
1. He asked to turn the 3D fighter into a 2D one with a Brawl Stars-like camera, and to explore six art styles.
2. The first drawings were rejected as too cartoonish. The second, serious round was approved.
3. He chose eight directions, Godot, and Vex as a female robot.
4. I built the Godot test, redrew both fighters and the arena, and added `play.bat`.
5. He asked what it would look like from behind the fighter: three pictures (`pictures/vex-behind-*.png`), then a 6.4 second clip (in the old chat as `vex-behind-clip.mp4`).
6. He asked for the best 3D camera for team modes and hazards: the research, measurements and comparison above.
7. He asked to save everything for a new session: this folder.

## In this folder
- `pictures/`: the camera comparison and the three pictures from behind Vex.
- `camera-tools/`: the scripts that made them, with their own README. The game does not use them.

The folder can be deleted once its contents are no longer needed.
