# Mini game notes

Detail for the older modes. Newer modes are described in their CHANGELOG.md entries and `docs/qa/<mode>.md`.

## Falling Tiles (FallingTiles)

- Three round mosaic floors about 50 studs across from the centre.
- Doors open fully (SlideDist 113) during a 3 s countdown.
- A touched tile turns red, shakes, cracks and crumbles 0.6 s later. A raycast under each player also triggers
  tiles, so standing still does not work.
- Out: lava (Y < -36: splash, burn 1.2 s, box) or the sand outside the pit (Y < 5, r > 105). 90 s limit.

## Lava Rising (LavaRising)

- Players spawn on the sand ring (r 135-180); CameraFocus turns their camera to the centre.
- Doors slide 42; the SiegeTower clone rises 175 studs (7 s); the LavaBarrier glass rises 127 studs (6 s).
- Lava (RisingLava, r 210) fills the pit from Y -40 to -1 in PHASE1 = 22 s, floods to Y 110 in PHASE2 = 75 s,
  then holds 5 s. A mouse-aimed lightning bolt was added on Dec 14 (LavaBoltClient).
- Out: root Y < lava + 2.5. Everyone above the lava at the end wins.
- Reset: drain 5 s, tower and glass sink, doors close, lights off, clones destroyed.

| Siege tower level | Y (floor top) | Half-width |
| --- | --- | --- |
| Ground deck (gangways to the doors) | -1.8 | 38 |
| Floors 1-2 | 18.2, 38.2 | 30 |
| Floor 3 | 58.2 | 27 |
| Floor 4 | 78.2 | 24 |
| Floor 5 | 98.2 | 20 |
| Top deck | 118.2 | 16 |

Three routes up: inside switchback stairs, the outside spiral ramp, and a central TrussPart ladder through
6 x 6 holes.

## Race to the End (RaceToTheEnd)

- Course from ORIGIN (0, 10, 115) toward -Z; a barrier holds players until the start; golden finish pad at the end.
- Sand or a red part sends you back to the start. First to the pad wins. Theme and hand-made course not started.

## Chariot Dodge (ChariotDodge)

- After the countdown an explosion drops the pit doors open like trapdoors (hinged on their outer edges). They
  swing shut in cleanup and end at ClosedPivot.
- Chariots race laps on the raked loops (r 140/170/200), one direction. A loop flashes red before a chariot
  enters; from 20% into the round chariots swerve between loops after a red path flashes.
- No collisions between chariots: MIN_GAP 30 studs, enter a loop only with room, swerve only into a clear lane.
- Animation through animParts / poseChariot (one BulkMoveTo per chariot per frame). New chariot parts need a
  name animParts knows (HorseLeg, HorseBody, HorseHead, Wheel, Driver) or they stay static.
- At 10 s the 3rd ring falls into LavaMoat; at 20 s the 1st ring (r 109.3-134) falls and widens the pit.
- Out: a chariot hit flings you; lava burns you. Difficulty: 1 -> 6 chariots, 55 -> 110 studs/s over 75 s.
- During the round the sand is a tiled copy; ArenaSand, loop patterns, GladiatorProps and SandCollision are hidden
  or off. All restored in cleanup.
