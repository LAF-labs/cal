"""Pass/fail gates for tools/ci.sh. Each prints one summary line (and details) and exits 0 or 1.

  python3 -I tools/ci/gates.py unit     <unit-tests.log> <expected-bundles>
  python3 -I tools/ci/gates.py ui       <ui-smoke.log>   <expected-tests>
  python3 -I tools/ci/gates.py warnings <release-archive.log>
  python3 -I tools/ci/gates.py launch   <launch.log>     <launch-baseline.txt> <cold-runs> <warm-runs>
  python3 -I tools/ci/gates.py release-args <launch.log>

Tests: python3 -I tools/ci/test_gates.py
"""
import re
import statistics
import sys

BUDGET = 1.30  # a median may be at most 30 % over its baseline (simulator noise is about ±10 %)


def unit(log: str, expected_bundles: int) -> tuple[bool, list[str]]:
    """Every test bundle ran at least one test, none failed, and no bundle is missing (RL-9)."""
    runs = re.findall(r"Test run with (\d+) tests?.*? (passed|failed)", log)
    total = sum(int(n) for n, _ in runs)
    failed = sum(1 for _, r in runs if r == "failed")
    empty = sum(1 for n, _ in runs if int(n) == 0)
    lines = [f"Swift Testing: {total} tests in {len(runs)} bundles ({expected_bundles} expected), "
             f"{failed} bundle(s) with failures, {empty} empty"]
    lines += sorted(set(re.findall(r"✘ Test .* failed.*", log)))[:10]
    ok = bool(runs) and failed == 0 and empty == 0 and len(runs) >= expected_bundles
    return ok, lines


def ui(log: str, expected: int) -> tuple[bool, list[str]]:
    """Exactly the expected number of UI tests ran, all passed (RL-9: a renamed suite runs 0)."""
    passed = len(re.findall(r"Test Case .* passed", log))
    failed = len(re.findall(r"Test Case .* failed", log))
    lines = [f"UI: {passed} passed, {failed} failed ({expected} expected)"]
    lines += [l[:220] for l in sorted(set(re.findall(r".*error: -\[CalUITests.*", log)))[:10]]
    return failed == 0 and passed == expected, lines


def warnings(log: str) -> tuple[bool, list[str]]:
    """The Release archive has no compiler warnings (listed when it does)."""
    found = sorted({l.strip() for l in log.splitlines()
                    if ": warning: " in l and "appintentsmetadataprocessor" not in l})
    return not found, [f"release warnings: {len(found)}"] + [w[:220] for w in found[:10]]


def read_baseline(text: str) -> dict[str, float]:
    return {k: float(v) for k, v in re.findall(r"^(\w+)=([\d.]+)\s*$", text, re.M)}


def launch(log: str, baseline: dict[str, float], cold_runs: int, warm_runs: int) -> tuple[bool, list[str]]:
    """Medians of the first frame and of the first frame with content, cold and warm (RL-5).
    Every launch must have produced its own line (RL-7)."""
    rows: dict[str, list[dict[str, float]]] = {"cold": [], "warm": []}
    missing = 0
    for line in log.splitlines():
        kind, _, rest = line.partition(" ")
        if kind not in rows:
            continue
        if "MISSING" in rest:
            missing += 1
            continue
        marks = {k: float(v) for k, v in re.findall(r"(\w+)=([\d.]+)", rest)}
        if "firstFrame" in marks and "contentFrame" in marks:
            rows[kind].append(marks)
        else:
            missing += 1
    ok = missing == 0 and len(rows["cold"]) == cold_runs and len(rows["warm"]) == warm_runs
    parts = []
    for kind in ("cold", "warm"):
        for mark, key in (("firstFrame", "first"), ("contentFrame", "content")):
            values = [r[mark] for r in rows[kind]]
            med = statistics.median(values) if values else 0
            base = baseline.get(f"{kind}_{key}_ms")
            if not values or base is None or med > base * BUDGET:
                ok = False
            parts.append(f"{kind} {key} {med:.0f} ms (base {base:.0f})" if base is not None
                         else f"{kind} {key} {med:.0f} ms (no baseline)")
    summary = ", ".join(parts)
    if missing or len(rows["cold"]) != cold_runs or len(rows["warm"]) != warm_runs:
        summary += f"; samples cold {len(rows['cold'])}/{cold_runs}, warm {len(rows['warm'])}/{warm_runs}, missing {missing}"
    return ok, [summary]


def release_args(log: str) -> tuple[bool, list[str]]:
    """RL-12: the Release build, launched with -useSampleData (the "probe" line of
    measure-launch.sh), opened the live store, so the capture-only arguments are compiled out."""
    probes = [l for l in log.splitlines() if l.startswith("probe ")]
    if not probes or "MISSING" in probes[-1]:
        return False, ["release-args: no probe launch line"]
    store = re.search(r"store=(\w+)", probes[-1])
    ok = store is not None and store.group(1) == "live"
    return ok, [f"Release with -useSampleData opened the {store.group(1) if store else '?'} store"]


def main(argv: list[str]) -> int:
    cmd, path = argv[1], argv[2]
    text = open(path, encoding="utf-8", errors="replace").read()
    if cmd == "unit":
        ok, lines = unit(text, int(argv[3]))
    elif cmd == "ui":
        ok, lines = ui(text, int(argv[3]))
    elif cmd == "warnings":
        ok, lines = warnings(text)
    elif cmd == "release-args":
        ok, lines = release_args(text)
    elif cmd == "launch":
        ok, lines = launch(text, read_baseline(open(argv[3]).read()), int(argv[4]), int(argv[5]))
    else:
        print(f"unknown gate {cmd}", file=sys.stderr)
        return 2
    print("\n".join(lines))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
