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
    xcodebuild test-without-building "${common[@]}" -only-testing:TipaTests \
      -test-timeouts-enabled YES -default-test-execution-time-allowance 60 -maximum-test-execution-time-allowance 90 \
      2>&1 | tee "out/$PART.log" | brief
    ok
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
    xcodebuild test-without-building "${common[@]}" "${args[@]}" -resultBundlePath out.xcresult \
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
    ;;
esac
cat "out/$PART.status"
[ "$(cat "out/$PART.status")" = "pass" ]
