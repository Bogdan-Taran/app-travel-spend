"""Regenerate platform icons from the user-provided TravelSpend artwork."""
from pathlib import Path
import subprocess
subprocess.run(['dart', 'run', 'flutter_launcher_icons'], cwd=Path(__file__).resolve().parents[1], check=True)
