# Overview

A Roman Colosseum party game. Everyone waits in the Emperor's Box, a random mini game runs on the arena floor,
losers return to the box, winners get coins.

Mini games in `src/minigames` (Dec 18, 2026): Falling Tiles, Lava Rising, Race to the End, Chariot Dodge,
Naval Battle, Hot Potato Torch, Mount Olympus Ball Roll, Lion Pit, Build & Battle, Balloon Battle, Ball Sumo,
Spinning Cube, Cannon Siege, Shark Platform, Medusa's Gaze, Gladiator Gauntlet, Plague Touch, Burning Village,
Chariot Race, Gladiator Duels. What is installed in the live place is in the newest entries of
[CHANGELOG.md](../CHANGELOG.md).

## Where it lives

| Item | Value |
| --- | --- |
| Place name | Baba's Mini Games (to be renamed Gladiator Minigames; not applied yet) |
| PlaceId / GameId | 123046126540152 / 10786290782 |
| Owner | ohBabamiki (UserId 12177872462). Transfer to the group Apeiron Labs (1073185176) is planned, not done |
| Saving | Cloud place with auto-save; Ctrl+S saves a version; Window > Version History |
| Max players | 20, set on Creator Hub: Places > Access > Maximum Visitor Count |
| Repo | babamike26/-private- (public, because branch protection on GitHub Free needs a public repo) |
| Model assets | Loaded by asset ID from `src/shared/ModelAssets.luau` (set, then mesh name) |

## Ground rules in Studio

- One person per area at a time (a mini game, the GameLoop, the Colosseum floor). The place auto-saves and the last
  write wins. Claim the area with an issue or a lock first ([coordination.md](../coordination.md)).
- Do not move the Colosseum. Everything is aligned to the arena centre at (0, y, 0). If it moves, Ctrl+Z, or put it
  back so `Lobby.Colosseum.Floor.LavaPit.Lava` is at X = 0, Z = 0.
- Build in edit mode, never during Play. Changes made while Play runs are lost when it stops.
- Clear the selection before you fly the camera (`game:GetService("Selection"):Set({})`). A selected model plus
  one drag moves it.
- Agree big structural changes (arena wall, floor, lava pit, game loop) first: every mini game depends on them.
