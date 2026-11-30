#!/bin/bash
# Records the scripted demo (DEMO_MODE=1) from the iOS Simulator.
U="$1"; TOKEN_FILE="$2"; OUT=demo/raw.mp4
xcrun simctl install "$U" build/Build/Products/Debug-iphonesimulator/PaperworkDecoder.app
xcrun simctl terminate "$U" dev.paperworkdecoder.app 2>/dev/null
xcrun simctl status_bar "$U" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularMode active --cellularBars 4
sleep 1
xcrun simctl io "$U" recordVideo --codec=h264 --force "$OUT" > demo/record.log 2>&1 &
REC=$!
sleep 2
python3 -c "import time;print(time.time())" > demo/rec_start.txt
SIMCTL_CHILD_DEMO_MODE=1 SIMCTL_CHILD_FIRAAppCheckDebugToken=$(cat "$TOKEN_FILE") xcrun simctl launch "$U" dev.paperworkdecoder.app
for i in $(seq 1 75); do
  sleep 3
  xcrun simctl spawn "$U" log show --last 4m --info --predicate 'subsystem == "dev.paperworkdecoder"' --style compact 2>/dev/null | awk -v t0="$(cat demo/rec_start.txt)" '/DEMO end/ { if ($NF > t0) found=1 } END { exit !found }' && break
done
sleep 1
kill -INT $REC; wait $REC
xcrun simctl spawn "$U" log show --last 5m --info --predicate 'subsystem == "dev.paperworkdecoder"' --style compact 2>/dev/null | grep -E "DEMO|error|Grounded" | sed -E 's/^.*\] //' | awk -v t0="$(cat demo/rec_start.txt)" '!/^DEMO/ || $NF > t0' > demo/markers.txt
cat demo/markers.txt; ls -la "$OUT"
