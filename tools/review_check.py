#!/usr/bin/env python3
"""Review grade for this repo. Runs on every pull request (GitHub Actions) and can be run locally:

    python tools/review_check.py --base origin/main

It stands in for the other person's review: it asks the questions a reviewer would ask about a
pull request and gives a grade. The safety check (tools/safety_check.py) guards Rojo and the map;
this check grades the code and the description.

MUST-FIX items (any one fails the pull request, grade F):
  1. `rojo build` fails.
  2. New selene errors (this includes Luau that does not parse).
  3. A new .luau file under src/ without `--!strict` on its first line.
  4. Added code that reads a service as `game.Players` instead of `game:GetService("Players")`.
  5. Added code that uses loadstring, getfenv, setfenv, or require(<asset id number>).
  6. A mini game module without Name, Description or Run (GameLoop needs all three).
  7. Test leftovers in added code: setting the ForceGame attribute, or ClaudeDebug objects.
  8. The description does not say how the change was tested.
  9. A changed server file has more remote handlers (OnServerEvent / OnServerInvoke) than calls to
     Remotes.gate(...), or a handler file under src/client or src/character. Every client-to-server
     remote is listed with its argument checks in src/shared/Net/Remotes.luau (docs/remotes.md).

POINTS (start at 100; the pull request needs 70 or more):
  - changed file is not formatted with stylua          -5 per file, at most -15
  - new selene warnings                                 -2 each,    at most -20
  - added wait( / spawn( / delay( (use task.*)          -3 each,    at most -15
  - added print( in src/ (debug output)                 -1 each,    at most -10
  - added TODO / FIXME / HACK                           -1 each,    at most -5
  - added HttpService use (HTTP is off in the live place)        -10
  - more than 800 added lines in src/ (hard to review)   -5; more than 2000: -10

NOTES (no points): new server-side remote handlers and new SetNetworkOwner(<player>) calls, so a
human knows where client input comes in.

The PR label "allow-low-grade" lets a pull request with fewer than 70 points pass. It does not
lift a must-fix item. A Claude adds the label only after its human has said yes in chat.
"""
import argparse, collections, json, os, re, shutil, subprocess, sys, tempfile

PASS_SCORE = 70
LOW_GRADE_LABEL = "allow-low-grade"
SERVICES = ("Workspace|Players|ReplicatedStorage|ReplicatedFirst|ServerStorage|ServerScriptService|Lighting|"
            "StarterGui|StarterPlayer|StarterPack|Teams|SoundService|TweenService|RunService|Debris|HttpService|"
            "UserInputService|CollectionService|PhysicsService|DataStoreService|MarketplaceService|Chat|TextChatService")
RE_GAME_DOT = re.compile(r"\bgame\.(" + SERVICES + r")\b")
RE_BANNED = re.compile(r"\b(loadstring|getfenv|setfenv)\s*\(|\brequire\s*\(\s*\d+\s*\)")
RE_OLD_WAIT = re.compile(r"(?<![\w.:])(wait|spawn|delay)\s*\(")
RE_PRINT = re.compile(r"(?<![\w.:])print\s*\(")
RE_TODO = re.compile(r"\b(TODO|FIXME|HACK)\b")
RE_FORCEGAME = re.compile(r"SetAttribute\s*\(\s*[\"']ForceGame[\"']|ClaudeDebug")
RE_HTTP = re.compile(r"GetService\s*\(\s*[\"']HttpService[\"']\s*\)")
RE_REMOTE = re.compile(r"\.OnServerEvent\s*:\s*Connect|\.OnServerInvoke\s*=")
RE_GATE = re.compile(r"\bRemotes\.gate\s*\(")
RE_OWNER = re.compile(r"SetNetworkOwner\s*\(\s*[^)\s]")
RE_TESTED = re.compile(r"\b(tested|playtest\w*|play-test\w*|not tested|test plan|how (it|this) was tested|checks?)\b", re.I)

must_fix, deductions, notes, skipped = [], [], [], []


def sh(*args, cwd=None):
    return subprocess.run(args, cwd=cwd, capture_output=True, text=True)


def git(*args):
    r = sh("git", *args)
    if r.returncode != 0:
        sys.exit(f"git {' '.join(args)} failed:\n{r.stderr}")
    return r.stdout


def strip_code(line):
    """The code part of a Luau line: no line comment, string contents blanked (so text in a string is not judged)."""
    out, quote, i = [], None, 0
    while i < len(line):
        c = line[i]
        if quote:
            if c == "\\":
                i += 2
                continue
            if c == quote:
                quote = None
                out.append(c)
        elif c in "\"'`":
            quote = c
            out.append(c)
        elif line.startswith("--", i):
            break
        else:
            out.append(c)
        i += 1
    return "".join(out)


def added_lines(base):
    """{path: [(line number, text)]} for lines this pull request adds under src/."""
    out = collections.defaultdict(list)
    path, n = None, 0
    for line in git("diff", "-U0", "--no-color", f"{base}...HEAD", "--", "src").splitlines():
        if line.startswith("+++ "):
            path = line[6:] if line.startswith("+++ b/") else None
        elif line.startswith("@@"):
            m = re.search(r"\+(\d+)", line)
            n = int(m.group(1)) if m else 0
        elif line.startswith("+") and not line.startswith("+++") and path:
            out[path].append((n, line[1:]))
            n += 1
    return out


