#!/bin/bash
# Runs one slice of the test plan on the booted simulator ($UDID) and leaves its results in out/.
# usage: ci/run_part.sh unit | ui-a | ui-b | demo
set -o pipefail
PART="$1"
mkdir -p out
common=(-project Tipa.xcodeproj -scheme Tipa -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath dd -parallel-testing-enabled NO)
brief() { grep -v CoreData | grep -E "Test Case .*(started|passed|failed|skipped)|skipped|error:|XCTAssert|Executed|\*\* TEST|Restarting after|exceeded|Fatal error|crashed" | head -400 || true; }
ok() { grep -q "TEST EXECUTE SUCCEEDED\|TEST SUCCEEDED" "out/$PART.log" && echo pass > "out/$PART.status" || echo fail > "out/$PART.status"; }

case "$PART" in
  unit)
    # TEST_RUNNER_-prefixed variables reach the test process without the prefix: the widget render test writes its images there.
    mkdir -p out/widget
    TEST_RUNNER_GLANCE_OUT="$PWD/out/widget" xcodebuild test-without-building "${common[@]}" -only-testing:TipaTests \
      -test-timeouts-enabled YES -default-test-execution-time-allowance 60 -maximum-test-execution-time-allowance 90 \
      2>&1 | tee "out/$PART.log" | brief
    ok
    # StoreKit Test is reported broken from the xcodebuild CLI on iOS 26.3+ simulators. If the runner also
    # has an older iOS 26 runtime, run the purchase test there and record the outcome separately.
    xcrun simctl list runtimes | tee out/runtimes.txt
    xcrun simctl list devices available -j > devices_all.json
    OLD=$(python3 - <<'PY'
import json, re
best = None
for rt, items in json.load(open("devices_all.json"))["devices"].items():
    m = re.search(r"iOS-(\d+)-(\d+)", rt)
    if not m: continue
    v = (int(m.group(1)), int(m.group(2)))
    if not ((26, 0) <= v <= (26, 2)): continue
    for d in items:
        if d["name"].startswith("iPhone") and (best is None or v > best[0]):
            best = (v, d["udid"], "%s iOS %d.%d" % (d["name"], v[0], v[1]))
if best: print(best[1], best[2].replace(" ", "_"))
PY
)
    if [ -n "$OLD" ]; then
      read -r OUDID ODESC <<< "$OLD"
      xcrun simctl boot "$OUDID" || true; xcrun simctl bootstatus "$OUDID" -b
      xcodebuild test-without-building -project Tipa.xcodeproj -scheme Tipa -destination "platform=iOS Simulator,id=$OUDID" \
        -derivedDataPath dd -parallel-testing-enabled NO -only-testing:TipaTests/StoreTests 2>&1 | tee out/storekit.log | brief
      { echo "StoreKit purchase test on $ODESC:"; grep -E "Test Case .*StoreTests.*(passed|failed|skipped)|skipped -|error:" out/storekit.log | grep -v CoreData | head -5; } > out/storekit.txt
    else
      echo "StoreKit purchase test: no iOS 26.0-26.2 simulator runtime on this runner; not run on an older runtime." > out/storekit.txt
    fi
    cat out/storekit.txt
    # Security check: the release binary must not contain the debug-only test hooks (forced Pro, throwaway store, fixed clock).
    xcodebuild build -project Tipa.xcodeproj -scheme Tipa -configuration Release -destination 'generic/platform=iOS Simulator' \
      -derivedDataPath ddrel CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E "error:|\*\* BUILD" | head -20
    APP=ddrel/Build/Products/Release-iphonesimulator/Tipa.app
    { echo "Release build scan for debug-only hooks ($(ls "$APP" 2>/dev/null | wc -l | tr -d ' ') files in bundle):"
      if [ ! -d "$APP" ]; then echo "  RELEASE BUILD FAILED - not checked"; echo fail > "out/$PART.status"
      else
        HITS=$(grep -rlaE -- "-seedDemo|-fixedNow|-uiTest|Developer: unlock Pro" "$APP" || true)
        if [ -n "$HITS" ]; then echo "  FOUND in: $HITS"; echo fail > "out/$PART.status"; else echo "  none found: -uiTest, -seedDemo, -fixedNow, 'Developer: unlock Pro' are absent"; fi
        echo "  control (string that must be present): $(grep -rlaE "app.tipa.pro.lifetime" "$APP" | wc -l | tr -d ' ') file(s) contain the product id"
      fi; } > out/release-hooks.txt
    cat out/release-hooks.txt
    # The widget must be built into the app, in debug and in release.
    { echo "Widget extension:"
      for cfg in dd/Build/Products/Debug-iphonesimulator ddrel/Build/Products/Release-iphonesimulator; do
        X="$cfg/Tipa.app/PlugIns/TipaWidgets.appex"
        if [ -d "$X" ]; then echo "  embedded in $(basename "$cfg"): $(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPointIdentifier' "$X/Info.plist" 2>/dev/null), bundle id $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$X/Info.plist" 2>/dev/null)"
        else echo "  MISSING from $(basename "$cfg")"; echo fail > "out/$PART.status"; fi
      done
      echo "  rendered layouts: $(ls out/widget 2>/dev/null | tr '\n' ' ')"; } > out/widget.txt
    cat out/widget.txt
    cp -R Tipa.xcodeproj out/Tipa.xcodeproj
    xcodebuild -version > out/toolchain.txt; echo "Simulator: ${SIMDESC:-unknown}" >> out/toolchain.txt
    ;;
  ui-a|ui-b)
    # Split the flow tests in two by alternating order, so both halves take about as long.
    R=1; [ "$PART" = "ui-b" ] && R=0
    args=()
    for n in $(grep -ho "func test[A-Za-z0-9]*" TipaUITests/SmokeUITests.swift | sed 's/func //' | sort | awk -v r=$R 'NR%2==r'); do
      args+=("-only-testing:TipaUITests/FlowUITests/$n")
    done
    # The hosted simulator sometimes fails to launch the app or drops a tap. A failed flow is retried (up to 3 runs);
    # the log keeps every failed attempt, so retries stay visible in evidence/test-summary.txt.
    xcodebuild test-without-building "${common[@]}" "${args[@]}" -resultBundlePath out.xcresult \
      -retry-tests-on-failure -test-iterations 3 \
      -test-timeouts-enabled YES -default-test-execution-time-allowance 300 -maximum-test-execution-time-allowance 400 \
      2>&1 | tee "out/$PART.log" | brief
    ok
    mkdir -p shots_raw out/shots
    xcrun xcresulttool export attachments --path out.xcresult --output-path shots_raw || true
    python3 ci/collect.py shots_raw out/shots || true
    ls out/shots | tr '\n' ' '
    ;;
  demo)
    which ffmpeg >/dev/null || brew install ffmpeg >/dev/null 2>&1 || true
    xcrun simctl io "$UDID" recordVideo --codec h264 --force demo_raw.mov & REC=$!
    sleep 3
    xcodebuild test-without-building "${common[@]}" -only-testing:TipaUITests/DemoTour 2>&1 | tee "out/$PART.log" | brief
    ok
    kill -INT $REC; wait $REC || true
    mkdir -p out/motion
    ffmpeg -loglevel error -y -i demo_raw.mov -vf "mpdecimate=hi=400:lo=200:frac=0.6,setpts=N/30/TB,scale=480:-2" -r 30 \
      -c:v libx264 -pix_fmt yuv420p -crf 30 -preset veryfast -an -movflags +faststart out/demo.mp4 || true
    ffmpeg -loglevel error -y -i demo_raw.mov -vf "fps=5,scale=150:-1,tile=10x4" -q:v 6 out/motion/sheet-%02d.jpg || true
    ls -la out/demo.mp4 out/motion | head -30 || true
    # Reduce Motion: with the system setting on the drop must hold still; with it off it must move.
    # Two screenshots two seconds apart, compared over the drop area only (the status bar clock may tick).
    rm_probe() {  # $1 = YES|NO
      xcrun simctl terminate "$UDID" app.tipa.Tipa >/dev/null 2>&1 || true
      xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility ReduceMotionEnabled -bool "$1"
      xcrun simctl launch "$UDID" app.tipa.Tipa -uiTest -fixedNow 2026-12-10T18:30 -seedDemo -pro >/dev/null
      sleep 10
      xcrun simctl io "$UDID" screenshot "rm_$1_a.png" >/dev/null 2>&1; sleep 2
      xcrun simctl io "$UDID" screenshot "rm_$1_b.png" >/dev/null 2>&1
      ffmpeg -hide_banner -i "rm_$1_a.png" -i "rm_$1_b.png" \
        -lavfi "[0]crop=iw:ih*0.36:0:ih*0.2[a];[1]crop=iw:ih*0.36:0:ih*0.2[b];[a][b]psnr" -f null - 2>&1 | grep -o "average:[a-z0-9.]*" | tail -1
    }
    { echo "Reduce Motion probe (PSNR between two frames of the drop, 2 s apart; 'inf' = identical frames):"
      echo "  Reduce Motion ON : $(rm_probe YES)"
      echo "  Reduce Motion OFF: $(rm_probe NO)"; } > out/reduce-motion.txt || true
    ffmpeg -loglevel error -y -i rm_YES_a.png -vf scale=644:-2 -q:v 4 out/reduce-motion-on.jpg || true
    cat out/reduce-motion.txt
    # Apple's accessibility audit over the main screens. Findings are recorded, not enforced.
    xcrun simctl terminate "$UDID" app.tipa.Tipa >/dev/null 2>&1 || true
    xcodebuild test-without-building "${common[@]}" -only-testing:TipaUITests/AuditUITests \
      -test-timeouts-enabled YES -default-test-execution-time-allowance 420 -maximum-test-execution-time-allowance 480 > out/audit.log 2>&1 || true
    { echo "Accessibility audit (XCUIApplication.performAccessibilityAudit): screen | check | element | finding"
      grep -ho "A11Y|.*" out/audit.log | sed 's/^A11Y|//' | awk '!seen[$0]++' | head -200
      grep -q "A11Y|" out/audit.log || echo "  no audit output was captured"; } > out/a11y-audit.txt
    cat out/a11y-audit.txt | head -80
    ;;
esac
cat "out/$PART.status"
[ "$(cat "out/$PART.status")" = "pass" ]
