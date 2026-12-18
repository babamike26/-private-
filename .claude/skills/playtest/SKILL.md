---
name: playtest
description: Set up and run a Roblox Studio playtest of a mode in its local test copy with tools/playtest.ps1. Use when the user says "playtest", "studio test", "test <game> in Studio", or asks for a fresh test copy. Never touches the live place.
---

# Playtest a mode in its local test copy

Arguments: the mode name from `tools/playtest-modes.json` (e.g. `naval`, `duels`), e.g. `/playtest duels`.
Full workflow and rules: `docs/playtest.md`. QA lists: `docs/qa/`.

Safety rules (from CLAUDE.md and docs/coordination.md; never skip):
- Test only in the local test copy. Never edit, Save to Roblox or Publish the live place.
- Never run `rojo syncback`.
- Only one session holds Studio and Rojo: claim the "Studio/Rojo" lock first (see step 2).
- After the ready notice, do not use the mouse or keyboard until the user says "done".
- Studio's Command Bar runs on Ctrl+Enter. Camera commands trigger a "Dangerous Command" dialog: ask first.

## Steps

1. **Before anything:** `git fetch` and report what `git log --oneline HEAD..origin/main` shows. Run the
   checks from CLAUDE.md (`stylua` on the files you changed only, `selene src`,
   `rojo build default.project.json -o builds/check.rbxl`). Fix failures before testing.
2. **Ask and lock:** tell the user the feature is ready and wait for the OK to set up. Claim the Studio/Rojo lock
   (the user's coordination doc and the local lock: `tools\playtest.ps1 -Action Status`).
3. **Setup:** `powershell -ExecutionPolicy Bypass -File tools\playtest.ps1 -Mode <mode>` (add `-Attr Name=Value`
   for bot skill etc.). It stops other Rojo servers, builds a clean test copy with ForceGame set, starts Rojo
   and opens Studio. Then, in Studio: click Connect in the Rojo plugin in the test copy tab and check that
   `ServerStorage.MiniGames.<Game>` is there. Stop at the point where the user presses Play.
4. **Ready notice:** one message with mode, branch and commit, what changed, and the QA items from
   `docs/qa/<mode>.md` that apply. Then hands off the mouse and keyboard until the user says "done".
5. **Results:** the user answers per item (number + OK / NOT OK). Run
   `tools\playtest.ps1 -Mode <mode> -Action Logs` and read the newest file in `<worktree>\playtest-logs\`
   for errors and the mode's own Output lines.
6. **Fix** what broke in `src/` (never in Studio for Rojo-managed scripts), rerun the checks. Rojo syncs the fix;
   rebuild the test copy (step 3) only if the map or attributes must be fresh.
7. **Teardown:** `tools\playtest.ps1 -Mode <mode> -Action Stop` (stops Rojo, saves logs, releases the local lock),
   then release the Studio/Rojo lock in the coordination doc. PlaytestGuard clears test attributes after Play;
   the next build starts clean anyway.
8. **Report** in technical-manual style (numbered lists, no emojis): what was tested, OK / NOT OK per item, errors
   from the log, fixes made (commit ids). Do not push: pushing has its own checklist (logs first).

## Runs by Claude with the Studio MCP server

Use the `Roblox_Studio` MCP tools (`.mcp.json`, Windows), not desktop clicks. Each PC turns the server on once
in Studio (start page > MCP > Enable Studio as MCP server).
- Allowlisted in `.claude/settings.json`: Studio state, play start/stop, console output, script and tree reads,
  screen capture. `execute_luau` and the input tools ask, because they act on any open place. A PC that runs
  only test copies can allow them in `.claude/settings.local.json`.
- Open only test copies with `open_place`. Before `close_place`, call `save_place` or the save prompt blocks it.
- Script edits go through `src/` and Rojo, not `multi_edit`.
- The `Read` denies in settings do not stop shell reads.
