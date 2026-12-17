"""Console entry point for ``pip install claudepet`` (Windows only).

Delegates to the bundled ``bin/claudepet.ps1`` so npm, pip, Release and the
Claude Code plugin all share one launcher implementation.
"""
import os
import subprocess
import sys
from pathlib import Path


def main() -> int:
    if os.name != "nt":
        print("[claudepet] ClaudePet only supports Windows 10/11.", file=sys.stderr)
        return 1
    pkg_dir = Path(__file__).resolve().parent
    script = pkg_dir / "bin" / "claudepet.ps1"
    if not script.exists():
        print(f"[claudepet] launcher missing: {script}", file=sys.stderr)
        return 1
    try:
        return subprocess.call(
            [
                "powershell.exe",
                "-NoProfile",
                "-ExecutionPolicy",
                "Bypass",
                "-File",
                str(script),
                *sys.argv[1:],
            ]
        )
    except FileNotFoundError:
        print("[claudepet] powershell.exe not found.", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
