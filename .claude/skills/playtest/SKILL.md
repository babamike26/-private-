---
name: playtest
description: Set up and run a Roblox Studio playtest of a mini game in the local test copy (snapshots\test.rbxl). Use when the user says "playtest", "studio test", "test <game> in Studio", or asks to get a fresh test copy. Never touches the live place.
---

# Playtest a mini game in the local test copy

Arguments: the mini game module name (default `NavalBattle`), e.g. `/playtest ChariotDodge`.

Safety rules (from CLAUDE.md and docs/coordination.md; never skip):
- Test only in the local copy `<Documents>\snapshots\test.rbxl`. Never edit, Save to Roblox or Publish the live place.
- Never run `rojo syncback`. Do not start `rojo serve` yourself: the human starts it (via the script below).
- ForceGame and the Rojo connection are locks in the Developer guide's Handoff log. In the local copy they are
  fine to use; the live-place locks are not.
- Don't drive Studio while the user is using the mouse. If a click fails with "a mouse button is down", stop and
  ask.
- Studio's Command Bar runs on Ctrl+Enter. Camera commands trigger a "Dangerous Command" dialog: ask first.

## Steps

1. **Before anything:** `git fetch` and report what `git log --oneline HEAD..origin/main` shows. Run the
   checks from CLAUDE.md (`stylua` on the files you changed only, `selene src`,
   `rojo build default.project.json -o builds/check.rbxl`). Fix failures before testing.
2. **Fresh test copy and Rojo:** ask the user to run, from the repo folder:
   `powershell -ExecutionPolicy Bypass -File tools\start-test.ps1 -Game <Game>`
   It backs up the old test.rbxl, walks them through File > Download a Copy, copies the ForceGame Command Bar
   line to the clipboard and starts `rojo serve`. Skip the download only if the user says the map hasn't
   changed since the last copy (then they just run `rojo serve default.project.json` and open test.rbxl).
3. **Wait for the user to say "ready"** (test.rbxl open, Rojo connected in that tab, ForceGame set).
4. **Verify in Studio** (computer use, if the user allows it): Explorer shows
   `ServerStorage.MiniGames.<Game>`; the Command Bar
   `print(game:GetService("ServerStorage"):GetAttribute("ForceGame"))` prints the game name.
5. **Solo test:** Play (F5). Watch the Output for errors and for lines the game prints. Take screenshots of the
   key moments. Stop with Shift+F5. Check `workspace.Arenas` is empty afterwards.
6. **Multiplayer test** when networking, RemoteEvents or teams changed: Test > Clients and Servers > 2 players.
   Check each client's Output too.
7. **Fix** what broke in `src/` (never in Studio for Rojo-managed scripts), rerun the checks, retest.
8. **Clean up the test copy:** remove debug objects (ClaudeDebug GUIs, preview folders, leftover parts in
   `workspace.Arenas`). Leave ForceGame set only if the user is still testing; otherwise clear it:
   `game:GetService("ServerStorage"):SetAttribute("ForceGame", "")`.
9. **Report** in technical-manual style (numbered lists, no emojis): what was tested, what passed, what failed,
   errors seen, fixes made (commit ids), and what the user should still try by hand. Do not push: pushing has its
   own checklist (logs first).
