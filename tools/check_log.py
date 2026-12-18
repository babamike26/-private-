import argparse
import re
import sys

STUDIO_LINE = re.compile(r"^\S+,[\d.]+,\w+,\d+,\w+ \[FLog::(\w+)\] (.*)$")
TIME_PREFIX = re.compile(r"^\d{1,2}:\d{2}:\d{2}(?:\.\d+)?\s+(?:-+\s+)?")
LEVEL_PREFIX = re.compile(r"^\[?(Error|Warning|Info|Output)\]?:?\s+", re.IGNORECASE)
LUNE_SUMMARY = re.compile(r"^(\d+) passed, (\d+) failed, (\d+) total$")

ERROR_PATTERNS = [
    re.compile(p)
    for p in (
        r"^FAIL\b",
        r"^(?:[A-Za-z]:)?(?=[^:]*[./\\])[A-Za-z_./\\][\w.\-/\\ ]*:\d+: ",
        r"attempt to (?:index|call|perform arithmetic|compare|concatenate|iterate over|modify a readonly)",
        r"is not a valid member of",
        r"Requested module experienced an error while loading",
        r"Script timeout",
        r"exhausted allowed execution time",
        r"stack traceback",
        r"cyclic require",
        r"invalid argument #\d",
        r"syntax error",
    )
]
WARN_PATTERNS = [re.compile(r"Infinite yield possible")]
CONTEXT = re.compile(r"^(?:\[?Stack (?:Begin|End)\]?|Script '.*'(?:, Line \d+| - function .*)?)$")

ENGINE_NOISE = [
    r"MeshContentProvider failed to process",
    r"Failed to load sound rbxassetid://",
    r"Unable to load plugin icon",
    r"Failed to load (?:beta features|plugin permissions|installed plugins) from cloud: ",
    r"Clipboard text is not valid JSON",
    r"ContentId: rbxassetid://\d+ failed",
    r"Failed to apply StyleRule",
    r"^\[Roblox\]\[",
    r"sabuiltin_",
    r'WaitForChild\("PlayerModule"\)',
]


class Finding:
    def __init__(self, level, lineno, text):
        self.level = level
        self.lineno = lineno
        self.text = text
        self.context = []


def split_line(raw):
    m = STUDIO_LINE.match(raw)
    if m:
        tag, msg = m.groups()
        level = {"CreatorError": "error", "CreatorWarning": "warning"}.get(tag)
        msg = LEVEL_PREFIX.sub("", msg, count=1)
        return level, msg.strip(), True
    msg = TIME_PREFIX.sub("", raw.strip())
    level = None
    m = LEVEL_PREFIX.match(msg)
    if m:
        word = m.group(1).lower()
        level = "error" if word == "error" else "warning" if word == "warning" else None
        msg = msg[m.end():]
    return level, msg.strip(), False


def detect_kind(lines):
    if any("[FLog::" in line for line in lines):
        return "studio"
    if any(LUNE_SUMMARY.match(line.strip()) or re.match(r"^(PASS|FAIL)  ", line) for line in lines):
        return "lune"
    return "text"


def check(lines, kind="auto", ignore=()):
    if kind == "auto":
        kind = detect_kind(lines)
    noise = [re.compile(p) for p in ENGINE_NOISE] + [re.compile(p) for p in ignore]
    findings = []
    ignored = 0
    last = None
    summary = None
    for lineno, raw in enumerate(lines, 1):
        if not raw.strip():
            last = None
            continue
        level, msg, studio = split_line(raw)
        if kind == "lune" and summary is None:
            m = LUNE_SUMMARY.match(msg)
            if m:
                summary = tuple(int(x) for x in m.groups())
                continue
        if last is not None and (CONTEXT.match(msg) or (not studio and raw[:1] in " \t")):
            if len(last.context) < 6:
                last.context.append(msg)
            continue
        if CONTEXT.match(msg):
            continue
        if any(p.search(msg) for p in noise):
            ignored += 1
            last = None
            continue
        if level is None or (level == "warning" and not studio):
            if any(p.search(msg) for p in ERROR_PATTERNS):
                level = "error"
            elif level is None and any(p.search(msg) for p in WARN_PATTERNS):
                level = "warning"
        if level is None:
            last = None
            continue
        last = Finding(level, lineno, msg)
        findings.append(last)
    if kind == "lune":
        if summary is None:
            findings.append(Finding("error", 0, "no test summary line: the test run stopped before the end"))
        elif summary[2] == 0:
            findings.append(Finding("error", 0, "the test run found 0 tests"))
        elif summary[1] > 0 and not any(f.text.startswith("FAIL") for f in findings):
            findings.append(Finding("error", 0, f"summary says {summary[1]} failed"))
    return kind, findings, ignored


def read_lines(path):
    if path == "-":
        return sys.stdin.read().splitlines()
    with open(path, encoding="utf-8-sig", errors="replace") as f:
        return f.read().splitlines()


def main(argv=None):
    ap = argparse.ArgumentParser(
        description="Fail on error strings in test or Studio output. Engines and runners can exit 0 after a script error."
    )
    ap.add_argument("files", nargs="*", default=["-"], help="log files; '-' or none reads stdin")
    ap.add_argument("--kind", choices=["auto", "lune", "studio", "text"], default="auto")
    ap.add_argument("--ignore", action="append", default=[], metavar="REGEX", help="skip lines that match (repeatable)")
    ap.add_argument("--fail-on-warn", action="store_true", help="warnings fail too")
    args = ap.parse_args(argv)

    failed = False
    for path in args.files:
        try:
            lines = read_lines(path)
        except OSError as e:
            print(f"check_log: cannot read {path}: {e}", file=sys.stderr)
            return 2
        kind, findings, ignored = check(lines, args.kind, args.ignore)
        errors = [f for f in findings if f.level == "error"]
        warns = [f for f in findings if f.level == "warning"]
        name = "stdin" if path == "-" else path
        for f in findings:
            where = f"{name}:{f.lineno}" if f.lineno else name
            print(f"{f.level.upper()}  {where}: {f.text}")
            for c in f.context:
                print(f"        {c}")
        print(f"check_log: {name} ({kind}): {len(errors)} errors, {len(warns)} warnings, {ignored} engine lines skipped")
        if errors or (args.fail_on_warn and warns):
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
