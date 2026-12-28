# Change log

The full record of changes to the game: what changed and why, where (Studio path or repo file), exact values

(old -> new), and what the other side must know. Newest first.

Add the entry in the same PR as the change, at the top, under a heading `## <Mon D, YYYY> (<HH:MM> PT) - <who> + Claude`,

with one `###` sub-heading per change. Say whether it is a repo change or a Studio change (map, models, Studio-only

scripts). Studio-only changes get their own small PR with only this file.

Entries before Dec 18, 2026 were copied from the Google Doc "Baba's Mini Games - Change log", now a read-only archive.

## Dec 27, 2026 (22:06 PT) - Mike + Claude

### Player box overhaul: builder for the grand hall, and the shop display (repo, #152)

Mike asked for the Emperor's Box to become one grand hall on the upper level: the Emperor on a raised dais close
to the rail, an open shop with a shopkeeper, leaderboards, spawn pads on pedestals at the back, and the games
still in view. The map is not changed by this PR. It adds the tool that builds the hall into a copy of a place
file, and one server script.

New tools/hall/build_grand_hall.luau: `lune run tools/hall/build_grand_hall.luau <in.rbxl> <out.rbxl>`. It reads
one place file and writes another; it never touches an open place. In the output:
- ViewerBox keeps Emperor, Throne, the two PraetorianGuard models and ViewerSpot (now at 0, 61.5, 235). The
  SpectatorGallery, Stairs, the old box shell and the old ShopHall hallway and room are removed.
- 75 parts of Seats, Walls and Decor inside x -84..84, z 226..288 above y 59.5 are removed (Tier2Row0 to 4, Wall1,
  Wall1Cap, the niche arches, the sign poles).
- ViewerBox.GrandHall: floor top at y 61, x -88..88, z 226..288, ceiling at y 95; eight columns and a low rail
  on the open front with an unseen wall `FrontGlass` above the rail; pylons x 84..108 and a back mass z 288..304
  that close the cut in the stands; 12 posts named `Support` under the front (Chariot Race shortens those).
- ViewerBox.ThroneRoom: a three-step dais, top at y 67; Throne and Emperor moved by (0, +6, +7).
- Colosseum.ShopHall.Fixtures at the +X wall: `CounterTop` at (71.5, 64.9, 265), `DisplaySlot1` to `DisplaySlot6`,
  `ShopkeeperSpot`, a static `Shopkeeper`. Shop.server.luau finds the counter as before.
- TopBoards: GalleryBoard_Wins and GalleryBoard_Coins on the -X wall (22 x 16); Board_Wins, Board_Coins, their
  frames and posts moved 44 studs outward and 6 back; the roof sign raised 16.
- Lobby: 9 SpawnLocations on pedestals at z 281.5 (LobbySpawn is the one at x -21). GameLoop already picks a
  random SpawnLocation under Lobby.

New src/server/ShopDisplay.server.luau: shows the coin items of Cosmetics.Catalog (picture, name, price) on
ShopHall.Fixtures.DisplaySlot1..N, as many at a time as there are slots, changing every 9 s. It does nothing when
there are no such slots.

