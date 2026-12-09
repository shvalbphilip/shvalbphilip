#!/bin/bash
# Runs unit tests, then UI tests, on the booted simulator ($UDID). Leaves logs, statuses and screenshots in out/.
set -o pipefail
mkdir -p out/shots
common=(-project Rega.xcodeproj -scheme Rega -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath dd -parallel-testing-enabled NO)
brief() { grep -v CoreData | grep -E "Test Case .*(passed|failed|skipped)|error:|XCTAssert|Executed|\*\* TEST|Fatal error|crashed" | head -300 || true; }
status() { grep -q "TEST EXECUTE SUCCEEDED\|TEST SUCCEEDED" "out/$1.log" && echo pass > "out/$1.status" || echo fail > "out/$1.status"; }

xcodebuild test-without-building "${common[@]}" -only-testing:RegaTests \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 60 2>&1 | tee out/unit.log | brief
status unit

# The share extension must be embedded in the app.
X="dd/Build/Products/Debug-iphonesimulator/Rega.app/PlugIns/RegaShare.appex"
if [ -d "$X" ]; then
  echo "embedded: $(/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPointIdentifier' "$X/Info.plist"), bundle id $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$X/Info.plist")" > out/share-extension.txt
  # Simulator builds carry entitlements in the binary's __entitlements section rather than in the signature.
  for B in "$X/RegaShare" "dd/Build/Products/Debug-iphonesimulator/Rega.app/Rega" "dd/Build/Products/Debug-iphonesimulator/Rega.app/Rega.debug.dylib"; do
    [ -f "$B" ] && echo "$(basename "$B"): app group in binary entitlements: $(strings -a "$B" | grep -c 'group.app.rega.Rega')" >> out/share-extension.txt
  done
  codesign -d --entitlements - "$X" 2>&1 | grep -E "application-groups|group\.app" >> out/share-extension.txt || true
else
  echo "MISSING: RegaShare.appex is not embedded" > out/share-extension.txt
fi
cat out/share-extension.txt

# UI flows. A failed flow is retried (hosted simulators drop taps); every attempt stays in the log.
xcodebuild test-without-building "${common[@]}" -only-testing:RegaUITests -skip-testing:RegaUITests/DemoTour -resultBundlePath out.xcresult \
  -retry-tests-on-failure -test-iterations 2 \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 240 -maximum-test-execution-time-allowance 360 \
  2>&1 | tee out/ui.log | brief
status ui
mkdir -p shots_raw
xcrun xcresulttool export attachments --path out.xcresult --output-path shots_raw || true
python3 ci/collect.py shots_raw out/shots || true
ls out/shots | tr '\n' ' '

# Demo video: record the simulator while the paced tour runs. Informational only; never affects the verdict.
which ffmpeg >/dev/null || brew install ffmpeg >/dev/null 2>&1 || true
xcrun simctl io "$UDID" recordVideo --codec h264 --force demo_raw.mov & REC=$!
sleep 3
xcodebuild test-without-building "${common[@]}" -only-testing:RegaUITests/DemoTour 2>&1 | tee out/demo.log | brief
kill -INT $REC; wait $REC || true
ffmpeg -loglevel error -y -i demo_raw.mov -vf "scale=590:-2" -r 30 -c:v libx264 -pix_fmt yuv420p -crf 27 -preset veryfast -an -movflags +faststart out/demo.mp4 || true
ls -la out/demo.mp4 || true

cp -R Rega.xcodeproj out/Rega.xcodeproj
{ xcodebuild -version; echo "Simulator: ${SIMDESC:-unknown}"; } > out/toolchain.txt
echo "unit: $(cat out/unit.status)  ui: $(cat out/ui.status)"
