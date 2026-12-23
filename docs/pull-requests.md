# Pull requests: check-in, checks, review, merge

## Before every push

Report the results to your human in plain words.

1. `git fetch origin` and `git log --oneline HEAD..origin/main`. If not empty, bring main in first (rebase if the
   branch is not pushed yet, else merge).
2. Overlap: `git diff --name-only origin/main...HEAD` against the files of every other open PR
   (`gh pr diff <n> --name-only`). A shared file = stop and warn.
3. Deletions: `git diff --name-status origin/main...HEAD`. A `D` or `R` under `src/` or `studio-only/` = stop and
   warn (Rojo does not delete it in Studio).
4. A change to `default.project.json` or `syncback.project.json` = stop and warn.
5. `python tools/safety_check.py --base origin/main` and `python tools/review_check.py --base origin/main`.
6. Read the open `mailbox` and `lock` issues and the open PRs for anything that conflicts.

"Stop and warn" means: tell your human which files and why, and wait for a clear yes.

## What GitHub enforces

- `main` changes only through a PR. No force-push, no branch deletion. Applies to the repo owner too.
- **safety-check** fails a PR that removes `$ignoreUnknownInstances`, maps the map or UI, makes two files with
  the same Studio name, commits a place file, deletes or renames files in `src/` or `studio-only/`, changes a
  Rojo project file, or touches the same files as another open PR. The last three can be allowed with the labels
  `allow-delete`, `allow-project-change`, `overlap-ok`.
- A PR that changes `tools/safety_check.py`, `tools/review_check.py` or `.github/` fails unless it has
  `allow-safety-change`. Both humans must say yes first. Both checks run from the base branch's copy.
- **review-grade** (`tools/review_check.py`) must pass. Must-fix items: `rojo build` fails, new selene errors, a new
  `.luau` file without `--!strict`, `game.Players` style access, `loadstring`/`getfenv`/`setfenv`/
  `require(<asset id>)`, a mini game without `Name`/`Description`/`Run`, test leftovers (ForceGame set in code,
  ClaudeDebug), a description that does not say how the change was tested, a changed server file with a remote
  handler that does not use `Remotes.gate` ([remotes.md](remotes.md)). Other findings cost points; a PR needs
  70 of 100. `allow-low-grade` lets a low score pass; it does not lift a must-fix item.
- Add any label only after your human says yes in chat. Never edit the check scripts or `.github/` to get past a
  failure.

## Review by risk

A PR is risky when it:

- touches a core system: `src/server/GameLoop.server.luau` or the ctx contract, `src/server/AdminServer.server.luau`,
  `src/shared/BotKit`, `src/shared/TestBots.luau`, `src/shared/ModelAssets.luau` layout, or `default.project.json`;
- touches saves: DataStoreService, saved leaderstats, purchases;
- touches CI: `.github/`, `tools/safety_check.py`, `tools/review_check.py`, the test runner;
- touches netcode: a new or changed RemoteEvent/RemoteFunction handler, network ownership, client-trusted values.

J-Rose's PRs (since Dec 21, 2026, issue #102):

- Every PR gets one goal check: a different model than the one that built the PR checks that it does what the job
  asked. There is no grading loop.
- A risky PR gets a strict grade as its one review, and merges only on a Pass. Size alone does not make a PR risky.
- Merge when CI is green and the review passed.

Mike's PRs (agreed Dec 17, 2026, mailbox J-017):

- A risky PR, or one that changes more than about 300 lines (`git diff --shortstat origin/main...HEAD`, not counting
  `docs/CHANGELOG.md`), gets full PR grading: the strict grading loop, merge only at A or B with a Pass. If unsure,
  grade it.
- Every other PR merges when safety-check and review-grade pass.

## Input safety in PR grading

PR grading always scores input safety when a PR adds or changes a remote, a handler, or a part a player owns
(`SetNetworkOwner(player)`). A Revise if any of these is missing ([remotes.md](remotes.md)):

1. The remote is in `src/shared/Net/Remotes.luau` with tight argument checks and a flood gap.
2. The handler calls `gate:check` before it reads an argument.
3. The handler checks the sender: in the round, alive, right team or seat, right phase; admin first for admin actions.
4. Game limits (cooldown, reach, ammo) are checked on the server.
5. The client sends wishes (aim, direction), never results (hits, damage, score, positions to teleport to).
6. `tests/Net/` passes; new pure validation logic has a test with bad input.

## Merge

- Each person merges their own PRs (agreed Dec 16, mailbox J-007). No OK from the other person. Required
  approving reviews for `main` stay at 0.
- Merge the other person's PR only when their side asks you to.
- Hold: the label `do-not-merge` makes safety-check fail. Only the human who set it says when it comes off.
- Never mark the other person's draft PR ready, and never close and reopen a PR to rerun checks.
- "Merge everything" covers the other person's PRs only when they are ready (not a draft, no hold).
- A hold does not stop another PR with the same commits: start every branch from `main`.
- Review the other person's PR in a local test copy. Install code in the live place only after the merge.
