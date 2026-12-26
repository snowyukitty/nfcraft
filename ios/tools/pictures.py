"""Give exported test attachments readable names: pictures.py EXPORTED OUT PREFIX"""
import json
import re
import shutil
import sys
from pathlib import Path

source, out, prefix = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
for test in json.loads((source / "manifest.json").read_text()):
    name = re.search(r"test(\w+)", test["testIdentifier"])[1]
    for item in test["attachments"]:
        kept = re.match(r"(\d\d-[\w-]+?)_\d+_", item["suggestedHumanReadableName"])
        if kept:
            shutil.copy(source / item["exportedFileName"], out / f"{prefix}-{name}-{kept[1]}.png")
