#!/usr/bin/env python3
"""Safety check for Baba's Mini Games.

Runs automatically on every pull request (GitHub Actions) and can be run by hand:
    python tools/safety_check.py                     # checks the project files only
    python tools/safety_check.py --base origin/main  # also checks what this branch changes

It FAILS (exit 1) when a change could delete or overwrite something important:
  1. A Rojo project node without "$ignoreUnknownInstances": true (Rojo would delete Studio objects).
  2. A Rojo mapping of Workspace / Lighting / Terrain / StarterGui / SoundService / Teams, or a $path on
     a whole ServerStorage (the map and assets live only in Studio).
  3. Two files that become the same Studio object (e.g. Foo.luau and Foo.server.luau in one folder).
  4. A place/model file (*.rbxl, *.rbxlx) committed.
  5. Deleted or renamed-away files in src/ or studio-only/   -> needs the PR label "allow-delete".
  6. Changes to default.project.json or syncback.project.json -> needs the PR label "allow-project-change".
  7. Files that another open pull request also changes        -> needs the PR label "overlap-ok".
  8. Changes to tools/safety_check.py, tools/review_check.py or .github/ -> needs the PR label "allow-safety-change".
  9. The PR label "do-not-merge" is set (a merge hold). Only the human who set the hold removes it.
Labels are the "yes, a human agreed" switch: a Claude must ask its human before adding one.
"""
import argparse, json, os, re, subprocess, sys, urllib.request

FORBIDDEN_TOP = {"Workspace", "Lighting", "Terrain", "StarterGui", "SoundService", "Teams"}
PROJECT_FILES = ["default.project.json", "syncback.project.json"]
PROTECTED_DIRS = ("src/", "studio-only/")
SAFETY_FILES = ("tools/safety_check.py", "tools/review_check.py", ".github/")
HOLD_LABEL = "do-not-merge"
errors, warnings = [], []


def err(msg):
    errors.append(msg)


def walk(node, path, fname):
    for key, child in node.items():
        if key.startswith("$") or not isinstance(child, dict):
            continue
        p = f"{path}.{key}" if path else key
        if child.get("$ignoreUnknownInstances") is not True:
            err(f'{fname}: node "{p}" is missing "$ignoreUnknownInstances": true (Rojo could delete Studio objects).')
        if not path and key in FORBIDDEN_TOP:
            err(f'{fname}: "{key}" must not be mapped. The map lives only in Studio.')
        if not path and key == "ServerStorage" and "$path" in child:
            err(f'{fname}: ServerStorage must not have a $path. Map single folders inside it instead.')
        walk(child, p, fname)


def check_projects():
    for f in PROJECT_FILES:
        if not os.path.exists(f):
            continue
        try:
            data = json.load(open(f, encoding="utf-8"))
        except Exception as e:  # noqa: BLE001
            err(f"{f}: not valid JSON ({e}).")
            continue
        walk(data.get("tree", {}), "", f)


def instance_name(fname):
    for suffix in (".server.luau", ".client.luau", ".server.lua", ".client.lua", ".luau", ".lua",
                   ".model.json", ".meta.json", ".json", ".rbxm", ".rbxmx", ".txt", ".csv", ".toml"):
        if fname.endswith(suffix):
            return fname[: -len(suffix)]
    return None


def check_duplicates():
    for root, _dirs, files in os.walk("src"):
        seen = {}
        for f in files:
            if f.endswith(".meta.json") or f == ".gitkeep":
                continue
            n = instance_name(f)
            if n is None:
                continue
            if n in seen:
                err(f'{root}: "{seen[n]}" and "{f}" would both become "{n}" in Studio.')
            seen[n] = f


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, check=True).stdout


def check_changes(base, labels):
    changed = git("diff", "--name-status", "-M", f"{base}...HEAD").splitlines()
    touched = []
    project_changed = False
    safety_changed = []
    for line in changed:
        parts = line.split("\t")
        status, paths = parts[0], parts[1:]
        old = paths[0]
        touched.extend(paths)
        if old.endswith((".rbxl", ".rbxlx")) or paths[-1].endswith((".rbxl", ".rbxlx")):
            err(f"{paths[-1]}: place files must not be committed.")
        if status.startswith(("D", "R")) and old.startswith(PROTECTED_DIRS) and not old.endswith(".gitkeep"):
            if "allow-delete" not in labels:
                err(f'{old}: deleted/renamed. Rojo will NOT remove it from Studio, and this removes the code from Git. '
                    f'If that is really wanted, a human adds the PR label "allow-delete".')
            else:
                warnings.append(f"{old}: deleted/renamed (allowed by label). Remember to delete it in Studio by hand.")
        if any(p in PROJECT_FILES for p in paths):
            project_changed = True
        safety_changed.extend(p for p in paths if p.startswith(SAFETY_FILES))
    if project_changed and "allow-project-change" not in labels:
        err('Rojo project file changed. This changes what Rojo touches in Studio for BOTH people. '
            'A human must review it and add the PR label "allow-project-change".')
    if safety_changed:
        msg = "The safety check itself changed: " + ", ".join(sorted(set(safety_changed)))
        if "allow-safety-change" not in labels:
            err(msg + '. Both humans must agree; then a human adds the PR label "allow-safety-change".')
        else:
            warnings.append(msg + " (allowed by label)")
    return touched


def check_hold(labels):
    if HOLD_LABEL in labels:
        err(f'This pull request has the label "{HOLD_LABEL}": it is on hold. Do not merge it, and do not merge '
            "another pull request that contains its commits. Only the human who set the hold removes the label.")


def check_overlap(touched, labels):
    token, repo, pr = os.environ.get("GITHUB_TOKEN"), os.environ.get("GITHUB_REPOSITORY"), os.environ.get("PR_NUMBER")
    if not (token and repo and pr):
        return

    def api(url):
        req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}",
                                                   "Accept": "application/vnd.github+json"})
        return json.load(urllib.request.urlopen(req))

    mine = set(touched)
    for other in api(f"https://api.github.com/repos/{repo}/pulls?state=open&per_page=100"):
        if str(other["number"]) == pr:
            continue
        files = {f["filename"] for f in api(other["url"] + "/files?per_page=100")}
        both = sorted(mine & files)
        if both:
            msg = (f'Overlaps with open PR #{other["number"]} "{other["title"]}" by {other["user"]["login"]}: '
                   + ", ".join(both))
            if "overlap-ok" in labels:
                warnings.append(msg + " (allowed by label)")
            else:
                err(msg + '. Talk to each other first; then a human adds the PR label "overlap-ok".')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", help="compare this branch with BASE (e.g. origin/main)")
    a = ap.parse_args()
    labels = set(json.loads(os.environ.get("PR_LABELS") or "[]"))
    check_projects()
    check_duplicates()
    check_hold(labels)
    if a.base:
        check_overlap(check_changes(a.base, labels), labels)
    for w in warnings:
        print(f"::warning::{w}")
    for e in errors:
        print(f"::error::{e}")
    if errors:
        print(f"\nSAFETY CHECK FAILED ({len(errors)} problem(s)). Nothing was merged. Read the messages above.")
        sys.exit(1)
    print("Safety check passed.")


if __name__ == "__main__":
    main()