def changed_files(base):
    out = []
    for line in git("diff", "--name-status", "-M", f"{base}...HEAD").splitlines():
        parts = line.split("\t")
        if parts[0][0] != "D":
            out.append((parts[0][0], parts[-1]))
    return out


def deduct(points, cap, count, what):
    if count:
        lost = min(cap, points * count)
        deductions.append((lost, what))


def check_added(added):
    game_dot, banned, leftovers, old_wait, prints, todos, http, remotes, owners = [], [], [], [], [], [], [], [], []
    for path, lines in added.items():
        if not path.endswith((".luau", ".lua")):
            continue
        for n, raw in lines:
            code = strip_code(raw)
            where = f"{path}:{n}"
            if RE_GAME_DOT.search(code): game_dot.append(where)
            if RE_BANNED.search(code): banned.append(where)
            if RE_FORCEGAME.search(raw.split("--")[0]): leftovers.append(where)
            if RE_OLD_WAIT.search(code): old_wait.append(where)
            if RE_PRINT.search(code): prints.append(where)
            if RE_TODO.search(raw): todos.append(where)
            if RE_HTTP.search(raw.split("--")[0]): http.append(where)
            if RE_REMOTE.search(code): remotes.append(where)
            if RE_OWNER.search(code) and "SetNetworkOwner(nil" not in code.replace(" ", ""): owners.append(where)

    def some(xs):
        return ", ".join(xs[:8]) + (f" and {len(xs) - 8} more" if len(xs) > 8 else "")

    if game_dot:
        must_fix.append('Service read as `game.X`. Use `game:GetService("X")`: ' + some(game_dot))
    if banned:
        must_fix.append("loadstring / getfenv / setfenv / require(asset id) is not allowed: " + some(banned))
    if leftovers:
        must_fix.append("Test leftovers in code (ForceGame is set, or a ClaudeDebug object): " + some(leftovers))
    deduct(3, 15, len(old_wait), "wait( / spawn( / delay( added; use task.wait, task.spawn, task.delay: " + some(old_wait))
    deduct(1, 10, len(prints), f"{len(prints)} print( added (debug output?): " + some(prints))
    deduct(1, 5, len(todos), "TODO / FIXME / HACK added: " + some(todos))
    if http:
        deductions.append((10, "HttpService use added. HTTP requests are off in the live place: " + some(http)))
    if remotes:
        notes.append("New server-side remote handlers. Check that each one validates what the client sends: " + some(remotes))
    if owners:
        notes.append("A player gets network ownership: the server must not trust that part's position or speed: " + some(owners))
    total = sum(len(v) for v in added.values())
    if total > 2000:
        deductions.append((10, f"{total} added lines in src/. Too much to review in one pull request; split it."))
    elif total > 800:
        deductions.append((5, f"{total} added lines in src/. Large; smaller pull requests are easier to check."))


def check_new_files(files):
    for status, path in files:
        if status == "A" and path.startswith("src/") and path.endswith(".luau") and os.path.exists(path):
            with open(path, encoding="utf-8", errors="replace") as f:
                if f.readline().strip() != "--!strict":
                    must_fix.append(f"{path}: new file without `--!strict` on its first line.")


def check_remote_gates(files):
    for status, path in files:
        if status == "D" or not path.startswith("src/") or not path.endswith(".luau") or not os.path.exists(path):
            continue
        code = "\n".join(strip_code(l) for l in open(path, encoding="utf-8", errors="replace"))
        handlers = len(RE_REMOTE.findall(code))
        if not handlers:
            continue
        if path.startswith(("src/client/", "src/character/")):
            must_fix.append(f"{path}: OnServerEvent / OnServerInvoke in a client script.")
        elif len(RE_GATE.findall(code)) < handlers:
            must_fix.append(f"{path}: {handlers} remote handler(s) but fewer Remotes.gate(...) calls. List the remote in "
                            "src/shared/Net/Remotes.luau and check every packet with its gate (docs/remotes.md).")


def check_minigames(files):
    seen = set()
    for _, path in files:
        m = re.match(r"src/minigames/([^/]+?)(?:\.luau|/.*)$", path)
        if not m or m.group(1) in seen:
            continue
        name = m.group(1)
        seen.add(name)
        entry = f"src/minigames/{name}.luau"
        if not os.path.exists(entry):
            entry = f"src/minigames/{name}/init.luau"
        if not os.path.exists(entry):
            continue
        src = open(entry, encoding="utf-8", errors="replace").read()
        missing = [k for k in ("Name", "Description", "Run")
                   if not re.search(r"(\.|\b)" + k + r"\s*=|function\s+[\w.]+[.:]" + k + r"\s*\(", src)]
        if missing:
            must_fix.append(f"{entry}: mini game module without {', '.join(missing)}. GameLoop needs Name, Description and Run.")


