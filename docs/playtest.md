# Playtest workflow (local test copies)

For every Claude session that sets up a Studio test on a PC. JROSE's default PC is the BabaAI workstation
(repo under `Documents`); the second PC is used only when JROSE asks for it. Never tests in the live place.

## 1. Parts

| Part | Where | Job |
| --- | --- | --- |
| `tools/playtest.ps1` | repo | One command per mode: lock, stop other Rojo, build a clean test copy, start Rojo, open Studio. |
| `tools/playtest-modes.json` | repo | Modes: worktree, test copy, ForceGame, QA file, extra attributes. |
| `tools/lune/build-test-copy.luau` | repo | Builds a test copy from the base map + the worktree's code (run by playtest.ps1). |
| `tools/studio-plugins/PlaytestGuard.server.lua` | repo; installed to `%LOCALAPPDATA%\Roblox\Plugins` | Warns while test attributes are set in the live place; a Clear button in test copies. |
| `docs/qa/<mode>.md` | repo | QA checklist per mode. |
| `<MyDocuments>\snapshots\base-map.rbxl` | PC only | The saved map. Never opened for edits. |
| `<MyDocuments>\snapshots\playtest-lock.json` | PC only | Local playtest lock (which mode has Studio and Rojo). |
| `<worktree>\playtest-logs\` | PC only, gitignored | Studio Output saved after each test. |

## 2. One-time setup

1. `rokit install` in the repo folder (adds Lune 0.11.2).
2. Base map: in Studio, open the live place, File > Download a Copy, save as any file, close the live place tab
   (no Save, no Publish). Then:
   `powershell -ExecutionPolicy Bypass -File tools\playtest.ps1 -Action SetBaseMap -From <that file>`
   Warning: in the Team Create place, Download a Copy first saves the editing session to Roblox ("Saved new
   changes ... to Roblox" in Output). That commits any open edits of other collaborators. Download only when
   nobody else is editing, and tell Mike in Claude notes.
3. Make a new base map only when Mike changes the map (World layout, floor, new assets). The Change log says when.

## 3. Commands

| Command | Result |
| --- | --- |
| `tools\playtest.ps1 -Mode naval` | Start a Naval Battle test (default action Start). |
| `tools\playtest.ps1 -Mode duels -Attr DuelsBotSkill=Easy` | Start with extra ServerStorage attributes. |
| `tools\playtest.ps1 -Mode naval -NoBuild` | Start without rebuilding the test copy (keeps Studio-side edits; ForceGame not set). |
| `tools\playtest.ps1 -Mode naval -Action Logs` | Save the Studio Output since Start to `<worktree>\playtest-logs\`. |
| `tools\playtest.ps1 -Mode naval -Action Stop` | Stop Rojo, save the logs, release the lock. |
| `tools\playtest.ps1 -Action Status` | Show the lock, Rojo servers, Studio windows, base map date. |

Run with `powershell -ExecutionPolicy Bypass -File ...` from any checkout that has the script.
Start stops if another mode holds the lock (use `-Force` only after the other thread agrees), or if Studio
has the mode's test copy open (close that tab without saving first).

## 4. Why the test copy is built, not downloaded

- Rojo never deletes scripts (`$ignoreUnknownInstances`), so a downloaded copy keeps old scripts from other branches.
  The build removes every script in the Rojo-mapped folders and puts in only the worktree's code.
- No live place tab is open during setup, so there is no Team Create save to the live place by mistake.
- ForceGame and the mode's attributes are written into the file, so nobody types them in the Command Bar.

## 5. Test attributes and the PlaytestGuard plugin

Test attributes (on ServerStorage): `ForceGame`, `Bots`, `BotSkill`, `<Mode>Bots`, `<Mode>BotSkill`, `NavalTestRole`.

1. In a test copy, PlaytestGuard never clears them by itself, so every Play run uses the same ForceGame. Click
   "Clear test settings" in the Playtest Guard toolbar to clear them at once.
2. In the live place, PlaytestGuard never clears anything. It opens a red "LIVE PLACE" panel while a test attribute is
   set. Studio has no publish event, so the panel cannot block Publish; it stays open until the attributes are clear.
   A live-place ForceGame is only allowed with the ForceGame lock issue (docs/coordination.md).
3. Each build starts from clear attributes, so nothing carries over from an earlier test.

## 6. Session rules for Claude (all threads)

1. **Studio/Rojo lock.** Before setup, claim the "Studio/Rojo" row in the Action items center (one thread at a time).
   `playtest.ps1` also enforces a local lock. Release both after `-Action Stop`.
2. **Authorization.** Tell J-Rose the feature is ready and wait for the OK before setup (project rule 6).
3. **Ready notice.** After setup, send one notice: mode, branch and commit, what changed, and the mode's QA checklist
   from `docs/qa/<mode>.md` (only the items that apply). J-Rose answers per item: number + OK or NOT OK.
4. **Mouse handoff.** After the ready notice, Claude does not use the mouse or keyboard on the PC until J-Rose says
   "done". Then Claude may use them again (for example to stop Play or read the Studio window).
5. **Logs.** After "done", run `-Action Logs` (or `-Action Stop`) and read the saved file. Do not ask J-Rose to copy
   Output lines. Run `python tools/check_log.py <file>` on it and report each error with file and line.
6. **Teardown.** `-Action Stop` when the test series is over, then release the Action items center lock.
