"""Build the iPhone app's words from the Android ones and ios/copy.json.

One wording, two phones: a line changed in strings.xml reaches both, and only
what really differs on iPhone is written twice.

    python ios/tools/strings.py            write the .strings files
    python ios/tools/strings.py --check    fail if they are out of date, or if
                                           the app uses a word that is missing
"""
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RES = ROOT / "android/app/src/main/res"
APP = ROOT / "ios/App"
LANGUAGES = {"en": "values", "ja": "values-ja", "zh-Hant": "values-zh-rTW"}
PLIST = {"NFCReaderUsageDescription"}
KEY = re.compile(r'words\(\s*"([a-z0-9_]+)"')


def android(folder):
    found = {}
    for item in ET.parse(RES / folder / "strings.xml").getroot().iter("string"):
        text = item.text or ""
        text = re.sub(r"\\(['\"\\nt@?])", lambda m: {"n": "\n", "t": "\t"}.get(m[1], m[1]), text)
        text = re.sub(r"</?b>", "**", text).replace("<br>", "\n")
        found[item.get("name")] = text
    return found


def apple(text):
    """Java's %1$s and %1$d, as Foundation reads them."""
    return re.sub(r"%(\d)\$([sd])", lambda m: f"%{m[1]}${'@' if m[2] == 's' else 'ld'}", text)


def quoted(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def placeholders(text):
    return sorted(re.findall(r"%\d\$(?:@|ld)", text))


def used_keys():
    code = "\n".join(p.read_text(encoding="utf-8") for p in sorted(APP.glob("*.swift")))
    # Keys also reach words() through variables, so any literal that names one counts.
    return set(KEY.findall(code)), set(re.findall(r'"([a-z0-9_]+)"', code)), code


def scene_keys(names, code):
    block = code.split("private func key(_ scene: Scene) -> String {", 1)[1].split("\n    }\n", 1)[0]
    raw = re.search(r"case (.checking.*?): return scene.rawValue", block, re.S)[1]
    stems = set(re.findall(r'return "(\w+)"', block)) | set(re.findall(r"\.(\w+)", raw))
    return {stem + "_title" for stem in stems} | {stem + "_detail" for stem in stems}


def main():
    base = android("values")
    copy = {k: v for k, v in json.loads((ROOT / "ios/copy.json").read_text(encoding="utf-8")).items() if k[0] != "_"}
    known = set(base) | set(copy)
    asked, literals, code = used_keys()
    scenes = scene_keys(known, code)
    # Scenes that share a title.
    aliases = {"checking_title": "hold_title", "writing_title": "hold_title", "proving_title": "hold_title",
               "moved_reading_title": "moved_title", "aside_changed_title": "aside_title"}
    guide = {f"guide_{n}_{part}" for n in (1, 2, 3) for part in ("title", "body")}
    needed = asked | (literals & known) | scenes | guide
    needed.discard("read_link_detail")  # The card's own host is the message.
    missing = {k for k in needed if k not in known and k not in aliases}
    if missing:
        sys.exit("No words for: " + ", ".join(sorted(missing)))
    unused = set(copy) - needed - PLIST
    if unused:
        sys.exit("Nothing in the app uses: " + ", ".join(sorted(unused)))

    stale, shapes = [], {}
    for language, folder in LANGUAGES.items():
        local = {**base, **android(folder), **{k: v[language] for k, v in copy.items()}}
        for name, keys in (("Localizable", needed), ("InfoPlist", PLIST)):
            lines = ["/* Built by ios/tools/strings.py. Change strings.xml or ios/copy.json instead. */"]
            for key in sorted(keys):
                text = apple(local[aliases.get(key, key)])
                if shapes.setdefault(key, placeholders(text)) != placeholders(text):
                    sys.exit(f"{key} takes different values in {language}")
                lines.append(f"{quoted(key)} = {quoted(text)};")
            path = APP / f"{language}.lproj" / f"{name}.strings"
            built = "\n".join(lines) + "\n"
            if "--check" in sys.argv:
                if not path.exists() or path.read_text(encoding="utf-8") != built:
                    stale.append(path.relative_to(ROOT).as_posix())
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(built, encoding="utf-8", newline="\n")
    if stale:
        sys.exit("Out of date, run ios/tools/strings.py: " + ", ".join(stale))
    print(f"{len(needed)} lines in {len(LANGUAGES)} languages")


if __name__ == "__main__":
    main()
