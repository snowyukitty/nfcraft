"""Check store listing lengths and that every locale is complete. Uploads nothing."""
from pathlib import Path
import re
import sys

LIMITS = {"Title": 30, "Short description": 80, "Full description": 4000, "Release notes": 500}


def main() -> int:
    text = (Path(__file__).resolve().parents[1] / "store/listing.md").read_text(encoding="utf-8")
    failed = False
    locales = re.split(r"^## ", text, flags=re.M)[1:]
    for block in locales:
        locale = block.split("\n", 1)[0].strip()
        fields = dict(re.findall(r"^### (.+?)\n(.*?)(?=^### |\Z)", block, flags=re.M | re.S))
        for name, limit in LIMITS.items():
            length = len(fields.get(name, "").strip())
            ok = 0 < length <= limit
            failed |= not ok
            print(f"{'PASS' if ok else 'FAIL'} {locale:6} {name:18} {length}/{limit}")
    return 1 if failed or len(locales) != 3 else 0


if __name__ == "__main__":
    sys.exit(main())
