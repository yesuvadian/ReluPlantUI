#!/usr/bin/env bash
# Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
# Runs every test of a chunk and builds its Word report: test_reports/<chunk-id>.docx
# Usage: tool/test_report/run_chunk.sh <chunk-id>   (tool/test_report/chunks/<chunk-id>.json describes the chunk)
# Needs the API running on 127.0.0.1:8010; the dev password is read from the API's .env and never printed.
set -u
ID=${1:?chunk id}
UI=$(cd "$(dirname "$0")/../.." && pwd)
WIN_UI=$(wslpath -w "$UI")
OUT="$UI/test_reports/$ID"; rm -rf "$OUT"; mkdir -p "$OUT/shots"
# Optional simulator plant (iot-simulator run --no-archive): its org admin feeds the populated-dashboard live tests.
# The credentials stay in the simulator's own files and are passed as defines; they are never printed or written to a report.
SIM_ARGS=""
SIM_DIR="${SIM_DIR:-/mnt/c/Users/VikaashPU/sim_run}"
if [ -f "$SIM_DIR/simulator-state.json" ] && [ -f "$SIM_DIR/simulator-secrets.json" ]; then
  SIM_EMAIL=$(python3 -c "import json,sys;print(json.load(open(sys.argv[1]))['org_admin_email'])" "$SIM_DIR/simulator-state.json")
  SIM_PW=$(python3 -c "import json,sys;print(json.load(open(sys.argv[1]))['org_admin_password'])" "$SIM_DIR/simulator-secrets.json")
  SIM_ARGS="--dart-define=SIM_EMAIL=$SIM_EMAIL --dart-define=SIM_PASSWORD=$SIM_PW"
fi
PW=$(grep '^DEV_USER_PASSWORD' "$UI/../ReluPlantAPI/.env" | cut -d= -f2 | tr -d '\r')
SHOTS="$WIN_UI\\test_reports\\$ID\\shots"
flutter_win() { powershell.exe -NoProfile -c "cd '$WIN_UI'; & C:\\flutter\\bin\\flutter.bat $1" 2>&1 | tr -d '\r'; }

flutter_win "analyze" > "$OUT/analyze.txt"
# Golden images are the visual evidence of the widget tests (Word section: unit and widget tests).
for g in "$UI"/test/widget/goldens/*.png; do [ -e "$g" ] && cp "$g" "$OUT/shots/unit-golden-$(basename "$g")"; done
flutter_win "test test --reporter json" > "$OUT/unit.json"
: > "$OUT/mock.json"; : > "$OUT/live.json"
for f in "$UI"/integration_test/*_mock_test.dart; do
  [ -e "$f" ] && flutter_win "test integration_test/$(basename "$f") -d windows --reporter json --dart-define=SHOT_DIR=$SHOTS" >> "$OUT/mock.json"
done
for f in "$UI"/integration_test/*_live_test.dart; do
  [ -e "$f" ] && flutter_win "test integration_test/$(basename "$f") -d windows --reporter json --dart-define=LIVE_PASSWORD=$PW $SIM_ARGS --dart-define=SHOT_DIR=$SHOTS" >> "$OUT/live.json"
done
python3 "$UI/tool/test_report/make_report.py" "$UI/tool/test_report/chunks/$ID.json" "$OUT" "$UI/test_reports/$ID.docx"
