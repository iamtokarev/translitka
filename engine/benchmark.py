"""Compare complete text and protected positions against synthetic fixtures."""
import json
import resource
import statistics
import time
from pathlib import Path

from .converter import convert
from .scoring import Scorer

FIXTURES = Path(__file__).resolve().parents[1] / "tests/fixtures"
SETS = {"cases": 46, "fresh": 24, "mixed": 32, "spelling": 32}


def fixtures(name):
    rows = json.loads((FIXTURES / f"{name}.json").read_text())
    assert len(rows) == SETS[name]
    return rows


def preserved(spans, row):
    # Map source boundaries through actual edits. A duplicate elsewhere
    # cannot compensate for a lost occurrence at the marked position.
    mapping = [0]
    for span in spans:
        start = mapping[-1]
        mapping.extend(start + n for n in range(1, len(span.source)))
        mapping.append(start + len(span.value))
    result = "".join(s.value for s in spans)
    for mark in row["keep"]:
        at = row["source"].index(mark)
        while at >= 0:
            if result[mapping[at]:mapping[at + len(mark)]] != mark:
                return False
            at = row["source"].find(mark, at + len(mark))
    return True


def run():
    scorer = Scorer()
    first = time.perf_counter()
    convert("my kupili ugol dlya grilya", {}, scorer)
    print(f"First scored conversion {time.perf_counter()-first:.3f}s")
    protected = marked = changes = fixes = 0
    for name in SETS:
        times = []
        rows = fixtures(name)
        correct = 0
        for i, row in enumerate(rows, 1):
            start = time.perf_counter()
            spans = convert(row["source"], {}, scorer)
            times.append((time.perf_counter()-start)*1000)
            output = "".join(s.value for s in spans)
            correct += output == row["expected"]
            if output != row["prototype"]:
                changes += 1
                print(f"{name} {i} changed {row['prototype']!r} → {output!r}")
            if output != row["expected"]:
                print(f"{name} {i} got {output!r}, want {row['expected']!r}")
            if row.get("keep"):
                marked += 1
                protected += preserved(spans, row)
            if "draft" in row and row["draft"] != row["expected"] == output:
                fixes += 1
        print(f"{name} {correct}/{len(rows)}, median {statistics.median(times):.2f}ms")
    print(f"Protected {protected}/{marked}, spelling fixes {fixes}, prototype deviations {changes}")
    print(f"Peak RSS {resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 2**20:.1f} MiB")


if __name__ == "__main__":
    run()