def check_description(body):
    if body is None:
        skipped.append("Description check (no pull request; runs on GitHub).")
        return
    text = re.sub(r"<!--.*?-->", "", body, flags=re.S).strip()
    if len(text) < 80:
        must_fix.append("The description is empty or too short. Say what changed and how it was tested.")
    elif not RE_TESTED.search(text):
        must_fix.append("The description does not say how the change was tested (or that it was not tested, and why).")


def selene_counts(cwd):
    r = sh("selene", "--display-style", "quiet", "src", cwd=cwd)
    counts = collections.Counter()
    for line in (r.stdout + r.stderr).splitlines():
        m = re.match(r"(.+?):\d+:\d+: (error|warning)\[(\w+)\]", line)
        if m:
            counts[(m.group(1).replace("\\", "/"), m.group(2), m.group(3))] += 1
    return counts, r


def check_tools(base, files, require):
    luau = [p for _, p in files if p.startswith("src/") and p.endswith(".luau") and os.path.exists(p)]
    missing = [t for t in ("stylua", "selene", "rojo") if not shutil.which(t)]
    if missing:
        msg = f"{', '.join(missing)} not installed: those checks did not run."
        (must_fix if require else skipped).append(msg)

    if "rojo" not in missing:
        with tempfile.TemporaryDirectory() as tmp:
            r = sh("rojo", "build", "default.project.json", "-o", os.path.join(tmp, "check.rbxl"))
            if r.returncode != 0:
                must_fix.append("`rojo build` failed:\n```\n" + (r.stderr or r.stdout).strip()[-1500:] + "\n```")

    if "stylua" not in missing:
        bad = [p for p in luau if sh("stylua", "--check", p).returncode != 0]
        deduct(5, 15, len(bad), "Not formatted with stylua (run `stylua <file>`): " + ", ".join(bad))

    if "selene" not in missing:
        head, run = selene_counts(".")
        if not head and run.returncode not in (0, 1):
            must_fix.append("selene could not run:\n```\n" + (run.stderr or run.stdout).strip()[-1500:] + "\n```")
            return
        with tempfile.TemporaryDirectory() as tmp:
            tree = os.path.join(tmp, "base")
            git("worktree", "add", "--detach", "-f", tree, git("merge-base", base, "HEAD").strip())
            try:
                for cfg in ("selene.toml", "roblox.yml"):
                    if os.path.exists(cfg) and not os.path.exists(os.path.join(tree, cfg)):
                        shutil.copy(cfg, tree)
                old, _ = selene_counts(tree)
            finally:
                sh("git", "worktree", "remove", "--force", tree)
        new_err, new_warn = [], []
        for (path, sev, lint), n in sorted(head.items()):
            more = n - old.get((path, sev, lint), 0)
            if more > 0:
                (new_err if sev == "error" else new_warn).append(f"{path}: {more} x {lint}")
        if new_err:
            must_fix.append("New selene errors: " + "; ".join(new_err))
        total_warn = sum(int(w.split(": ")[1].split(" x ")[0]) for w in new_warn)
        deduct(2, 20, total_warn, f"{total_warn} new selene warnings: " + "; ".join(new_warn[:10]))


def letter(score):
    return "A" if score >= 90 else "B" if score >= 80 else "C" if score >= 70 else "D" if score >= 60 else "F"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True, help="branch to compare with, e.g. origin/main")
    ap.add_argument("--require-tools", action="store_true", help="fail when stylua, selene or rojo is missing (CI)")
    a = ap.parse_args()
    labels = set(json.loads(os.environ.get("PR_LABELS") or "[]"))
    body = os.environ.get("PR_BODY") if os.environ.get("PR_NUMBER") else None

    files = changed_files(a.base)
    check_added(added_lines(a.base))
    check_new_files(files)
    check_minigames(files)
    check_remote_gates(files)
    check_description(body)
    check_tools(a.base, files, a.require_tools)

    score = max(0, 100 - sum(p for p, _ in deductions))
    low = score < PASS_SCORE
    waived = low and LOW_GRADE_LABEL in labels
    passed = not must_fix and (not low or waived)
    grade = "F" if must_fix else letter(score)

    points = "must-fix items" if must_fix else f"{score}/100"
    out = [f"## Review grade: {grade} ({points}) - {'PASS' if passed else 'FAIL'}", ""]
    if must_fix:
        out += ["### Must fix"] + [f"- {m}" for m in must_fix] + [""]
    if deductions:
        out += ["### Points lost"] + [f"- -{p}: {w}" for p, w in deductions] + [""]
    if notes:
        out += ["### Notes for a human"] + [f"- {n}" for n in notes] + [""]
    if skipped:
        out += ["### Not checked"] + [f"- {s}" for s in skipped] + [""]
    if not (must_fix or deductions):
        out += ["Nothing to fix.", ""]
    if low and not must_fix:
        out.append(f'Fewer than {PASS_SCORE} points. ' + ("Allowed by the label." if waived else
                   f'Fix the items above, or a human adds the PR label "{LOW_GRADE_LABEL}".'))
    report = "\n".join(out)
    print(report)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as f:
            f.write(report + "\n")
    sys.exit(0 if passed else 1)


if __name__ == "__main__":
    main()
