"""Assemble the relocatable Apple silicon app from the locked mise build."""
import os
import plistlib
import shutil
import subprocess
import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / ".build/translitka"
APP = BUILD / "release/translitka.app"
RES = APP / "Contents/Resources"
RUNTIME = RES / "python"
BASE = Path(sys.base_prefix)
LIB = "lib/python3.13"
SITE = LIB + "/site-packages"
sys.path.insert(0, str(ROOT))
from engine.setup import FILES, MODEL, REVISION


def copy_runtime():
    # The mise standalone interpreter locates libpython relative to its bin/.
    # Do not copy the venv launchers or their absolute interpreter symlinks.
    if sys.version_info[:2] != (3, 13) or Path(sys.prefix) != ROOT / ".venv":
        raise RuntimeError("Run mise run build with the locked Python environment")
    binary = BASE / "bin/python3.13"
    if "@executable_path/../lib" not in subprocess.check_output(["otool", "-l", binary], text=True):
        raise RuntimeError("Expected the relocatable mise Python build")
    (RUNTIME / "bin").mkdir(parents=True)
    shutil.copy2(binary, RUNTIME / "bin")
    (RUNTIME / "lib").mkdir()
    for library in (BASE / "lib").glob("*.dylib"):
        shutil.copy2(library, RUNTIME / "lib")
    shutil.copytree(BASE / LIB, RUNTIME / LIB,
                    ignore=shutil.ignore_patterns("site-packages", "__pycache__", "*.pyc"))
    shutil.copytree(ROOT / ".venv" / SITE, RUNTIME / SITE,
                    ignore=shutil.ignore_patterns("__pycache__", "*.pyc", "_virtualenv.*"))
    for name in ("__init__", "converter", "scoring", "setup", "worker"):
        shutil.copy2(ROOT / f"engine/{name}.py", RES / "engine")
    shutil.copy2(ROOT / "scripts/bundled_worker.py", RES)
    target = RES / ".models/rubert-tiny2" / REVISION
    target.mkdir(parents=True)
    for name in FILES:
        shutil.copy2(MODEL / name, target / name)


def sign(path):
    result = subprocess.run(["codesign", "--force", "--sign", "-", "--timestamp=none", path],
                            stderr=subprocess.PIPE, text=True)
    if result.returncode:
        raise RuntimeError(f"Unable to sign {path}: {result.stderr}")


def main():
    if APP.exists():
        shutil.rmtree(APP)
    (RES / "engine").mkdir(parents=True)
    (APP / "Contents/MacOS").mkdir()
    with (ROOT / "macos/Info.plist").open("rb") as file:
        info = plistlib.load(file)
    version = tomllib.loads((ROOT / "pyproject.toml").read_text())["project"]["version"]
    info.update(CFBundleName="translitka", CFBundleDisplayName="translitka",
                CFBundleExecutable="translitka", CFBundleIdentifier="local.translitka.app",
                CFBundleShortVersionString=version, CFBundleVersion=version,
                CFBundleIconFile="AppIcon.icns", LSMinimumSystemVersion="14.0",
                NSHighResolutionCapable=True, LSApplicationCategoryType="public.app-category.utilities")
    info["NSServices"][0]["NSPortName"] = "translitka"
    with (APP / "Contents/Info.plist").open("wb") as file:
        plistlib.dump(info, file)
    shutil.copy2(BUILD / "translitka", APP / "Contents/MacOS")
    shutil.copy2(BUILD / "AppIcon.icns", RES)
    shutil.copy2(ROOT / "NOTICE.md", RES)
    copy_runtime()
    print("Signing embedded Python and native libraries…", flush=True)
    for path in RUNTIME.rglob("*"):
        if path.is_symlink():
            raise RuntimeError(f"Unexpected link in bundle: {path}")
        if path.is_file() and (path.suffix in (".dylib", ".so") or os.access(path, os.X_OK)):
            with path.open("rb") as file:
                if file.read(4) in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf"):
                    sign(path)
    sign(APP)
    subprocess.run(["codesign", "--verify", "--deep", "--strict", APP], check=True)
    print(f"Built {APP} ({version})")


if __name__ == "__main__":
    main()
