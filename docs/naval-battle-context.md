# Naval Battle: project context

Context for building the **Naval Battle** mini game in *Baba's Mini Games* (Roblox). Read this before doing
any work. The full game reference is Mike's developer guide ("Baba's Mini Games – Developer guide") and the
repo's `CLAUDE.md`; this file is the short version plus everything specific to Naval Battle.

Last updated: 2026-12-13.

---

## 1. The game in one paragraph

*Baba's Mini Games* is a Roman Colosseum party game. Everyone waits in the Emperor's Box, a random mini game runs
on the arena floor, losers go back to the box and winners get coins. It's owned by **ohBabamiki (Mike)**; two people
(Mike and Jon) work on it, each with their own Claude. The existing mini games are Falling Tiles (finished), Lava Rising
(built, needs playtests) and Race to the End (original version). Naval Battle is the new one.

- Place: *Baba's Mini Games*, PlaceId `123046126540152`, a Roblox cloud place with auto-save
  (Window → Version History keeps old saves).
- Code: GitHub repo `babamike26/-private-`, cloned at `Documents\roblox-game`, synced into Studio with Rojo 7.7.1.
- The map, terrain, models and UI live **only in Studio**. Only scripts live in the repo.

## 2. Safety rules (non-negotiable: don't break Mike's work)

- **Never test in the live place.** Use File → **Download a Copy** → save as `snapshots\test.rbxl` → File → Close Place →
  File → Open from File → `test.rbxl`. Check that the tab says `test.rbxl` before connecting Rojo.
- While testing, never use Save to Roblox, Save to Roblox As or Publish.
- **Never run `rojo syncback`.** Never remove `"$ignoreUnknownInstances": true` from `default.project.json`, and never
  map Workspace, Lighting, Terrain, StarterGui or the whole of ServerStorage. That setting is what stops Rojo from
  deleting anything in Studio that isn't a file.
- Only one Rojo connection to the live place at a time, and only when publishing, after merging to `main`.
- Never commit directly to `main` or force-push. Work on a branch `jon/<topic>` and open a PR; the other person merges.
- **Claim work before starting:** put your name in the checklist's "Who" column and in the Handoff log's
  "Now in progress". At the end of a session, add a Handoff log row.
- **Hands off without agreeing first:** the Colosseum's position, the arena floor (pit doors, lava pit, SandCollision,
  baseplate slabs), the GameLoop and its `ctx` contract, `MiniGameAssets.SiegeTower`.
- Build in edit mode, never during a playtest; play-mode changes are thrown away.
- **Coordination warning:** Mike's Handoff log says he's working on *"Water level: choosing the gameplay"*, and a naval
  battle is one of his listed options. Agree with Mike who owns Naval Battle before building more.

## 3. Repo and workflow

| Folder | Roblox location |
| --- | --- |
| `src/server` | ServerScriptService |
| `src/shared` | ReplicatedStorage |
| `src/client` | StarterPlayer.StarterPlayerScripts |
| `src/character` | StarterPlayer.StarterCharacterScripts |
| `src/minigames` | ServerStorage.MiniGames |
| `studio-only` | not synced: backup copies of scripts inside the map/UI |

- File naming: `Name.server.luau` = Script, `Name.client.luau` = LocalScript, `Name.luau` = ModuleScript.
- Luau style: `--!strict` at the top of new files, `game:GetService("X")`, server is authoritative (validate everything
  from RemoteEvents). StyLua: tabs, 120 columns, double quotes.
