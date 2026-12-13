# Project guide for Claude Code

This is a Roblox game edited by two people, each running their own Claude Code session.
Code lives in this Git repo and is synced into Roblox Studio with **Rojo** (partially managed:
Rojo owns the code folders below; the map, terrain, models and UI stay in Studio).

## Layout (what maps where)

| Folder          | Roblox location                         |
| --------------- | --------------------------------------- |
| `src/server`    | ServerScriptService                     |
| `src/shared`    | ReplicatedStorage                       |
| `src/client`    | StarterPlayer.StarterPlayerScripts      |
| `src/character` | StarterPlayer.StarterCharacterScripts   |
| `src/minigames` | ServerStorage.MiniGames                 |
| `studio-only`   | not synced (backup copies of map/UI scripts) |

`default.project.json` defines this mapping. Don't change it unless asked, and say so if you do,
because it changes what Rojo deletes/overwrites in Studio for both people.

## Rojo file naming

- `Name.server.luau` → Script (server)
- `Name.client.luau` → LocalScript
- `Name.luau` → ModuleScript
- A folder with `init.server.luau` / `init.client.luau` / `init.luau` becomes that script type,
  and the other files in the folder become its children.
- `Name.model.json` / `.rbxm` → instances (RemoteEvents, models). `.meta.json` → properties.
- Every node in `default.project.json` has `"$ignoreUnknownInstances": true`, so Rojo only adds/updates
  scripts that exist as files and **never deletes** anything in Studio that isn't on disk. Keep it that way.
  Side effect: deleting a file does NOT delete the script in Studio — delete it in Studio by hand too.

## Safety rules for Rojo (added 2026-12-12, agreed with ohBabamiki)

- Never remove `$ignoreUnknownInstances: true` from any node, and never map `Workspace`, `Lighting`,
  `Terrain`, `ServerStorage` or `StarterGui` wholesale. The map (Colosseum, RomeCity, lava pit, siege tower
  assets) lives only in Studio.
- All live scripts were imported on 2026-12-12 (byte-for-byte copies of Studio). The mini game modules
  in ServerStorage.MiniGames are mapped from `src/minigames`. Three scripts live inside the map/UI and are NOT
  synced: see `studio-only/README.md` (backup copies only; edit those in Studio).
- Never run `rojo syncback` again; the import is done. Edit files, not Studio, for Rojo-managed scripts.
- Before anyone presses Connect: save a named version in Studio (File > Version History) first.

## Rules

- Write Luau. Put `--!strict` at the top of new files; don't add it to old files unless fixing them.
- Use `game:GetService("X")`, never `game.X`.
- Server is authoritative: never trust values from RemoteEvents/RemoteFunctions without validating.
- Only edit files under `src/` (and docs/config when asked). Never touch `*.rbxl`, `snapshots/`, `builds/`.
- **Never run `rojo syncback`** unless the user explicitly asks — it can overwrite and delete files.
- Don't run `rojo serve` yourself; the human runs it alongside Studio.

## Before saying a change is done

1. `stylua src` (format)
2. `selene src` (lint — fix new warnings you introduced)
3. `rojo build default.project.json -o builds/check.rbxl` (proves the project still builds)

Then tell the user what to test in Studio (Play / Play Here / multi-client test if networking changed).

## Git workflow (two people, shared repo)

- `main` is always playable. Never commit directly to `main`, never force-push to `main`.
- Start work with `git checkout main && git pull`, then a branch: `<name>/<short-topic>`
  (e.g. `jon/shop-ui`).
- Small, focused commits with clear messages. Open a PR; the other person reviews and merges.
- Before opening a PR: `git fetch && git rebase origin/main`, rerun the checks above.
- If a rebase conflicts in a file you didn't write, stop and ask rather than guessing.
- Check `git status` before committing so you don't commit stray files.

Personal notes/preferences go in `CLAUDE.local.md` (gitignored), not here.
