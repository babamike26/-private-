# Project guide for Claude Code

A Roblox party game (Roman Colosseum mini games) made by two people, J-Rose and Mike (ohBabamiki), each with
their own Claude. Code lives here and syncs into Studio with **Rojo**. The map, terrain, models and UI stay in Studio.

Shared state is in this repo and its GitHub Issues, not in Google Docs. Every session, read
[docs/coordination.md](docs/coordination.md) (loaded below) and do its session-start steps. Game reference, read
only the part you need: [overview](docs/guide/overview.md), [world and arena](docs/guide/world.md),
[game loop and ctx](docs/guide/game-loop.md), [older modes](docs/guide/minigames.md),
[testing and Studio](docs/guide/studio.md), [playtests](docs/playtest.md), [BotKit](docs/botkit.md).
Before you design anything a player sees (model, map, colour, effect, UI), read the [art bible](docs/art-bible.md).

## Layout

| Folder          | Roblox location                         |
| --------------- | --------------------------------------- |
| `src/server`    | ServerScriptService                     |
| `src/shared`    | ReplicatedStorage                       |
| `src/client`    | StarterPlayer.StarterPlayerScripts      |
| `src/character` | StarterPlayer.StarterCharacterScripts   |
| `src/minigames` | ServerStorage.MiniGames                 |
| `studio-only`   | not synced (backup copies of map/UI scripts) |

`Name.server.luau` = Script, `Name.client.luau` = LocalScript, `Name.luau` = ModuleScript; a folder with
`init.*.luau` becomes that script and the other files its children.

## Rojo safety

- Every node in `default.project.json` keeps `"$ignoreUnknownInstances": true`, so Rojo never deletes in Studio.
  Deleting a file does not delete the script in Studio: delete it there by hand too.
- Never map `Workspace`, `Lighting`, `Terrain`, `ServerStorage` or `StarterGui` wholesale. Do not change the
  project files unless asked, and say so if you do.
- Never run `rojo syncback`. Edit files, not Studio, for Rojo-managed scripts. `studio-only/README.md` lists the
  three scripts edited in Studio.
- `rojo serve` only for a local test copy (`tools/playtest.ps1`). The live place needs the Rojo lock issue, your
  human's yes, and a saved version first.

## Code rules

- Luau. `--!strict` at the top of new files. `game:GetService("X")`, never `game.X`.
- The server is authoritative. Every client-to-server remote is listed in `src/shared/Net/Remotes.luau` and its
  handler checks each packet with `Remotes.gate(name)` first. Rules: [docs/remotes.md](docs/remotes.md).
- Almost no comments: only for a hidden danger or a reason the code cannot show. No header blocks or banners.
- Edit `src/`, `tests/`, `tools/`, `docs/`. Never commit `*.rbxl`, `snapshots/`, `builds/`.
- Model meshes load by asset ID from `src/shared/ModelAssets.luau`.
- `tools/models/`: headless Blender generators for model sets (`lib/rbxkit.py` helpers, `naval/make_*.py`). They
  write to `$NAVAL_OUT`, never into the repo. `gen_meshmap.py` rebuilds `src/minigames/NavalBattle/NavalMeshMap.luau`
  (run stylua after it). Claim a script with an issue before you edit the other person's script.

## Before saying a change is done

1. `stylua src`
2. `selene src` (fix new warnings you introduced)
3. `rojo build default.project.json -o builds/check.rbxl`
4. `lune run tools/lune/run-tests.luau` (Luau tests without Studio; add a `tests/**/*.spec.luau` for new pure logic)
5. Log check: `lune run tools/lune/run-tests.luau 2>&1 | python tools/check_log.py --kind lune`. After a Studio
   run, save the `get_console_output` text (Studio MCP) or the `tools\playtest.ps1 -Action Logs` file and run
   `python tools/check_log.py <file>`. Exit 1 = an error to fix. Fix the cause, not the check. Add
   `--ignore <regex>` only for engine noise, never for our own scripts.

Then say what to test in Studio (Play, Play Here, or a multi-client test if networking changed).

## Git and PRs

- `main` is always playable. One branch and one PR per piece of work, `<name>/<topic>`, started from the latest
  `main`. Never build on an unmerged branch. Never commit to or force-push `main`.
- On a pushed branch bring in main with `git merge origin/main`; rebase only before the first push. A conflict in
  a file you did not write: stop and ask.
- Before every push: the check-in in [docs/pull-requests.md](docs/pull-requests.md). Add a label
  (`overlap-ok`, `allow-delete`, `allow-project-change`, `allow-low-grade`) only after your human says yes;
  `allow-safety-change` needs both humans.
- Each person merges their own PRs when **safety-check** and **review-grade** pass. J-Rose's PRs also need
  one goal check by a different model than the builder, or a strict grade if they are risky (core systems, saves, CI,
  netcode). Mike's PRs keep full PR grading for risky PRs and for more than about 300 lines. See [Review by risk](docs/pull-requests.md#review-by-risk).
- `do-not-merge` holds a PR; only the human who set it lifts it.
- Every PR that changes the game adds an entry at the top of [docs/CHANGELOG.md](docs/CHANGELOG.md) and says
  `Closes #<n>` for the issue it finishes.

## Token use

- Optional per person: `/model opusplan` (Opus plans, Sonnet executes).
- Subagents in `.claude/agents/`: `repo-scout`, `luau-implementer`, `changelog-drafter`. Give each a full brief.
- Large modules (HotPotatoTorch, ChariotDodge, GameLoop): Grep for the function, then read that range.
- Read `docs/CHANGELOG.md` from the top and stop when you have what you need.
- `docs/naval-battle-context.md` is for Naval Battle work only.

## Working together

@docs/coordination.md

Personal notes go in `CLAUDE.local.md` (gitignored).
