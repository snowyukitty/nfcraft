#!/usr/bin/env bash
# Compile the iPhone app and walk through it. Needs a Mac with Xcode; the
# ios-app job in CI is one.
#
#   ios/tools/app.sh device   compile for a real iPhone, unsigned
#   ios/tools/app.sh walk     build once, then every visit in the Simulator:
#                             three languages, large text, a small iPhone.
#                             Names pick some: walk en ja zh large small
#
# Each walk writes to its own new folder under ios/build. The pictures show the
# screens with a pretend card, so they are engineering evidence and never store
# screenshots.
set -euo pipefail
cd "$(dirname "$0")/.."
build="$PWD/build"
mkdir -p "$build"
xcodebuild -version

common=(-project nfcraft.xcodeproj -scheme nfcraft -derivedDataPath "$build/derived" COMPILER_INDEX_STORE_ENABLE=NO)

# Keeps the whole log, shows what matters, and still fails when Xcode does.
quietly() {
    local log="$1" status=0; shift
    "$@" >"$log" 2>&1 || status=$?
    grep -E "error:|warning: |BUILD|AUDIT|Test Case.*(passed|failed)|Executed" "$log" | sort -u || true
    return "$status"
}

case "${1:-}" in
device)
    quietly "$build/device.log" xcodebuild "${common[@]}" -configuration Release \
        -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
    app="$build/derived/Build/Products/Release-iphoneos/nfcraft.app"
    # What a phone would get, and that nothing pretend is in it.
    (cd "$app" && find . -type f | sort)
    strings "$app/nfcraft" >"$build/strings.txt"
    if grep -iE "rehears|pretend|NFCRAFT_CARD" "$build/strings.txt"; then
        echo "FAIL: the release build contains the pretend reader." >&2
        exit 1
    fi
    otool -L "$app/nfcraft" >"$build/libraries.txt"
    grep -q CoreNFC.framework "$build/libraries.txt"
    echo "PASS: compiles for iPhone, with Core NFC and without the pretend reader."
    ;;
walk)
    out="$build/walk-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$out/pictures"
    list="$(xcrun simctl list devices available)"
    pick() { grep -E "^ +$1 \(" <<<"$list" | tail -1 | grep -oE '[0-9A-F-]{36}' | head -1 || true; }
    big="$(pick 'iPhone 17 Pro')"
    [ -n "$big" ] || big="$(pick 'iPhone 1[5-9][^(]*')"
    small="$(pick 'iPhone SE[^(]*')"
    if [ -z "$small" ]; then
        small="$(xcrun simctl create small com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation || true)"
    fi
    echo "Simulators: ${big:?no iPhone simulator} ${small:-none}"
    quietly "$out/build.log" xcodebuild "${common[@]}" -destination "id=$big" build-for-testing
    export TEST_RUNNER_NFCRAFT_WORDS="$PWD/App"
    failed=0
    shift
    wanted=" ${*:-en ja zh large small} "
    walk() { # name, simulator, language, text size or "", then xcodebuild arguments
        local name="$1" device="$2" language="$3" text="$4"
        shift 4
        [[ "$wanted" == *" $name "* ]] || return 0
        echo "== $name"
        export TEST_RUNNER_NFCRAFT_LANGUAGE="$language"
        if [ -n "$text" ]; then export TEST_RUNNER_NFCRAFT_TEXT="$text"; else unset TEST_RUNNER_NFCRAFT_TEXT; fi
        quietly "$out/$name.log" xcodebuild "${common[@]}" -destination "id=$device" \
            -resultBundlePath "$out/$name.xcresult" "$@" test-without-building || failed=1
        mkdir -p "$out/raw/$name"
        xcrun xcresulttool export attachments --path "$out/$name.xcresult" --output-path "$out/raw/$name" >/dev/null || true
        python3 tools/pictures.py "$out/raw/$name" "$out/pictures" "$name" || true
    }
    plain="-skip-testing:nfcraftUITests/FlowTests/testGallery"
    walk en "$big" en ""
    walk ja "$big" ja "" "$plain"
    walk zh "$big" zh-Hant "" "$plain"
    walk large "$big" zh-Hant UICTContentSizeCategoryAccessibilityL "$plain"
    [ -z "$small" ] || walk small "$small" en "" "$plain"
    exit "$failed"
    ;;
*)
    echo "usage: ios/tools/app.sh device|walk [name...]" >&2
    exit 2
    ;;
esac
