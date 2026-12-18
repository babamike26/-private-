# World layout and arena systems

The arena centre is the world origin. The sand floor top is at about Y = 1, radius 220. Angles use
`math.atan2(z, x)` (0 deg = +X, 90 deg = +Z). If the map or floor moves, update this file and `ctx.FloorY`.

| Thing | Where | Notes |
| --- | --- | --- |
| Arena sand | r 0-220, top Y 1.0 | Visual ArenaSand (CanCollide off) + invisible SandCollision ring of 96 blocks (r 109.3-221) |
| Arena wall (podium) | r 220-222, Y 0-36 | Torches and statues on top |
| Gates | 0, 180 and 270 deg, r 220 | Arch tops at Y 30 |
| Emperor's Box | +Z side (90 deg), r 227-263, floor Y 60 | Spawn, waiting area, throne room, Emperor NPC; Lobby.LobbySpawn and ViewerSpot |
| Spectator gallery | Under the box, r ~225-262, Y 38.7-59 | Stairs from the box; glass front; gallery boards |
| Seats | Tier 1 rows Y 38-50, walkway 50, back wall 64; tier 2 from 64 | Two niche bands with statues |
| Outer wall | r 363 | Open arcade rings at Y 113-145 and 145-177, attic to ~189 |
| Grand pillars | r 398 at 45/135/225/315 deg, ~340 tall | Chains to a hub at (0, 222, 0); hanging scoreboard at (0, 180, 0), bottom ~169 |
| Rome city | r ~420-1000 | Houses, temples, palace, avenue and triumphal arch to the south (-Z), watchtower |
| Hills | 7 hills, smooth Terrain grass | Old parts in ServerStorage.HillParts_backup |
| Old aqueduct | East edge (x ~891) to a water tower at (579, -295) | |
| Colosseum aqueduct | Water tower to the castellum at 285 deg, r ~392 | Channel Y 116-124 enters through the arcade arch at 286.4 deg |
| Baseplate | 4 slabs around a 442 x 442 opening | Backups: ServerStorage.OldBaseplate_backup, Baseplate_backup_moat |

Keep anything built in the centre below Y ~160 (hanging scoreboard).

## Shop hallway (Colosseum.ShopHall, Studio only)

- Doorway in the back wall of the Spectator Gallery, between the Top Gladiators Wins board and the box stairs
  (x 13-21). Hallway r 262-287, floor Y 41, into a shop room r 287-307, ceiling Y 55.
- Counter, shelves, 6 display pedestals (DisplaySlot 1-6), hidden ShopkeeperSpot. No shop code yet.
- Cut seat and wall blocks carry ShopCarvePiece; originals in ServerStorage.ShopHall_backup.

## Arena floor (workspace.Lobby.Colosseum.Floor)

The floor centre is two sliding doors over a lava pit of radius 109. A mini game may open it and must close it.

| Object | What it is | Key attributes / values |
| --- | --- | --- |
| ArenaSand | Visual sand union with a hole for the pit | CanCollide off |
| SandCollision | 96 invisible blocks, r 109.3-221, top Y 1.0 | The real floor outside the pit |
| PitDoorA / PitDoorB | Half-disc doors with sand, dais, sunburst, inner rings | ClosedPivot (CFrame), SlideX (+1 / -1), SlideDist (113 = fully open) |
| LavaPit | Basalt walls Y 0 to -50, lava at -40, LavaBed at -48.5 | Open (bool, drives client effects), LavaY (-40); PointLights off while closed |
| FloorDecor | Raked sand rings, sun rays, gladiator props | |

Door pattern used by the mini games:

- Drop, then slide: progress 0-1/3 drops each door 3.2 studs, 1/3-1 slides it `dir * dist` along X from ClosedPivot.
  About 30 steps per second, smoothstep easing.
- Falling Tiles slides the full 113; Lava Rising slides 42.
- Open: `LavaPit:SetAttribute("Open", true)` and enable its PointLights. Turn both off after the doors close.
- Close in cleanup, after players are moved out (start ~0.5 s later in a `task.delay`).
- The client script LavaFX animates the lava while `LavaPit.Open` is true.

Lava moat (Floor.LavaMoat): a hidden lava ring under r 176-194 (walls to -50, lava -40, bed -50, 16 lights;
attributes Open, LavaY, InnerR 176, OuterR 194). It is under ArenaSand and SandCollision. A mode opens it by
removing the sand above it. Nothing solid is under the sand except SandCollision: a mode that removes sand
must expect open space below.

## Reusable assets (ServerStorage.MiniGameAssets)

Stored at their final raised position; clone into `workspace.Arenas`.

| Asset | Parts | Notes |
| --- | --- | --- |
| SiegeTower | ~356 | PrimaryPart = Floors.GroundDeck. Made by a generator script: hand edits are lost on regeneration |
| LavaBarrier | 192 | 64 glass panels at r 211, Y 0.5-124.5, bronze posts, rope chains. Also holds a flood inside r 211 |

## Water system (hidden until a game shows it)

| Object | Where | How to use it |
| --- | --- | --- |
| RomeCity.ColosseumAqueduct | Water tower to the castellum | Decorative; top water strip always visible |
| Lobby.Colosseum.AqueductCascade | Arcade arch at 286.4 deg, 12 chute segments, over the wall lip at r 219 | ChuteWater and Waterfall are hidden: set Material from attribute ShowMaterial (Glass), Transparency from ShowTransparency (0.25). Enable Splash on SplashPoint parts and Mist on BasinSplash |
| AqueductCascade.FloodWater | Cylinder r 220, Y 1.2 | Attributes FloorY 1.2, MaxY 30. Show it the same way and raise it |
| Lobby.Colosseum.WaterInlets | Two spouts at 247 and 293 deg, Y ~24 | SluiceGate (attribute Open = false), hidden WaterStream with a disabled WaterPour emitter |

Flood sequence: open the sluice gates and show the streams; show the cascade and enable Splash and Mist; show
FloodWater and raise it on the server (~10 updates per second); raise the LavaBarrier first if the water goes
above the wall (Y 36). Reverse it all in cleanup. Decide whether the pit doors stay closed (the pit is 50 deep).
