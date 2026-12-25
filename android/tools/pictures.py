"""Run every Android unit test and keep the pictures the app draws while it runs.

The pictures are the real activity and the real drawing code on the JVM, with a
simulated card in place of the radio. They show what the screens look like. They
are not evidence of a write to a physical card.

Usage: python android/tools/pictures.py [--out DIR] [--fresh]
Needs a JDK (21) and an Android SDK with platform 36, found through ANDROID_HOME,
android/local.properties, or adb on PATH.
"""
from __future__ import annotations

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET

ANDROID = Path(__file__).resolve().parents[1]
BUILD = ANDROID / "app/build"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=ANDROID / "pictures")
    parser.add_argument("--fresh", action="store_true",
                        help="build as on a clean machine, with an empty Gradle home in this checkout")
    args = parser.parse_args()
    out = args.out.resolve()
    env = dict(os.environ)
    if args.fresh:
        env["GRADLE_USER_HOME"] = str(ANDROID / ".gradle/fresh-home")
    adb = shutil.which("adb")
    if "ANDROID_HOME" not in env and not (ANDROID / "local.properties").exists():
        if not adb:
            print("No Android SDK found. Set ANDROID_HOME.", file=sys.stderr)
            return 2
        env["ANDROID_HOME"] = str(Path(adb).resolve().parents[1])
    java = Path(env["JAVA_HOME"]) / "bin/java" if env.get("JAVA_HOME") else "java"
    run = subprocess.run(
        [str(java), "-classpath", str(ANDROID / "gradle/wrapper/gradle-wrapper.jar"),
         "org.gradle.wrapper.GradleWrapperMain", ":app:testDebugUnitTest", "--console=plain", "-q",
         *(["--no-daemon"] if args.fresh else [])],
        cwd=ANDROID, env=env)
    if run.returncode:
        print("FAIL: Android unit tests")
        return 1
    tests = failed = 0
    for report in (BUILD / "test-results/testDebugUnitTest").glob("*.xml"):
        suite = ET.parse(report).getroot()
        tests += int(suite.get("tests"))
        failed += sum(int(suite.get(k)) for k in ("failures", "errors", "skipped"))
    out.mkdir(parents=True, exist_ok=True)
    pictures = sorted((BUILD / "reports/visual/flow").glob("*.png")) \
        + sorted((BUILD / "reports/visual/art").glob("*.png"))
    for picture in pictures:
        shutil.copyfile(picture, out / picture.name)
    print(f"{'FAIL' if failed or not pictures else 'PASS'}: {tests} Android tests, "
          f"{failed} not passed, simulated cards only")
    return 1 if failed or not pictures else 0


if __name__ == "__main__":
    sys.exit(main())
