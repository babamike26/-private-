# Game loop, mini game contract and scripts

A mini game is one ModuleScript in `src/minigames` (ServerStorage.MiniGames) with `Name`, `Description` and
`Run(ctx)`, which returns the winners. The GameLoop picks it up by itself. Every ModuleScript directly in that
folder counts as a mini game, so shared code goes in `src/shared`.

## Round lifecycle (`src/server/GameLoop.server.luau`)

- Lobby countdown: `INTERMISSION` = 15 s, needs `MIN_PLAYERS` (1 now; set to 2 before publishing).
- Pick from a shuffled playlist: no game repeats within `NO_REPEAT_WITHIN` = 2 rounds, unless the ServerStorage
  attribute ForceGame names one.
- Participants = players without the AdminMode attribute, plus Studio test bots (`src/shared/TestBots.luau`).
- `require` the module and call `Run(ctx)`; it returns an array of winners.
- Winners get `WIN_COINS` = 10 and +1 Wins; everyone who played gets `PLAY_COINS` = 2 via [PlayerData](player-data.md), which mirrors saved totals to leaderstats.
- Everyone returns to the Emperor's Box.

## ctx

| Field | What it does |
| --- | --- |
| ctx.Players | Participants at the start |
| ctx.StartCount | How many started |
| ctx.FloorY | Arena floor height (1.4) |
| ctx.GetAlive() | Players still in the round |
| ctx.IsAlive(player) | Is this player still in |
| ctx.Eliminate(player) | Knocks them out and teleports them to the box |
| ctx.Teleport(player, cframe) | Moves a player's character |
| ctx.GetRoot(player) | HumanoidRootPart, or nil |
| ctx.SetStatus(text) | Top status bar (ReplicatedStorage.Status) |
| ctx.ShouldContinue() | False when the round should end |
| ctx.Cleanup | Cleanup helper used by the loop |

A change to ctx or the loop needs the GameLoop lock and the review for a risky PR
([Review by risk](../pull-requests.md#review-by-risk)).

## Rules for a module

- Build the round's parts in `workspace.Arenas` (clone big builds from ServerStorage.MiniGameAssets); destroy them
  at the end.
- Wrap the main loop in `pcall` so an error still ends the round and resets the arena.
- Players who are being knocked out (burning in lava) are not winners.
- Put slow resets (draining, lowering, closing doors) in `task.delay(0.5, ...)` after returning the winners.
- Test bots are tables, not Players. Use the TestBots helpers (`fireClient`, `setNetworkOwner`,
  `playerFromCharacter`, `container`) instead of `FireClient`, `SetNetworkOwner(player)` or
  `GetPlayerFromCharacter`.
- Bots for a mode: BotKit (`src/shared/BotKit`, see [botkit.md](../botkit.md)).
- Meshes: `require(ReplicatedStorage.ModelAssets)`, load with `AssetService:CreateMeshPartAsync`, and keep the
  plain parts as a fallback when a mesh fails.

## ForceGame

In edit mode, set the ServerStorage attribute ForceGame to a module name and every round plays that game. An empty
string goes back to random. Setting it during Play does not work. In the live place it needs the ForceGame lock.

## Scripts and remotes

| Script | Location | What it does |
| --- | --- | --- |
| GameLoop | ServerScriptService | Countdown, game pick, rounds, coins and wins, box teleports |
| AdminServer | ServerScriptService | Admins = ADMIN_NAMES {"ohBabamiki"} + the place creator; IsAdmin / AdminMode via AdminRemote |
| MiniGames.* | ServerStorage | One module (or folder) per mini game |
| AdminClient | StarterPlayerScripts | Admin panel: fly (F), noclip (N), fly speeds 40/120/350, walk 50, teleports |
| FlagWaver, LavaFX, CameraFocusClient, ArenaCrowd | StarterPlayerScripts | Banners, lava effects, camera focus, crowd |
| <Mode>Client | StarterPlayerScripts | Per-mode input and effects |
| StatusClient | StarterGui.StatusGui (Studio only) | Status bar text |
| TopBoardsUpdater | Colosseum.TopBoards (Studio only) | Wins / Coins boards every 2 s |
| EmperorDialog | Emperor model (Studio only) | Dialog conversations |

| Remote / value | In ReplicatedStorage | Used for |
| --- | --- | --- |
| Status | StringValue | Status bar text |
| AdminRemote | RemoteEvent | SetAdminMode from the admin panel |
| CameraFocus | RemoteEvent | Server -> client: look at a Vector3 |

Modes create their own RemoteEvents at runtime (TorchThrow, NavalCombat, ChariotRaceWhip, ChariotRaceDrive, BuildBattle and others).
Validate every value that comes from a client.

Admin mode: the bottom-left toggle takes an admin out of the rounds. Teleports include the box, arena centre,
top of the Colosseum (0, 195, -363), the south gate, the arch, temples, palace, watchtower and both aqueducts.