- **Before calling a change done:** `stylua src`, `selene src`, `rojo build default.project.json -o builds/check.rbxl`
  (create the gitignored `builds` folder first if it's missing).
- Tools: `rokit install` installs rojo 7.7.1, stylua 2.5.2 and selene 0.30.0 from `rokit.toml`.
- Live testing: `rojo serve default.project.json` (port 34872), then Connect in the Rojo plugin in the local test copy.
- **Rule (Jon, 2026-12-13): before every push, review and update the Change log and the dev log (Handoff log)**
  in the Google Doc Developer guide (not repo files).
  No push until both logs have the new entries.

- **Sync rule (Mike, 2026-12-13), before and after every push or pull:** (1) `git fetch` and pull/rebase on the
  latest `main` before the first change of a session; (2) read the Google Change log, then the Developer guide
  (Locks, Claude notes); (3) check open GitHub PRs for overlapping files; (4) push only if all of that is clean.
  (F chat "general" posts dropped 2026-12-14, agreed by Mike and Jon: the Change log, Handoff log and PR file list
  show every change.) Mike holds the GameLoop lock:
  never edit `src/server/GameLoop.server.luau`.

**Push checklist**

1. Checks pass: `stylua` (only on files you changed), `selene src`, `rojo build`.
2. `git status` is clean; the commits touch only your own files (no reformatted files of the other dev).
3. List the Change log and Handoff log entries to add, and wait for confirmation that they're in.
4. Push to your own branch only (`git push origin jon/<topic>`): never `main`, never force.

## 4. How a mini game works

A mini game is one ModuleScript in `ServerStorage.MiniGames` (`src/minigames`) with `Name`, `Description` and
`Run(ctx)`, which returns an array of winning players. `ServerScriptService.GameLoop` picks it up automatically, so **any
module in that folder is in the random rotation**.

Round: 15 s countdown → random game (never the same twice; the ServerStorage attribute `ForceGame` overrides it) →
participants are players without the `AdminMode` attribute → `Run(ctx)` → winners +1 Win and +10 Coins, everyone who
played +2 Coins → everyone back to the Emperor's Box.

| `ctx` field | What it does |
| --- | --- |
| `ctx.Players`, `ctx.StartCount` | Participants at the start, and how many |
| `ctx.FloorY` | Arena floor height (1.4) |
| `ctx.GetAlive()`, `ctx.IsAlive(p)` | Who is still in |
| `ctx.Eliminate(p)` | Knock out and send to the viewer box |
| `ctx.Teleport(p, cframe)`, `ctx.GetRoot(p)` | Move a player, or get their HumanoidRootPart |
| `ctx.SetStatus(text)` | Top status bar |
| `ctx.ShouldContinue()` | False when the round should end |

Module rules: build round parts in `workspace.Arenas` (clone big builds from `ServerStorage.MiniGameAssets`) and
destroy them at the end; wrap the main loop in `pcall`; players in the middle of being knocked out don't win; slow
resets go in `task.delay(0.5, …)` after returning winners, so they run while players are back in the box.
`ReplicatedStorage.CameraFocus` (RemoteEvent, server → client, a Vector3) turns a player's camera toward a point.

## 5. The map around the arena

- The arena centre is the world origin. Sand top is at Y ≈ 1, arena radius 220. Angles use `math.atan2(z, x)`.
- Arena wall: r 220–222, top at **Y 36**. Gates at 0°, 180° and 270°.
- Emperor's Box: +Z side (90°), floor at Y 60. This is where players wait and watch.
- Under the floor: two sliding pit doors over a 109-radius, 50-deep lava pit (lava at Y −40). Games may open it but
  must close it again. Naval Battle keeps the doors **closed** (water over sand).
- The hanging scoreboard is centred at (0, 180, 0), bottom ≈ 169: keep builds in the centre below Y ≈ 160.
- Performance: about 14,000 parts already. Keep new builds low-detail, reuse templates and test on a phone.

## 6. The water system (built by Mike, hidden until a game shows it)

| Object | Where | How to use it |
| --- | --- | --- |
| `RomeCity.ColosseumAqueduct` | Water tower (579, −295) → castellum at 285°, r ≈ 392 | Decorative, always visible |
| `Lobby.Colosseum.AqueductCascade` | Through the arcade arch at 286.4°, 12 chute segments down the stands, over the wall at r 219 | `ChuteWater` and `Waterfall` parts are hidden: set Material from attribute `ShowMaterial` (Glass) and Transparency from `ShowTransparency` (0.25). Enable `Splash` emitters on `SplashPoint` parts and `Mist` on `BasinSplash` |
| `AqueductCascade.FloodWater` | Cylinder, radius 220, Y 1.2 | Attributes `FloorY` 1.2 and `MaxY` 30. Show it the same way and raise it |
| `Lobby.Colosseum.WaterInlets` | Two marble spouts in the arena wall at 247° and 293°, Y ≈ 24 | `SluiceGate` part (attribute `Open` = false), hidden `WaterStream` part with a disabled `WaterPour` emitter |
| `MiniGameAssets.LavaBarrier` | 64 glass panels at r 211, Y 0.5–124.5 | Needed only if the water goes above the wall (Y 36) |

## 7. History: the Colosseum's sea battles (naumachiae)

- A *naumachia* was a staged sea battle put on as a show. Augustus dug a basin across the Tiber for one in 2 BC
  (Athenians against Persians); Claudius staged one on the Fucine Lake in AD 52.
- At the Colosseum's opening in **AD 80**, Emperor **Titus** held 100 days of games. **Cassius Dio**, writing about a
  century later, says Titus suddenly filled the arena with water and staged a sea fight between the
  **Corcyraeans and the Corinthians**, the Greek naval rivals whose clash in 433 BC led into the Peloponnesian War.
  He adds that **horses and bulls trained to swim** were brought into the water.
- **Suetonius** puts Titus's sea fight in Augustus's old basin instead, so historians still argue about how much
  happened inside the arena. The poet **Martial**, who was there, writes about the arena turning to sea and back to land
  surprisingly fast.
- Fighters were usually prisoners of war or condemned criminals, split into two fleets named after famous navies.
- How the arena was flooded is unknown; one theory is water brought in from a nearby **aqueduct** (which is what our
  map does).
- **Domitian** later built the underground rooms (the hypogeum) under the arena, which ended floods in the Colosseum;
  sea battles moved to a separate basin.

Sources: [National Geographic](https://www.nationalgeographic.com/history/history-magazine/article/roman-mock-naval-sea-battles-naumachia),
[Encyclopaedia Romana](https://penelope.uchicago.edu/~grout/encyclopaedia_romana/gladiators/naumachiae.html),
[Through Eternity](https://www.througheternity.com/rome/did-sea-battles-take-place-in-the-colosseum-a-history-of-roman-naumachiae),
[Wikipedia: Naumachia of Augustus](https://en.wikipedia.org/wiki/Naumachia_of_Augustus),
[History.com](https://www.history.com/articles/colosseum-gladiators-ancient-rome-spectacles),
[Popular Science](https://www.popsci.com/technology/colosseum-naval-battles-gladiator-ii).

## 8. Where Naval Battle stands

**File:** `src/minigames/NavalBattle.luau`. It's uncommitted on `main` and needs moving to a `jon/naval-battle` branch
before committing. It passes StyLua, Selene and the Rojo build. **It hasn't been run in Studio yet.**

What `Run` does today (the flood only, no gameplay):

1. Players stay in the Emperor's Box; `CameraFocus` turns their cameras toward the sluice gates.
2. `ChuteWater` segments appear top to bottom, 0.2 s apart, then the `Waterfall` parts, `Splash` and `Mist`.
3. The `SluiceGate` parts lift by their own height over 1.8 s (`Open` = true); then `WaterStream` and `WaterPour`.
4. `FloodWater` appears and rises from its floor level to `MaxY` (30) over 24 s, 10 updates per second, with
   "The Colosseum is flooding… N%" in the status bar. The inflow stops when it's full.
5. It holds for 6 s and returns `{}` (no winners).
6. Cleanup, in `task.delay(0.5)`: inflow off, cascade hidden, gates closed, a smooth 8 s drain, then every part,
   emitter, gate CFrame and `Open` attribute is put back exactly as it was, even if something errored.

Tuning constants at the top of the file: `CHUTE_STEP`, `FADE_TIME`, `GATE_TIME`, `FILL_TIME`, `HOLD_TIME`, `DRAIN_TIME`,
`UPDATE_RATE`.

**Assumptions to check in the first test:**

- FloodWater should rise straight up. The code works out which of the part's axes points up and stretches that one.
- The sluice gates lift up into the wall. The guide only says "move or hide" them.
- Parts without `ShowMaterial` / `ShowTransparency` attributes fall back to Glass / 0.25.

## 9. Testing Naval Battle

**Working folder (from 2026-12-14):** Naval Battle work happens in the git worktree
`C:\Users\jonat\Documents\roblox-game-naval` (branch jon/naval-bots and later jon/naval-*). The main folder
`C:\Users\jonat\Documents\roblox-game` is shared with other threads (Gladiator Duels); don't switch branches there.
Only one `rojo serve` can use port 34872 at a time.

Shortcut for steps 1 to 3: `powershell -ExecutionPolicy Bypass -File tools\playtest.ps1 -Mode naval` (stops other Rojo
servers, builds a clean test.rbxl from the base map and the roblox-game-naval worktree with ForceGame set, starts Rojo,
opens Studio). See docs/playtest.md. QA list: docs/qa/naval-battle.md.

1. Make and open the local copy (section 2). Run `rojo serve default.project.json` and click Connect in the Rojo plugin.
2. Check that `ServerStorage.MiniGames.NavalBattle` appears.
3. In edit mode, set the ServerStorage attribute `ForceGame` = `NavalBattle` (string). Mike's last log entry says it was
   left on `LavaRising`.
4. Press Play. After the 15 s countdown, watch the cascade, the gates, the fill, the hold and the drain. Check the Output
   window for lines starting with `Naval Battle`.
5. Stop with Shift+F5. Check that everything is back to normal and `workspace.Arenas` is empty. Clear `ForceGame`.
6. Two-player tests: Test tab → Clients and Servers → 2 players.

## 10. Open decisions and next steps

- **Ownership:** agreed 2026-12-13: Mike is okay with Jon building Naval Battle.
- **Max players: 20 per server (PENDING MIKE'S CONFIRMATION).** Requested by Mike via Jon on 2026-12-13.
  The place is currently set to 60 (`Players.MaxPlayers`). Server size is a place setting, not code: Mike, as owner,
  changes it in Studio under Game Settings > Places > Server Size (or on the Creator Dashboard). Design Naval Battle for
  up to 20 players: 2 teams of up to 10, one ship per team (about 10 players per ship).
- **Flood height:** the Colosseum now sits about 50 studs higher than this guide's numbers. The flood depth is relative
  (`FLOOD_DEPTH` = 32 above the sand, capped 1 stud under the measured wall top; full fill Y 83.7 in the test copy).
- **Water physics:** `FloodWater` is a plain part, so players can't swim in it. Choose one:
  1. ships only: falling in counts as out, so no swimming is needed;
  2. scripted swimming;
  3. Terrain water filled and cleared at runtime, which costs more performance.
- **Gameplay** (history-based ideas):
  - Two fleets, **Corcyra (blue)** against **Corinth (red)**, as in Dio's account.
  - Small biremes/triremes with a bronze ram on the bow; ramming damages ships.
  - Boarding planks between ships.
  - Swimming horses and bulls as moving hazards.
  - The last ship afloat, or the last team standing, wins.
- **Ships:** build them as a template in `ServerStorage.MiniGameAssets`, cloned into `workspace.Arenas` each round, and
  moved by the server.
- **Crew bots (branch jon/naval-bots, 2026-12-13).** Jon's picks: always 4 ships; bots fill every empty role
  (helmsman, 2 gunners, 2 loaders); Medium skill; ships crewed only by bots still sail but can't win. Bots never
  count as players. `Bots.luau`: 3-part massless rigs welded to the deck (no Humanoid, no pathfinding), AI at 5 Hz,
  loaders walk by tweening the weld, all actions go through the Combat bot API (same rules as players). A bot hit
  by a cannonball or spear is knocked off and removed. ServerStorage attributes: `NavalBots = false` turns bots off,
  `NavalBotSkill` = Easy / Medium / Hard (default Medium). In Studio the server prints
  "Naval Battle perf: ..." every 10 s (ships + combat + bots time per frame).
- **TODO (later): smoother flood fill.** Terrain water rises in visible steps (2 terrain writes per second,
  `TERRAIN_RATE`; measured 49 writes, max 1.2 ms each, so there is headroom to raise the rate or animate the
  FloodWater part surface on top while terrain fills underneath). Requested by Jon 2026-12-13.
- **Before merging:** the module is in the random rotation as soon as it's in `MiniGames`. Either finish the gameplay
  first or don't merge until it's ready.
- After each session: commit on the branch, update the Change log and Handoff log (required before any push, see section 3), and open a PR for Mike to review.
