"""Validate the release from a different working directory with no build paths."""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = Path(sys.argv[1]).resolve()
RES = APP / "Contents/Resources"
PYTHON = RES / "python/bin/python3.13"
ENV = {"PATH": "/usr/bin:/bin", "HOME": os.environ["HOME"], "HF_HUB_OFFLINE": "1"}


def test_bundle():
    subprocess.run(["codesign", "--verify", "--deep", "--strict", APP], check=True)
    if (RES / "checkout.txt").exists() or any(p.is_symlink() for p in APP.rglob("*")):
        raise RuntimeError("Unexpected link or checkout reference in release")
    with tempfile.TemporaryDirectory() as work:
        options = dict(cwd=work, env=ENV, check=True, timeout=90)
        subprocess.run([APP / "Contents/MacOS/translitka", "--self-test"], **options)
        subprocess.run([PYTHON, "-I", "-B", "-c", """
import pathlib, sys
root = pathlib.Path(sys.executable).resolve().parents[1]
assert pathlib.Path(sys.base_prefix) == root
assert all(pathlib.Path(item).resolve().is_relative_to(root) for item in sys.path), sys.path
"""], **options)
        samples = []
        for name in ("cases", "fresh", "mixed", "spelling"):
            samples.extend(json.loads((ROOT / f"tests/fixtures/{name}.json").read_text()))
        lines = [json.dumps(dict(version=1, id=str(i), text=row["source"], rules={}))
                 for i, row in enumerate(samples)]
        run = subprocess.run([PYTHON, "-I", "-B", "-u", RES / "bundled_worker.py"],
                             input="\n".join(lines)+"\n", text=True, stdout=subprocess.PIPE, **options)
        for i, (row, line) in enumerate(zip(samples, run.stdout.splitlines(), strict=True)):
            reply = json.loads(line)
            if reply["id"] != str(i) or reply["text"] != row["prototype"]:
                raise RuntimeError(f"Bundled worker regression in example {i+1}")
    subprocess.run(["codesign", "--verify", "--deep", "--strict", APP], check=True)
    print(f"Bundled worker reproduced all {len(samples)} prototype results.")


if __name__ == "__main__":
    test_bundle()
