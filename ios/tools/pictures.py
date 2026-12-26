"""Name and shrink exported test attachments: pictures.py EXPORTED OUT PREFIX (macOS)"""
import json
import re
import subprocess
import sys
from pathlib import Path

source, out, prefix = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
for test in json.loads((source / "manifest.json").read_text()):
    name = re.search(r"test(\w+)", test["testIdentifier"])[1]
    for item in test["attachments"]:
        kept = re.match(r"(\d\d-[\w-]+?)_\d+_", item["suggestedHumanReadableName"])
        if kept:
            subprocess.run(["sips", "-Z", "1400", "-s", "format", "jpeg", source / item["exportedFileName"],
                            "--out", out / f"{prefix}-{name}-{kept[1]}.jpg"], check=True, stdout=subprocess.DEVNULL)
