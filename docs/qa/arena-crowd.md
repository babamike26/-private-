# QA: Arena crowd

Setup: `tools\playtest.ps1 -Mode crowd`. ForceGame = `FallingTiles` (a short round, to see the cheers).
Test copy: `test-crowd.rbxl`. The crowd is the LocalScript `ArenaCrowd` (StarterPlayerScripts); it is not a mini game.
Answer each item: number + OK or NOT OK (+ note).

## In the Emperor's Box (before the round)

1. Within about 15 s after you spawn, spectators appear on the seat tiers all the way around the arena.
2. The spectators sit on the seat steps: none float in the air, none are sunk into the stone.
3. The spectators face the arena centre.
4. No spectators are in the Emperor's Box, in the Spectator Gallery under it, on the arena sand or on top of the arena wall.
5. No spectators stand inside statues, torches, stairs, arches or the aqueduct cascade.
6. The crowd is calm: only a slow, small sway.
7. Walking and the camera feel as smooth as without the crowd (no new lag).

## Round

8. When the status bar shows the game name, the crowd stands up and cheers for about 3 s.
9. During the round the crowd is lively: bounces, fist pumps, and now and then a fan jumps up with both arms high.
10. The round plays as normal: you can not bump into, stand on or hit a spectator.
11. When the status bar shows "Winner: ...", the crowd cheers for about 7 s and a wave runs around the stands.
12. After the cheer the crowd sits down and is calm again during "Next game in ...".

## Look (opinions)

13. Crowd size: too few, right, or too many?
14. Spectator look (block body, ball head, arms, hair or laurel wreath, some toga sashes): good enough, or what must change?

## Switches and log

15. Output (Claude checks the log): no errors from ArenaCrowd.
16. (Claude checks) Workspace attribute `CrowdEnabled = false` hides the crowd; `true` shows it again.
