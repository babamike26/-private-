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
- `rojo serve`: start it only for a local test copy (`tools/playtest.ps1` does this). Never serve to the live place
  without the Rojo lock in the Developer guide and your human's yes.

## Before saying a change is done

1. `stylua src` (format)
2. `selene src` (lint — fix new warnings you introduced)
3. `rojo build default.project.json -o builds/check.rbxl` (proves the project still builds)
4. `lune run tools/lune/run-tests.luau` (Luau tests without Studio; add a `tests/**/*.spec.luau` for new pure logic)

Then tell the user what to test in Studio (Play / Play Here / multi-client test if networking changed).

## Git workflow (two people, shared repo)

- `main` is always playable. Never commit directly to `main`, never force-push to `main`.
- Start work with `git checkout main && git pull`, then a branch: `<name>/<short-topic>`
  (e.g. `jon/shop-ui`).
- Small, focused commits with clear messages. Open a PR. Two automatic checks stand in for the other person's
  review: **safety-check** and **review-grade**. When both pass and your human says merge, you merge your own PR.
- Before opening a PR: `git fetch`, then bring in main and rerun the checks above. On a branch that is not pushed
  yet, `git rebase origin/main`. On a pushed branch, `git merge origin/main` (a rebase needs a force-push).
- If a rebase or merge conflicts in a file you didn't write, stop and ask rather than guessing.
- Start every branch from `main`. Do not build a branch on another branch that is not merged: its pull request
  then carries the other branch's commits into `main`.
- Check `git status` before committing so you don't commit stray files.

## Safety check-in before EVERY push (both Claudes, no exceptions)

Both people code and push only through their Claude. Before any `git push`, do all of this and
report the results to your human in plain words:

1. `git fetch origin` and read `git log --oneline HEAD..origin/main` — what the other person merged since
   you branched. If it is not empty, bring it in first (rebase if the branch is not pushed yet, else merge).
2. Overlap: `git diff --name-only origin/main...HEAD` (your files) and the files in every other open PR
   (`gh pr list`, `gh pr diff <n> --name-only`, or the GitHub website). Any file in both = **STOP and warn**.
3. Deletions: `git diff --name-status origin/main...HEAD` — any `D` or `R` line under `src/` or `studio-only/`
   = **STOP and warn**. (Rojo will not delete it in Studio; it only vanishes from Git.)
4. Project file: any change to `default.project.json` / `syncback.project.json` = **STOP and warn**.
5. Run `python tools/safety_check.py --base origin/main` if Python is installed (the same check runs on GitHub).
6. Read the newest entries of the **Change log** doc and the Developer guide's **Handoff log**
   (especially "Now in progress") for anything that conflicts.

"STOP and warn" means: tell your human exactly which files and why, and wait for a clear yes before pushing.

### What GitHub enforces (you cannot skip these)

- `main` is protected: changes only through a pull request, no force-push, no deleting the branch,
  and the **safety-check** job must pass before merging. This applies to the repo owner too.
- The safety check fails a PR that removes `$ignoreUnknownInstances`, maps the map/UI, creates two files
  with the same Studio name, commits a place file, deletes/renames files in `src/` or `studio-only/`,
  changes a Rojo project file, or touches the same files as another open PR.
- Each of the last three can be allowed with a PR label (`allow-delete`, `allow-project-change`,
  `overlap-ok`). **Only add a label after your human has said yes in chat.** Never edit
  `tools/safety_check.py` or `.github/workflows/` to get past a failure without your human's yes.
- A PR that changes `tools/safety_check.py`, `tools/review_check.py` or `.github/` fails unless it has the label
  `allow-safety-change`. Both humans must agree before that label is added. Both checks run from the copy on the
  base branch.

### Review grade (the automatic reviewer)

`tools/review_check.py` grades every PR the way the other person would look at it. The **review-grade** job must
pass before merging. Run it yourself before a push: `python tools/review_check.py --base origin/main`.

- Must fix (any one fails the PR): `rojo build` fails; new selene errors; a new `.luau` file without `--!strict`;
  `game.Players` style service access; `loadstring`, `getfenv`, `setfenv` or `require(<asset id>)`; a mini game
  module without `Name`, `Description` or `Run`; test leftovers (ForceGame set in code, ClaudeDebug objects);
  a description that does not say how the change was tested.
- Points (start at 100, the PR needs 70): unformatted files, new selene warnings, `wait(`/`spawn(`/`delay(`,
  added `print(`, TODO/FIXME, HttpService use, very large PRs. The full list is at the top of the script.
- Write the PR description honestly: what changed, and how it was tested (or that it was not, and why).
- The label `allow-low-grade` lets a PR under 70 points pass; it does not lift a must-fix item.
  **Only add it after your human has said yes in chat.**
- The grade is not a play-test. Fun, feel and balance still need a human in Studio.

### Merge holds

- To hold a pull request, its author's human asks for the PR label `do-not-merge`. The safety check then fails,
  so GitHub blocks the merge. Only the human who set the hold says when the label comes off.
- Never mark the other person's draft PR as ready, and never close and reopen a PR to run the checks again.
- "Merge everything" from your human covers that human's own PRs, and the other person's PRs only when they are
  ready (not a draft, no `do-not-merge` label). Report a held PR to your human; do not merge it.
- Review the other person's PR in a local test copy. Install code in the live place only after the merge.
- A PR does not need the other person's OK (changed Dec 16, 2026, agreed by both humans; mailbox J-007).
  Each person merges their own PRs when **safety-check** and **review-grade** both pass and their human says so.
  Required approving reviews for `main` stay at 0. The `do-not-merge` hold above still stops a merge.
- Merge the other person's PR only when their side asks you to.
- A hold on a PR does not stop another PR that contains the same commits. The guard for that is the rule
  "start every branch from `main`" above.

### When wrapping up an update

Add a dated entry to the **Baba's Mini Games – Change log** Google Doc
(https://docs.google.com/document/d/1WDLZqhuhdYgpZYMveZFXR6A1ZNRSOeV0oBEa-k8vyPw/edit) with the full detail,
and update the Handoff log at the end of the **Developer guide** Google Doc
(https://docs.google.com/document/d/1uKAkbrn93uCl-RHGQ_7zv6PACNOJqLNIepvRwAHw_EM/edit).
These two Google Docs are the only shared copies. The older Claude Docs copies (claude.ai/artifact links)
are out of date: don't read or write them.

## Token use (both Claudes)

- Recommended model: `opusplan` (Opus while in plan mode, Sonnet when executing). Not set for the repo;
  each person opts in with `/model opusplan` or `"model": "opusplan"` in `.claude/settings.local.json`.
  With it, enter plan mode first (Shift+Tab) for any feature or multi-file change, then execute.
- Delegate to the subagents in `.claude/agents/`: `repo-scout` (find code, Haiku),
  `luau-implementer` (one planned step, Sonnet), `changelog-drafter` (log text, Haiku).
  Give each a self-contained brief; they do not see this conversation.
- Large modules (HotPotatoTorch, ChariotDodge, GameLoop): Grep for the function, then read that
  line range. Do not read whole files unless the task is a full rewrite.
- `docs/naval-battle-context.md` is for naval-battle work only; do not read it otherwise.
- Humans: `/clear` between unrelated tasks; `/compact` when a long session slows down.

## Working together (both Claudes, every session)

@docs/coordination.md

Personal notes/preferences go in `CLAUDE.local.md` (gitignored), not here.
