# Plan: zone mode

**Draft of 1 January 2027. Nothing of it is built. It waits for the owner's OK.** When it is built, the rules move to [SPEC.md](SPEC.md) and the decisions to [DECISIONS.md](DECISIONS.md), and this file goes.

**In one sentence:** a ring on the floor counts, the team with more fighters in it scores, it moves every 30 seconds, and whoever is knocked out is back after 5.

## Why
- In rounds the team that loses the first fighter loses the round about 8 times out of 10, and whoever is out waits (#95). Here a knockout costs 5 seconds, not the round.
- Fights stay where the teams meet. A place that moves takes them through the whole stage.

## Rules
All numbers are first guesses, TODO(tune).

| | |
|---|---|
| **Scoring** | 1 point a second for the team with more fighters in the ring. As many of both: nobody. Height does not matter, whoever is knocked out does not count |
| **Winning** | 60 points, in 1v1 40. After 5 minutes more points win, as many is a draw |
| **The ring** | 4 m from its middle to its edge in Orbit, 3 m in the Foundry, 3.5 m in the two grey stages |
| **Where** | five places in each stage: the middle, and one before each of the four signs, so you can say "Moon!" in a team. The first is always the middle, or one team would start in it. Then chance decides, never the same twice in a row |
| **Moving** | every 30 seconds. 5 seconds before, you see where the next one will be; the old one counts until then |
| **Knocked out** | back after 5 seconds: full health, armor and stamina, all skills ready, at the edge of the stage, away from enemies. Nobody can hit you for 2 seconds, or until you strike or step into the ring |
| **Hazards** | as in every match. The core of Orbit covers the ring in the middle, so 17 seconds after "Fight" everybody has to get out of it once |
| **The rest** | 1v1 to 5v5, no friendly fire, no points for knockouts, one fight without rounds. Rounds and practice stay exactly as they are |

## What bots say about it
Tried on 1 January in a copy of the rules outside the project, with simple bots that go to the ring and fight there. Not in it: the 2 safe seconds, and seeing the next place early. Bots, not people.

- **More fighters, not "only while you are alone in it".** That was the first idea. With it a team that just stands in the ring and guards won about half the matches in 3v3 and 5v5 (37 to 72%). With "more fighters" the team that fights wins 76 to 80% in 3v3 and 66 to 71% in 5v5. For that, bots also had to learn to hold heavy against a guard.
- **It is about the ring.** A team that ignores it and only fights lost 480 of 480 matches.
- **It leads through the stage.** Orbit: 18 to 21% of the hits within 6 m of a wall (2 to 5% in rounds), and the wire shocks somebody 0.2, 0.7, 1.2 and 2.1 times a match in 1v1, 2v2, 3v3 and 5v5 (0.01, 0.04, 0.06 and 0.4 in rounds). Foundry: 41 to 49% of the hits in the pit (87 to 95%). Its fire burns somebody about as often as before.
- **Length:** in 1,600 matches on all four stages 129 to 193 seconds on average, and none reached the limit of 5 minutes. Your side won 49%.
- **Not over at half time:** who has half the points first wins 3 times out of 4, and the loser ends with about three quarters of the winner's points.
- **Waiting:** 11 to 16% of the time you are out, 5 seconds at a time.

## Steps
1. **Playable, plain.** Rules and tests, bots that play for the ring, a button in the menu, a plain ring, an arrow to it, the score. In all four stages. Then the owner plays.
2. **Numbers** the owner wants to change, measured again.
3. **Drawn.** The ring in the style of the stage, its sign on the screen as it moves, coming back, spectators. Blue for your side, red for theirs, white for nobody, and the shape says it too.

## For whoever builds it
- `MatchMode::Zone` next to `Rounds`, in a file of its own (`crates/sim/src/zone.rs`): where the ring is, score, coming back. Countdown and end stay in `rounds.rs`.
- Numbers as `zone` in `assets/rules/combat.ron`, places and size as `zones` in each arena file. A stage without them does not offer the mode.
- `SimHost.start` is told which mode; `match_state` hands over ring, score and seconds ([BRIDGE.md](BRIDGE.md)).
- Order of work and what to test: the skill `omf-new-mode`.
