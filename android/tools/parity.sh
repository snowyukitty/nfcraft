#!/usr/bin/env bash
# Prove the Android encoder and nfcraft/ndef.py produce the same bytes, and
# that the pruned write plan still ends at those bytes.
#
# Ndef.java has no Android dependencies, so it compiles and runs on a desktop
# JVM. Both sides print area bytes, the page-by-page write plan, the strict
# decode round trip, emptiness and the occupied-region guard for the same
# inputs; any divergence shows up as a diff. PlanTest then checks the pruning
# that decides which of those pages actually travel over the radio.
#
# Usage: tools/parity.sh   (from the Android app directory)
#
# JAVA_HOME selects the JDK, PYTHON the interpreter, and NFCRAFT_ROOT the
# checkout holding nfcraft/ndef.py. Each is discovered when not set.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/.." && pwd)"
nfcraft="${NFCRAFT_ROOT:-$(cd "$root/.." && pwd)}"
[ -f "$nfcraft/nfcraft/ndef.py" ] || nfcraft="$(cd "$root/../.." && pwd)"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT

if [ -n "${JAVA_HOME:-}" ]; then
    javac="$JAVA_HOME/bin/javac"
    java="$JAVA_HOME/bin/java"
else
    javac="javac"
    java="java"
fi

python="${PYTHON:-$nfcraft/.venv/Scripts/python.exe}"
[ -x "$python" ] || python="${PYTHON:-python}"

if [ ! -f "$nfcraft/nfcraft/ndef.py" ]; then
    echo "Cannot find nfcraft/ndef.py. Set NFCRAFT_ROOT to the checkout holding it." >&2
    exit 2
fi

mkdir -p "$out/src/app/nfcraft"
cp "$root/app/src/main/java/app/nfcraft/Ndef.java" "$out/src/app/nfcraft/"
cp "$here/app/nfcraft/Harness.java" "$out/src/app/nfcraft/"
cp "$here/app/nfcraft/PlanTest.java" "$out/src/app/nfcraft/"
cp "$root/app/src/main/java/app/nfcraft/Tag21x.java" "$out/src/app/nfcraft/"
cp "$here/app/nfcraft/LinkTest.java" "$out/src/app/nfcraft/"
cp "$root/app/src/main/java/app/nfcraft/RecentUrls.java" "$out/src/app/nfcraft/"
cp "$here/app/nfcraft/HistoryTest.java" "$out/src/app/nfcraft/"
cp "$root/app/src/main/java/app/nfcraft/TagProfile.java" "$out/src/app/nfcraft/"
cp "$here/app/nfcraft/ProfileTest.java" "$out/src/app/nfcraft/"
cp "$root/app/src/main/java/app/nfcraft/CardJob.java" "$out/src/app/nfcraft/"
cp "$here/app/nfcraft/JobTest.java" "$out/src/app/nfcraft/"
cp "$root/app/src/test/java/app/nfcraft/SimCard.java" "$out/src/app/nfcraft/"
mkdir -p "$out/src/android/nfc/tech"
cp "$here/stub/android/nfc/tech/NfcA.java" "$out/src/android/nfc/tech/"

"$javac" -d "$out/classes" -sourcepath "$out/src" \
    "$out/src/android/nfc/tech/NfcA.java" \
    "$out/src/app/nfcraft/Ndef.java" \
    "$out/src/app/nfcraft/TagProfile.java" \
    "$out/src/app/nfcraft/ProfileTest.java" \
    "$out/src/app/nfcraft/Tag21x.java" \
    "$out/src/app/nfcraft/CardJob.java" \
    "$out/src/app/nfcraft/JobTest.java" \
    "$out/src/app/nfcraft/Harness.java" \
    "$out/src/app/nfcraft/PlanTest.java" \
    "$out/src/app/nfcraft/LinkTest.java" \
    "$out/src/app/nfcraft/RecentUrls.java" \
    "$out/src/app/nfcraft/HistoryTest.java"
"$java" -cp "$out/classes" app.nfcraft.Harness > "$out/java.txt"

NFCRAFT_ROOT="$nfcraft" PYTHONIOENCODING=utf-8 "$python" "$here/ref.py" > "$out/python.txt"

if ! diff -u "$out/python.txt" "$out/java.txt"; then
    echo "FAIL: the encoders diverged. Do not write cards until this is resolved." >&2
    exit 1
fi
echo "PASS: the Android encoder matches nfcraft/ndef.py byte for byte."

# The remaining checks do not depend on each other, so they run side by side.
status=0
pids=()
for check in PlanTest LinkTest HistoryTest ProfileTest JobTest; do
    "$java" -cp "$out/classes" "app.nfcraft.$check" > "$out/$check.txt" 2>&1 &
    pids+=("$!:$check")
done
for entry in "${pids[@]}"; do
    wait "${entry%%:*}" || { status=1; echo "FAIL: ${entry##*:}" >&2; }
    cat "$out/${entry##*:}.txt"
done
exit "$status"
