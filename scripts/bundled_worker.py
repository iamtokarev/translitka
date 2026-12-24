"""Entry point executed with the bundled interpreter in isolated mode."""
import sys
from pathlib import Path

resources = Path(__file__).resolve().parent
if not sys.flags.isolated or Path(sys.prefix).resolve() != resources / "python":
    raise RuntimeError("Bundled interpreter required")
sys.path.insert(0, str(resources))

from engine.worker import serve

serve()