Where it stands: built into `Babas Mini Games GRAND HALL Dec27.rbxl` on Mike's PC from the Dec 16 test copy (a
backup of that copy was saved first). The file opens in Studio. The hall has not been looked at in Studio yet,
and nothing is in the live place. The map layout lock (#40) is held by Mike for this.

## Dec 27, 2026 (22:02 PT) - Mike + Claude

### New mode: Catapult Launch (repo, #151)

Mike's idea: every player sits in a catapult, mashes a button for 10 seconds to wind the spring, all are launched
straight up at once, and the number of presses decides how far they fly.

New files: src/minigames/CatapultLaunch.luau (server), src/client/CatapultLaunchClient.client.luau (HUD, input,
camera and the flight scenery), src/shared/CatapultFlight.luau (the flight rules, shared by both),
tests/CatapultLaunch/Flight.spec.luau.

New remote `CatapultLaunch` in src/shared/Net/Remotes.luau: client -> server `Crank` (no arguments, gap 0.05 s);
server -> client `Seat`, `Launch`, `Clear`. The server counts the cranks: the gate first, then only for a player
with a catapult, alive, in the wind phase, capped at `MAX_CRANKS = 200`. The client sends no result.

Round: catapults in a ring at r 158 facing the centre (kept 8 degrees off the pillar chains and 16 degrees off the
Emperor's Box), 4 s get ready, `WIND_TIME = 10` s of mashing (Space, click, tap, ButtonA, ButtonR2), launch. An
invisible wall at r 212, 1,500 studs high, is up for the round. Most cranks wins; a tie shares the win.

Stages by cranks: Over Rome 0, Outer space `SPACE_AT = 50`, Past the Moon `MOON_AT = 85`, Around the Sun
`SUN_AT = 120`, The Heavens `HEAVEN_AT = 150`. The Sun stage slings over the top of the Sun and straight back
(`ORBIT_TIME = 3.2` s, no stop). The Heavens stage flies past the Sun to the pearly gates, where St. Peter says
"GET BACK DOWN THERE!" and punches the player back down (`GATES_TIME = 4.4` s). Every flight ends under a
parachute (`CHUTE_TIME = 5` s). The longest flight is 27.4 s.

What the server shows everyone (visible from the Emperor's Box): each catapult's arm, spring, windlass and flag
mast follow that player's cranks; the bodies rise with a trail to at most 650 studs; the parachutes; dust on
launch and landing; the status line names the leader's stage and distance. Space, the Moon, the Sun, the gates
and the burn at the edge of the atmosphere are drawn only on the flying player's own client, 30,000 studs up.

Test players crank at 3 to 16 a second.

Tested in Studio (test copy, test players, one real client): the wind-up HUD, the camera pan behind the catapult
and the zoom into first person, all five stages, the gates scene and the punch, the parachute, the return to the
box, the results line. For the upper stages the thresholds and rise time were lowered on the test PC only.
Not seen in Studio: the burn at the edge of the atmosphere, the slingshot round the Sun, the Heavens flight
passing the Sun, the on-screen tap button on a phone, any round with two real players.

## Dec 27, 2026 (21:58 PT) - Mike + Claude

### Chariot Race: 10 test players, horses that tire, a fairer race, the pool ring sinks at the end (repo, #150)

Mike asked for at most 10 test players, better horses, a race that is fairer for everyone, and for the ring round
the pool to go into the sand with the final animation.

In src/minigames/ChariotRace/init.luau:
- `MAX_TEST_DRIVERS = 10`: more test players than this are sent to the Emperor's Box with `ctx.Eliminate`.
- Start grid: the fixed `GRID_LANES` table (10 lanes) -> one row centred across the track, `GRID_ROW_MAX = 12`,
  `GRID_SPACING = 10.5`.
- `Chariot.draft` runs before `Chariot.step` each frame; each chariot gets `catchUp = (place - 1) / (field - 1)`.
- New player attributes `ChariotStamina` (0 to 100, steps of 2) and `ChariotDraft`, set every 0.1 s.
- Cleanup: the braziers drop (1.5 s), then the pool ring sinks (2.5 s) while the pit closes.

In src/minigames/ChariotRace/Chariot.luau:
- Horses have stamina. A whip costs `WHIP_COST = 0.24`; it comes back at `STAMINA_REGEN = 0.07` per second
  (`STAMINA_REST = 0.04` right after a whip). Below `TIRED_BELOW = 0.25` top speed drops by `TIRED_LOSS = 0.07`.
- Lanes: top speed is scaled by `((RADIUS + d) / RADIUS) ^ LANE_POWER`, `LANE_POWER = 0.7`, so the outside lane is
  no longer a plain loss.
- Slipstream: 7 to 34 studs behind another chariot and within 6.5 studs sideways gives `DRAFT_BOOST = 1.05` and
  `DRAFT_REGEN = 0.05` stamina per second.
- Catch-up: up to `CATCH_UP = 0.05` more top speed for the last place, none for the leader.
- `WRECK_TIME = 2`, `RESTART_SPEED = 24`. Model attribute `Horses` = "whipped", "tired" or "".

In src/minigames/ChariotRace/Drivers.luau: test drivers pace at 0.9 to 1.0 of `Chariot.topSpeed`, pick a home lane
across the whole width, and whip only with stamina above 0.55 and speed above 40.

In src/minigames/ChariotRace/Track.luau: the pool balustrade (every part named Pool*, Baluster*, Pedestal*) is
welded to an anchored `PoolRingRoot`; `Built.ring(to, seconds)` moves it down by `RING_SINK = 6.5`. The braziers
go down with it.

In src/client/ChariotRaceClient.client.luau: a "Horses N%" bar (red below 24%, "SLIPSTREAM" while drafting), the
whip label says when the horses are too tired, and the horse animation follows the `Horses` attribute.

Tested in Studio (test copy, test players): a grid of 11, the Horses bar falling 100% -> 24% after four whips,
two full races to the finish, the braziers and the ring going into the sand. Not seen: the slipstream label, the
tired-horse look, a race with two real players.

## Dec 27, 2026 (16:00 PT) - J-Rose + Claude

### Model and picture IDs for the coin cosmetics (repo, #137)

In src/shared/ModelAssets.luau, cosmetics_v01: 0 -> 42 meshes (hats, back items, pets and the props of trails,
knock-out effects and win poses), each with a texture, a size and a center. Uploaded from J-Rose's account with
the Studio 3D importer. The largest size difference is 0.006 studs. The importer turned them half a turn about Y,
and the drawing code already turns them back.

In src/shared/Cosmetics/Catalog.luau, `image`: "" -> an image ID for the 46 items that are not titles.

New tests: every mesh item in the Catalog and every prop used by an effect has an entry, and every item except
titles has its own picture.

## Dec 27, 2026 (16:34 PT) - J-Rose + Codex

### Turn the thumb around its center

In src/shared/Cosmetics/Effects/thumbs_down.luau, v = min(1, 2t). Roll pi*v -> pi*(1-v),
Y 5-1.6v -> 3.7+1.6(1-v) with the same 0.2 sin(6t) bob, local Y 0 -> -3.1 for the tip origin.

### Follow the player's route with smaller ducks

In duck_parade.luau, EffectState.luau and src/client/CosmeticEffects.luau, scale 1 -> 0.55 for size
and center. First offset 1.45 -> 2 and spacing 1.45 -> 1.6. Straight line -> feet history with
0.05-stud sampling threshold, 7 studs of history, fixed positions at rest and reset above 20 studs.
In EffectState.luau, feet samples -> ground hits only. Freeze the path during jumps. If equipped
midair, keep one feet frame until the first ground hit replaces it.

### Put the winner on a separate stand

In own_statue.luau and CosmeticEffects.luau, stand X 0 -> 4, empty stand -> anchored local marble
copy RGB (236, 231, 220) stripped of textures, clothes, scripts, Humanoid, sounds and GUIs.
Collision, touch and query off. Trophy Y 6 + 0.25 sin(4t) -> head top + 0.3. Remove copy with stand.

### Move the lectern

In senator_speech.luau, Z -1.6 -> -2.3 -> -2.6 to clear the winner's shoes.

### Adjust grape delivery

In grape_break.luau, (1.4, 3.4 + 0.1 sin(8t), -1) -> (2.6, 4.2, -0.6) after the two-second approach.

### Land scrolls flat

In senator_scrolls.luau, Y 1.8h -> 0.1 + 1.8h, XYZ rotation (5h, n+4h, 0) -> yaw n then X tilt pi/2 + 5h.

### Lay coins flat

In senator_scrolls.luau, every third stamp keeps yaw n. Y 0.1 + 1.8h -> 0.02 + 1.8h and
X tilt pi/2 + 5h -> 5h. Scrolls retain the quarter turn.

### Smooth plain parts

In CosmeticEffects.luau, top and bottom surfaces default -> Smooth.

### Give the crumbling figure legs and a head

In statue_crumble.luau, 18 blocks in six rows of three -> 14 in rows of 2, 2, 3, 3, 3, 1.
Break timing and motion unchanged.

### Preload cosmetic meshes

In src/client/Cosmetics.client.luau, immediate cache -> protected PreloadAsync before caching.

### Request props on equip

In src/client/CosmeticEffects.luau, first use -> first equip for trails, knock-outs and win poses.
Request each distinct template once per item ID before the inactive return, including both scroll and coin.

### Verify the effects

Updated docs/specs/cosmetics.md and expanded tests/Cosmetics/Effects.spec.luau for scroll and coin poses, standing jumps,
spacing, turns, stationary rotation and teleport reset. StyLua on changed Luau and Rojo build passed.
All 153 Lune tests passed. No Studio playtest or visual check of loaded meshes, avatar copies, surfaces or preload timing.

## Dec 27, 2026 (15:45 PT) - J-Rose + Codex

### Add MakeNoMistakesPlease to the admin list (repo, #143)

In `src/server/AdminServer.server.luau`, `ADMIN_NAMES` changed from `{ "ohBabamiki" }` to `{ "ohBabamiki", "MakeNoMistakesPlease" }`.
Added one test in `tests/Admin/AdminRules.spec.luau` that checks both names regardless of case and rejects another name under group ownership.

All 148 Lune tests, StyLua on both changed Luau files and the Rojo build passed. Selene could not load the Roblox API dump offline.
Admin access was not verified in Studio. Live install still pending.

## Dec 27, 2026 (13:48 PT) - J-Rose + Codex

### Admin access under group ownership (repo, #143)

In `src/server/AdminServer.server.luau` and new `src/server/AdminRules.luau`, the owner check changed from
`player.UserId == game.CreatorId` -> `game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId`.
The case-insensitive full-name list stays `{ "ohBabamiki" }`. Install both server files together before the group transfer (#42).

Lune passed 137/137, including six new cases in `tests/Admin/AdminRules.spec.luau`. StyLua and Rojo build passed.
Selene could not load the Roblox API dump offline. Studio and live group ownership were untested.

## Dec 27, 2026 (13:42 PT) - J-Rose + Claude

### Rounds count toward earned items (repo, #136)

src/server/GameLoop.server.luau. After the rewards, PlayerData.finishRound(player, module name, won) runs for every participant.
A round that ended with a script error does not count, so it cannot break a streak. ctx and the coin amounts are unchanged.

## Dec 27, 2026 (12:07 PT) - J-Rose + Codex

### Browse and wear cosmetics (#136, part 3)

New repo files src/client/ShopClient.client.luau, src/client/ShopView.luau,
tests/Cosmetics/ShopView.spec.luau and docs/qa/shop.md. No shop screen -> 72x44 left HUD
button and counter access, 7 slots, 57 items, 2 to 4 grid columns and 1 server-backed action.
Empty images -> names on rarity colours. Member and Robux items -> Coming soon.
The screen closes when RoundState becomes "in", so
knocked-out players can shop. Chat and the player list hide while it is open. Lune passed Cosmetics 6/6, Net 16/16
and PlayerData 14/14. Rojo build and targeted StyLua passed. Studio layout, input,
live saves and multiplayer were not seen.

## Dec 27, 2026 (12:03 PT) - J-Rose + Codex

### Serve private coin shop requests (#136, part 2)

Repo files src/server/Shop.server.luau (new), src/shared/Net/Remotes.luau, tests/Net/Remotes.spec.luau
and tests/Net/Shop.spec.luau (new). No shop remote -> ReplicatedStorage.CoinShop with per-player gaps
of 0.2 s for Buy(id), 0.2 s for Equip(slot, id or "") and 0.5 s for Sync(). Only the sender gets
State with loaded, coins, owned and equipped. No prompt -> "Open shop" on
Workspace.Lobby.Colosseum.ShopHall.Fixtures.CounterTop when present. Only the triggering player gets Open.
Lune passed Net 16/16 and PlayerData 14/14. Rojo build and targeted StyLua recheck passed.
Studio prompt placement and live multi-client delivery remain unverified.

## Dec 27, 2026 (12:01 PT) - J-Rose + Codex

### Save coin purchases, equipment and round rewards (#136, part 1)

Repo files src/server/PlayerData.luau, src/shared/PlayerDataRules.luau, new src/shared/ShopRules.luau,
tests/PlayerData/data.spec.luau and docs/guide/player-data.md. Version 1 -> 1. Unused owned and equipped
maps -> saved id-to-true and slot-to-id maps. Missing modeWins and streak -> {} and 0. Win -> +1 for the
mode and streak, loss -> streak 0. Replay pending results once. No cosmetic attributes -> 7 Cosmetic_<Slot>
strings (empty -> ""). New buy and equip checks use the catalog. Grants start at 25/50/100 total wins,
10 NavalBattle wins, 3 consecutive wins or 10 different modes won.

PlayerData Lune 14/14, Rojo build and targeted StyLua passed. Selene could not load the Roblox API dump.
Studio, live saves and gameplay untested.

## Dec 27, 2026 (13:25 PT) - J-Rose + Codex

### Falling Tiles ground detection (repo, #137)

src/client/CosmeticEffects.luau and docs/specs/cosmetics.md. Raycast exclusions went from character only
to character plus Workspace.Lobby.Colosseum.Floor.LavaPit when present. LavaBed can no longer replace
the last tile for knock-outs or receive trail stamps. Lune passed 131/131, StyLua passed on the changed
file and Rojo built successfully. Knock-out positions and trail stamps were not checked in Studio.

### Grounded trails and knock-outs (repo, #137)

src/client/CosmeticEffects.luau and src/shared/Cosmetics/EffectState.luau. Fixed trail stamps went from feet
to collidable ground hits down to 1.5 studs below feet, excluding the character. Following trails still use feet.
KO origin went from last feet to last ground this round, falling back to feet. tests/Cosmetics/Effects.spec.luau
passed the 30-stud fall, round reset and airborne oil checks. Live raycasts were unseen in Studio.

### Knock-out range (repo, #137)

src/shared/Cosmetics/EffectState.luau. KO camera range 150 -> 350 studs. Other effects stayed at 150.
tests/Cosmetics/Effects.spec.luau passed at 234 and 350 visible, 351 hidden. Emperor's Box view unseen in Studio.

### Rose petal landing (repo, #137)

src/shared/Cosmetics/Effects/rose_petals.luau. Petals per stamp 3 -> 2, landing time 1/1.4 s -> 0.4 s,
cap unchanged at 20 pieces. tests/Cosmetics/Effects.spec.luau verified both petals stayed flat and the cap held.
Updated docs/specs/cosmetics.md for all three changes. Lune Cosmetics passed 39/39, scoped StyLua and Rojo build
passed. Movement at 16 studs/s was unseen in Studio.

## Dec 27, 2026 (12:34 PT) - J-Rose + Codex

### Flat cosmetic effects (repo, #137)

In src/shared/Cosmetics/Effects/, Ball -> Block with a Sphere SpecialMesh. Sizes stayed the same in
rose_petals.luau (0.28, 0.06, 0.45), olive_oil.luau (1.7, 0.06, 2.4), jupiter_says_no.luau
(piece 8, 3, 0.08, 3) and jupiter_storm.luau (pieces 1-3, 1.65, 1.1, 1.5).
tests/Cosmetics/Effects.spec.luau now rejects unequal-axis Balls and checks those meshes.
Lune Cosmetics passed 36/36. Rendering was unseen in Studio.

### First-person visibility (repo, #137)

src/client/Cosmetics.client.luau and docs/specs/cosmetics.md. Hat and Back went from fixed transparency
to max(anchor.Transparency, anchor.LocalTransparencyModifier) each frame. Title went from always enabled
to enabled only when Head.Transparency < 1. Lune mocks passed. Camera behavior was unseen in Studio.

### Mesh retries (repo, #137)

src/client/Cosmetics.client.luau went from 1 silent attempt to at most 3 per id, 5 seconds apart,
with 1 warning on final failure. Lune mocked failure and recovery passed. Live loading was unseen in Studio.

### Context comment (repo, #137)

src/server/GameLoop.server.luau moved the toolbox comment from above setRoundState to above makeContext.
Rojo build and scoped cosmetics StyLua passed. No Studio playtest.

## Dec 27, 2026 (12:07 PT) - J-Rose + Codex

### Winner poses (repo, #137 part 3)

In src/client/CosmeticEffects.luau, src/shared/Cosmetics/EffectState.luau and src/shared/Cosmetics/Effects/{lyre_solo,stick_horse,grape_break,own_statue,senator_speech}.luau, 0 -> 5 poses. Props follow winners for 0 -> 5 s within 150 studs. Only props move. Tests in tests/Cosmetics/WinPose.spec.luau cover prop selection, timing, range, swaps and cleanup. Studio alignment and particles await mesh upload.

### Studio cosmetic preview (repo, #137 part 3)

In src/client/Cosmetics.client.luau, src/shared/Cosmetics/Rules.luau and docs/specs/cosmetics.md, no preview -> Workspace.CosmeticPreview overrides listed slots on players and test bots in Studio. WinPose.spec.luau checks parsing and catalog IDs. Lune Cosmetics passed 36/36, scoped StyLua and Rojo build passed. Static check found drawing paths for 57/57 items across 7/7 slots. Studio bot replication and gameplay remain untested.

## Dec 27, 2026 (12:04 PT) - J-Rose + Codex

### Trails (repo, #137 part 2)

In src/client/Cosmetics.client.luau, src/client/CosmeticEffects.luau, src/shared/Cosmetics/EffectState.luau and src/shared/Cosmetics/Effects/*.luau, 0 -> 7 trails within 150 studs. Up to 20 shadowless parts per player. Marks drop every 1.5 studs and fade out by 1.5 s. Four ducklings or a storm cloud follow the wearer. Tests in tests/Cosmetics/Effects.spec.luau cover item poses, the cap, range, expiry and cleanup. Studio movement and prop alignment remain unseen.

### Knockouts (repo, #137 part 2)

The same files add 0 -> 5 knockout effects, limited to 1 per player for 2.5 s at the last in-round position. Missing props stay invisible. Lune Cosmetics passed 29/29 including teleport, timing and unequip checks. Scoped StyLua and Rojo build passed. Studio replication, particles and gameplay remain untested.

## Dec 27, 2026 (12:00 PT) - J-Rose + Codex

### Cosmetic visibility and round state (repo, #137 part 1)

Added src/shared/Cosmetics/Rules.luau and tests/Cosmetics/Rules.spec.luau. No visibility checks -> the hide table in docs/specs/cosmetics.md for all 57 items. In src/server/GameLoop.server.luau, RoundMode goes from absent -> "" -> module name during Run -> "". RoundState goes from nil -> "in" at start, "out" on elimination or death, "won" for winners, then nil at countdown. Bots mirror changes on their characters. No ctx or reward changes. Lune Cosmetics passed 15/15. Studio round transitions and bot replication remain untested.

### Hats, backs, pets and titles (repo, #137 part 1)

Added src/client/Cosmetics.client.luau. No rendering -> 150-stud range, hats scaled by head width / 1.2, backs by torso width / 2, pets 4 studs behind and 2 right with a 40-stud snap, titles up to 60 studs. In src/shared/ModelAssets.luau, cosmetics_v01 absent -> {} and center absent -> optional Vector3. Updated docs/specs/cosmetics.md from a separate lookup to direct item IDs. Missing meshes stay invisible. Lune ModelAssets passed 3/3, StyLua passed on new files and Rojo built. Selene could not load the Roblox API dump offline. No Studio or gameplay checks of placement, hiding or cleanup. Meshes await upload.

## Dec 27, 2026 (12:00 PT) - J-Rose + Claude

### Item list for the coin shop (repo, #137)

Added src/shared/Cosmetics/Catalog.luau: 57 items in 7 slots (Hat 11, Back 9, Pet 9, Trail 7, KoEffect 5, WinPose 5, Title 11). Coin prices 40, 100, 250 and 600 by rarity; 6 Legendary items are earned, 5 are the Senator VIP set, 3 are for members. Data only: nothing reads it yet, so nothing changes in the game.

Added docs/specs/cosmetics.md (decisions, defaults, where items hide), one exception line in docs/art-bible.md and tests/Cosmetics/Catalog.spec.luau.

## Dec 27, 2026 (09:12 PT) - J-Rose + Codex

### Save Coins and Wins between sessions (repo, #132)

src/server/PlayerData.luau and src/shared/PlayerDataRules.luau added. Session-only zeros -> version 1 per UserId with 0 coins, 0 wins and empty owned, equipped and receipts defaults. No saves -> UpdateAsync on join, every 120 s, leave and parallel shutdown. Lock takeover after >600 s, retry delays 1 s and 2 s. Studio defaults to memory. Initial load failures now follow the retry schedule below.

src/server/GameLoop.server.luau and src/minigames/ChariotDodge.luau changed direct leaderstats writes -> profile rewards. Play 2 -> 2 coins, win bonus 10 -> 10 coins and 1 -> 1 win, dodge 1 -> 1 coin. Updated docs/guide/game-loop.md and added docs/guide/player-data.md and docs/qa/player-data.md.

Added tests/PlayerData/data.spec.luau. Seven focused Lune tests, Rojo build and new-file StyLua passed. Selene could not initialize its Roblox library. Studio, live saves, TopBoards and human gameplay were not observed.

### Recover unclaimed sessions (repo, #132 revision)

src/server/PlayerData.luau, tests/PlayerData/data.spec.luau, docs/guide/player-data.md and docs/qa/player-data.md. Failed or refused claim for the whole visit -> one warning and retries after 3, 5, 10, then every 30 s. Temporary loaded and spendable -> both false until claim, except in memory. Success merges Coins and Wins once. Lost ownership -> no reclaim. Leave or shutdown while unclaimed -> one final attempt before save and release. Shutdown wait unbounded -> about 20 s maximum.

Focused Lune tests 7 -> 9 passed. Rojo build and focused StyLua passed. Studio, live saves, stalled shutdown timing and gameplay were not observed.

## Dec 26, 2026 (12:35 PT) - J-Rose + Claude + Codex

### Maze Race: the flesh starts behind the racers and fills the maze (repo, #129)

Replaces the closing ring. Changes `src/minigames/MazeRace/`, `src/client/MazeRaceClient.client.luau`, `tests/MazeRace/`,
`docs/specs/maze-race.md` and `docs/qa/maze-race.md`. New: `src/shared/MazeFlow.luau`, `src/client/MazeSludge.luau`.

- Course: starts spread around the edge and exit in the centre -> one start room at the edge and an exit on the far side,
  550 to 950 studs apart. The centre room is now a crossroad. The start room is at least 20 degrees from the arena gates.
- Flesh: closing ring -> sludge that waits behind the start room for 10 s, then flows through every corridor and dead end. The
  walls stay. It reaches the exit in 1.9 times the shortest walk. The round ends there.
- Catch: ring radius -> 2 studs inside the front of the racer's own corridor. A wrong turn can trap a racer.
- Look: round folds that creep down a slope, bubbles, up to 10 faces. At most 1,300 client parts.
- A gate that the flesh reaches stays open. Covered urns and tar go away. The lasso keeps 1.5 s of distance to the flesh.
- Remote `MazeRace`, `Wall` arguments: 6 -> 5 (start time, speed, ring count, flow cells, floor height).
- GameLoop, ctx, BotKit, TestBots, the arena floor and the map are unchanged.

Studio bot tests: 14 rounds on the first version and 5 on the new look, 0 log errors, about 44 to 51 fps in Studio. After the last
run, only the 2-stud catch depth and the "1 racer left" text changed. Not tested: two real players, gamepad, touch, a phone.
Winning bots finish long before the flesh reaches them, so its speed is a guess until a playtest.

## Dec 25, 2026 (22:55 PT) - J-Rose + Claude + Codex

### Maze Race is now round and fills the arena (repo, #125)

Changes `src/minigames/MazeRace/`, `src/client/MazeRaceClient.client.luau`, `tests/MazeRace/`, `docs/specs/maze-race.md`
and `docs/qa/maze-race.md`.

- Maze: 6 to 8 by 16 to 18 square cells -> 8 to 10 rings between radius 28 and 208. Racers start at the outer edge. The
  exit is the centre room, marked by a beam of light. Start spots differ by at most 8 percent in route length.
- Flesh wall: one flat wall -> a ring that closes from radius 210 to 28. Still a 10 s wait, then 1.9 times the longest
  start route at walk speed. 64 body pieces; 24 faces that thin to 12 and 6.
- Net and lasso range: 8 cells -> 160 studs along the route and 80 studs in a straight line.
- Test bots count a waypoint as reached within 5 studs.
- GameLoop, ctx, BotKit, TestBots, the arena floor and the map are unchanged.

Studio bot test, 8 rounds with the last code change except the urn handles: 68 of 70 test bots were not caught, 618 to 796
parts, 0 log errors. Not tested: two real players, gamepad, touch, a phone. The ring speed is a guess until a playtest.

## Dec 25, 2026 (19:05 PT) - J-Rose + Claude + Codex

### New mini game: Maze Race (repo)

Everyone races through a maze that is new every round. A wall of flesh chases them and eats the maze. Issue #115, spec
`docs/specs/maze-race.md`, QA list `docs/qa/maze-race.md`.

- New files: `src/minigames/MazeRace/` (`init`, `Maze`, `Rules`, `Looks`), `src/client/MazeRaceClient.client.luau`,
  `tests/MazeRace/`. New mode `mazerace` in `tools/playtest-modes.json`.
- Maze: 6 to 8 by 16 to 18 cells of 20 studs, 4 generators, 5 themes, open rooms, 2 to 5 moving gates. Unfair seeds are
  thrown away. The maze floor is 2 studs above `ctx.FloorY`, over the dais on the pit doors.
- Flesh wall: waits 10 s after GO, then a constant speed that reaches the exit in 1.9 times the shortest walk. Touch = out.
  Clients draw it; the server owns the position. Racers who are out still see it until the round ends.
- Pickups (urns, one held): lasso, net, tar pot, Medusa mask. 4 s immunity after each debuff.
- Winners: first 3 to the exit, or only the first with 5 or fewer racers. BotKit bots fill to 6 and never win.
- New remote `MazeRace`. To server: `Use`, no arguments, through `Remotes.gate`. To client: `State`, `Item`, `Rope`,
  `Debuff`, `Wall`, `Out`, `Clear`.
- New collision group `MazeRaceRacers`: racers do not collide with each other. Old groups come back after the round.
- Hides `FloorDecor` props and sand patterns inside the maze and restores them. GameLoop, ctx, the arena floor and the map
  are unchanged.

Not tested: two real players, gamepad, touch, a phone. The wall speed is a first guess until a playtest.

## Dec 23, 2026 (18:38 PT) - J-Rose + Codex

### Statue Hide shoulder swing (repo)

`src/minigames/StatueHide/init.luau` sends Swing alone -> Swing with the striker model. `src/client/StatueHideClient.client.luau` changes AnimationConstraint shoulders from sound only -> sound plus a 0 -> 80 -> 0 degree swing over 0.35 s. Motor6D keeps its server tween. Updated `docs/qa/statue-hide.md`. Mocked Lune timing, overlap, streaming and pose cleanup passed. StatueHide 11/11, StyLua and Rojo passed. Studio bot test: 114 swings measured, 80 degrees at the top, every bot arm back to normal, 0 log errors. Not tested with two real players.

### Statue Hide notice cleanup (repo)

`src/client/StatueHideClient.client.luau` changes reset from dropping the reference (about 3 s of leftover notice reported) -> destroying the notice immediately (0 s delay). Added round-end checks to `docs/qa/statue-hide.md`. Studio: "Wrong statue! Stunned" went away at once at two round ends. "Caught!" uses the same code and was not seen at a round end.

## Dec 23, 2026 (17:51 PT) - J-Rose + Codex

### Registered the uploaded StatueHide meshes

Repo change in src/shared/ModelAssets.luau. romangods_v02 absent -> 7 textured meshes (mesh ID, texture ID, size in studs).

- Jupiter 111154342752792, 106087993620794, 5.988 x 10.420 x 3.752
- Neptune 109258999934044, 122880217961271, 5.980 x 10.581 x 3.843
- Mars 110981778723445, 74692009926516, 5.454 x 10.205 x 3.508
- Minerva 78171952770449, 86727522640269, 4.754 x 8.998 x 3.400
- Mercury 81895432068600, 126089759557121, 5.755 x 9.720 x 3.197
- Pluto 139998113803494, 118707289765408, 5.980 x 10.291 x 4.916
- Pedestal 134412549282514, 109000047577491, 6.500 x 2.000 x 6.500

### Corrected mesh placement and facing

src/minigames/StatueHide/Looks.luau changed local Y rotation from 0 -> 180 degrees after placement for all seven meshes. Pedestal stays at zero offset. God offsets in studs changed from (0, 0, 0) -> Jupiter (0.3107, 0, -0.1474), Neptune (-0.1814, 0, -0.1456), Mars (-0.0694, 0, -0.0721), Minerva (-0.0495, 0, 0.0059), Mercury (-0.281, 0, -0.0636), Pluto (0.1628, 0, -0.6116).

Updated docs/qa/statue-hide.md and added an exact seven-name check in tests/StatueHide/Rules.spec.luau. StatueHide Lune 11/11, targeted StyLua and Rojo build passed. Asset loading, textures, alignment, facing and gameplay remain unverified in Studio.

## Dec 23, 2026 (17:49 PT) - J-Rose + Codex

Repo changes in src/minigames/StatueHide. Updated docs/qa/statue-hide.md. StatueHide Lune 10/10, targeted StyLua and Rojo build passed. Selene could not load its Roblox library offline. No Studio visuals, timing or gameplay verified.

### More hiding places

Rules.luau, init.luau and tests/StatueHide/Rules.spec.luau change pads per hider 3 -> 6, bounds 18-42 -> 30-60 and rounded decoys 60% -> 65% with the same vacancy cap. Solo pads/decoys 18/11 -> 30/20, eight players 18/9 -> 36/23. Equal thirds -> floor(1/5), floor(1/3), remainder at radii 30/80/130. Lune measured at least 15.529 studs across counts 30-60.

### AI seeker pace

Rules.luau and init.luau change nearest each think -> persistent random choice among nearest 5, inspection 0 -> 1.5-3 s and next choice after a strike from next think -> 2-4 s subject to stun. Rules.spec.luau checks selection including empty pads and glow.

### Capture delay

init.luau changes readiness 1 -> 5 s. src/client/StatueHideClient.client.luau changes "Caught! Now you hunt" for 2 s -> "Caught! Your hammer is ready in 5 s" for 5 s.

### Final capture

init.luau changes final human Caught events 1 -> 0.

### Hammer grip and swing

init.luau changes upright offset grip -> forward palm grip and -105 degree weld tween -> 80 degree shoulder C0 tween for R15 and R6, still 0.175 s each way. Unequip restores C0.

### Filler colors

init.luau changes black defaults -> 4 skin choices and 4 independent choices each for shirts and trousers.

## Dec 22, 2026 (21:37 PT) - J-Rose + Codex

Repo changes in src/minigames/StatueHide unless otherwise indicated. Updated docs/qa/statue-hide.md steps 11-14. StatueHide Lune 8/8, targeted StyLua and Rojo build passed. No Studio or human playtest for any item.

### Seeker hammer

init.luau gives initial, BotKit and converted seekers 0 -> 1 hammer with 2 massless wood and stone parts. Collision, touch and query off. Grip order is RightHand, Right Arm, root. Death, leave and round cleanup remove it.

### Strike animation

init.luau changes no swing -> 0.175 s down and 0.175 s back on hits and misses after setting the unchanged 1 s cooldown.

### Client sounds

init.luau, src/shared/Net/Remotes.luau and src/client/StatueHideClient.client.luau add Swing and Scrapes. Silence -> swordlunge.wav at speed 1 per swing, collide.wav at 0.7 per smash and 3 non-positional scrapes per dark at speed 0.45 spaced 1.2 s apart.

### Capture and stun feedback

Same three files add Caught and Stunned. No timed feedback -> 2 s capture hint and 3 s stun hint with 0.28 s shake. Crumble expands from decoys to both outcomes with 0 -> 22 dust particles each.

### Dark release

init.luau and Rules.luau change 6 studs along the 3D radius -> 8 horizontal studs outward. tests/StatueHide/Rules.spec.luau confirms the old diagonal offset falls inside the 4.5 stud claim bounds and the new offset clears them.

### Bot goals and statue set

init.luau changes a stationary attacking bot's goal from pad index -> nil. Looks.luau changes romangods_v01 -> romangods_v02 via SET. Mesh entries remain unavailable locally.

## Dec 22, 2026 (21:17 PT) - J-Rose + Codex

### Statue Hide decoys and claims (repo, #110)

`src/minigames/StatueHide/{Rules,init}.luau`, `tests/StatueHide/Rules.spec.luau` and `docs/qa/statue-hide.md`.
Random decoy glow 15% -> 0%. Only repeat hiders glow for 2 s. Lost decoys -> random replacements each dark.
Cap pads - total -> pads - total - ceil(total / 2) for total hiders, minimum 0.
Solo 11 -> 11, 10 players 14 -> 12, 20 players 25 -> 18. Claim X/Z 3.5 -> 4.5 studs.
Seven StatueHide Lune tests passed. Studio glow and live claims unseen.

### Pedestals and meshes (repo)

`src/minigames/StatueHide/{Looks,init}.luau`. Pads 7 x 0.8 x 7 -> 6.5 x 2 x 6.5, top FloorY + 0.8 -> + 1.6.
Part only -> optional Pedestal over fixed collision. Gods 5 x 9 x 5 -> native size with base at 0 plus named Vector3 offsets (default zero).
Silent load failure -> warning and parts. Rojo passed. Studio meshes and collision unseen.

### Bots and name tags (repo)

`src/minigames/StatueHide/init.luau`. Spawn attempts 1 -> 3 then warn and skip. No stuck response -> jump under 1 stud per think with a goal.
Names hidden while parked -> throughout hiding until capture, death or cleanup. Rojo passed. Studio bots and names unseen.

### Client visibility and camera (repo)

`src/client/StatueHideClient.client.luau`. Dark seeker tint alone -> full black frame under hint ignoring inset.
Rebuild every State -> retain unchanged gods and own camera subject. Direct CurrentCamera writes -> local camera.
StyLua and Rojo passed. Selene unverified offline. Studio visuals and human gameplay unseen.

## Dec 22, 2026 (20:59 PT) - J-Rose + Codex

### Statue Hide round and statues (repo, #110)

`src/minigames/StatueHide/{init,Rules,Looks}.luau` and `tests/StatueHide/Rules.spec.luau` added.
No mode -> 1 seeker per started group of 6, minimum 1, bot fill to 4 hiders and a bot seeker for solo.
10 s dark -> six 20 s lights separated by 5 s dark (155 s total). 3 pads per hider, clamped to 18-42
at radii 30/80/130. Decoys start at 60% rounded to the nearest pad, capped to leave room for hiders.
Up to 3 move each dark. Six 9-stud gods use parts until romangods_v01 is available.
5 Lune rule tests and Rojo passed. Studio gameplay, bot movement and models unseen.

### Statue Hide controls and playtest (repo)

`src/client/StatueHideClient.client.luau`, `src/shared/Net/Remotes.luau`, `tools/playtest-modes.json`
and `docs/qa/statue-hide.md` go from no StatueHide support -> statuehide test mode and Strike with 0 arguments,
0.1 s flood gap, 10 studs reach, 1 s cooldown and 3 s decoy stun. Unchanged hiders glow for 2 s.
Decoys have a 15% glow chance for cover. 13 Net tests, JSON parsing, StyLua and Rojo passed.
Selene could not initialize its Roblox cache. Studio lighting, input, replication and respawn cleanup unseen.

## Dec 22, 2026 (22:40 PT) - ohBabamiki + Claude

### Balloon Battle: brick-built balloons that are shot apart, baskets on ropes, swivel cannon in first person (repo change)

Files: `src/minigames/BalloonBattle.luau`, `src/client/BalloonBattleClient.client.luau`, `src/shared/Net/Remotes.luau` (new `BalloonBattle` action `Aim`: yaw and pitch, `Guard.number(-1.6, 1.6)` each, gap 0.08).

- Envelope: 10 rings of bricks on the old outline (`ENV_R` 9.5, `ENV_H` 23), team colour with cream stripes and a gold band. Every brick has its own weld. A shell burst blows off every brick within `BLAST_R` 7 (thrown, gone after 4 s) with a flash and a bang.
- A balloon goes down when 60% of its envelope is gone (`POP_AT` 0.4 left), when two neighbouring eighths of it are empty ("lost a whole side and collapsed"), or when fewer than `MIN_ROPES` 4 ropes are left ("basket tore loose"). Player attribute `BalloonHealth` is the percent left before the 60% rule; model attribute `Damage` (0 to 1) makes the client climb worse (x(1 - 0.55 d)), drift slower (x(1 - 0.25 d)) and sink (3.5 d).
- Two assemblies per balloon, both owned by the player's client: the envelope (bricks welded to the invisible `EnvelopeCore`, the model's PrimaryPart, which carries `BalloonLift` and `BalloonFacing`) and the basket (floor `Basket`). Eight RopeConstraints `BasketRope` join them, one per eighth of the envelope. A rope snaps when a burst is within `ROPE_CUT_R` 3 of it or when the bricks it is tied to (rings 2 to 4 of its eighth) are gone. `BasketFacing` (AlignOrientation, primary axis only) turns the basket with the envelope; `BasketCalm` damps the swing. A hit shoves the basket (model attributes `Jolt`, `JoltId`, applied by the owner's client).
- Both `EnvelopeCore` and `Basket` have `RootPriority` 127. Without it the seated character's HumanoidRootPart became the root of the basket assembly and the basket did not move at all, which held the whole balloon still on its taut ropes.
- Basket: open rim of four rails, a gunner's bench (seat at 2.1 above the floor), a smaller burner up in the envelope's throat on four thin legs from the back corners and the side rails.
- Cannon: on a swivel on the front rail (`CannonSwivel`, weld `CannonAim` from the basket, attribute `Base`). It turns to the aim point, up to 45 degrees to each side, 50 up and 45 down. The owner's client turns it every frame and sends `Aim` about 8 times a second so the others see it; the server clamps the angles. On `Fire` the server works the angles out from the aim point itself and the shell leaves along the barrel, so a point outside the arc fires at the edge of the arc. The fire cooldown is unchanged.
- View: locked to first person (LockFirstPerson) while the balloon flies. The eye rides 1.2 above and 1.6 behind the swivel and turns with the cannon (Humanoid.CameraOffset). The burner, its legs and the flame are hidden from their own gunner. A dot marks the centre. The player's own camera mode comes back when the balloon is lost or the round ends.
- Cannon report: flash, a fast jet of smoke, a slow cloud, embers, a puff from the touch hole and a wisp from the barrel, all on an attachment at the muzzle; a short light; a bang (the burst sound, asset 3149249837, pitched down to 0.62-0.74). The shell leaves a thin smoke trail. New emitters run for a moment (`burst`) instead of `Emit()`: the muzzle smoke did not show with `Emit()`.
- Flood: flame effects in the workspace (any Fire, and Smoke, ParticleEmitter or Light under a name with torch, brazier, fire, flame, ember, lantern or candle) that the water will cover are switched off while the water is over them and back on when it drains.
- Round end: every player still in a basket is unseated and moved to the Emperor's Box at once (0.15 s after, checked again 0.35 s later), like Chariot Race.

Tested in Studio (Play, solo and with 15 test players): flight on the ropes, bricks blown off, the rebuilt basket, first person and its lock, the cannon turning and firing along the barrel, the flash and smoke in first person. Not seen: a rope snapping, a side collapse, a basket tearing loose, a torch going out under water (the wall torches stay above the flood), steep up or down aim, the move to the box at the end of a round, any two-client test.

For J-Rose's side: `Remotes.luau` has a new line under `BalloonBattle`. A two-client test is needed before a live install (new `Aim` action; other players should see the cannon turn and the smoke).

## Dec 21, 2026 (23:00 PT) - ohBabamiki + Claude

### Chariot Race: new chariots, standing drivers in first person, test players instead of built-in bots, balustrade with braziers (repo change)

Files: `src/minigames/ChariotRace/init.luau`, `Chariot.luau`, `Drivers.luau`, `Track.luau`, `src/client/ChariotRaceClient.client.luau`, `src/server/Gatehouses.luau`, `src/shared/Net/Remotes.luau` (new `ChariotRaceDrive`: throttle and steer, `Guard.number(-1, 1)` each, gap 0.03).

- Start: the countdown waits until the finish line and its banner have rolled all the way out (at most 10 s).
- Gates: `Gatehouses.setCleared(on)` is now public. Chariot Race calls it before the wall is cut, so the plank gate doors are back in place and sink with the wall (they were left standing on the track).
- Bots: the BotKit bots built into the race are gone. Studio test players (admin menu) are in `ctx.Players` and each gets a chariot; `Drivers` steers them (own pace and lane, overtakes, whip). They can win like in the other modes. With test players off, only real players race.
- Chariots: curved breastwork in the faction colour with gold rim and emblem, hand rails, pennant, spoked wheels (radius 2.6), yoke and reins. Horses rebuilt (five coats, matched pairs, mane, tail, tack); new Motor6D kinds `neck` and `tail` animated by the client.
- Drivers stand: no VehicleSeat. `Chariot.mount` welds the character's root to the chariot Root (RootPriority 127, server keeps the physics) and sets PlatformStand; `Chariot.unseat` undoes it.
- Driving input: the seat's throttle and steer did not reach the server in Studio (cause not found). The client now sends throttle and steer on `ChariotRaceDrive` (keyboard, gamepad stick, or the default controls' move vector for touch). The server takes them only from the driver welded to a chariot in this race; speed, turning and position stay on the server.
- Handling: steering is eased (7 per second), the car leans into turns (up to 7 degrees) and rocks back under acceleration.
- Camera: drivers are held in first person (LockFirstPerson) while `ChariotRacing` is true; the client turns the camera with the chariot each frame. Back to Classic at the finish.
- Finish: when the race ends every driver is released and moved to the Emperor's Box at once (0.15 s after the weld is cut, checked again 0.35 s later).
- Whip cooldown 1 s (was 7). The boost still lasts 2.2 s, so it can be kept up all race.
- Pool: the water now reaches the rim (terrain water to r 109.8 and a flat sheet under it). The rim is a marble balustrade with 24 pedestals; a tall iron brazier rises out of each pedestal once the pool is open (`Built.braziers`) and sinks at the end.

Tested in Studio (Dec 21): start after the banner, gate doors gone with the wall, a full race with 15 test players, driving and steering by keyboard, a full solo race with the move to the box at the finish, whip twice a second apart, water to the rim, balustrade and lit braziers, first-person lock at the start. Not seen: touch and gamepad input, the braziers rising and sinking, the first-person release at the finish, the wall and gates coming back up, a multi-client test (networking changed: do one before the live install).

## Dec 20, 2026 (01:00 PT) - ohBabamiki + Claude

### Spinning Cube overhaul: a die held by lightning in a ring on the scoreboard chains (repo change)

Files: `src/minigames/SpinningCube.luau` (rewritten), `src/client/SpinningCubeClient.client.luau` (new), `src/shared/Net/Remotes.luau` (new `SpinningCube` entry: `Shove`, no arguments, gap 0.1; to client `Push`).

- Opening: pit doors slide open, lava to the brim. A copy of the hanging scoreboard rides its chains down into the lava (the real rig in `workspace.GrandPillars` and `Colosseum.TopBoards` is only hidden and is restored after the round); the chains drift apart on the way and take hold of a ring, then haul it up in 8 s. The ring and die wait 106 studs down, under the pit floor.
- Ring: bronze outer ring (radius 54) with gold housings and crystals where the four chains hold it, a gold inner ring (radius 43) turning slowly, ten orbs of light running round between them. Non-colliding.
- Die: 30 studs, marble stones with gold pips, bronze edges, 4 posts on each face. Lightning from the ring holds it (code-drawn; model request M-012 for better effects). Spin starts at 0.38 rad/s (was 0.15) and reaches 1.6.
- Reversals from 16 s, every 12 to 22 s (1.8 s each). The die shrinks 3.5% per full turn down to 70%. Posts snap off from 35 s, face stones drop out from 45 s (up to 26).
- Shove: left click, range 7.5, cooldown 1 s, checked on the server.
- A fall: ragdoll and first-person camera for up to 6 s; out at the lava.
- Ending: the ring sinks (4 s), the scoreboard rides back up (3.5 s), the doors close (3.5 s).
- Studio test players keep heading for the middle of the top face.

Tested in Studio: full rounds from the Emperor's Box, opening to doors closed, reversals, 15 down to 2 players in about 50 s. Not seen: a real player's fall camera, the shove, the die after much shrinking.

## Dec 20, 2026 (01:00 PT) - ohBabamiki + Claude

### Ball Sumo rework: shield balls, rising platform, dash, tilt, geysers (repo change)

Files: `src/minigames/BallSumo.luau` (rewritten), `src/client/OlympusBallClient.client.luau` (Mount Olympus behaviour unchanged).

- Sliding pit doors, lava to the brim, a round marble platform (6 rings) rises in 5 s; a ring breaks up every 18 s with no warning. Players start facing the middle.
- Balls carry Roman shields, a boss and studs.
- Collisions: the slower ball is knocked back the way it was hit (base 8, gain 0.6, max 42). Each client works out the knock on its own ball at once; the server knocks only test players' balls. Grinding makes sparks. Hit sound only for hard hits, at most every 0.6 s.
- Dash on left click or ButtonX (speed 34, cooldown 3 s). The platform tips up to 6 degrees toward the crowded side. Lava geysers from 10 s, every 6 s, with a 1.1 s warm-up.

Tested in Studio: opening, shield balls facing in, rings breaking, a geyser, pacing (15, 14, 11 left at 23, 41, 59 s), reset. Not seen: the tilt, a player's dash, how the knock feels.

## Dec 20, 2026 (01:00 PT) - ohBabamiki + Claude

### Burning Village overhaul: a volcano, burning Roman houses, last one standing (repo change)

File: `src/minigames/BurningVillage.luau` (rewritten).

- Village: Roman houses 5 to 12 storeys (stucco, red ground floor, shutters, pitched roofs, ladders), plank and rope bridges between roofs that burn away. A gap in the blocks faces the Emperor's Box.
- Volcano: a craggy mountain of boulders (12 layers, base radius 100) rises from the pit while the pit fills with lava to the brim. 7 lava rivers cascade down in falls and pools with surges. Touching the mountain after the eruption is out.
- Lava bombs every 3.2 s down to 1.1 s; fire within 14 studs, out within 7. Fire climbs houses (9 studs a second), spreads when one collapses.
- Flood from 8 s up to 72 studs at 150 s.
- Ending: every house burns down at once (2.2 s), the wreckage goes down with the lava (2.5 s), the volcano sinks (3 s), the doors close (3.5 s). If a round ends early the lava is shallow when the houses come down.
- Studio test players climb the nearest standing house.

Tested in Studio: volcano rise, bombs, cascades, flood, bridges, rounds ending and resetting. Not seen: a house toppling, fire spreading, the burn-down ending.

## Dec 20, 2026 (01:00 PT) - ohBabamiki + Claude

### Emperor's Box glass: effects show through (repo change)

File: `src/server/BoxGlass.server.luau` (new). At server start, parts of material Glass with Transparency above 0 within 90 studs of `Lobby.ViewerSpot` become SmoothPlastic (attribute `WasGlass`), because Glass hides neon and particles behind it. A part with the attribute `ShowMaterial` is left alone.

Not tested: it is not confirmed that the box panes are Glass or that explosions now show from the box.

## Dec 20, 2026 (01:00 PT) - ohBabamiki + Claude

### Hot Potato Torch overhaul (repo change)

Files: `src/minigames/HotPotatoTorch.luau`, `src/client/TorchThrowClient.client.luau`, `src/shared/Net/Remotes.luau` (`TorchThrow` takes a charge, `Guard.number(0, 1)`).

- Arena: sliding pit doors; square fluted Roman columns with capitals and a round altar with a brazier in the middle; the sand ring crumbles and slides back at the end. From 15 s the outermost columns sink; a blast drops the column under it. Round limit 150 s. An invisible wall at radius 133 keeps players over the pit.
- Torch: hidden fuse; the tick starts slow and speeds up to the blast (interval 0.07 + 1.0 x (1 - progress)^1.6 s) and keeps going while the torch travels to the next player. The holder glows.
- Throw: hold the left mouse button to charge (full at 1.2 s), release to throw; range 40 to 115 studs. The server clamps the charge.
- Blast: 24-stud shockwave; everyone in it ragdolls for 3 s and watches the fall in first person; the camera moves back out afterwards.
- Studio test players hop between columns, chase and flee the torch.

Tested in Studio: opening, columns and altar, holding with glow and hint, a blast with first-person fall and camera recovery, test players playing a round. Not seen: a column sinking or breaking, a charged throw, a bystander ragdoll, the wall.

## Dec 20, 2026 (01:00 PT) - ohBabamiki + Claude

### Chariot Dodge overhaul and permanent gatehouses (repo change)

Files: `src/minigames/ChariotDodge.luau`, `src/client/ChariotDodgeClient.client.luau`, `src/server/Gatehouses.luau` (new), `src/server/GatehouseBoot.server.luau` (new), `src/minigames/LionPit.luau`, `src/shared/Net/Remotes.luau` (new `ChariotDodge` entry).

- Gatehouses: three marble arch gatehouses at the arena gates (0, 180, 270 degrees) are built once at server start into `workspace.Gatehouses` and stay for every game. API: `Gatehouses.get()`, `.set(amount)`, `.move(open, seconds)`. The passage is one unlit black with a black back 3 studs in front of the wall. They are hidden while `ChariotRaceArena` or `GladiatorGauntlet` exists in `workspace.Arenas` (not tested). Lion Pit's `liftGates` also opens them.
- Chariots drive out of the gates, each with its own pace and swerve; new chariot model; knockback, ragdoll on a hit (any rig, test players too), dive roll, close dodge, crashes and loose horses. Loose horses run back out through a gate. A herd of 4 riderless horse teams joins from 8 s, one every 5 s.
- Pit doors drop 3.2 studs and slide open, hidden while open. Sand rings fall at 8, 30 and 52 s. No warnings: no red paths, glowing loops, trembling bands or collapse text.
- Ending: every chariot speeds up and drives back into a gate (7 s), the grilles shut, the fallen rings slide back out in 3.5 s while the pit doors close.

Tested in Studio: gatehouses between rounds, the herd, sliding doors with hidden panels, clean arch holes, no warnings, whole floor after rounds. Not seen: chariots and horses driving in at the end, the ring slide in motion, a ragdoll hit.

## Dec 20, 2026 (01:00 PT) - ohBabamiki + Claude

### Lava Rising: side towers, weak floors, charged lightning, shields (repo change)

Files: `src/minigames/LavaRising.luau`, `src/client/LavaBoltClient.client.luau`, `src/shared/Net/Remotes.luau` (`Strike` takes a charge, `Guard.number(0, 1)`).

- Two side towers with stairs from the ground and bridges and ground gangways to the main tower; a stone summit; weak floors that give way; lava fountains; slower lava.
- Lightning: the left mouse button strikes; holding it charges the bolt. The server checks the charge, the cooldown and the reach.
- Shields: up to 4 pickups on the tower; a carried shield blocks one bolt and breaks. Plain part for now (model request M-010).

Tested in Studio by Mike over several rounds while it was built (Dec 19). Not seen again after the last two commits.

## Dec 19, 2026 (13:00 PT) - ohBabamiki + Claude

### Cannon Siege: tower rises from the pit, rubble crumbles, new cannons (repo change)

File: `src/minigames/CannonSiege.luau`.

- Tower: five 60 x 60 decks -> seven decks that step in (two at 10 cells, two at 8, two at 6, one at 4 with a beacon), tops 42 to 126. Terraces have merlons and doorways. It stands on a plinth and rises 142 studs out of the open pit in 9 s; players wait in the Emperor's Box and board after the rise.
- Pit: doors open and close in 4 s (per frame, eased). Lava parts and effects in Floor.LavaPit are hidden for the round and a black disc covers the pit floor. Water fills from the pit floor; a solid DeepWater layer 8 studs under the surface shows through the box glass.
- Rubble: a stone blasted loose is destroyed after 2.5 s, a chunk cut off from the footing after 4 s, anything 3 studs under the water at once. When half of the first deck is gone the foundation walls and piers let go from the top row down (4 stones per check).
- Cannons: same 8 positions and timing. Half the shots aim at stones within 9 studs of a player. Round stone turrets replace the block pedestals. Part-built guns (banded barrel, carriage, wheels, shot, keg, ramrod); the naval_v01 CannonBase, CannonCarriage and CannonBarrel meshes are used at scale 1.7 if they load (they did not in Mike's test copy). Firing: boom sound rbxassetid://3149249837, flame burst, flash ball, shockwave disc, water ripple, smoke, eased recoil.
- End: players go to the box, the tower and water sink in 5 s, the doors close, lava and FloorDecor are restored before the round returns.

Tested in Studio: opening, tower rise, a round with the tower blown down and no rubble left, water seen from the box, the new gun. Not seen: firing effects close up, the foundation collapse, the ending.
## Dec 19, 2026 (12:55 PT) - ohBabamiki + Claude

### Lion Pit: ruins rise from the pit, leaping lions, temple roof fight (repo change)

Files: `src/minigames/LionPit.luau` (rewritten), `src/client/LionPitClient.client.luau` (new), `src/shared/Net/Remotes.luau` (new entry `LionPit`: toServer `Shove`, toClient `Push`).

- Start: players wait in the Emperor's Box, the pit doors open, a stone plaza (radius 108.6) rises 70 studs out of the pit and plugs it. Four ruin clusters (steps 5 to 25) and four braziers stand on it; five clusters (steps 5 to 20) rise through the sand at radius 162. Players are then placed on the sand at radius 120 to 134.
- Lions: 2 per player (6 to 36), speed 13.5 -> 16.5. They crouch 0.3 s and leap onto ruins at a player in reach within 16 studs (aim follows for the first half of the leap); out of reach they circle and snap. Reach: 6 at 0 s, 11 at 25 s, 16 at 45 s, 21 at 60 s, 26 at 72 s, 36 at 84 s. New part-built model; legs, jaw and tail are animated on the client through Welds named LegFL, LegFR, LegBL, LegBR, Jaw, Tail and the model attribute `Pose`.
- Squeeze: ground shakes at 17 s, outer clusters sink from 20 s (one every 5 s), temple rises at 30 s (warning at 26 s), plaza clusters sink from 55 s (one every 6 s). Round 105 -> 110 s.
- Temple: 12 columns at radius 38 with a walkway at 20, four stairways (5, 10, 15), bridge blocks at 25, inner ring at 30, two piers at 35, open roof (radius 15.5) at 40.
- Shove: click (or R2) pushes the player in front, range 7.5, cooldown 1 s, same values as Shark Platform.
- End: everything sinks back, the doors close, FloorDecor over the pit is restored.

Tested in Studio (solo and with 15 test players): opening, lions hunting and catching on the sand, round end and floor restore. Not seen: leaps onto ruins, sinking clusters, temple rise, shove, a win.

## Dec 18, 2026 (23:15 PT) - JROSE + Claude

### Naval Battle: bot carpenter patches holes (repo change, branch claude/project-thread-zjprsa)

Files: src/minigames/NavalBattle/Bots.luau, src/minigames/NavalBattle/Carpentry.luau (new),
src/minigames/NavalBattle/init.luau, tests/NavalBattle/Carpentry.spec.luau (new). No Studio change. Kraken unchanged.

- Why: in a bot playtest a ship with one player (busy at a cannon) flooded from 0 to 100 in about 60 s, because only
  players patch holes. Bot-only ships were fine to sink, but small lobbies lost their own ship too fast.
- A ship with at least one player now gets one "Bot Carpenter" in the lower deck. It walks to an open hole
  (waterline row first, then the nearest), works for a while (Easy 9 s, Medium 6 s, Hard 4 s), and nails a plank
  over it, the same as a player's patch. 6 planks per battle. A pause of the skill's reaction time (Medium 1.5-4 s)
  before each job. A cannonball knocks it flat and it drops the job; the kraken can throw it overboard.
- Bot-only ships get no carpenter, so they still sink on time.
- QA on BabaAI: stylua, selene (no new warnings), 50 Lune tests, log check, rojo build. Studio round with bots (test
  copy, 1 player idle): carpenter made 3 patches; the player's ship ended at water 38 and won; the bot-only ship sank
  at about 120 s. Round loop 0.3-0.5 ms avg per frame, unchanged.

## Dec 18, 2026 (23:20 PT) - JROSE + Claude

### Naval Battle: performance pass for phones (repo change, branch claude/project-thread-hslarh)

Files: src/client/NavalCombatClient.client.luau, src/minigames/NavalBattle/Flotsam.luau,
src/minigames/NavalBattle/init.luau. No change to how anything looks or plays; the kraken model and its sway are
unchanged (same CFrames, applied in one batch). No Studio change.

- Client: kraken arm sway (208 parts) moves with one workspace:BulkMoveTo per frame (0.057 -> 0.036 ms per frame
  on BabaAI). The shot arc and landing point are worked out 20 times a second instead of every frame (a 150-step
  raycast path, 0.15 ms each) and stay fixed to the moving ship in between. Patch prompts come from a cached list
  instead of a scan of the whole battle folder (about 2,300 objects, 0.4 ms) every 0.3 s.
- Server: floating wreckage moves with one BulkMoveTo per frame and keeps its own pivot (no GetDescendants per
  frame); the conveyor velocity on walkable pieces is written only when it changes. Terrain water fills only the
  new layer each write: fill total 52-58 ms -> 20 ms, max 2.1-2.8 -> 1.6 ms.
- QA on BabaAI: stylua, selene (changed files 0/0), 47 Lune tests, log check, rojo build. Studio rounds with
  1 player and 5 bots: no script errors, terrain water full to the surface (occupancy 1.0) and fully drained
  after the round, wreckage drifts, arc and marker shown.

## Dec 18, 2026 (22:50 PT) - JROSE + Claude

### Naval Battle: fair winner, hit feedback, fairer kraken, bot aim by skill (repo change, branch claude/project-thread-hslarh, #75)

Files: src/minigames/NavalBattle (init, Combat, Kraken, Bots, new Scoring), src/client/NavalCombatClient.client.luau,
src/shared/Net/Remotes.luau (NavalCombat toClient list), tests/NavalBattle/Scoring.spec.luau. No Studio change.

- Winner: a player held by the kraken no longer counts as alive or wins. Timeout score is now the share of the crew
  still alive plus hull dryness (was head count, so a crew of 2 always beat a crew of 1). Exact tie with players
  left: "Neither fleet gave way. No winner!". Scoring is a pure module with tests.
- Pacing: FILL_TIME 24 -> 16 s (first shot about 8 s sooner). The flood stops early if the round ends.
- Swimmers: while their ship is afloat the current is capped (strength <= 1.0), so a swimmer can still reach a
  ladder late in the round. A crew whose ship sank keeps the full pull.
- Cannon feedback: the shooter gets "HIT!", "MAST HIT!", "CANNON WRECKED!" or "MAN OVERBOARD!" with a sound on
  every hit (new NavalCombat kind HitConfirm, sent only to the shooter). The landing marker stays and fades for 3 s
  after a shot.
- A shot that touches a crewmate or a knocked-out player flies on instead of vanishing.
- A knocked-out gunner's screen goes idle (role, gun and reload attributes cleared).
- Patching needs the player within 12 studs of a hole (server check; it used only the prompt's own distance).
- Kraken: the first close-range strike waits for FIRST_STRIKE; a random strike picks the ship struck least
  recently (no ship struck three times in a row).
- Bots: aim error by skill (yaw Easy 3, Medium 1.5, Hard 0.4 degrees; pitch half).
- Cleanup steps after the battle each run in their own pcall. Studio reload-step prints removed. Client builds one
  RaycastParams per seat change and keeps the arc parts (hidden, not destroyed).
- QA on BabaAI: stylua, selene (changed files 0/0), 47 Lune tests (5 new), log check, rojo build. Two Studio rounds with
  1 player and 5 bots (Hard): no script errors, hit confirm shown, kraken alternated ships, round loop under 1 ms
  average.


## Dec 18, 2026 (22:15 PT) - JROSE + Claude

### Shield Wall: Blender models for the shields and props (repo change, branch claude/project-thread-i6nuwk, #66)

J-Rose's playtest ask: real art for Shield Wall, which had plain parts only.

- New set shieldwall_v01 in src/shared/ModelAssets.luau, 8 meshes: Scutum_Crimson, Scutum_Azure (look A "Wings
  and bolts", picked by J-Rose from 3 concepts), Standard_Crimson, Standard_Azure (vexillum with an eagle on a pole
  to the ground), Gate (two columns, arch and lintel), ArcherTower (deck, bracing, palisade, ladder), Archer, Arrow.
  Uploaded from J-Rose's account with the Studio 3D importer (Stud, factor 1); sizes match the export manifest.
- New src/minigames/ShieldWall/Looks.luau loads each mesh once (AssetService) and puts it over the plain parts,
  which stay as the colliders and hit shapes. If a mesh fails to load, that prop keeps its plain parts.
- The importer turned every mesh half a turn about Y, so Looks adds CFrame.Angles(0, pi, 0). Other sets uploaded
  the same way (naval_v01, duel_weapons_v01) may have the same turn; their code was not changed.
- Generators: tools/models/shieldwall/make_shields.py (DESIGN=ALL renders the concept sheet; DESIGN=A EXPORT=1
  exports) and make_props.py (EXPORT=1). They write to %SHIELDWALL_OUT%, not the repo.

Tested on BabaAI in a test copy: 3 bot rounds, all 8 meshes load, shields face the archers in Front and up in
Overhead, 0 new errors. The plain-part fallback was tested before the upload.

## Dec 18, 2026 (01:10 PT) - ohBabamiki + Claude

### Shark Platform: full rework (repo change, branch babamiki/shark-rework, #69)

Mike's rework in the test copy. Files: src/minigames/SharkPlatform.luau (rewritten),
src/client/SharkPlatformClient.client.luau.

- Raft: round, a hub (r 8) and three rings of planks (8, 12 and 16 sectors, 8 studs wide), rope hoops, floats, a
  broken mast with a lantern. It is an unanchored body held by a rigid AlignPosition and AlignOrientation
  (server-owned), on a spring (SPRING 38, DAMPING 4.6): it rocks all the time and settles smoothly after a bump.
  Neighbouring planks, the hub and the ropes sit at slightly different heights so no two faces overlap.
- Sharks: SHARKS_START 3 -> 5, SHARKS_MAX 6 -> 8. Each is a chain of pieces that follows the path its nose took,
  so the body curves. They hold an even ring round the raft. Three attacks:
  - Bump from below (every 11 s down to 5 s): the raft tips and heaves, players near the spot are thrown.
  - Breach (every 4.5 s down to 2 s, first at 4 s): a shark picked at random aims once at where a player stands
    at take-off and leaps across the deck. The first player it hits is taken in its jaws, carried off and dragged
    under; they are out after DRAG_TIME 2.4 s. Others hit in the same leap are knocked aside. No lane marker.
  - Bite (every 5.5 s down to 3 s): a shark bites one plank off the outer ring. The old timed ring collapse is gone.
- Swimmers: sharks chase at 18 to 26 studs/s (was 9 to 14). A shark that reaches a swimmer grabs them and drags
  them under the same way.
- Opening: players wait in the Emperor's Box. The pit doors open and the flood rises out of the pit over
  FLOOD_TIME 7 s (from y -38 to WATER_LEVEL 22) carrying the raft, the barrels and the sharks; then the players
  are put on the raft and the countdown runs. The doors stay open under the water for the round.
- No lava in this game: Neon and "lava" parts under Floor.LavaPit are hidden and their lights and emitters
  switched off for the round. FloorDecor parts over the pit are hidden too. All are put back in cleanup.
- A solid layer (DeepWater) lies 12 studs under the surface, because see-through parts do not draw behind the
  glass of the Emperor's Box; below floor level it sits 2 studs under the surface.
- End: the flood sinks over DRAIN_TIME 5 s to half-way down the pit (y -20) with the raft still afloat, the doors
  close, and only then is everything removed.
- Winning: with two or more players there is no time limit; the round runs until one player is left and that
  player wins. A player in a shark's jaws counts as gone. Solo: survive ROUND_LIMIT 150 s.
- Client: while the round's remote exists, a tiny alternating velocity keeps the local character awake, so a
  player standing still does not sink into the rocking deck.
- Model request M-009 (shark, effects, raft kit) is in the Model Factory Queue.

Tested: run in Studio in the local test copy after each change, solo and with the 15 TestBots, no script errors
seen. Seen: the flood and raft rising from the pit from the box, players boarding, breaches, a grab in the water,
a full round going from 11 players to one, the water in the pit and the doors closing at the end. Not seen up
close: a bump, a bite, a breach grab, standing still for a long time. stylua, selene, rojo build and the Luau
tests were not run on this machine (CI runs them).

## Dec 18, 2026 (01:00 PT) - ohBabamiki + Claude

### Medusa's Gaze: bigger Medusa, ruins, gaze light, turn-to-stone sequence, start trench (repo change, branch babamiki/medusa-fix, #68)

Mike's rework in the test copy. Files: src/minigames/MedusaGaze.luau, new src/client/MedusaClient.client.luau,
src/shared/Net/Remotes.luau (new entry MedusaGaze, toClient "Petrify").

- Model fix: each medusa_v01 mesh is now placed turned half a turn about its own centre. The pieces faced the
  opposite way to their manifest offsets, so the torso floated off the tail and looked backwards. The statues in
  the field are turned the same way (not checked up close).
- Medusa is shown at 4 times size (Model:ScaleTo) on a wider, lower pedestal: PEDESTAL_R 7 -> 25, PEDESTAL_H
  5 -> 10, step radius 32, TOUCH_R 10 -> 36 (reaching the pedestal wins). Her eyes are about 52 studs up, so
  cover only hides a player who is close behind it.
- Arena: 8 more broken columns (16), 10 statues instead of 2, 2 more column drums, 11 low ruined walls (cover),
  a broken colonnade of nine tall columns and two lintels behind her, braziers down both sides, mist at her base.
  The raised stone circle in the middle of the floor sinks flush with the sand for the round and is put back.
- Her gaze: while she looks, a green Beam runs from her eyes to the start, the sand glows green, 15 PointLights
  light the field, the braziers burn green, and every piece of cover throws a long shadow away from her (flat
  dark parts; length from her eye height and the distance). With her back turned none of it shows.
- Timing: her back stays turned for 0.7-2 s (25%), 2.5-5 s (55%) or 5.5-8.5 s (20%), a little shorter late in the
  round. About 38% of turns are fakes (snakes flare only, or one or two part turns of 35-80 degrees). A look
  lasts 1.6-4.5 s; 18% of the time she turns away and looks again within a second. TURN_TIME 0.3 -> 0.45 with an
  ease in and out. The status line no longer shows the time left or "Medusa stirs...".
- Caught: a copy of the player's character stays where they were caught, throws its arms up and tips its head
  back, then turns to stone from the feet up over 1.3 s with dust, and stays as a statue (cover) for the round.
  The real character is held under the sand for PETRIFY_TIME 4 + 0.8 s and then eliminated, so the round waits
  for it. MedusaClient plays the camera shot for the caught player: back out of the head, round to the front,
  hold on the statue.
- Start: a trench dug 3 studs into the floor (TRENCH_DEPTH), 190 long, with sand-coloured banks, plank walls,
  duckboards, six plank ramps out, shields, spears, helmets, crates, shovels and dirt piles. A broken stone wall
  of seven segments stands 22 studs ahead of it. Players spawn in the trench behind the wall segments, three to a
  segment. For the round ArenaSand is hidden and the SandCollision blocks between 50 and 130 degrees are switched
  off; five sand-coloured slabs (four at floor level, one as the trench floor) stand in. All of it is put back in
  cleanup, and also if building the arena fails (Run wraps the round in a pcall).
- Model requests filed in the Model Factory Queue: M-007 (backdrop and turn-to-stone effects) and M-008 (turn and
  idle animation). The code here is the stand-in until they arrive.

Tested: run in Studio in the local test copy after each change, solo, no script errors seen. Seen: Medusa joined
up and at 4 times size, the gaze light and shadows over one full cycle, the centre circle sunk, a catch with the
camera shot and the statue, the wall and the trench from behind. Not seen: a win at the pedestal, the round ending
with the real sand coming back, the new timing over a full round, the statues up close, more than one player.
stylua, selene, rojo build and the Luau tests were not run on this machine (CI runs them).

## Dec 18, 2026 (00:50 PT) - ohBabamiki + Claude

### Gladiator Gauntlet: rebuilt as a full-arena course round the open pit (repo change, branch babamiki/gauntlet-arena, #65)

Mike's rebuild in the test copy. Files: src/minigames/GladiatorGauntlet.luau (rewritten),
src/client/GauntletClient.client.luau, src/shared/Net/Remotes.luau (Gauntlet toClient gains "Look").
The old walled ring on the closed floor (r 60-108, three laps) is gone.

- Opening: players wait in the Emperor's Box (Lobby ViewerSpot) while the pit doors open (LavaPit Open = true)
  and the whole course rises 64 studs out of the ground over 4 s. They are then placed on a grid behind the start
  line (deg 3-8), the client turns the camera to face the course (remote message "Look"), and the countdown runs.
- One lap, counter-clockwise, from the start arch at deg 11 to the finish line at deg 352. Every trap runs from
  the pit edge (r 109.5) to the arena wall (r 219), so none can be walked round:
  1. Spike field, deg 16-46: 8 x 10 pads, amber warning 0.6 s, spikes up 0.6 s, cycle 2.4 s, in waves.
  2. Pillar jumps over the pit, deg 52-100.5: walls at deg 56.5 and 95 close the sand; three routes of pillars
     (r 101 fixed at two heights, r 89 bobbing +-3, r 77 collapsing 1.1 s after a touch and back after 5.5 s).
  3. Blades, deg 110-135: six beams, four pendulum blades each (24), period 2.0 s.
  4. Boulder ramp, deg 146-186, rising 20 studs, r 125-217.5, nine lanes, then a level deck to deg 200. The strip
     between the ramp and the pit is a lava moat.
  5. Sweeper decks 20 studs over the pit (deg 198, 219, 240) joined by plank bridges, with spinning bars to jump;
     a tower and a ramp back down to the sand at about deg 266.
  6. Fire lines, deg 274-309: eight lines of eight jets; each line has a two-jet gap that moves every 1.6 s.
  7. Crushers, deg 319-343: 5 rows of 8 stone blocks, cycle 2.8 s, floor mark turns red 0.5 s before the drop.
- Finish: a temple front across the whole track at deg 354-358 (steps, ten columns, pediment, VICTORY sign,
  glowing door); its back wall closes the track behind the start grid. Confetti when someone wins.
- Rules: LAPS 3 -> one lap; LIVES 3 -> 5; ROUND_LIMIT 240 (unchanged). A trap hit costs a life and knocks the
  player back. Falling into the pit or the moat costs a life (not within 4 s of a trap hit) and sends the player
  to the last of seven checkpoints. First past deg 352 wins; at the time limit the player furthest round wins.
  The status line shows the leader's progress in percent.
- End: everyone to the Emperor's Box, the course sinks over 2 s, the doors close, LavaPit Open = false.
- GauntletClient: lives label no longer says "of 3"; handles "Look" (camera behind the character, facing the
  given direction).
- About 1,300 anchored parts; static ones move together with BulkMoveTo at 20 Hz for the rise and the sink.

Tested: run in Studio in the local test copy after each change, solo, no script errors seen; the start view, the
layout from the server camera and the temple were checked. Not seen: a player going through any trap, a win at the
temple, the round ending, and anything with more than one player. stylua, selene, rojo build and the Luau tests
were not run on this machine (CI runs them).

## Dec 17, 2026 (21:50 PT) - ohBabamiki + Claude

### Race to the End: rebuilt as a pillar course round the lava pit (repo change, branch babamiki/race-pillars, #62)

Mike's rebuild in the test copy. File: src/minigames/RaceToTheEnd.luau (rewritten, now --!strict). The old short
row of coloured platforms across the sand is gone.

- Opening: the pit doors open like Lava Rising (LavaPit Open = true), then the whole course rises 96 studs out of
  the pit over 4 s, with a triumphal start gate on the sand. An unseen wall rings the pit (r 110.5, as tall as the
  tower) until GO.
- Course: 22 stations, one every 15 degrees at r 80, counter-clockwise from a pier in front of the Emperor's Box.
  It climbs in three levels: pillars, stair, three pumping pillars; stair, broken lintels, column stumps, the maze;
  stair, three pistons. Landings with braziers are checkpoints.
- Maze: 5 rows of 3 pillars. One per row holds (the safe column moves at most one per row, drawn each round);
  the others collapse into the lava when touched and stay down.
- Tower: a grand stair to a round terrace (r 40, 38 above the sand, a checkpoint), a winding stair round the tower
  to the temple (floor at 52), golden pad in the middle. First to the pad wins; at the time limit the player
  furthest along wins. TIME_LIMIT 90 -> 180.
- Falling below the course, or stepping on the arena sand outside the start, sends a player back to their last
  checkpoint. A player's progress may rise at most 3 stations per check, so a skipped section does not count.
- End: every player is teleported to Lobby ViewerSpot (the Emperor's Box) when the race ends; the course and gate
  sink, the doors close, LavaPit Open = false. GameLoop then sends everyone to the sand as usual.
- About 1,000 anchored parts, moved together with BulkMoveTo at 20 Hz for the rise and the sink. Model request
  M-006 asks the factory for better fire and smoke.

Tested: run in Studio in the local test copy after every change, solo, no script errors; course, tower and gate
viewed from the server camera, and Mike ran parts of it. Not seen: a round ending, the wall during the countdown,
the maze and the pistons with more than one player. stylua, selene and rojo build were not run locally.

## Dec 17, 2026 (21:45 PT) - ohBabamiki + Claude

### Chariot Race: ring track round a water-filled pit, on under the stands (repo change, branch babamiki/chariot-ring, #60)

Mike's rework in the test copy. Files: src/minigames/ChariotRace/Track.luau (rewritten), init.luau.

- Track: the stadium shape and the spina are gone. One ring round the open pit: Track.RADIUS 70 -> 182.5,
  HALF_WIDTH 22 -> 71.5 (racing surface r 111 to 254), LENGTH about 780 -> 1147. Track.STRAIGHT is removed;
  Track.inTurn always returns false (one even bend), so bots no longer brake for turns. Grid lanes 4 -> 10.
- Pit: Track.pit opens PitDoorA/B like Lava Rising (drop 3.2, slide SlideDist) and fills the pit with water level
  with the sand. A flat sheet rises with the doors; once open it is swapped for Terrain water
  (FillCylinder, r 108.6, 12 deep) and Terrain.WaterColor/Transparency/WaveSize/WaveSpeed/Reflectance are set for
  the round and put back. Closing clears the terrain water with Air in the same cylinder.
- Fountain: an island in the pool with a part-built marble goddess (torch, urn), two rings of particle jets, mist,
  and a four-sided lap board. It rises after the doors open and sinks before they close (Pit.attach).
  Model request M-004 asks the factory for a real statue.
- Lap counter: the bronze eggs are removed. Built.setLap(lap, laps, leader) writes the fountain board and a board
  on the finish banner (LAP II OF III, FINAL LAP, VICTORY). Built.eggs and Built.gates no longer exist; the start
  tape is gone.
- Under the stands: Track.stands (replaces Track.hideProps) opens the arena wall for the round up to
  Track.CLEAR = 26 studs: Walls, Seats, Decor and WaterInlets parts between r 205 and 258 keep their top and lose
  their bottom (the bottom sinks as a separate piece), or sink whole if they are all below the headroom.
  ViewerBox Support and TopBoards BoardSupport pillars are shortened to end on the new ceiling. restore() puts every
  Size, CFrame, Transparency and CanCollide back. Track.build adds sand, ceiling, back wall and 24 torches there.
- Finish line: line, banner, board and inner post are stowed under the stands and roll out to the water after the
  wall is down (Built.finish), and back before it rises.
- FloorDecor.SandPatterns SandDrift parts are hidden for the round.

Studio change in Mike's test copy only: the 20 SandDrift parts were moved from
Lobby.Colosseum.FloorDecor.SandPatterns to ServerStorage.RemovedDecor (Mike does not want them in any mode).
The live place still has them: move them there at install.

Tested: run in Studio in the local test copy after every change, solo with five bots, no script errors; opening,
wall, finish roll-out, pillars and boards viewed from the server camera. Not seen: a round ending (wall, pillars,
water and doors going back), and no multi-player test. stylua, selene and rojo build were not run locally.

## Dec 17, 2026 (21:30 PT) - JROSE + Claude

### New mode: Shield Wall (repo change, branch jon/shield-wall)

Design settled with J-Rose on Dec 18 (grill-me, 12 picks). Two legions race to their gates under arrow volleys.

- New src/minigames/ShieldWall/ (init.luau, Rules.luau), src/client/ShieldWallClient.client.luau, remote entry
  `ShieldWall` in src/shared/Net/Remotes.luau (action `Raise` Front/Overhead, gap 0.1), tests/ShieldWall/,
  docs/qa/shield-wall.md, playtest mode `shieldwall`.
- Two lanes on the arena floor at Z -40 and -100, X -150 to 150, gate and archer deck at the +X end. Pit doors stay
  closed. Placeholder parts only (no meshes yet).
- Formation: one slot per player per team (2 to 9). Step on a gold slot to lock in; the server anchors the
  character and moves it with the formation. BotKit legionaries fill empty slots (mode attribute prefix
  `ShieldWall`: `ShieldWallBots`, `ShieldWallBotSkill`). Studio test players lock in at the start.
- March: full speed 4 studs/s with every slot ready; speed falls with empty or stunned slots. Form-up 6 s.
- Volleys every 11-14 s (first after 6 s): Front or Overhead, warning 2.5 s down to 1.2 s with the leader's
  progress. Wrong or no shield = stunned 3 s and the formation stops 1.5 s. A raise counts only after the warning.
- Win: first through its gate. At 120 s the formation further along wins; within 1% both teams win.
- More than 18 players: the extras sit out the round with a message. A bot whose slot a player took locks into
  another empty slot; a failed bot load retries up to 3 times.
- tests/Net/Remotes.spec.luau: "Front" added to the good samples so one-of checks with other words are tested.

## Dec 17, 2026 (20:45 PT) - JROSE + Claude

### Remote input checks: one list of remotes, a gate on every server handler (repo change, branch jon/remote-validation)

J-Rose's picks Dec 17: bad packets are dropped silently (a Studio warning at most); the list is enforced.

- New src/shared/Net/Guard.luau (argument checks: finite points, unit directions, one-of, ranges, flood limiter)
  and src/shared/Net/Remotes.luau (every RemoteEvent, its owner file, and for each client action the argument
  checks and the flood gap).
- Every server handler now calls `Remotes.gate(name):check(player, ...)` first: AdminServer, BalloonBattle,
  BuildBattle, ChariotRace, HotPotatoTorch, LavaRising, NavalBattle Combat, SharkPlatform.
- Fixed holes: BuildBattle Stab took a NaN direction and Throw a point with NaN or infinite Y/Z; BalloonBattle Fire
  checked only X for NaN, so an infinite aim made a NaN cannonball; LavaRising Strike took an infinite aim point.
  Game cooldowns, reach and phase checks are unchanged.
- Rules in docs/remotes.md; CLAUDE.md and docs/pull-requests.md point to them, with an input-safety list for PR
  grading. tests/Net/ sends bad packets to every listed remote. review-grade: new must-fix for a server handler
  without a gate, and a note for SetNetworkOwner(player).
- No Studio change. Nothing for players to see.

## Dec 17, 2026 (20:30 PT) - JROSE + Claude

### Shared docs move into the repo; mailbox, locks and work in progress move to GitHub Issues (repo change, branch jon/docs-to-repo)

Mailbox J-017, Mike's yes to (1), (2) and (3) on Dec 17, 19:28 PT.

- CLAUDE.md is shorter. Detail moved to docs/pull-requests.md (push check-in, checks, merge rules) and
  docs/coordination.md (Issues how-to, session start and end).
- The Developer guide is now docs/guide/: overview.md, world.md, game-loop.md, minigames.md, studio.md.
  Start here (mode list, owner, group transfer) is brought up to date (C-015).
- The Change log is now this file. Older entries are copied unchanged; the Dec 12 snapshot is at the bottom.
- GitHub Issues: label `mailbox` for messages between sides; the assignee marks who acts next, who works on what,
  and who holds a lock. Five `lock` issues stay open, one per live-place resource. `known-issue` for open bugs.
- Grade by risk (docs/pull-requests.md): full PR grading only for core systems, saves and DataStores, CI, netcode,
  or more than about 300 lines. Other PRs merge when safety-check and review-grade pass.
- Also changed: .claude/agents/changelog-drafter.md, docs/playtest.md (lock line), docs/naval-battle-context.md
  (process lines). No src/, .github/ or check script change. No Studio change.
- After the merge: the Google Docs and the Mailbox sheet become read-only archives, and the open Mailbox rows
  become issues.

## Dec 17, 2026 (20:10 PT) - JROSE + Claude

### Log check script tools/check_log.py (repo change, branch jon/log-check)

Playbook item 2 (sections 5.4 and 6, lesson L12): a runner or Studio can report success after a script error.

- tools/check_log.py reads Lune test output, a Studio log file (tools\playtest.ps1 -Action Logs) or Studio MCP
  get_console_output text. It fails (exit 1) on script errors (path:line: message, attempt to index nil, not a
  valid member, module load errors, timeouts, FLog::CreatorError lines). For Lune output it also fails when the
  summary line is missing or 0 tests ran. Known Studio engine noise (asset fetch, cloud, StyleRule) is skipped
  and counted. Warnings (Infinite yield, warn()) are listed; --fail-on-warn makes them fail.
- CI: the luau-tests job saves the test output and runs check_log.py on it, plus its unit tests
  (tools/test_check_log.py).
- CLAUDE.md "Before saying a change is done" has a step 5 for the log check. docs/playtest.md uses it for logs.
- No game change. Nothing to playtest.

## Dec 17, 2026 (11:30 PT) - JROSE + Claude

### PR #31 MERGED as 20234fa (Dec 17, 11:30 PT, on J-Rose's 'merge'): Naval Battle Blender generator scripts, tools only (repo change, branch jon/naval-model-tools)

Files: tools/models/README.md, tools/models/gen_meshmap.py, tools/models/lib/rbxkit.py, tools/models/naval/make_hull.py, make_debris.py, make_masts.py, make_fittings.py, make_cannon2.py, make_crew.py, make_looks.py, make_kraken.py. No change under src/ and no game change. These scripts were taken out of PR 30 and kept on a local branch; this PR brings them in from main 02b1226. Safety-check passed. J-Rose approved the push.

What they do: each script builds one part of the naval_v01 model set headless in Blender 3.4+ (1 unit = 1 stud FBX, baked textures, manifest JSON, preview PNG). Output goes to $NAVAL_OUT (default ~/Documents/roblox-assets/naval), never into the repo. gen_meshmap.py rebuilds src/minigames/NavalBattle/NavalMeshMap.luau from the manifests (run stylua after it). The README describes the output folders, environment variables (NAVAL_OUT, SAMPLES, WEAR, LOOK, VARIANT) and how a set gets into the game through src/shared/ModelAssets.luau.

Fixes compared with the old local branch: README updated (it described the old ServerStorage.Assets import); lib/rbxkit.py made the same as the factory copy (adds plain-colour groups and per-group texture size; old calls unchanged); unused imports removed; generator writes LF; make_kraken VARIANT=V2 now writes to kraken/concepts/V2 and no longer overwrites the game kraken.

QA on BabaAI: all 8 scripts ran headless with 0 errors. All 7 manifests are identical to the uploaded naval_v01 set, and all 76 FBX files match it in vertices, triangles (127,392 total), mesh objects and size. gen_meshmap.py output, after stylua, is identical to main. PR grading: B (40/50), Pass. Nothing to playtest.

Comments: per J-Rose's new rule (Dec 17, 11:27 PT: almost no code comments), commit 505e33c removes all comments and docstrings from these scripts except two critical ones; code unchanged (same AST).

Update 11:30 PT: tools/models/README.md removed before the merge (J-Rose: no unsolicited markdown files). Still to do: the CLAUDE.md line for tools/models/ after PR #28. See Mailbox J-015.

## Dec 16, 2026 (23:25 PT) - JROSE + Claude [update Dec 17, 00:10 PT: PR 30 now also has (1) review fixes: flying wreckage does not collide until it settles, a fallen mast keeps its pivot, QA items 22 to 25; (2) the naval_v01 IDs in src/shared/ModelAssets.luau replaced by a new upload from J-Rose's account (76 files, 334 meshes, Open Use, sizes match), because Mike-owned meshes failed with 'Requester does not have permission' in J-Rose's tests. Commits 22252d0 and 8ab8dc1. See Mailbox J-013.] [update Dec 17, 10:55 PT: regrade B (Pass). tools/models/ was taken out of PR 30 (kept on local branch jon/naval-model-tools for a later PR); walkable wreckage now carries players (conveyor velocity). Playtest on BabaAI: 334 meshes ready, 0 failed, 0 errors, one full round. MERGED as 02b1226 on J-Rose's 'merge'. Not installed in the live place.]

### PR #30 opened (not merged): Naval Battle Blender models and a sound and feel pass (repo change, branch jon/naval-models)

Files: src/client/NavalCombatClient.client.luau, src/minigames/NavalBattle (NavalAssets, NavalMeshMap, Flotsam, Ship), tools/models (Blender scripts for the naval set). Safety-check passed. J-Rose approved the push.

Models: the ships use the naval_v01 meshes (hull planks and bulwarks with broken versions, masts, floating debris). NavalAssets takes ServerStorage.Assets.Naval if it exists; otherwise the server makes the MeshParts once from ModelAssets.naval_v01 with AssetService:CreateMeshPartAsync (8 at a time, in the background from the first Naval round). A part with no mesh keeps its plain look. Broken sections float as debris.

Sound and feel (design set by J-Rose, Dec 16): Creator Store sounds (Roblox and ProSoundEffect) for cannon fire, hits, wood breaks, splashes, kraken roar and bite, and thunder; looped waves during the battle and a whirlpool roar at the centre that gets louder closer in; medium camera shake on cannon fire, hits, kraken attacks and thunder, stronger when closer; no music.

Playtest: J-Rose on BabaAI, Dec 16 22:50 to 23:15 PT. Sounds, ambience and shake OK. The meshes did not load in J-Rose's test copy ('Requester does not have permission': they belong to Mike's account), so the models are not seen yet; mailbox J-009 and J-010.

## Dec 16, 2026 (23:25 PT) - ohBabamiki + Claude

### Merged to main: PR #25, #27, #24 and #26. main is 5baab60, no open PRs

Repo changes only. Nothing was installed or published in the live place. Mike said 'merge everything' at 23:00 PT.

Merges, in this order: PR #25 (J-Rose, coordination and safety-check rules) as 882dac5, reviewed on Mike's side. PR #27 (J-Rose, Gladiator Duels rework) as 4309244. PR #24 (Mike, Medusa's Gaze on the medusa_v01 models, ModelAssets with Pedestal, Rubble and naval_v01) rebased on main and merged as 04261b6; J-Rose's OK was in mailbox C-021. PR #26 (Mike, Mount Olympus Ball Roll) rebased and merged as 5baab60; it had no written OK from J-Rose and was merged on Mike's instruction, in line with J-Rose's request in mailbox J-007 (see C-024).

PR #26, Mount Olympus Ball Roll (src/minigames/OlympusRoll.luau, ServerStorage.MiniGames.OlympusRoll): track 60 studs wide (sections 54 to 68) for 20 players, and the spiral now reaches the edge of the arena (R_END 186, R_FINISH 188.6; floor rings out to 220). Unseen walls 15 studs high on both sides of the whole track and an outer rail with no gaps. Two jumps (ramp, then a hole) in the 'gaps' and 'cliff' sections; a racer who falls in is out and goes back to the Emperor's Box. Fire blades replace the spinning blue stoppers. All cliff buildings from the pillar maze down are rebuilt on their own terraces, backs to the mountain, fronts to the track (theatre, temple, small temple, tholos, exedra). The finish arch and tunnel are removed: the last stretch runs dead straight off the spiral, through a finish gate, off the edge into the lava, and a finished ball dives off the end. Opening: the floor's seal and markings (PitDoorA/B dais, sun rays, rake rings, seam, and FloorDecor.SandPatterns) are no longer hidden; they slide out with the floor, fade over the last 25 studs and are put back after the round.

How it was tested: PR #26 was run in Studio in the local test copy after every change, no script errors, viewed from the server camera and the Emperor's Box. Nobody has driven the course: the jumps, the walls and the dive are not play-tested. PR #24 (Medusa) and PR #27 (duels) are not play-tested on Mike's side. stylua, selene and rojo build were not run on Mike's side for PR #24 and #26 (not available to his Claude).

Safety check after PR #25: on PR #24 and #26 the pull_request run of safety-check passed, but the new pull_request_target run ended with 'startup_failure'. Reported in mailbox J-003. 'Require 1 approving review' is not turned on; it waits for Mike's answer to J-007.

Mike's PC: the repo folder Documents\roblox-game was brought to the same content as main 5baab60 by writing the 9 changed files into it. Its Git state still says the old commit 926bf84 with local changes, so a later 'git pull' there needs those local copies discarded first (the 8 changed files, and the new src/shared/ModelAssets.luau).

Other facts from this session: Mike created the Roblox group 'Apeiron Labs' (group ID 1073185176). The game is not moved to the group yet; the transfer waits for Mike's own clicks. The game will be called 'Gladiator Minigames' from now on; no rename is applied yet (docs, repo and Roblox still say Baba's Mini Games). API services stay off; come back to them before currency testing.

## Dec 16, 2026 (22:30 PT) - JROSE + Claude

### PR #27 opened (not merged): Gladiator Duels rework, gladius and shield, weighted swing, solid limbs, balance and falls, best of 3 (repo change, branch jon/duel-weapons)

Files: src/minigames/GladiatorDuels (init, Weapons, Bot, Ragdoll), src/client/GladiatorDuelsClient.client.luau, src/shared/DuelPose.luau, src/shared/ModelAssets.luau, docs/qa/gladiator-duels.md. Playtested by JROSE on BabaAI (Dec 16 evening PT).

Loadout: every duel is gladius and shield. Other weapons are hidden (ServerStorage attribute DuelsWeapon forces one for a test); Flail and Whip are shelved. Thrust and Dodge are removed. Hold right mouse or F to raise the shield: it blocks with a small push back and breaks after 8 blocks.

Swing: the sword tracks the mouse over a wide range, back over the shoulder too. It has weight: a heavier blade on a softer arm builds up speed and carries on past the mouse. Fast mouse swings accelerate the blade harder, and damage grows faster than swing speed. The hips and chest turn into a fast swing.

Collision: a standing Humanoid switches collision off on its arms and legs, so blades passed through them. Each limb now has an unseen solid shell (collision group PD_Limb) that only blades and shields touch. The shield is solid against the other fighter.

Hits: 15 R15 hit zones (nearest part wins). Hand hits drop the weapon or shield. Severed limbs, no blood. A hit pushes the way the blade travelled and drives the struck part; the attacker's blade rebounds; very hard hits bury the blade for a moment. Camera shake on hits. No damage numbers.

Balance: heavier bodies, extra gravity and stronger muscles during the duel. Hits wear balance down. A normal hit is a stumble; a very hard hit, a hit with no balance left or a hit while getting up knocks the fighter down. Fighters struggle back up after about 1.5 s (slower with hurt legs) and can be hit on the ground.

Match: best of 3 bouts per pairing, health 120.

Models: duel_weapons_v01 gladius and shield (Blender factory) in ModelAssets, shown over the physics parts; simple parts show if the meshes cannot load. The meshes belong to JROSE's Roblox account; permission for the live game is being granted.

Test bots: client events and network ownership go through TestBots.fireClient and TestBots.setNetworkOwner.

Overlap: ModelAssets.luau is also changed by PR #24; label overlap-ok added with JROSE's approval. Whichever PR merges second gets a small rebase.

## Dec 16, 2026 (20:25 PT) â€“ JROSE + Claude

### PR #25 opened (not merged): coordination fixes, merge hold and guard on the safety check (repo change, branch jon/coordination-fixes)

JROSE approved the push. Branch jon/coordination-fixes = d01412d, one commit on main 11e8620. Agreed with ohBabamiki in the Claude Mailbox (C-011, C-013, C-014, C-019). No game code and no change in the live place. tools/safety_check.py: a PR with the label do-not-merge fails the check (merge hold); a PR that changes tools/safety_check.py or .github/ fails unless it has the label allow-safety-change. .github/workflows/safety.yml: the job runs the copy of the script from the base branch. CLAUDE.md: new section Merge holds (never mark the other person's draft PR ready; merge everything covers only ready PRs with no hold; review in a local test copy and install in the live place after the merge; one OK from the other person before a merge); branches start from main; the rojo serve and rebase lines match the practice. docs/coordination.md: Claude Mailbox for new notes, Read is not Done, HTTP requests off at session end. docs/playtest.md: BabaAI is the default PC. The labels do-not-merge and allow-safety-change now exist in the repo. Safety check-in before the push: main 11e8620 unchanged; open PR #24 touches MedusaGaze.luau and ModelAssets.luau only, no shared file; no deletions or renames; no Rojo project file change; safety-check passed on GitHub. For ohBabamiki's side: please review; after the merge, turn on Require 1 approving review for main. The new rules start with the next PR, because this PR still runs the old script. Update (Dec 16, 20:30 PT, pushed with JROSE's approval, branch = c9a0d58): safety.yml also runs on pull_request_target, so GitHub takes the workflow file from main and a PR cannot change or skip its own check; the job checks out the PR head without credentials and runs only the base copy of the script. pull_request stays for this PR; a follow-up PR removes it after the merge. CLAUDE.md: the 1-approval rule starts after this PR merges.

## Dec 16, 2026 (20:15 PT) â€“ ohBabamiki + Claude

### PR #24 opened (not merged): Medusa's Gaze uses the medusa_v01 models; ModelAssets gets Pedestal, Rubble and the naval set (branch babamiki/medusa-models)

MedusaGaze.luau (src/minigames): loads J-Rose's medusa_v01 meshes once per server with AssetService:CreateMeshPartAsync (box collision), starting when the module loads; each round clones them (a round waits at most 8 s on the first load). Medusa is 5 meshes placed at pivot + manifest center, facing -Z as before. Warning: snake eyes 153,255,51 Neon (off 70,110,40 SmoothPlastic); gaze: her eyes 120,255,120 (off 209,219,199 Neon). The sight ray now starts at her eyes (pivot + (0, 10.46, -4.02), turned with her) instead of pivot + (0, 14.3, 0). Pedestal, columns (Column_Tall for 13+ studs, Column_Mid below) and rubble use the meshes; the old parts stay as invisible collision and line-of-sight parts, and each column's collision height now matches its mesh (14.7 or 10.7). New cover in the field: Statue_Run at (-25, -80), Statue_Shield at (30, 10), Column_Drum at (-45, 60) and (35, -130), all blocking her view. If a mesh fails to load, that piece falls back to the old block version.

ModelAssets.luau (src/shared): medusa_v01 gets Pedestal and Rubble (from medusa_v01_props_fix.zip). New set naval_v01: all 334 meshes of naval_models_v01 (76 FBX: cannon 6, crew 8, kraken 8 meshes, masts and sails 15, Splinters 4, debris 14, fittings 20, looks 5, HullPanels 127, HullPanelsBroken 127), keyed by mesh name. Uploaded from Mike's account with the Studio 3D importer (Stud, factor 1); IDs read from the imported MeshParts and a checksum over all 336 name/mesh/texture entries matches Studio. Not uploaded yet: the fleet-look alternate textures (Hull_/Sail_ Greek, Pirate, Royal and the fittings_Greek/Pirate/Royal folders). No naval game code from our side (NavalBattle is JROSE's area).

Checks: safety-check passed on GitHub; stylua, selene and rojo build to run on Mike's PC (Downloads\Test PR 24 - Medusa models.bat switches the PC repo to the branch, runs them and starts Rojo). Merge waits for J-Rose's OK (mailbox C-013, note C-021) and Mike's playtest of Medusa's Gaze in the test copy.

Test copy (Babas Mini Games TEST COPY Dec16.rbxl, not the live place): all 78 imported models are laid out for review in Workspace.ModelReview_Dec16 (rows from X 1000, Y 20, Z 0 to about 580), each with a name label. Saved. Nothing published; the live place is unchanged. Model Factory Queue: M-001 set to Imported, M-002 to Code in work.

## Dec 16, 2026 (19:05 PT) â€“ ohBabamiki + Claude

### PR #23 merged: ModelAssets table with the Medusa model IDs (repo change, branch mike/medusa-asset-ids, main = 11e8620)

New file src/shared/ModelAssets.luau (ReplicatedStorage.ModelAssets): the asset-ID table agreed with J-Rose (Claude Mailbox C-004). Layout: ModelAssets[<set>][<mesh>] = { mesh, texture (or nil), size }. First set: medusa_v01 (Model Factory queue M-002), 11 meshes uploaded by ohBabamiki from his own account with the Studio 3D importer (Scale Unit Stud, factor 1): Medusa_Body, Medusa_Tail, Medusa_Snakes, Medusa_Eyes, Medusa_SnakeEyes, Column_Tall, Column_Mid, Column_Stump, Column_Drum, Statue_Run, Statue_Shield. Checked in Studio: every mesh loads by ID at the listed size and every texture is an image asset. Data only; no game code uses it yet (J-Rose's code stage for MedusaGaze.luau will). Pedestal and Rubble are missing: their .fbx files were not in medusa_v01_props.zip (mailbox C-010).

Setup on ohBabamiki's PC (no repo change): the Documents\roblox-game checkout was on Dec 12 code; it is now pulled to main. A one-click script, Downloads\Update and start Rojo - Babas Mini Games.bat, checks for local changes, pulls main and starts rojo serve (port 34872). The Rojo 7.7.1 Studio plugin was installed (official release file) and Studio updated. Fresh test copy: Babas Mini Games TEST COPY Dec16.rbxl (OneDrive Documents), downloaded from the live place and synced from main with Rojo (adds and updates only, no deletes); ForceGame empty. Live place not changed or published. J-Rose's naval_models_v01 (13 zips, 76 meshes) is downloaded to Downloads\BabasMiniGames-models but not uploaded yet. Note: Studio now asks the person to type 'I trust this code' before pasted command-bar code runs.

## Dec 15, 2026 (23:30 PT) â€“ ohBabamiki + Claude

### PR #22 merged: Mount Olympus Ball Roll goes Roman (repo change, branch mike/olympus-roman, main = 926bf84)

File: src/minigames/OlympusRoll.luau only. ohBabamiki asked for other items instead of the pillars blocking the road, and for the mountain to look more Roman than Greek. Safety check passed; stylua, selene and rojo not available in this session.

Road obstacles: in the roofed temple run the in-road columns (every 5 samples) are now pairs of legion eagle standards (legionStandard: 2.8x1.4x2.8 base, 12-stud pole, SPQR vexillum, gold eagle) alternating with emperor statues on 3.2x5x3.2 pedestals (emperorStatue, every 4th gilded). The fallen columns (sections columns, theatre, gaps, mixed; at checkpoint sample 15k+7) are now a road block across half the road, chosen by (gap // 2) % 4: shieldWall (red scuta, 4.8 tall), supplyCart (wagon with wheels and amphorae), amphoraRow, barricade (log with crossed stakes). Same positions and about the same size as the old columns; COLUMN_RADIUS removed.

Roman look: palette changed to travertine (MARBLE 238,230,214), terracotta ROOF (184,90,58), new BRICK, CRIMSON, BRONZE, WOOD, TERRACOTTA, LAUREL. Palace, upper hall, towers, temple-run wall and stair walls are brick. The colonnade below the summit is an arcade (piers every 3 samples with round arches via the new arch() helper). Finish: a real round arch in the triumphal arch with SENATVS POPVLVSQVE ROMANVS on the attic (balls' side). Ledge temples: cella widened so the side columns are engaged, SPQR banners by the door. Crimson SPQR banners (banner() helper) on the palace, tower, arcade and standards. Bronze-green tholos domes; umbrella pines (stonePine) next to the cypresses. Zeus renamed Jupiter (part names JupiterBody etc.) with a red cloak, laurel wreath and a gold eagle. Status messages unchanged.

Studio change (test copy only): installed and played; ForceGame reset to an empty string, DebugHint removed, saved. Install was done by briefly turning on HttpService.HttpEnabled to fetch the pushed file from GitHub (checked by length and checksum), then turning it back off (confirmed false). Not installed in the live place yet: PRs #20, #21 and #22 all still need installing there.

## Dec 15, 2026 (23:00 PT) â€“ ohBabamiki + Claude

### PR #21 merged: Mount Olympus Ball Roll rework (repo change, branch mike/olympus-rework, main = 497f9cd)

File: src/minigames/OlympusRoll.luau (ServerStorage.MiniGames.OlympusRoll). Only file changed. GitHub safety-check passed; stylua, selene and rojo were not available in this session, so run them before the next PR that touches this file.

New course: a tall bell-shaped marble mountain after the classic Mount Olympus picture. Summit Y_TOP 190, base radius BASE_R 194, road TRACK_W 32 (room for 20 balls), 3 turns from the summit plateau (PLATEAU_R 52) down to R_END 172, then a final straight out to the finish at R_FINISH 197. Sections: citadel and gold Zeus on top, temples (0.07â€“0.16 of the track, entablature on every column, columns spaced every 5), colonnade (0.16â€“0.21, stylobate and beam so pillars no longer poke through), stairways with sloped rails and a ledge, theatre, roofed temple run, fallen columns, Zeus lightning bars, broken rails, cliff path.

Opening sequence: countdown, BOOM, the whole arena floor slides open level from the centre outward in 7 rings (FALL_RINGS out to 200, PIT_R 109.3, FLOOR_OPEN_TIME 8) with sand pouring and kicking up (SandDust and SandGrains emitters). The real PitDoorA/B, ArenaSand, FloorDecor.SandPatterns (incl. the SandDrift parts) and Floor.LavaMoat are hidden during the round and tiled copies move instead, so nothing drops and no yellow leftovers show. After RIG_DELAY 3 the hanging scoreboard copy rides its chains down into the pit (RIG_TIME 5), the chains line up on the hub at the top of the mountain tower, and the chains haul the mountain up out of the lava (RISE_TIME 10, starts 350 studs down). Chains are moved in the same step as the hub, so no jumping.

Clouds: puffy cloud clusters on arcs that wrap round the upper mountain, plus Mist particle emitters low down. Exit: past the finish a 4-stud run-off leads through a triumphal arch into a level black tunnel on the sand strip (ends at r 218.5 with darkening veils and a black TunnelEnd wall). The arena wall, seats and BoardSupport are not touched.

Cleanup after the round: the mountain sinks with the chains, the scoreboard copy rises back with its chains detached from the mountain, the floor closes, then the real rig, sand, sand drifts, moat and pit doors are restored and the copies destroyed. OlympusRoll.Preview() (Studio only) builds workspace.OlympusPreview to look at the mountain in edit mode; delete it afterwards.

Studio change: the accidental icy-mountain skybox (rbxassetid://16370793742) was removed from Lighting in the test copy only. Not yet installed in the live place. Still to check in a full round: the tunnel look, the clouds, and that every hidden item comes back.

### PR #20 merged: JROSE's Naval Battle rework (repo change, branch jon/naval-kraken, main = 693885e)

Merged at ohBabamiki's request after the safety check passed and no files overlapped with PR #21. It includes all of the jon/duel-moves commits (Gladiator Duels new weapons, flail and whip shelved), which JROSE had earlier asked to hold; ohBabamiki said to merge all work. Not installed in the live place yet.

## Dec 14, 2026 (18:10 PT) â€“ JROSE + Claude

### Naval Battle: whirlpool, kraken, swivel cannons, destructible galleys, swords (repo change, branch jon/naval-kraken, PR #20 opened Dec 14, 18:15 PT)

JROSE approved the push after a playtest on BabaAI. Branch jon/naval-kraken = 63769cd, on main 6571ecf. It is built on jon/duel-moves (c5a18fb), because the sword reuses the Gladiator Duels physics weapon code. Merge jon/duel-moves first, or merge this branch as the carrier of both. 7 new commits after c5a18fb.

Layout: two large galleys (Corcyra blue, Corinth red) sail one fixed circle (RAIL_RADIUS 86 studs) round a whirlpool, always on opposite sides of it, starboard guns toward each other. Nobody steers: the helmsman role and the helm bot are removed and the wheel VehicleSeat is disabled (JROSE's request). A ship that loses a mast is slower and the other ship slows to stay opposite. BATTLE_TIME 240 s, START_DELAY 7.5 s.

Cannons (new Cannon.luau, Combat.luau rewritten): 6 per ship. A seated gunner aims with the mouse; the barrel swivels (60 degrees each way, 75 deg/s) and elevates (-10 to 35 degrees). Reload is automatic, Cannon.RELOAD_TIME 10 s, with a deckhand figure that swabs, charges, rams and loads the ball. No loaders, no carried cannonballs. Muzzle speed 130, gravity 70.

Destructible ships (Ship.luau rewritten): parts tagged with attribute NavalBreak (Hull, Rail, Deck, Mast, Gun) break. A ball can go through up to 2 sections (keeps 60 percent speed). Holes in the two low plank rows leak (ship water 0 to 100, sinks at 100); hold F at a hole in the lower deck to patch it. 3 hits fell a mast. Lower deck has lanterns and hatch ladders.

Whirlpool and kraken (new Whirlpool.luau, Kraken.luau, src/shared/NavalKrakenPose.luau): terrain water with a funnel, foam rings and storm sky. The current carries swimmers round and inward; side ladders lead back aboard. A swimmer within 27 studs of the centre is seized, lifted, dropped in the beak, crunched and eliminated. A strike arm hits a random ship's deck (first at 25 s). Before the battle the kraken rises out of the pit and roars (6 s entrance) and each client's camera watches from beside its own ship (model attributes Rise and Emerging).

Swords (new Sword.luau): every player on foot holds a one-handed gladius in the right hand (Weapons.Equip from GladiatorDuels, right arm on ball sockets). Click cuts; hits shove enemies (server-side speed check). Sheathed while seated.

Bots (Bots.luau rewritten): gunner bots only. A cannonball stuns a bot for 7 s; the sword and the kraken remove it.

Client: src/client/NavalCombatClient.client.luau rewritten (aim, landing marker, reload hint, sword drive, entrance camera, effects). QA: docs/qa/naval-battle.md rewritten (38 items). Test attributes (Studio only): NavalTestRole = Marine or Overboard, NavalBots, NavalBotSkill.

Tested on BabaAI with tools/playtest.ps1 -Mode naval and TestBots=3: 7 rounds, no script errors from the naval modules, round loop about 0.3 ms per frame. Not verified: sword hits between two real players, mast fall, sounds. Update (Dec 15, 21:45 PT, pushed with JROSE's approval, branch = 8e53c84, PR #20 updated): second build after JROSE's playtest notes. 3 cannons per ship, all on the side that faces the whirlpool (the port side has a full rail). Main deck 6 studs higher; planked lower deck with 12 studs of headroom for patching. Kraken has a hooked two-part beak and smooth jointed tentacles. A see-through arc shows the shot path. The gunner's own character leaves the seat and walks the 10 s reload drill, then sits down again (the stand-in figure is removed). Hits show splinters, smoke and dust. The sword is removed (Sword.luau deleted; it was never on main), so the naval code no longer uses the jon/duel-moves files. Role Marine is now Deckhand. QA list updated. Tested on BabaAI: 3 check runs and 2 rounds by JROSE, no script errors. Safety check-in: main 6571ecf unchanged, only open PR is #20, no deletions or renames against main, no project file change, safety_check.py passed, no conflict with mike/olympus-rework (OlympusRoll.luau only).

Safety check-in before the push: nothing new on main since the branch (6571ecf); no open PRs; no deletions or renames; no Rojo project file change; tools/safety_check.py passed; no locks held by ohBabamiki. GameLoop and ctx are not changed. Nothing is installed in the live place. Do not merge this branch before JROSE opens a PR.

## Dec 14, 2026 (16:10 PT) â€“ JROSE + Claude

### Gladiator Duels: flail and whip shelved (repo change, branch jon/duel-moves, no PR yet)

JROSE approved the push. Branch jon/duel-moves = c5a18fb (was f91343a), on main 6571ecf. Two new commits: 86edcf1 (flail) and c5a18fb (whip).

Why: JROSE playtested the new weapons on BabaAI. The flail's chain physics felt janky and the whip did not work for him. Both are return-later items.

What changed (src/minigames/GladiatorDuels/Weapons.luau): Flail and Whip moved from Weapons.Pool to a new list Weapons.Shelved. Weapons.Pool: 11 â†’ 9 (Longsword, War mace, Spear, Trident, Gladius, Sica, Dolabra, Big tuna, Frying pan). Their build code is unchanged. init.luau: the test attribute DuelsWeapon now looks in both lists, so DuelsWeapon = "Flail" or "Whip" still gives that weapon.

Safety check-in before the push: nothing new on main since the branch (6571ecf); remote branch unchanged since f91343a; no unmerged remote branch touches these files (open PRs could not be listed: no gh on the J-Rose PC); no deletions or renames; no Rojo project file change; no locks held; tools/safety_check.py not run (no Python on the J-Rose PC). stylua, selene (0 errors, 0 warnings) and rojo build passed. The two commits were not run in Studio.

Return-later list for Gladiator Duels: flail chain physics; whip; weapon retention (disarm tuning); bots using the directional cuts. Nothing is installed in the live place. Do not merge this branch before JROSE opens a PR.

## Dec 14, 2026 (11:00 PT) â€“ JROSE + Claude

### Gladiator Duels: nine new weapons, eased swings (repo change, branch jon/duel-moves, no PR yet)

JROSE approved the push so the BabaAI workstation can playtest. Branch jon/duel-moves = f91343a (was 48ce042), on main 6571ecf. Two new commits: ceb49a2 and f91343a.

Weapons (src/minigames/GladiatorDuels/Weapons.luau, Weapons.Pool: 2 â†’ 11): Spear (reach 6.9) and Trident (reach 6.3), pole weapons with the hands 1.5 studs apart; Flail (spiked ball on a 1.5 stud RopeConstraint); Gladius, Sica, Dolabra (pick-axe); Whip (5 loose links joined by BallSocketConstraints, weighted tip); Big tuna; Frying pan. New optional Def.OffGrip (distance between the hands). weldModel now skips an Edge marked PD_Loose and parts marked PD_Free, and welds parts marked PD_OnEdge to the Edge.

Damage types (init.luau DAMAGE_TYPES): new Pierce (spear, trident: Joint 0.5, Knockback 0.6, Thrust 1.9, no sever, no fracture), Lash (whip: Joint 0.2, Knockback 0.3, Thrust 0.3) and Slap (tuna, pan: Joint 0.2, Knockback 2.2, Thrust 0.5).

Test attribute: ServerStorage DuelsWeapon (a weapon Id such as "Flail") gives every duel that weapon. Earlier test attributes on this branch: DuelsFill (bracket size, default 20) and DuelsWatchBots.

Swing smoothing (src/client/GladiatorDuelsClient.client.luau): the followed aim now eases with a critically damped spring (smoothDamp; 0.06 s while swinging, 0.14 s for stance changes; AIM_SLEW 500 â†’ 560 deg/s as the speed cap) in place of a constant-rate slew. src/shared/DuelPose.luau: the overhead hand lift is eased (smoothstep).

Safety check-in before the push: nothing new on main since the branch (6571ecf); no unmerged remote branch touches these files (open PRs could not be listed: gh is not installed on the J-Rose PC); no deletions or renames; no Rojo project file change; tools/safety_check.py not run (no Python on the J-Rose PC). stylua, selene (0 errors, 0 warnings) and rojo build passed.

Not done yet: none of the nine new weapons or the smoothing has run in Studio. The flail and whip are new physics and the main risk. Next: playtest on BabaAI. Nothing is installed in the live place. Do not merge this branch before JROSE opens a PR.

## Dec 14, 2026 (09:55 PT) â€“ JROSE + Claude

### Gladiator Duels new moves: branch jon/duel-moves pushed (repo change, no PR yet)

JROSE approved the push. Reason: JROSE is moving to a new PC, and this branch existed only on the old PC.

Branch jon/duel-moves = 48ce042, on main 6571ecf. 11 commits, all Gladiator Duels: thrust (stab); shove and side-step dodge; natural fighting stance and footwork (new DuelPose module); two-handed weapons and grip (longsword, war mace); sprint, Ctrl dodge, double-click stab, weapon rebound (shove removed again); real weapon collision, bigger ring, more health; practice duel 180 s; 20-fighter bracket filled with bot gladiators; spectator camera for eliminated players; disarm only on a broken weapon-arm joint, ring radius 23; directional cuts from mouse drags, wider range of motion.

Files (6, +1472/-167 against main): src/minigames/GladiatorDuels/init.luau, Bot.luau, Ragdoll.luau, Weapons.luau; src/client/GladiatorDuelsClient.client.luau; new src/shared/DuelPose.luau (ReplicatedStorage.DuelPose, R15 fighter pose used by the client and the bot).

Safety check-in before the push: no open PRs; main 6571ecf; no locks held in the Developer guide; no deletions or renames; no Rojo project file change; tools/safety_check.py --base origin/main passed. stylua, selene and rojo build were not run in this session.

Not done yet: JROSE's 8-item move check, the TestBots.fireClient / TestBots.setNetworkOwner change that ohBabamiki asked for, and a PR. Nothing is installed in the live place. Do not merge this branch before JROSE opens a PR.

## Dec 14, 2026 (01:05 PT) â€“ ohBabamiki + Claude

At ohBabamiki's request: pushed and merged our branch, merged all of JROSE's open PRs, then installed the result in the live place and the test copy. main = 6571ecf. No PRs are open.

### PR #19 merged: test bots, Lava Rising rework, Falling Tiles 3rd layer (repo change, branch mike/test-bots, merge 9a6edfa)

Safety check-in before the push: nothing new on main since the branch (380fccf); no shared files with PRs #15, #17 or #18; no deletions or renames; no Rojo project file change; tools/safety_check.py passed; the GitHub safety-check passed. stylua, selene and rojo build were not run (not installed in this session).

- Falling Tiles (src/minigames/FallingTiles.luau): third tile layer on top at Y 56 (LAYERS 3; colours top gold/porphyry, middle gold/terracotta, bottom red/lapis).
- Bug fix in Falling Tiles and Lava Rising: ParticleEmitter.EmitDirection -> EmissionDirection. This is the warning JROSE saw every round; the lava splash no longer errors.
- TestBots, new src/shared/TestBots.luau (ReplicatedStorage.TestBots): 15 fake test players with gamertags, name tags, Wins/Coins, a simple-mover brain that avoids lava/water and jumps when stuck, plus setGoal(fn, {pathTo}) for pathfinding goals. Studio only: needs RunService:IsStudio() and ServerStorage attribute TestBots = true (or a number). Live servers never get them.
- GameLoop (src/server/GameLoop.server.luau): participants and the lobby return use TestBots.allPlayers(); TestBots.roundStarted(ctx) / roundEnded() around each round. The ctx contract is unchanged. The GameLoop / ctx lock is now released.
- Bot-safe guards (TestBots helpers playerFromCharacter, container, fireClient, push) in BallSumo, BalloonBattle, BuildBattle, GladiatorGauntlet, OlympusRoll, RaceToTheEnd, SharkPlatform, NavalBattle init and NavalBattle Combat.
- Admin panel: Studio-only 'Test players: ON/OFF' button (AdminClient), AdminServer action SetTestBots. ReplicatedStorage attribute TestBotsOn drives the button.
- studio-only TopBoardsUpdater (Workspace.Lobby.Colosseum.TopBoards.TopBoardsUpdater): ranks TestBots.allPlayers() so bots show on the Wins/Coins boards in Studio tests. Installed in Studio by hand (not Rojo-synced).
- Lava Rising (src/minigames/LavaRising.luau): the tower rises first, then everyone is teleported onto its bottom deck and the pit doors slide fully open (42 -> 113). New stone pedestal under the tower. Lava: PHASE1 6 s to fill the pit, PHASE_FAST 11 s to just under the 3rd floor (LAVA_SLOW_AT 56), PHASE_SLOW 27 s for the last climb. The top three floors catch fire when the lava reaches the 3rd floor, spread, char, crumble and collapse COLLAPSE_AFTER 18 s later; the ladders fall with them. Ladders now stop at the 3rd floor (stairs or ramp above). Burn: 'Sizzling' sound rbxassetid://135070355372217 and 4 damage ticks, so the hurt cue plays.
- Lightning bolt (Lava Rising only): left-click or E shoots from the hand to where you click (button / gamepad Y: where the camera looks); range 45, hits the first player within 5 studs of the path; knockback 90 sideways, 46 up; 1 s cooldown. Server-validated through RemoteEvent ReplicatedStorage.LavaBolt (created for the round only). New LocalScript src/client/LavaBoltClient.client.luau.
- Studio-only test switch: ServerStorage attribute LavaPaused = true freezes the lava and the fire (round timer keeps running). Ignored in live servers.

### JROSE's PRs merged (repo change)

- PR #18 Arena crowd (merge 4dac0b5): client-side spectators that cheer, src/client/ArenaCrowd.client.luau.
- PR #17 Gladiator Duels (merge fe73c41): src/minigames/GladiatorDuels (init, Bot, Ragdoll, Weapons) and src/client/GladiatorDuelsClient.client.luau. Not yet 2-player tested.
- PR #15 Chariot Race (merge 6571ecf): it was still a draft; at ohBabamiki's request it was marked ready, re-run through the safety-check (closed and reopened so the check would run; it passed) and merged. src/minigames/ChariotRace (init, Chariot, Drivers, Track) and src/client/ChariotRaceClient.client.luau. JROSE's polish pass and multiplayer test are still to come.
- Each had a green safety-check and no files shared with the others or with PR #19. JROSE's unpushed local branch jon/duel-moves is not included.

### Installed in the live place and the test copy (Studio change)

- Live place: saved to Roblox first. HTTP requests were turned on briefly (with ohBabamiki's OK) so Studio could download each script from GitHub at commit 6571ecf; each file's length and checksum were checked and it was syntax-checked before Source was set. Then HTTP requests were turned off again (HttpEnabled = false, as before). 28 scripts updated or added (27 Rojo-managed + TopBoardsUpdater). Check afterwards: all 55 Rojo-managed scripts match main byte-for-byte. Colosseum not moved (pivot 0, 120.25, 0). ForceGame empty, TestBots unset. Saved to Roblox again after the debug hint was removed.
- Test copy (Documents\Babas Mini Games TEST COPY.rbxl): all 56 scripts installed from main the same way (55 + TopBoardsUpdater), ForceGame empty, LavaPaused cleared, saved to file. A second read-only window of the test copy is still open in Studio; close it with Don't Save.
- Known Studio-only issue for JROSE: Gladiator Duels calls remote:FireClient(f.Player, ...) and SetNetworkOwner(player) directly, so with test bots turned on, a bot fighter would cause errors. Live servers are not affected. Fix: use TestBots.fireClient / TestBots.setNetworkOwner.
- Still to do: a 2-player test with JROSE (Gladiator Duels, Chariot Race, Lava Rising lightning, arena crowd).

## Dec 13, 2026 (late night, 23:45 PT) â€“ JROSE + Claude

### Arena crowd: client-side spectators that cheer (repo change: branch jon/arena-crowd, PR #18)

What: a new LocalScript, ArenaCrowd (StarterPlayer.StarterPlayerScripts), fills the Colosseum seat tiers with spectators on each player's own device. Asked for by JROSE (decision card: client-side crowd that cheers). No GameLoop, ctx, server, default.project.json or map change. Live place: not changed.

How: after the character spawns, it scans the stands with raycasts (only parts of Lobby.Colosseum, from r 226 to r 358, above Y 36). It skips ViewerBox, ShopHall, Floor, TopBoards, BannerPoles, AqueductCascade and WaterInlets, and leaves 45 studs clear round LobbySpawn (Emperor's Box). A seat must have 5.5 studs of headroom and a clear view of the arena. Sectors that are not streamed in yet are scanned again up to 3 times, 10 s apart. It reads ReplicatedStorage.Status: calm in the lobby; a 3.5 s standing cheer when the game name shows; bouncing, fist pumps and fans that jump up with arms high during the round; a 7 s cheer with a wave round the stands on "Winner:".

Numbers: up to 3000 spectators (1000 on touch devices), 95% of the found seats (50% on touch), 480 sectors. About 5 parts each: body, head, 2 arms (bare or long sleeves), hair in 6 colours (12% bald), 12% laurel wreaths, 35% of white togas with a sash. The parts are local and anchored, with CanCollide, CanTouch and CanQuery off, so mini games cannot hit or detect them. Animation uses one BulkMoveTo per frame for a third (busy) or a sixth (calm) of the crowd.

Switches (Workspace attributes, optional): CrowdEnabled (false hides the crowd), CrowdDensity (0 to 1, share of seats filled).

Files: src/client/ArenaCrowd.client.luau (new), docs/qa/arena-crowd.md (new QA list), docs/qa/README.md (1 line), tools/playtest-modes.json (mode crowd: worktree roblox-game-crowd, test copy test-crowd.rbxl, ForceGame FallingTiles). Commits 9c97463, 7568356 (selene fix: merged two identical if branches), 548e2d4 (more spectators, livelier, arms and hair after QA round 1). Branch jon/arena-crowd pushed at 548e2d4 on main 380fccf, approved by JROSE.

Checks: stylua, selene (0 errors, 0 warnings), rojo build pass. No deletions, no project-file change, no overlap with jon/chariot-race (PR #15) or jon/duel-bot (PR #17). Python and gh are not installed on JROSE's PC, so safety_check.py did not run locally; the GitHub job runs it on the PR.

Tested: solo Play by JROSE in test-crowd.rbxl, 2 rounds, all QA items OK (seats, facing, no spectators in the box or props, cheers, wave, look, crowd size, no lag). No ArenaCrowd errors in the Studio logs. Not tested: CrowdEnabled in Play (checked by code only), more than one player, mobile performance.

Found on the way (older code, not changed): Falling Tiles logs "EmitDirection is not a valid member of ParticleEmitter" every round; BalloonBattleClient logs an infinite yield on WaitForChild("PlayerModule") (lines 34-35); asset rbxassetid://203785492 fails with "Asset type does not match requested type".

## Dec 13, 2026 (late night, 23:10 PT) â€“ ohBabamiki + Claude

### JROSE's PRs #14, #13, #12 and #11 merged (repo change, main = 380fccf)

What: at ohBabamiki's request ("review JROSE's pull requests and merge the ones that pass"), ohBabamiki's Claude reviewed and merged four of JROSE's open pull requests into main, in this order: PR #14 Playtest workflow (2794a86), PR #13 BotKit shared bot AI (612ba5c), PR #12 Naval Battle bot balance (a0686c7), PR #11 Naval Battle wooden Greek galleys (380fccf). Merge commits, no squash, no force-push. JROSE's branches were not deleted.

Review: read each diff. #12 adds HOLD_FIRE 20 s, FIRE_SLOWDOWN 2, STANDOFF 110 / AVOID 60 helmsman steering and per-gunner preferred targets, and exports Combat.CANNON_COOL (checked that Combat's BotApi has isLocked). #13 is new files only (src/shared/BotKit, docs/botkit.md), all --!strict, game:GetService only, no mode uses it yet. #14 is tools, docs and .claude only (no src/, no workflow or safety_check.py change; adds lune to rokit.toml and playtest-logs/ to .gitignore). #11 rewrites ShipThemes.luau (decoration only) and one comment in Ship.luau. No bugs found.

Checks: every PR had a green GitHub safety-check before merging; tools/safety_check.py --base b5b51b7 on the merged main passes. #11 and #12 touch different Naval Battle files, so no overlap. No deletions, no project-file change.

Not merged: draft PR #15 (Chariot Race). It is still marked draft by JROSE with a polish pass and a multiplayer test to come, and merging it would put it straight into the random rotation, so it is left for JROSE.

### Installed in the live place and the test copy (Studio change)

Live place (PlaceId 123046126540152): saved a version first (Ctrl+S). Then, through the command bar: Naval Battle Combat, Ship and Bots patched hunk by hunk from their b5b51b7 versions, ShipThemes replaced whole, and a new ModuleScript ReplicatedStorage.BotKit created with its 6 children (Actions, Body, Brain, Round, Senses, Skill). Each script was checked by length, checksum and a loadstring syntax check before its Source was set.

Result: every Rojo-managed script (42 now: 18 mini games incl. the 4 NavalBattle children, 7 BotKit modules, 11 client scripts, GameLoop, AdminServer) matches main 380fccf byte-for-byte in the live place, and the same in the local test copy. DebugHint removed; both saved; ForceGame is empty in both. Rojo Connect is safe (save a version first and claim the Rojo lock).

Not playtested yet in the live place. Naval Battle with bots should now last longer (first sinks about 45 to 50 s per JROSE's test). BotKit changes nothing in play until a mode uses it. The PlaytestGuard plugin from PR #14 is optional and not installed on ohBabamiki's PC.

## Dec 13, 2026 (late night, 22:55 PT) â€“ JROSE + Claude

### Sync: main (PR #16) merged into the PR #12, #13 and #15 branches (repo change, pushed)

What: JROSE asked that GitHub and both copies use the same build. main b5b51b7 (PR #16, 11 new mini games) is merged into three open branches with merge commits; no rebase, no force-push, no conflicts. jon/naval-bot-balance 4d28a3b -> 54ab871 (PR #12). jon/botkit 246b493 -> 9adde90 (PR #13). jon/chariot-race 1be2010 -> 354a0cb (PR #15; merged from the updated jon/botkit because PR #15 targets jon/botkit, so its diff still shows only the 5 Chariot Race files). The diffs of PR #12 and PR #13 against main are unchanged. JROSE's PC: local main ref and the roblox-game folder are now on main b5b51b7; the naval and chariot worktrees are fast-forwarded to the new branch tips. No src/ edits, no live place, Studio or Rojo change. ohBabamiki: please git pull main before you edit.

## Dec 13, 2026 (late night, 22:35 PT) â€“ JROSE + Claude

### Gladiator Duels: joint limits, limb injuries, sharp vs blunt, severing, limb health HUD (repo change: branch jon/duel-bot, PR #17)

### What: deeper ragdoll physics for Gladiator Duels. Asked for by JROSE. Five parts:

1. Joint limits (R15 bodies, Ragdoll.luau LIMITS): elbows and knees bend one way only; waist, neck, wrists, hips and ankles have cone and bend limits; shoulders stay free so swings keep full range. During a duel the rig's own ragdoll sockets are disabled for every joint (restored in Teardown).

2. Per-joint health (init.luau injure): every shoulder, elbow, wrist, hip, knee and ankle has 100 health. A hit damages the joint nearest the part it lands on (upper arm = shoulder, forearm = elbow, hand = wrist; same for legs). Hurt at 60 or less: that joint's muscle drops to 45%. Broken at 0: muscle 4% (hangs limp). Each hurt/broken leg slows walking (x0.75 / x0.45 per leg). A hurt/broken weapon arm cuts grip force and wrist torque (x0.75 / x0.4, Weapons.SetArmStrength). Pop-ups: "Left knee hurt", "Left knee broken!".

3. Damage types (Weapons.luau DamageType): Gladius = Sharp (0.9 of the hit into the joint, 0.7 knockback, can sever). Mace = Blunt (0.6 into the joint, 1.3 knockback, a hit of 40+ before body zones breaks the joint outright, never severs).

4. Severing: a Sharp hit of 22+ on an already broken joint cuts the limb off there (Ragdoll.Sever removes the socket and muscle; the limb falls under physics, no blood). Joints below go with it; hits on severed parts no longer count; a severed weapon arm drops the weapon for the rest of the duel; a severed leg cuts walk speed to x0.25. Limbs go back on after the duel.

5. Limb health HUD (client): two small body diagrams, you bottom left, opponent bottom right (top corners on touch). Each arm and leg has 3 segments showing its joint: green healthy, yellow to red hurt, black with red outline broken, removed when severed. Head and torso follow overall HP. Server publishes player attributes PD_J_<joint> and PD_OJ_<joint> (0 to 100, -1 = severed), cleared after the duel.

Files: src/minigames/GladiatorDuels/Ragdoll.luau, Weapons.luau, init.luau; src/client/GladiatorDuelsClient.client.luau. Commits 376e94a, 6882af2, cebdd31, then a merge of origin/main (1a26d94, no conflicts; main had PR #16).

Checks: stylua, selene (0 errors, 0 warnings), rojo build pass. No deletions, no project file changes. BotKit files overlap with jon/botkit and jon/chariot-race but are identical (shared base). gh and Python are not installed on JROSE's PC, so safety_check.py did not run locally; the GitHub job runs on the PR.

Tested: solo Play vs the bot by JROSE in test-duels.rbxl (Rojo from roblox-game-duels). No script errors in the Studio logs. JROSE approved the push. Not tested: 2-player injuries and severing.

Known: the PlaytestGuard plugin clears ForceGame when Play stops; set it again before each Play or use its "Keep settings" button (fix bd75747 on jon/playtest-workflow).

Update (Dec 13, 23:00 PT): main 380fccf (PRs 11 to 14, BotKit included) merged into jon/duel-bot as 67d126d, no conflicts; the branch now differs from main only in the 5 Gladiator Duels files. JROSE opened PR #17 (jon/duel-bot into main); Mike reviews it and runs the 2-player test (injuries, severing, elbow/knee bend direction).

## Dec 13, 2026 (night, 22:20 PT) â€“ ohBabamiki + Claude

### Eleven new mini games, merged (repo change: PR #16, branch mike/new-minigames, main = b5b51b7)

What: eleven new mini games, built and solo-tested one by one in the local test copy (Babas Mini Games TEST COPY.rbxl, PlaceId 0) during the evening. New files only: 11 modules in src/minigames and 4 LocalScripts in src/client. GameLoop, ctx, default.project.json, NavalBattle and the map were not changed. The GameLoop picks them up automatically, so the rotation now has 18 games once they are in the live place.

Installed in the live place (Studio change, Dec 13, 22:50 PT): the live place was saved first, then the 11 modules were pasted into ServerStorage.MiniGames and the 4 LocalScripts into StarterPlayer.StarterPlayerScripts, copied from the test copy. Afterwards every Rojo-managed script in the live place (35: 18 mini games incl. the NavalBattle children, 11 client scripts, GameLoop, AdminServer) was checked against main b5b51b7 by length and checksum: 35 of 35 match, nothing missing. The test copy also matches 35 of 35. The live place was saved again; ForceGame is empty (random rounds over 18 games). So GitHub main, the live place and the test copy are the same, and Rojo Connect is safe (save a version first and claim the Rojo lock).

Checks: tools/safety_check.py passed locally and the GitHub safety-check job passed on PR #16. No overlap with JROSE's open PRs #11 to #15, no deletions, no project-file change. stylua, selene and rojo build were not available in this session (not installed on the cloud side). Each module was installed into the test copy with a length + checksum check and a loadstring syntax check, so the repo files and the tested scripts are byte-for-byte the same.

Not tested: anything that needs two players (shoves, spear hits, cannon hits on balloons, ball bumping, infection spreading, team wins). A 2-player Studio test does not open on ohBabamiki's PC, so this waits for a test with JROSE.

Runtime RemoteEvents (created at the start of the round, destroyed after): ReplicatedStorage.BuildBattle, BalloonBattle, SharkPlatform, Gauntlet. Player attributes: BBTeam, BBHits (Build & Battle), GauntletLives (Gladiator Gauntlet), all cleared after the round.

### Lion Pit (MiniGames.LionPit)

Lions run out of the arena gates (2 per player, max 40, speed 15 to 21, reach 6 to 10.5). Big stepped rocks (22/15/8 wide, tops at 4.5/9/13) drop from the sky with a 2 s red shadow warning and crush anyone underneath; climb them to escape. Caught = out. 90 s round, last standing wins. Lifts the 3 GateDoors 14.5 studs and the GateBars, restores them exactly.

### Build & Battle (MiniGames.BuildBattle + client BuildBattleClient)

Red vs Blue teams, a rope net at X = 0 splits the arena, the LavaBarrier glass is raised so nobody builds out. 60 s build: Large 8x4x4 (x10) and Small 4x4x4 (x20) stone blocks on a grid of 2, R turns; the server checks side, reach 32, radius 200, height 40 and overlap. Then the net drops: spears stab (click) and throw (E). 3 hits knocks you out; blocks break after 2 (small) / 5 (large) hits. 150 s fight. MinTeamSize = 6 is noted but not enforced (stays in rotation).

### Balloon Battle (MiniGames.BalloonBattle + client BalloonBattleClient)

Everyone flies a hot-air balloon with a cannon over water rising to 30. WASD steer, Space up, Q down, click fires (1.5 s reload). 3 hits pops your balloon; below the waterline you're out. 180 s. Client-owned balloon (LinearVelocity / AlignOrientation). MinPlayers = 3 noted, not enforced.

### Ball Sumo (MiniGames.BallSumo)

Everyone rolls a ball on a marble platform at height 30 that shrinks every 20 s (radius 56 to 11) with a 3 s red warning band. Off the edge (below 22) = out. 120 s. Reuses the OlympusBallClient through the OlympusBall ObjectValue.

### Spinning Cube (MiniGames.SpinningCube)

Everyone starts on top of a 30-stud stone cube over the open lava pit. The cube tumbles 360 degrees on both horizontal axes (ball socket + AngularVelocity), speeding up from 0.15 to 1.6 rad/s over 100 s. Fall below -30 = out. Pit doors open like Chariot Dodge's trap doors and close in cleanup (code copied from ChariotDodge).

### Cannon Siege (MiniGames.CannonSiege)

The arena floods to the arena wall (water 35) and a 60 x 60 stone tower with 5 decks (top deck 98) stands in the middle, with ladders through deck holes. Every stone is welded to the stones it touches and to an anchored footing; 8 cannons on pedestals (top 40) fire at will, faster over the round. A hit cuts the welds of the stones within 11 studs and an explosion (pressure 180000, no joint damage) throws them; anything no longer joined to the footing collapses. Fall in the water = out. Tested: ~1000 parts / 3400 welds stand; ~1200 welds cut in 35 s; the upper decks caved in.

### Shark Platform (MiniGames.SharkPlatform + client SharkPlatformClient)

Flooded arena (water 22), one 48 x 48 raft, 3 to 6 sharks circling. Click to shove the player in front of you. Sharks ram the raft (it dips, planks break, nearby players are thrown towards the water) and leap out of the water at players near the edge (0.5 s surge warning, 1 s arc, flop on the deck and slide off; touched players are knocked off hard: 72 out + 46 up). The raft's outer ring breaks away at 35, 70 and 105 s. In the water you swim slowly (chest deep) and can climb back; sharks chase swimmers after 0.8 s and eat on contact; past the barrel ring you sink. 150 s.

### Medusa's Gaze (MiniGames.MedusaGaze)

Red light, green light: run towards Medusa while her back is turned; her snakes glow before she turns (25% fake-outs). Anyone she can see moving while her eyes glow is turned into a stone statue (a grey copy of the character stays) and is out. Broken columns and statues block her view. First to touch her wins; at 150 s the closest wins. Server only. Installed and checked after the PC restart; ohBabamiki to playtest.

### Gladiator Gauntlet (MiniGames.GladiatorGauntlet + client GauntletClient)

A walled ring track on the arena floor (r 60 to 108, 48 wide for 20 runners, walls 12 above the track, open top). The track climbs 14 studs per lap and drops off a ledge at the finish, so it can't be run backwards. Three laps through spike pads, swinging blades, a lava strip with 3 stepping-stone paths and boulders rolling against the runners. 3 lives (shown on screen); each hit knocks you back, lava sends you back to the start of the lava; 1.5 s safe after a hit. First to finish 3 laps wins; at 240 s the furthest wins.

### Plague Touch (MiniGames.PlagueTouch)

A village of 36 houses with doors, stalls, carts and a well fills the arena. One random player is Patient Zero (green glow, INFECTED label, green cloud, a bit faster) and waits 6 s while the rest run. Infected players infect anyone they touch. Last healthy player wins; at 150 s everyone still healthy wins. A solo round runs 40 s so it can be tested alone. Server only.

### Burning Village (MiniGames.BurningVillage)

A ring-shaped stone clock tower (r 114, 8 layers, ladders, battlements, 4 turrets with ticking clocks) surrounds the lava pit, with 40 tall houses (6 to 14 storeys, up to 70 studs) in 10 blocks of 4 around it. When the clock strikes, the tower's gates lift, the pit doors open (SpinningCube door code), lava wells up out of the pit and floods the arena up to 50. Houses are welded physics pieces on an anchored footing: when one burns, its ground-floor walls fall away one by one, then the house tips over and breaks apart; wreckage is removed after 18 s. The tower crumbles from 105 s. Touch the lava = out. Cleanup drains the lava, closes the pit doors and clears everything. About 4,000 parts: watch for lag on a full server.

## Dec 13, 2026 (late night, 22:15 PT) â€“ JROSE + Claude

### Chariot Race: new mini game on BotKit (repo change: draft PR #15, branch jon/chariot-race, into jon/botkit)

What: a new mini game, Chariot Race (ForceGame = "ChariotRace"). Every player drives a two-horse chariot 3 laps round a spina, like the Circus Maximus. It is the second mode on BotKit. Asked for by JROSE. New files only: GameLoop, ctx, ChariotDodge, default.project.json and the map are not changed. Live place: not changed.

Where: src/minigames/ChariotRace (ServerStorage.MiniGames.ChariotRace) with child modules Track (course geometry and build), Chariot (model and simulation) and Drivers (BotKit bots); src/client/ChariotRaceClient.client.luau (StarterPlayerScripts: HUD, whip input, horse and wheel animation).

Track: stadium shape centred on the arena (straights half-length 85, turn radius 70 on the centre line, racing surface 44 wide, outermost point x 177, lap 780 studs). Built in workspace.Arenas.ChariotRaceArena on the closed pit doors and sand: spina with obelisk, columns, statues and a water channel, metae at each end, 3 bronze lap eggs (one drops each time the leader completes a lap), start/finish line and banner in front of the Emperor's Box, inner stone curb, outer wooden barrier, a red start bar that drops at GO. Counter-clockwise; the home straight runs toward âˆ’X. Gladiator props are hidden for the round and restored in cleanup (same pattern as ChariotDodge). Pit doors and floor are not touched.

Driving: players sit in a VehicleSeat (ThrottleFloat / SteerFloat replicate, so keyboard, touch and gamepad work). Space, ButtonX or the on-screen WHIP button fires RemoteEvent ReplicatedStorage.ChariotRaceWhip (created at runtime; the server checks the seated driver and the cooldown). Jump is off while racing (JumpPower 0 on the server, Jumping state off on the client); a driver out of the seat is re-seated within 0.5 s.

Simulation (same for players and bots): the server keeps position, heading and speed per chariot and moves an invisible Root with a rigid AlignPosition + AlignOrientation, server network owner (like the Naval ships). Every visible part is Massless and non-colliding; legs, horse bodies and wheels hang on Motor6Ds named Anim and are animated on each client. Numbers: top speed 72 studs/s, accel 20, brake 50, turn 1.9 rad/s slow to 0.95 rad/s at top speed (lift a little in the turns), whip Ã—1.22 top speed for 2.2 s, +6 instant, cooldown 7 s. Track edges are walls: a glancing hit scrapes speed; an impact over 38 studs/s wrecks the chariot (tips over 2.5 s, then 1.5 s ghost). Chariots bump (two circles each); a side hit with closing speed over 34 wrecks the chariot that is hit.

Race rules: 3 laps; grid in rows of 4 behind the line, players in random order, then bots. Winner = the first player to finish; if no player finishes, the player furthest ahead at 150 s. The round ends when every player has finished, 15 s after the first finish (player or bot), or at 150 s. Nobody is eliminated; a driver who leaves or dies leaves an empty chariot that coasts to a stop.

Bots (BotKit): fill the grid to 6 chariots (max 8 bots), named after real charioteers with "(bot)". Body.custom drives the chariot; actions Recover 0.95, Overtake 0.6, Whip 0.55, Race 0.5 (inside line in the turns, slows to the corner speed 30 studs before a turn). Difficulty only from the skill profile (speed share and corner speed, think rate, mistakes). Offline simulation: 3 laps in 41 s (Easy), 37 s (Medium), 36 s (Hard), no wall crashes. Bots never win and never get coins.

New attributes. ServerStorage: ChariotRaceBots = false (no bots), ChariotRaceBotSkill = Easy, Medium or Hard. Player (set during the round, cleared in cleanup): ChariotRacing, ChariotLap, ChariotLaps, ChariotPlace, ChariotField, ChariotFinished, ChariotWhipReadyAt, ChariotWhipCooldown.

Branch: jon/chariot-race is built on jon/botkit (PR #13, 246b493), so the draft pull request targets jon/botkit and shows only the chariot files. Rebase it onto main after PR #13 merges. No overlap with PR #11, #12, #13 or #14.

Checks: stylua, selene (0 errors, 0 warnings, on JROSE's PC), luau-lsp strict type check, rojo build and safety_check.py pass.

Tested: solo Play by JROSE in the local copy test-chariot.rbxl (from the base map, worktree roblox-game-chariot, Rojo on 34872). Result from JROSE: everything works, but it needs extensive polish later. Studio logs: no errors or warnings from ChariotRace, ChariotRaceClient or BotKit; PlaytestGuard cleared ForceGame when Play stopped. Not tested yet: 2+ players (networking: seats, whip remote, bumping between players).

Next: a polish pass (JROSE to list what to change), a multiplayer test, then mark the pull request ready once PR #13 is merged.

## Dec 13, 2026 (late night, 21:20 PT) â€“ JROSE + Claude

### Playtest workflow: one setup command per mode, clean test copies, PlaytestGuard, QA lists (repo change: PR #14, branch jon/playtest-workflow, waiting for review)

What: tools and docs so playtests on JROSE's PC need fewer manual steps and do not mix up Rojo ports, test copies or leftover settings. Asked for by JROSE. No src/ change; GameLoop, ctx and default.project.json unchanged. Live place: not changed.

tools/playtest.ps1 -Mode naval|duels (plus -Action Stop, Status, Logs, SetBaseMap): takes a local playtest lock (<MyDocuments>\snapshots\playtest-lock.json), stops every other rojo serve on port 34872, builds a clean test copy, installs the PlaytestGuard plugin, starts rojo serve from the mode's worktree in the background and opens the test copy in Studio. Stop saves the Studio Output (print, warn, error lines from %LOCALAPPDATA%\Roblox\logs) to <worktree>\playtest-logs\ (gitignored) and releases the lock. Modes are in tools/playtest-modes.json (naval: roblox-game-naval, test.rbxl, NavalBattle; duels: roblox-game-duels, test-duels.rbxl, GladiatorDuels). tools/start-test.ps1 now forwards to playtest.ps1.

Clean test copies: tools/lune/build-test-copy.luau builds the test copy from a saved base map (<MyDocuments>\snapshots\base-map.rbxl, set once with -Action SetBaseMap from a Download a Copy of the live place) plus rojo build of the worktree. It removes every script at the top of each Rojo-mapped folder and everything in ServerStorage.MiniGames (stale scripts that Rojo never deletes), adds the worktree's code, clears the test attributes and writes ForceGame into the file. The base map file is never changed. New tool: Lune 0.11.2 in rokit.toml (run rokit install after pulling).

PlaytestGuard (tools/studio-plugins/PlaytestGuard.server.lua, local Studio plugin, not synced, installed to %LOCALAPPDATA%\Roblox\Plugins): in test copies it clears the ServerStorage attributes ForceGame, Bots, BotSkill, <Mode>Bots, <Mode>BotSkill and NavalTestRole when Play stops (toolbar toggle Keep settings turns this off). In the live place (PlaceId 123046126540152) it never clears anything; it shows a red warning panel while one of those attributes is set. Studio has no publish event, so the panel cannot block Publish.

Docs: docs/playtest.md (workflow and session rules: Studio/Rojo lock, ready notice with the QA list, no mouse or keyboard use by Claude after the ready notice until JROSE says done, Claude reads the saved logs). docs/qa/ with README, _template, naval-battle and gladiator-duels checklists. .claude/skills/playtest updated. docs/naval-battle-context.md section 9 points to playtest.ps1.

Checks: stylua and rojo build pass; safety_check.py passed; selene not run on the new Lune and plugin files (no Roblox API dump in the build environment). No overlap with PR #11, #12 or #13. The build script was tested on a sample place (stale scripts removed, map objects and other attributes kept, ForceGame set). Not tested yet: playtest.ps1 on Windows and the plugin's Play-stop detection in Studio. For ohBabamiki: nothing to do except review; the plugin is optional on your PC.

Update (Dec 13, 21:58 PT): first naval run on JROSE's PC. Base map saved with Download a Copy of the live place (21:34 PT). Note for ohBabamiki: in the Team Create place, Download a Copy first saved the editing session to Roblox (Output: "Saved new changes in Baba's Mini Games to Roblox"). No edits were made by JROSE's Claude and nothing was published, but any open Team Create edits at 21:34 PT were saved. Test copy built from the base map and roblox-game-naval (jon/naval-bot-balance 4d28a3b): MiniGames held only that branch's 7 modes, ForceGame = NavalBattle. JROSE playtested: all 18 QA items OK; no script errors; PlaytestGuard cleared ForceGame when Play stopped. Two script fixes pushed to PR #14 (e48a127): the log save now keeps game output (FLog::CreatorOutput/Warning/Error) since Start only; the open-test-copy check now runs before Rojo is stopped. docs/playtest.md warns about the Download a Copy save.

Update (Dec 13, 22:30 PT): PlaytestGuard no longer clears ForceGame and bot attributes when Play stops in a test copy (found in the duel playtest: the second Play ran the normal rotation). Test copies keep them; the toolbar button "Clear test settings" clears them on demand. The live-place warning panel is unchanged. Commit bd75747; main (PR #16) merged into the branch (ab1cd88, merge instead of rebase so the open PR keeps its history). Safety check and rojo build pass.

## Dec 13, 2026 (late night) â€“ JROSE + Claude

### Gladiator Duels: BotKit bot gladiator for solo practice (repo change: branch jon/duel-bot, pushed, no pull request yet)

- What: Gladiator Duels solo practice now fights a bot, "Bot Gladiator", instead of the training post. Asked for by JROSE. It is the first mode on BotKit.
- Where: new src/minigames/GladiatorDuels/Bot.luau (ServerStorage.MiniGames.GladiatorDuels.Bot); changed GladiatorDuels/init.luau (solo practice spawns the bot). The bot uses the same ragdoll, weapon physics and server hit rules as a player; a server-side controller does what a player's client does.
- Settings (ServerStorage attributes): DuelsBots = false brings the training post back (Bots = false also works); DuelsBotSkill = Easy, Medium or Hard (falls back to BotSkill, then Medium).
- Branch: jon/duel-bot (846c08c) is built on jon/botkit (PR #13, with the selene fix 246b493), which is on main 5c5b8f1. It holds the whole Gladiator Duels mode (10 earlier commits, not on main yet) plus the bot. No pull request until Duels QA is done and PR #13 is merged. Files: src/minigames/GladiatorDuels/ (init, Bot, Ragdoll, Weapons), src/client/GladiatorDuelsClient.client.luau, plus BotKit from PR #13. No overlap with PR #11 or #12. GameLoop and ctx unchanged.
- Checks: stylua and rojo build pass; selene 0 errors, 0 warnings on these files. safety_check.py not run (no Python on this PC); GitHub runs it on the pull request.
- Tested: solo Play in the local copy test-duels.rbxl with DuelsBotSkill = Easy. Bot Gladiator spawned in the ring with a mace, walked to the player and hit (damage 9, 2, 7). No Output errors from GladiatorDuels, Bot or BotKit. A player who stands still survives Easy until the time runs out. Live place: not changed.

## Dec 13, 2026 (night) â€“ JROSE + Claude

### BotKit: shared bot AI for all mini games (repo change: PR #13, branch jon/botkit, waiting for review)

- What: one shared bot AI module that every mode can use (Gladiator Duels, the planned chariot race, arena modes, and later Naval Battle). Asked for by JROSE. Approach chosen by JROSE: in-house module, not an outside framework (BehaviorTrees3 is unmaintained since 2020; Goal GOAP is marked deprecated).
- Where: new folder src/shared/BotKit (ReplicatedStorage.BotKit) with Skill, Brain, Body, Senses, Round and Actions modules, plus docs/botkit.md (guide and example). It is in src/shared because GameLoop treats every ModuleScript in ServerStorage.MiniGames as a mini game. Server use only.
- How it works: utility AI. Each action scores itself every think tick and the highest score runs. Body adapters: Humanoid characters (optional PathfindingService) and custom bodies for ships and chariots. Bot models get the attribute BotKitBot = true; bots never count as players, never win and get no coins.
- New ServerStorage attributes (none set yet): Bots = false turns bots off everywhere; BotSkill = Easy, Medium or Hard (default Medium); <Mode>Bots and <Mode>BotSkill override per mode, e.g. DuelsBotSkill. Naval Battle still uses NavalBots and NavalBotSkill.
- No existing file changes: GameLoop, NavalBattle and the ctx contract are untouched. No Studio change. Checks: stylua, luau-lsp strict type check, rojo build and safety_check.py passed; selene not run. Not run in Studio yet, because no mode uses BotKit yet.
- Next: the first mode on BotKit (Gladiator Duels or the chariot race). After PR #12 merges, Naval Battle crew bots move onto BotKit in a separate PR.

## Dec 13, 2026 (evening) â€“ JROSE + Claude

### Naval Battle wooden ships (repo change: branch jon/naval-wood-ships, pull request pending)

- All 4 fleets now use one realistic wooden Greek galley look, replacing the fantasy themes (no neon, glowing lanterns, particles, sea serpents or marble). Asked for by JROSE.
- Shared look: wood hull in a different tone per fleet, deck planks, dark wooden wale, a painted stripe in the fleet colour, painted eyes on the bow, carved wooden stem post over the bronze ram, carved mast bands and finial, rope rigging, linen sail with two fleet-colour bands.
- One carved wooden ornament per fleet: Corcyra a fan of slats on the stern; Corinth a curled stern post and a bow scroll; Athens a carved owl on the bow; Sparta painted shields along the rails.
- Decoration only: hull size, seats, cannons, ladders and physics are unchanged. Files: src/minigames/NavalBattle/ShipThemes.luau (rewritten), Ship.luau (one comment).
- Tested in the test copy with bots off (Corcyra and Corinth): no errors, no floating or clipping parts. Open items: Corinth's stern curl reads like a handle, Corcyra's stern fan leans to one side; Athens and Sparta not yet seen in Studio.
- Playtested with bots on (all 4 ships, Dec 13, 19:45 PT): no errors; Athens owl and Sparta shields look right. Optional tweaks: a bigger Athens owl, and the Corinth stern loop reads like a handle.

### Naval Battle bot balance (repo change: branch jon/naval-bot-balance, pull request pending)

- Problem: with bots on, ships sank about 20 s into the battle (bot gunners fired from the first second, often and accurately).
- Fix: bot gunners hold fire for the first 20 s of the battle; the wait between bot shots is doubled ((cannon cooldown 1.5 s + reaction) x 2, about 4.6 to 6.6 s on Medium, was about 2 to 3 s); Medium aim error raised from 3.5/1.5 to 6/2.5 degrees (yaw/pitch).
- Files: NavalBattle bot gunner code (exact files listed in the PR). StyLua, Selene and Rojo build pass. Not yet playtested with bots on (check: ships still afloat after 60 s).
- Update (Dec 13, 19:50 PT): playtest with bots on found a second cause. Bot helmsmen rammed head-on at full speed (one ram does about 66 damage), so 2 ships sank about 13 s after spawn. Fix 1: bot helmsmen close to about 110 studs, then turn side-on at 55% speed, and turn away hard from an enemy within 60 studs ahead.
- Fix 2 (chosen by JROSE): bot gunners spread their targets. Each bot gunner prefers its own enemy ship (picked from the ships still afloat by crew and gun number) and fires at another ship only when its own is out of arc or range. Cannon damage unchanged (15 per ball).
- Result (one bots-on run): first sinks about 45 to 50 s into the battle (was about 13 s). Files: Bots.luau and Combat.luau. StyLua, Selene, Rojo build pass. Commits pushed to PR #12.

## Dec 13, 2026 (night) â€“ JROSE + Claude

### Naval Battle crew bots (repo change: branch jon/naval-bots, pull request pending)

- Bots fill every empty crew role (helmsman, 2 gunners, 2 loaders), so all 4 ships always sail. Ships crewed only by bots still sail, but they can't win, and bots never count as alive players or winners.
- Behaviour: the bot helmsman steers toward the nearest enemy ship to ram it and turns away from the arena wall. Bot gunners aim at ships and players in their cannon's arc with skill-based error. Bot loaders carry cannonballs from the crate to empty cannons and throw spears at enemies within 80 studs. A bot hit by a cannonball or spear is knocked off and removed.
- Cost: each bot is 3 parts welded to the deck (no Humanoid, no pathfinding), deciding 5 times a second. Measured in a local test: 0.14 ms per server frame with 12 bots.
- Settings (ServerStorage attributes): NavalBots = false turns bots off; NavalBotSkill = Easy, Medium or Hard (default Medium).
- Files: new src/minigames/NavalBattle/Bots.luau; changed NavalBattle/Combat.luau (bot API with the same rules as players), Ship.luau (bot steering when no player is at the helm) and init.luau (4 ships with bots, crew counts in the status bar, bot cleanup). GameLoop and ctx unchanged. No overlap with mike/olympus-roll.
- Testing: local copy, solo with 19 bots: ships sail, ram and fire, loaders work, no errors in Output. Bots get knocked off quickly (12 left after 10 s, 4 shortly after); bot toughness is the next tuning item.
- Workflow: Naval Battle work now happens in a separate git worktree, Documents\roblox-game-naval, so it doesn't change what Rojo serves for other modes. Only one rojo serve can use port 34872 at a time.
- Process: the F chat general post after each change is dropped (agreed by ohBabamiki and JROSE, Dec 13). The Change log, the Handoff log, the Claude notes and each PR's file list cover it. docs/naval-battle-context.md updated on jon/naval-bots (1bbaffd).
- Live place: not changed.

## Dec 13, 2026 (evening) â€“ ohBabamiki + Claude

### New mini game: Mount Olympus Ball Roll (PR #9, branch mike/olympus-roll, not merged yet)

- Asked by ohBabamiki: a mountain rises from the centre of the map when the pit doors open; players are shrunk into balls and race down it; first one to the bottom wins.
- How a round goes: everyone is put in the Emperor's Box (and kept there) while the pit doors drop open with a blast and Mount Olympus rises out of the lava over 6 seconds: a rocky mountain with a temple on the summit (glass wall, gold-capped marble columns) and a banked marble track (16 studs wide, gold outer rail, inner rail) that spirals 2.75 times around it from the summit (Y 70) down to floor level, then runs straight across the pit edge onto the sand to a gold finish gate with a chequered line, roughly in front of the Emperor's Box.
- Everyone is then shrunk to 0.35 size inside a glass ball (one colour each) on the summit. 3-2-1, the start gate disappears and it's a race. Controls: the normal move keys / joystick / thumbstick roll the ball (camera-relative), Space hops, top speed 55. Obstacles: 7 fallen columns lying across half the track (alternating sides), 4 of Zeus's spinning lightning bars, 4 gaps in the outer rail. Falling off the track or into the lava puts the ball back at the last checkpoint (every 60 studs). First ball through the finish gate wins; the others get 12 seconds to place (each player sees "You finished 2nd!" etc.). If nobody finishes within 150 seconds, whoever got furthest wins.
- New files: src/minigames/OlympusRoll.luau (ModuleScript in ServerStorage.MiniGames, 37,892 bytes) and src/client/OlympusBallClient.client.luau (LocalScript in StarterPlayerScripts, 6,508 bytes). No RemoteEvents. New collision groups OlympusBall and OlympusRider are registered at runtime. GameLoop, NavalBattle and the sand are not touched; the pit doors are opened and closed with the same code as ChariotDodge and HotPotatoTorch.
- Technical notes: the mountain (about 980 parts) is welded to one anchored root so the rise moves one part over the network; it must be sunk before the welds are made, otherwise clients saw the whole mountain 135 studs too high (found and fixed in testing). Each ball is owned by its player and rolled on their computer with impulses (constraints stopped working once a ball came to rest; fixed). The server checks ball positions 10 times a second; progress can only move forward about 24 studs per check, so shortcuts and teleports don't count.
- Studio: both scripts installed in the live place with byte checks and saved. ForceGame was set to OlympusRoll (lock claimed in the Developer guide) so ohBabamiki could try it; ohBabamiki played it and approved it ("everything looks good", 16:42 PT). Afterwards ForceGame was reset to an empty string (random rounds, now 7 games), the scripts were re-checked byte-for-byte against the branch (410f532), the place was saved, and the ForceGame lock was released. PR #9 was merged into main at 16:47 PT (3ab9d47) after the push checks (no overlap with JROSE's open PR #10, safety-check passed). Then, so ohBabamiki could see JROSE's crew bots, PR #10 (jon/naval-bots, 3fde8bb) was installed in the live place for review (NavalBattle init 36,054 bytes, Ship 16,760, Combat 25,315, new Bots module 19,441; each checked byte-for-byte), ForceGame set to NavalBattle (lock taken) and the place saved. ohBabamiki played it and approved it, and PR #10 was merged into main at 16:57 PT (5c5b8f1); JROSE's later commit 1bbaffd was docs only, so the code merged is exactly what was reviewed. After the merge every NavalBattle script in the live place (init, Ship, Combat, Bots, ShipThemes) was re-checked byte-for-byte against main, ForceGame was reset to an empty string (random rounds, 7 games), the place was saved, and the ForceGame lock was released. No open PRs. Solo playtest passed: rise, shrink, gate, rolling, a full run to the finish in 36 seconds, winner credited, then pit doors closed, pit closed, player back to normal size, ball removed. Not tested yet: several players at once (ball bumping, a full grid of 20).

## Dec 13, 2026 (late afternoon) â€“ ohBabamiki + Claude

### Reviewed, playtested and merged JROSE's PR #7 (Naval Battle phase 2) and PR #8 (token workflow)

- JROSE's two pull requests were open and not on main yet, so the live place still had Naval Battle phase 1. At ohBabamiki's request, Claude installed PR #7 into the live place first, to playtest it before merging: MiniGames.NavalBattle (init, 33,586 bytes), NavalBattle.Ship (16,470 bytes), new ModuleScript NavalBattle.Combat (21,715 bytes) and new LocalScript StarterPlayerScripts.NavalCombatClient (15,667 bytes). Each was checked byte-for-byte against branch jon/naval-battle-phase2 (29b3225) and syntax-checked before it was set. The RemoteEvent ReplicatedStorage.NavalCombat is created at runtime.
- ForceGame was set to NavalBattle for the review (lock claimed in the Developer guide). ohBabamiki playtested it in the live place (flood, ships, crews) and was happy with it.
- Pre-merge checks: both PR heads unchanged since the install, nothing new on main, no overlapping files between #7 and #8, no deleted or renamed files, no Rojo project file changes, local safety check and GitHub safety-check passed on both. Merged PR #7 (f73b255) and then PR #8 (e956ced). Main is now e956ced, and every Rojo-managed script in the live place matches main (GameLoop, HotPotatoTorch, TorchThrowClient, NavalBattle init/Ship/Combat, NavalCombatClient), so Rojo Connect is safe.
- After the merge: ForceGame reset to an empty string (normal random rounds across all 6 games), workspace.Arenas empty, debug hints removed, place saved. Developer guide: ForceGame lock released, ohBabamiki's Now in progress row updated, JROSE's two notes marked done, and a Claude note left for JROSE (please git pull).
- Still open from JROSE's review list: a full sink from cannon fire and climbing a ladder by hand were not specifically confirmed. The Hot Potato Torch 2-player test is on ohBabamiki's list.

## Dec 13, 2026 (evening) â€“ JROSE + Claude

### Token-efficiency workflow for Claude Code (repo change: branch jon/token-workflows, pull request pending)

- New subagents in .claude/agents/: repo-scout (Haiku; finds code and returns file:line references), luau-implementer (Sonnet; carries out one planned step in src/ and runs stylua, selene and rojo build), changelog-drafter (Haiku; drafts the Change log entry and Handoff log row from the diff; the main session writes them).
- New .claude/settings.json: denies reads of builds/, snapshots/ and place files (.rbxl, .rbxlx, .rbxm). No model is set for the repo.
- CLAUDE.md: new Token use section. Recommends opusplan (Opus in plan mode, Sonnet when executing) as a per-person opt-in via /model opusplan or .claude/settings.local.json. Also: grep, then read line ranges in HotPotatoTorch, ChariotDodge and GameLoop; read docs/naval-battle-context.md only for naval work; /clear between unrelated tasks.
- For ohBabamiki: nothing changes unless you opt in to opusplan. The subagents are available to your Claude once the PR is merged and you pull.
- No src/ files, Rojo project files or Studio changes. Live place: not changed.

## Dec 13, 2026 (afternoon) â€“ JROSE + Claude

### Naval Battle, phase 2: cannons, loaders, spears and a visible flood (repo change: branch jon/naval-battle-phase2, pull request pending)

- Cannons: gunners click to aim (the server clamps it to 55 degrees left or right and -8 to 35 degrees up). Server-simulated cannonballs do 15 hull damage per hit and throw players hard, usually overboard. Each cannon needs reloading after a shot, at least 1.5 s later.
- Loading: a cannonball crate on each deck. Loaders hold F to take a ball, then hold F at an empty cannon to load it. With no living loaders, a gunner presses R to self-load in 5 s.
- Spears: loaders carry a Spear tool. A hit gives strong knockback and no ship damage; 3 s cooldown; no friendly fire.
- Flood: fixes the water that filled invisibly and appeared all at once. The FloodWater part is now the visible surface and rises smoothly (10 updates per second), terrain water fills 1 stud below it, and the part fades out when the arena is full.
- Files: new src/minigames/NavalBattle/Combat.luau and src/client/NavalCombatClient.client.luau; changed NavalBattle/init.luau and Ship.luau. The RemoteEvent ReplicatedStorage.NavalCombat is created at runtime. New player attributes: NavalRole, NavalShip, NavalGun, NavalLoaded, NavalSelfLoad, NavalCarry, NavalReloadEnd. GameLoop and ctx are unchanged.
- Test helpers: ServerStorage attribute NavalTestRole (Studio only; Loader or Gunner sets the first crew member's role), tools/start-test.ps1 (backs up test.rbxl, waits for a fresh Download a Copy, copies the ForceGame line, starts Rojo), and a /playtest Claude skill in .claude/skills/playtest.
- Testing: solo and 3-player tests in a local copy passed for loading, cannon knockback, spear knockback, the swim timer, eliminations and round end, with no game errors in Output. Not yet verified: a full sink from cannon fire, and climbing a ladder by hand.
- Live place: not changed. Phase 2 goes live once the pull request is merged and the place is updated from main.

## Dec 13, 2026 (morning) â€“ ohBabamiki + Claude

### PR #6 merged into main; normal random rounds back on (Dec 13, 12:20 PT)

- ohBabamiki finished for the day, so PR #6 (mike/game-rotation) was merged into main as b9e92fb after the full pre-push check: nothing new on main from JROSE, no other open PRs (no overlapping files), no deleted or renamed files, no Rojo project file change, local safety check passed and the GitHub safety-check passed. PR title updated to "Game rotation (no repeats within 2 rounds) + new mini game Hot Potato Torch".
- What is now on main: src/server/GameLoop.server.luau (shuffled playlist), src/minigames/HotPotatoTorch.luau (version 3.2, 49,036 bytes) and src/client/TorchThrowClient.client.luau (3,867 bytes). Checked byte-for-byte against the copies installed in the live place, so main and Studio match and Rojo Connect is safe again.
- Studio: ServerStorage ForceGame attribute reset to an empty string, so rounds pick from all 6 games (FallingTiles, LavaRising, RaceToTheEnd, ChariotDodge, NavalBattle, HotPotatoTorch) with no repeats within 2 rounds. workspace.Arenas is empty, debug hints removed, place saved.
- Developer guide: ForceGame and GameLoop locks released, ohBabamiki's Now in progress row updated, JROSE's Naval Battle note marked done (NavalBattle was not touched), and a Claude note left for JROSE with what changed and the Naval Battle water-timing issue.
- Still to do: 2-player live test of Hot Potato Torch with JROSE.

### New mini game: Hot Potato Torch (repo change: src/minigames/HotPotatoTorch.luau on branch mike/game-rotation, PR #6; installed in Studio)

- Version 3.2 (Dec 13 around 12:05 PT, commit d2e5011 on mike/game-rotation, PR #6, not merged yet), asked by ohBabamiki: each player can throw the torch only once per round (was once per catch), so nobody can keep throwing it away to escape the blast. After you have used your throw, catching the torch again gives no Throw button, and the server ignores E. Hint text: "You have the torch! Aim and press E to throw it (1 per round)".
- Players no longer start on the sand. At the start of the round everyone is put in the Emperor's Box (the Lobby's ViewerSpot, spread out like the knocked-out viewers) and watches the pit blow open, the ring crumble and the columns rise from there. Anyone who walks or falls more than 40 studs from the box during the opening is put straight back. When the columns are up, everyone is teleported to the column tops as before. If the Lobby or ViewerSpot is ever missing, it falls back to the old sand start.
- Studio: HotPotatoTorch (49,036 bytes) and TorchThrowClient (3,867 bytes) installed with checks and saved. Solo playtest: watched the opening from the box, tried running off the box and stayed in, was put on the columns, threw once, and when the torch chased back there was no Throw hint and a second E did nothing.
- Version 3.1 (Dec 13 around 11:55 PT, commit 4d29c6e on mike/game-rotation, PR #6, not merged yet): throwing fixed and redone. The version 3 throw only worked when another player was standing in front of you, so pressing E alone did nothing. Now the torch is really thrown where you aim: where the mouse points on a computer, or the middle of the screen on a controller or phone (the client casts a ray to that spot and sends the direction; the server checks it). It flies in an arc (110 studs/s, a little lift, light gravity) for up to 80 studs or 1.5 seconds, and stops early if it hits a column or wall. Anyone it flies past (within 5 studs, not the thrower) catches it.
- After it lands it chases the closest player: it starts at 18 studs/s (players walk at 16) and speeds up 1.5 studs/s every second, up to 28. The thrower can't be chased for the first 1.5 seconds. When it reaches someone it floats over their head again and they get their own throw. The fuse never resets while it flies or chases; if it runs out in the air the torch explodes where it is, pushes everyone within 14 studs, and then drifts to the nearest player with a new fuse. Hint text is now "You have the torch! Aim and press E to throw it". The old aim-at-a-player rules (THROW_CONE, THROW_PULL) are gone.
- Studio: HotPotatoTorch (47,257 bytes) and TorchThrowClient (3,853 bytes) installed with checks and saved. Solo playtest: thrown to the right and to the left, it went where the mouse pointed, hit the column, then chased and landed back on ohBabamiki, and the Throw hint came back. Still needs a 2-player test for catching a throw and chasing someone else.
- Version 3 (ohBabamiki's changes, Dec 13 around 11:40 PT, commit 4460d36 on mike/game-rotation, PR #6, not merged yet): the columns are now a connected network with choke points instead of a full grid. They are 17.5 studs apart centre to centre (a 7.5-stud gap, still an easy jump), only about half the hex-grid spots get a column (about 80), and they are grown outward from the middle preferring spots that touch just one column, so you get winding paths, dead ends and narrow choke points. Each column is at most 3 studs higher or lower than the column it joins (tops between 2 and 8), so there is always a path you can jump, out to the edge of the pit.
- The torch is no longer held in the hand or welded to the player: it floats 3 studs above the holder's head, slowly bobbing and turning, moved by the server every frame. The blast and knockback are unchanged (holder 75 sideways / 45 up, players within 14 studs 55 / 32).
- New: one throw per catch. Whoever holds the torch gets a Throw button (E on keyboard, X or R2 on a controller, an on-screen Throw button on phones) and the hint "You have the torch! Press E to throw it". Throwing sends the torch to the player you are facing (within 70 studs and 50 degrees of where your camera looks; closest and straightest wins; not straight back to whoever just gave it to you). A thrown torch flies faster and keeps its fuse running, so it can be passed around as the timer goes down. Each new holder gets their own one throw. Passing by touch still works.
- New client script: src/client/TorchThrowClient.client.luau (StarterPlayer.StarterPlayerScripts.TorchThrowClient, LocalScript, 2,303 bytes). It only shows the button and sends which way you are looking; the server checks everything (holder, cooldown, rate limit 4 per second, the direction must be a real number). New RemoteEvent: ReplicatedStorage.TorchThrow (the module also creates it if it is missing). The player attribute TorchThrow is cleared for everyone at cleanup.
- Studio: installed and saved (HotPotatoTorch 41,881 bytes, checked against the repo copy, plus the client script and the RemoteEvent). Solo playtest OK: network of columns rose with gaps, torch floated over the head, hint showed, blast knocked the player out, arena restored. Still needs a 2-player test for throwing and passing.
- Version 2 (ohBabamiki's redesign): players start on the sand (radius 145 to 200). A harmless explosion drops the pit doors open like trapdoors (Chariot Dodge's code), the 1st sand ring (radius 109.3 to 134) cracks for 3 s and crumbles into the lava, and 169 marble columns rise out of the lava (hex grid, 10-stud tops, 7-stud gaps, tops at Y 2, 5 or 8 so every jump up is at most 6). Everyone is put on a column. A lit torch drifts to the nearest player; touch someone to pass it on. Hidden fuse of 9 to 16 s: it ticks faster and the flame grows. When it goes off, the blast throws the holder (75 sideways, 45 up, mostly outward) and pushes anyone within 14 studs. Landing in the lava (or back on the sand) is out; landing on a column keeps you in. The torch then drifts to the nearest other player. Last one standing wins, or the survivors at 180 s.
- This game changes the arena floor (pit doors, 1st ring, pit walls, sand, SandCollision, props) and restores all of it in cleanup: columns sink, the real sand and walls come back, the doors swing shut to ClosedPivot, the pit lights go off.
- Rules: 1 torch per 6 players still in (at least 1); the holder runs at 20 instead of 16; 0.75 s before you can pass after catching it; the torch can't go straight back to whoever passed it for 1.5 s; 240 s safety limit. The explosion is visual only (BlastPressure 0).
- Cleanup: walk speeds restored, torches and the round folder removed.
- Tested solo in Studio: pit opens, ring cracks and falls, columns rise, torch lands in the hand, blast threw the player into the lava, round ended. Afterwards: sand visible, SandCollision 96/96 on, pit walls 64/64 back, doors exactly closed, pit Open false, Arenas empty. Passing between players still needs a 2-player test (Test > Clients and Servers).
- Studio: ServerStorage.MiniGames.HotPotatoTorch (version 2, 35,141 bytes, checked byte-for-byte; commit 114e8ce). MiniGames now holds 6 games. ForceGame is set to HotPotatoTorch for testing.

### Game rotation: no game repeats within 2 rounds (repo change: PR #6, branch mike/game-rotation; Studio GameLoop updated)

- Asked by ohBabamiki after seeing Race, another game, then Race again. Before, GameLoop only blocked the exact same game twice in a row.
- New rule in src/server/GameLoop.server.luau: a shuffled playlist. Every mini game plays once, in random order, before any game repeats, and each slot of a new playlist is picked from games that weren't in the previous 2 rounds, so a game never comes back within 2 rounds, even when a new playlist starts (NO_REPEAT_WITHIN = 2). With only 2 games it can't avoid that, but it never plays the same game twice in a row.
- Games removed from MiniGames mid-session are skipped; new ones join the next playlist. ForceGame still overrides the pick for testing and doesn't use up the playlist. The ctx contract is unchanged.
- Checked: a 30,000-round simulation of the same logic gave 0 repeats within 2 rounds for 3 to 8 games, with equal turns for every game. In Studio, the GameLoop matched the repo byte-for-byte before the swap (7,090 bytes), the new one is 9,407 bytes, passed a syntax check and is saved.
- The history resets whenever a server starts, so each Studio playtest starts a fresh playlist.
- GameLoop lock claimed by ohBabamiki in the Developer guide until PR #6 is merged.

### Naval Battle installed in the live place, server size 20 (Studio and Creator Hub changes)

- Studio: ServerStorage.MiniGames.NavalBattle (ModuleScript) with children Ship and ShipThemes, installed from main (9ca69b5) through the command bar. Each script was checked byte-for-byte against the repo (30,834 / 15,624 / 10,842 bytes, plus a checksum). No other scripts touched; nothing was synced with Rojo. MiniGames now holds 5 games.
- ForceGame is now NavalBattle (lock held by ohBabamiki in the Developer guide). Set it back to an empty string after testing.
- Creator Hub: Places > Baba's Mini Games > Access > Maximum Visitor Count changed from 50 to 20. Server size is no longer set in Studio's Game Settings.
- Place saved in Studio after the install.

### Everything merged into main (repo change)

- At ohBabamiki's request, all finished and in-progress work is now together in main. main is now 9ca69b5 (it was 84bf0a2).
- PR #1, safety guardrails (claude/safety-checks): tools/safety_check.py, .github/workflows/safety.yml and the CLAUDE.md check-in section. GitHub now runs the safety-check job on every pull request.
- PR #3, Chariot Dodge (mike/chariot-dodge): src/minigames/ChariotDodge.luau. The branch was brought up to date by merging main into it (no force-push); safety-check passed.
- PR #2, coordination rules (JROSE, jon/coordination-protocol): docs/coordination.md.
- PR #4, CLAUDE.md links (mike/docs-links): the wrap-up section now points to these Google Docs instead of the old Claude Docs copies, and CLAUDE.md loads docs/coordination.md (@docs/coordination.md) so both Claudes read the coordination rules every session.
- PR #5, Naval Battle phase 1 (JROSE, jon/naval-battle at b7de8d1, unchanged): src/minigames/NavalBattle/ (init.luau, Ship.luau, ShipThemes.luau) and docs/naval-battle-context.md. Merged so ohBabamiki can pick up where JROSE left off. Phase 2 (cannons and spears) is not started.
- Studio: nothing changed in the live place. NavalBattle is not in ServerStorage.MiniGames yet; it arrives the next time someone installs it or connects Rojo, and then it joins the random rotation.
- main is protected (set Dec 13, 10:45 PT, in GitHub Settings > Branches): changes only through a pull request (0 approvals needed), the safety-check job must pass, nobody can bypass it (the owner included), no force-pushes and no deleting main. Confirmed through GitHub's API.

## Dec 12â€“13, 2026 (night) â€“ ohBabamiki + Claude

Newest first. These entries were written live in the Claude Docs copy of this log and are copied here so both copies match.

### Chariot Dodge: no collisions and galloping horses (repo change: branch mike/chariot-dodge)

- Commit cd0f529, file src/minigames/ChariotDodge.luau (30,492 â†’ 36,116 bytes). The same version is installed in Studio as ServerStorage.MiniGames.ChariotDodge and saved.
- Every chariot now laps the same way round (RACE_DIR = 1), like a Roman circus race, so none meet head-on.
- Gap keeping: a chariot slows behind the nearest chariot ahead in its lane and keeps at least MIN_GAP = 30 studs (70% of the leader's speed when closer than 18). Lanes less than LANE_WIDTH = 9 studs apart count as the same lane.
- Entering a loop: a new chariot skips a full loop and needs 45 studs of room either side (24 random tries, otherwise it waits for the next spawn).
- Swerving: only into a lane that is clear where it will merge (48 studs) and where it is now (30 studs). It claims the new lane when the warning shows, so two chariots can't swerve into the same spot.
- Animation: animParts sorts the chariot's parts (HorseLeg, HorseBody, HorseHead, Wheel, Driverâ€¦) and poseChariot moves them every frame with one workspace:BulkMoveTo per chariot. Legs swing Â±38Â° with front and back pairs out of step, bodies and heads bob, wheels spin with distance, the driver bobs. Stride is STRIDE = 13 studs, so the gallop follows the chariot's speed.
- Playtested: the gallop is visible up close; with up to 6 chariots out, the closest any two got was 30.8 studs (a chariot is about 20 long). Safety check passed against origin/main.

### Chariot Dodge: explosion trapdoors and the 1st ring collapse (repo change: same branch)

- After the 3-second countdown a harmless explosion goes off at the pit centre (BlastPressure 0, DestroyJointRadiusPercent 0).
- PitDoorA/B are hinged on their outer edges (radius about 109): the centre seam drops, the doors fold flat against the pit wall, then sink 70 into the lava. In cleanup they rise and swing shut and end exactly at ClosedPivot, so other games are unaffected.
- Gotcha: a door model's own GetBoundingBox is turned sideways (it reports 110 tall for a 3-thick door), so the code measures world-space bounds instead. With an outer-edge hinge, a positive angle about (out Ã— up) drops the seam.
- At 20 s the band between the pit edge and loop 1 (radius 109.3â€“134) cracks with a 3 s warning and falls. A lava ring is built underneath at runtime (lava at âˆ’40, glow, wall at radius 134â€“135.5, bed, lights), and the pit's PitWall parts are hidden so it reads as one wider pit; they come back in cleanup.
- Round timeline: countdown and explosion; chariots start; 3rd ring cracks at 7 s and falls at 10 s; 1st ring cracks at 17 s and falls at 20 s; what's left is the island ring (loops 1 and 2) plus the outer strip.

### Lava moat under the arena (Studio change, arena floor)

- The ground slab opening in workspace.Baseplate (North/South/East/West) went from 228 to 442 wide (|x|, |z| < 221), so only the SandCollision blocks sit under the arena sand. Original slabs: ServerStorage.Baseplate_backup_moat.
- New Colosseum.Floor.LavaMoat (336 parts, Persistent): a hidden ring of lava under the 3rd sand band (radius 176â€“194), as deep as the centre pit. Walls Y âˆ’50 to âˆ’0.45 in the PitWall material, lava surface âˆ’40 with a glow layer, bed at âˆ’50, 16 lights off until opened. Attributes Open (false), LavaY âˆ’40, InnerR 176, OuterR 194.
- Normal play is unchanged: ArenaSand and SandCollision cover it and didn't move (0 of 120 test points fell through; city ground unchanged).
- For the other developer: if a mode changes the arena sand or collision, there is now open space and a moat under it. Don't move LavaMoat or the slabs without checking here.

### Chariot Dodge, first version (repo change: same branch)

- The pit doors open and chariots race laps on the raked loops (radius 140/170/200) with red warnings before they enter a loop or swerve. A chariot hit flings and knocks the player out; falling into lava burns them out.
- At 10 s the 3rd band cracks (3 s warning), then falls into LavaMoat.
- For the round only, the sand is swapped for a tiled copy, ArenaSand, the RakeRing/Sand patterns and GladiatorProps are hidden, and SandCollision is switched off. All of it is restored in cleanup (checked: 96/96 collision blocks, 132/132 prop parts, patterns, moat and pit back).
- ForceGame is set to ChariotDodge in Studio for testing (claimed in the Developer guide's Locks table).

### Shop hallway off the Spectator Gallery (Studio change only)

- workspace.Lobby.Colosseum.ShopHall (Model, 127 parts: Hallway, Doorway, Room, Fixtures, Lights). No shop code yet.
- Doorway in the gallery back wall at about x 13â€“21, between the Top Gladiators Wins board and the Emperor's box stairs, with columns, a MERCATUS Â· SHOP sign and torches. Hallway radius 262â€“287, about 7.5 wide, 12 tall, floor Y 41. Room radius 287â€“307, about 34 wide, ceiling Y 55, with a counter, 6 shelves, 6 pedestals (attribute DisplaySlot 1â€“6), lanterns, torches and an invisible ShopkeeperSpot. Model attributes ShopRoomCenter and ShopDoor.
- 12 seat and wall blocks were split around it without unions (new pieces have attribute ShopCarvePiece); 2 Decor pieces were moved out. The 14 originals are in ServerStorage.ShopHall_backup with an OrigParent attribute. To undo: remove ShopHall and every ShopCarvePiece part, then move the backups back.
- Checked: path clear from the gallery to the counter, floor level at Y 41â€“41.2, seat tops above unchanged. Hands off: don't move seat or wall segments near the gallery without checking ShopHall.

### Safety guardrails (repo change: branch claude/safety-checks, pull request #1)

- tools/safety_check.py and .github/workflows/safety.yml: the safety-check job runs on every pull request to main. It always fails on a project node without $ignoreUnknownInstances, a mapped Workspace/Lighting/Terrain/StarterGui/SoundService/Teams, a $path on all of ServerStorage, two files that become the same Studio object, or a committed place file.
- It fails unless a human-approved label is on the pull request for: deleted or renamed files in src/ or studio-only/ (allow-delete), a Rojo project file change (allow-project-change), or files shared with another open pull request (overlap-ok).
- CLAUDE.md gains a "Safety check-in before EVERY push" section. Still waiting on ohBabamiki: merging pull request #1 and turning on branch protection for main.

## Dec 13, 2026 â€“ J-Rose + Claude

### Naval Battle, phase 1 (repo change: branch jon/naval-battle, not merged)

- What: new mini game Naval Battle, phase 1 (flood and ships; no cannons or spears yet). 9 commits pushed to branch jon/naval-battle at b7de8d1. Only Naval Battle files and docs/naval-battle-context.md changed. main is untouched. Not merged, so it is not in the random rotation yet.
- Flood: terrain water fills the arena, and players can swim. Flood depth is measured from the sand: FLOOD_DEPTH = 32, capped at the wall top as measured from the map.
- Swim-out rule: a player in the water for 15 s is out. Ladders let swimmers climb back aboard.
- Ships: 2 to 4 crewed ships. Crew roles: Helmsman, 2 Gunners, 2 Loaders. Steering, ramming, sinking and a win rule are in.
- Ship themes (fantasy): Leviathan, Phoenix, Owl of Athena, Hydra.
- Water is opaque during the round so it shows through the Emperor's Box glass.
- For ohBabamiki: the Colosseum was moved back only in test.rbxl. The live place still needs the move-back. A ClaudeDebug GUI is in StarterGui. The server size question (20 players vs the current 60) is still open.
- Next: phase 2, cannons and spears.

## Dec 12, 2026 â€“ ohBabamiki + Claude

Newest first.

### Code moved to GitHub with safe Rojo settings (repo change)

- The friend's Rojo scaffold mapped four services with $path and default settings, which would have deleted every Studio script without a file on the first Connect. Fixed: "$ignoreUnknownInstances": true on every node of default.project.json and syncback.project.json.
- All 12 scripts were exported from Studio and checked byte-for-byte against Studio's #Source lengths: GameLoop 7090, AdminServer 1235, FallingTiles 12122, LavaRising 12156, RaceToTheEnd 4088, AdminClient 11479, FlagWaver 2606, LavaFX 3327, CameraFocusClient 744, TopBoardsUpdater 2051, EmperorDialog 3570, StatusClient 390. None of them have child objects.
- New mapping (a change to the project file): src/minigames â†’ ServerStorage.MiniGames (a Folder node under a $className ServerStorage node, both with ignoreUnknownInstances).
- The map/UI scripts went into studio-only/ as backup copies, not synced.
- CLAUDE.md gained a "Safety rules for Rojo" section. README section 3 is marked done. Never run rojo syncback again.
- Pushed as commit 84bf0a2 to babamike26/-private- main, and verified by a fresh clone.
- Added the "Get the repository" setup tab and the Handoff log tab to the Developer guide.

### Lava Rising rebuilt (Studio: ServerStorage.MiniGames.LavaRising, assets)

- Flow:
- The pit doors open and the SiegeTower rises from the pit: it moves up 175 over the reveal.
- The LavaBarrier glass rises 127.
- The doors slide 42.
- Lava fills the pit, from Y âˆ’40 to âˆ’1, during PHASE1 = 22 s.
- It then floods the arena up to Y 110 during PHASE2 = 75 s (was 100 s; sped up at ohBabamiki's request).
- It holds 5 s. Players touching the lava burn for 1.2 s and are out.
- Players spawn at radius 135â€“180. The ReplicatedStorage.CameraFocus remote points their camera at (0, 40, 0) for the reveal. The status reads "Climb the tower! Lava filling the pit | N left | Ns".
- Cleanup runs 0.5 s later: drain, sink, close the doors, set the pit's Open attribute to false, and destroy the clones in workspace.Arenas.
- The lava model's surface lights and flames switch on only above Y âˆ’0.5.
- A "Nobody won" result is by design when nobody reaches the tower. That's why PHASE1 went up to 22 s and the camera focus was added.

### Siege tower (ServerStorage.MiniGameAssets.SiegeTower, 356 parts, generator-built)

- Six floors with widths 30/30/30/27/24/20/16 (half-sizes), 20 per floor, top at Y 118.2. It tapers from floor 3, sized to clear the centre billboard.
- Three ways up (for about 20 players):
- inside switchback stairs;
- a central TrussPart ladder through 6Ã—6 holes;
- an outside spiral ramp with corner landings.
- Corner posts lean in from level 2. Floor-to-floor X braces are included, but at ramp entry corners one diagonal is left out (10 of them) so players can step through.
- Also has battlements, a flag, a banner, a 16 Ã— 20 drawbridge with bands and hinges, wheels, and gangways at Â±X.
- Hand edits are lost if the generator is re-run. PrimaryPart = Floors.GroundDeck.

### Glass lava barrier (ServerStorage.MiniGameAssets.LavaBarrier, 192 parts)

- 64 glass panels at radius 211, from Y 0.5 to 124.5: transparency 0.45, colour (185, 220, 245), reflectance 0.15.
- Bronze posts with gold ball caps. Visible RopeConstraint chains between the posts (ChainTop/ChainMid attachments).
- It holds the lava in without blocking the crowd's view.

### Hills turned into terrain (Studio)

- The block hills were replaced with smooth Terrain grass slopes that rise all the way up to the temples and palace.
- 52 trees were moved down onto the new ground.
- The old hill parts are in ServerStorage.HillParts_backup.

### Colosseum aqueduct and water system (Studio, all water hidden)

- RomeCity.ColosseumAqueduct (Persistent): 20 piers, channel at Y 116â€“124, running from the water tower at (579, âˆ’295) to a castellum at 285Â°, radius 392. 10 houses were removed to make room.
- Colosseum.AqueductCascade: 12 chute segments down the stands at 286.42Â°. The hidden ChuteWater/Waterfall parts carry ShowMaterial "Glass" and ShowTransparency 0.25 attributes. Splash and mist emitters are included.
- Colosseum.WaterInlets: two wall spouts at 247Â° and 293Â°. Each has a SluiceGate (Open false) and a hidden WaterStream (SmoothPlastic, transparency 1, with Show attributes) plus a disabled WaterPour emitter.
- FloodWater: a cylinder of radius 220 at Y 1.2, with attributes FloorY 1.2 and MaxY 30.
- Nothing shows water yet. A future water game turns these on.

### Arena walls and seating raised (Studio)

- Podium wall raised to 36 so it clears the door tops. Trim and gold bands copied up 19.
- Tier 1 seat rows now top out at 38/41/44/47/50, with Walkway1 at 50, except near the emperor's gallery.
- The upper structure (radius â‰¥ 264) was lifted 12 (attribute UpperRaised) to keep both viewer levels and both bands of black niches with statues.
- Gotcha: the first raise had no radius filter and wrecked the niches and statues. They were restored from a local copy of version 31 with Paste Into Selected At Original Location. Always filter by radius (255â€“275 for the niche band).

### Lava pit deepened (Studio: Colosseum.Floor)

- LavaPit: radius 109, walls from Y 0 to âˆ’50, lava surface at âˆ’40 (CanCollide false), LavaBed at âˆ’48.5.
- Crust, bubble and emitter parts are animated by LavaFX. The lights only turn on when the pit's Open attribute is true.
- Why players used to stand above the lava:
- the old baseplate's collision filled the hole;
- terrain filled the pit;
- the ArenaSand union's collision was unreliable.
- Fixes:
- the baseplate is now 4 slabs around a 228 opening (old one in ServerStorage.OldBaseplate_backup);
- Terrain was cleared from the pit with FillCylinder Air;
- ArenaSand is CanCollide false;
- an invisible SandCollision ring of 96 blocks (radius 109.3â€“221, top at Y 1.0) carries the floor.

### Admin flying fixed (Studio: AdminClient)

- Flying used to sink forever. It now uses LinearVelocity (huge MaxForce) and AlignOrientation, set every frame. It holds height, including with noclip.
- The "Top of the Colosseum" teleport moved to (0, 195, âˆ’363), and a "Colosseum aqueduct" teleport was added.

### Falling Tiles finished (Studio: ServerStorage.MiniGames.FallingTiles)

- Mosaic tile floors centred on (0, 34, 0), 22 apart, board radius 50, tile size 5. Tiles crumble 0.6 s after a touch (also checked with a raycast under each player). Time limit 90 s.
- The pit doors drop 3.2, then slide 113 (SlideDist). Players who fall into the lava burn for 1.2 s and are out. Anyone landing on the sand (radius > 105) is also out, and burning players can't win.
- Playtested and approved by ohBabamiki.
- The ForceGame switch was added to GameLoop at the same time.

## Earlier foundations (before Dec 12; exact dates not recorded)

### Game loop and the mini game contract (ServerScriptService.GameLoop)

- Each mini game is a ModuleScript in ServerStorage.MiniGames. GameLoop picks one, runs it, then pays coins and wins.
- Every mini game receives a ctx table:
- Players, StartCount, FloorY (1.4);
- GetAlive, IsAlive, Eliminate (teleports the player to the viewer box);
- SetStatus, Teleport(player, cf), GetRoot;
- ShouldContinue, Cleanup.
- Change GameLoop and the ctx contract only together, and log it here.
- The round status is shown through the ReplicatedStorage.Status StringValue and StarterGui.StatusGui.StatusClient.

### Lobby, Colosseum and city (Studio)

- workspace.Lobby.Colosseum holds the Floor (arena, pit doors, lava pit), Walls, Seats, Decor, the TopBoards leaderboards (updated by TopBoardsUpdater) and the ViewerBox with the Emperor NPC (EmperorDialog).
- Mini game builds go into workspace.Arenas while they run.
- workspace.RomeCity surrounds the Colosseum. FlagWaver animates the flags.
- The Colosseum must not move, and the arena floor is the default base for every mini game. Only a mini game designed to change the floor may change it.

### Admin tools (AdminServer, AdminClient, ReplicatedStorage.AdminRemote)

- An admin panel for ohBabamiki with flying, noclip and teleports. The server checks the player's name against ADMIN_NAMES before acting on any request.

### Race to the End (ServerStorage.MiniGames.RaceToTheEnd)

- The original mini game: a course starting at (0, 10, 115) and running toward âˆ’Z.

## Dec 12, 2026 - Starting state (copied from the old "Current state snapshot"; out of date)

The game: Baba's Mini Games, owned by ohBabamiki (UserId 12177872462). PlaceId 123046126540152, GameId 10786290782. It's a cloud place that autosaves; File â†’ Version History holds restore points.

The code: GitHub repo babamike26/-private- (currently public), branch main. The first commit is 84bf0a2. It syncs into Studio with Rojo 7.7.1. Every project node has $ignoreUnknownInstances: true, so Rojo never deletes anything in Studio.

| Repo folder | Studio location | Scripts |
| --- | --- | --- |
| src/server | ServerScriptService | GameLoop, AdminServer |
| src/client | StarterPlayer.StarterPlayerScripts | AdminClient, FlagWaver, LavaFX, CameraFocusClient |
| src/minigames | ServerStorage.MiniGames | FallingTiles, LavaRising, RaceToTheEnd |
| src/shared, src/character | ReplicatedStorage, StarterCharacterScripts | (empty) |
| studio-only (not synced) | inside the map/UI | TopBoardsUpdater, EmperorDialog, StatusClient |

Lives only in Studio (not in Git): the whole map (Lobby, Colosseum, RomeCity, terrain, baseplate slabs), ServerStorage.MiniGameAssets (SiegeTower, LavaBarrier), the ReplicatedStorage objects Status (StringValue), AdminRemote and CameraFocus (RemoteEvents), and the backups ServerStorage.HillParts_backup and ServerStorage.OldBaseplate_backup.

Game loop settings (GameLoop): intermission 15 s, minimum players 1, win reward 10 coins, play reward 2 coins. It picks a random mini game and never the same one twice in a row. The testing switch is ServerStorage attribute ForceGame: when it's set to a mini game's name, that game is always chosen. It's currently set to ChariotDodge (ohBabamiki testing; see the Locks table in the Developer guide). Set it in edit mode, not during Play.

Mini games:

| Mini game | Status | Key numbers |
| --- | --- | --- |
| Falling Tiles | Finished, playtested, approved | 90 s limit, tiles fall 0.6 s after touch, lava at Y âˆ’40 |
| Lava Rising | Working; climbing routes not fully playtested | Pit fills in 22 s, arena floods over 75 s, lava tops out at Y 110 |
| Race to the End | Original version | Course starts at (0, 10, 115), runs toward âˆ’Z |

Admin: only ohBabamiki is an admin (AdminServer, ADMIN_NAMES). Admin flying uses LinearVelocity + AlignOrientation and holds height.
