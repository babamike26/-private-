# roblox-game

Code for the game, synced into Roblox Studio with Rojo. Two of us edit it, each with Claude Code.
Rojo owns the code folders in `src/`; the map, terrain, models and UI stay in Studio (Team Create is fine for those).

| Folder          | Roblox location                       |
| --------------- | ------------------------------------- |
| `src/server`    | ServerScriptService                   |
| `src/shared`    | ReplicatedStorage                     |
| `src/client`    | StarterPlayer.StarterPlayerScripts    |
| `src/character` | StarterPlayer.StarterCharacterScripts |
| `src/minigames` | ServerStorage.MiniGames               |
| `studio-only`   | not synced: backup copies of scripts inside the map/UI |

---

## 1. One-time setup (each person, Windows)

1. **Git**: install from git-scm.com (includes Git Bash, which Claude Code uses on Windows).
2. **Rokit** (toolchain manager), in PowerShell:
   ```powershell
   Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
   ```
   Close and reopen the terminal afterward.
3. **Tools**, from inside this repo folder:
   ```powershell
   rokit install
   rojo --version   # should say 7.7.1
   ```
4. **Rojo Studio plugin**: `rojo plugin install` (or install "Rojo" from the Creator Store). Restart Studio.
5. **VS Code** (optional, but you get autocomplete): open the folder and accept the recommended extensions
   (Luau LSP, StyLua, Selene, Rojo).
6. **Claude Code**: run `claude` inside the repo folder. It reads `CLAUDE.md` and `.claude/settings.json`
   automatically, so you both get the same rules, permissions and auto-formatting.

---

## 2. Create the GitHub repo (do once — whoever owns the game)

```powershell
cd $HOME\Documents\roblox-game
git init -b main
git add -A
git commit -m "Rojo project scaffold"
```

On github.com: **New repository** → name it (private) → *don't* add a README → create. Then:

```powershell
git remote add origin https://github.com/<you>/<repo>.git
git push -u origin main
```

Repo **Settings → Collaborators** → add the other person.
Optional but recommended: **Settings → Branches → add rule for `main`** → require a pull request before merging.

The second person then runs `git clone https://github.com/<you>/<repo>.git` and does section 1.

---

## 3. Import the existing scripts from the game — ALREADY DONE (2026-12-12)

All 12 scripts were copied out of Studio byte-for-byte and are in this repo. Do NOT run syncback again.
Every node in `default.project.json` has `$ignoreUnknownInstances: true`, so Rojo never deletes anything in Studio.
The steps below are kept only for reference.


Uses Rojo's `syncback`, which reads a saved place file and writes its scripts out as files.

1. In Studio, open the game and **File → Save to File As…** → save into this repo as
   `snapshots\game.rbxl` (the `snapshots` folder is gitignored).
2. Make a branch and do a dry run first:
   ```powershell
   git checkout -b import-existing-scripts
   rojo syncback syncback.project.json --input snapshots/game.rbxl --dry-run --list
   ```
   Read the list. It should be scripts and things from the four services above. If it lists something you
   don't want in Git (big models in ReplicatedStorage, etc.), add its instance path to
   `syncbackRules.ignoreTrees` in `syncback.project.json` (e.g. `"ReplicatedStorage/BigMapAssets"`) and re-run.
3. Apply it and look at what changed:
   ```powershell
   rojo syncback syncback.project.json --input snapshots/game.rbxl
   git add -A
   git status --short
   ```
4. Check the result builds: `rojo build default.project.json -o builds/rebuilt.rbxl`, open
   `builds\rebuilt.rbxl` in Studio and make sure the scripts are all there.
5. Commit, push, open a PR, merge into `main`.

Notes:
- Scripts in **StarterGui / Workspace / ServerStorage** aren't covered — they stay in Studio. If you want those in
  Git later, move them into one of the four services, or add a mapping to both project files.
- Non-script instances (Models, Parts) come out as binary `.rbxm`. Git can store them but can't show useful diffs.
- If the dry run shows `.meta.json` files beside everything, Studio wrote properties this Rojo version doesn't know;
  add them under `ignoreProperties` and re-run.
- Never re-run syncback from an old snapshot over newer work — it overwrites without comparing to Git.

---

## 4. Day-to-day workflow

```powershell
git checkout main
git pull
git checkout -b <yourname>/<thing>
rojo serve
```

In Studio, open the Rojo plugin → **Connect**. Now ask Claude Code (in another terminal) for changes;
they appear in Studio live. Test with Play.

When it works:

```powershell
git add -A
git commit -m "Add shop UI"
git push -u origin <yourname>/<thing>
```

Open a PR on GitHub. Each person merges their own PRs after the checks and the review in
[docs/pull-requests.md](docs/pull-requests.md) pass. Claude Code can do the commit/push steps too —
it'll ask first.

### Avoiding stepping on each other

- **Only one Rojo connection to the live/Team Create place at a time.** Two people syncing different branches into
  the same place fight each other. For day-to-day dev, each person syncs into their **own local copy**
  (File → Save to File → open that copy → connect Rojo).
- **Publishing**: after merging to `main`, one person pulls `main`, opens the real place, connects Rojo once to sync,
  then publishes.
- Don't edit Rojo-managed scripts directly in Studio — the next sync overwrites them. Edit files instead.
- Keep PRs small and merge often; rebase on `main` (`git fetch; git rebase origin/main`) before opening one.

---

## Checks (Claude runs these before finishing; you can too)

```powershell
stylua src
selene src
rojo build default.project.json -o builds/check.rbxl
```
