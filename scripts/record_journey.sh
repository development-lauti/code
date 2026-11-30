#!/usr/bin/env bash
# Records one video journey.
#
#   scripts/record_journey.sh kids_mode            # Linux desktop build on Xvfb (default)
#   scripts/record_journey.sh kids_mode --android  # Android emulator instead
#   LAUTI_VIDEO_LANG=de scripts/record_journey.sh kids_mode   # app in German
#
# Runs integration_test/video/<journey>_journey_test.dart and records the
# screen while the test drives the app (the test prints @@REC once the app
# shows, and all marks as one @@MARKS line at the end). Writes
#   video/recordings/<journey>/<lang>/clip.mp4    (30 fps, H.264)
#   video/recordings/<journey>/<lang>/marks.json  (mark times in seconds from clip start)
#
# Linux: runs off-screen on Xvfb (apt install xvfb) with its own data folder,
# so the developer's database and preferences stay untouched.
# Android: emulator only. A test build on a real phone with the release app
# installed would force an uninstall and lose its data. See docs/VIDEOS.md.
set -euo pipefail

journey=${1:?usage: scripts/record_journey.sh <journey> [--android]}
target=${2:-linux}
root=$(cd "$(dirname "$0")/.." && pwd)
test_file="integration_test/video/${journey}_journey_test.dart"
out="$root/video/recordings/$journey/${LAUTI_VIDEO_LANG:-en}"

cd "$root"
[[ -f $test_file ]] || { echo "No such journey: $test_file" >&2; exit 1; }
mkdir -p "$out"
tmp=$(mktemp -d)
cleanup_steps=("rm -rf '$tmp'")
cleanup() { for ((i = ${#cleanup_steps[@]} - 1; i >= 0; i--)); do eval "${cleanup_steps[i]}" || true; done; }
trap cleanup EXIT

# Runs the journey test; calls start_recording on @@REC, saves @@MARKS.
run_journey() {
  set +e
  "$@" --reporter expanded --dart-define=VIDEO_LANG="${LAUTI_VIDEO_LANG:-en}" 2>&1 | while IFS= read -r line; do
    echo "$line"
    if [[ $line == *"@@REC"* ]]; then start_recording; fi
    if [[ $line == *"@@MARKS "* ]]; then
      echo "${line#*@@MARKS }" | tr -d '\r ' | base64 -d >"$tmp/marks.jsonl"
    fi
  done
  local status=${PIPESTATUS[0]}
  set -e
  return "$status"
}

# ---------------------------------------------------------------- Linux ----
record_linux() {
  command -v Xvfb >/dev/null || { echo "Xvfb missing: sudo apt install xvfb" >&2; exit 1; }
  # Phone-like logical size at 2x, so the clip is 824x1830.
  local logical=412x915 scale=2
  local w=$((${logical%x*} * scale)) h=$((${logical#*x} * scale))
  local display=:${LAUTI_XVFB_DISPLAY:-77}

  Xvfb "$display" -screen 0 "$((w + 16))x$((h + 16))x24" -nolisten tcp >"$tmp/xvfb.log" 2>&1 &
  local xvfb_pid=$!
  cleanup_steps+=("kill $xvfb_pid")
  sleep 1

  start_recording() {
    date +%s%3N >"$tmp/rec_start"
    ffmpeg -loglevel error -y -f x11grab -draw_mouse 0 -framerate 30 \
      -video_size "${w}x${h}" -i "$display.0+0,0" \
      -c:v libx264 -preset ultrafast -qp 0 "$tmp/raw.mkv" &
    echo $! >"$tmp/rec_pid"
  }

  mkdir -p "$tmp/data"
  local status=0
  DISPLAY=$display GDK_SCALE=$scale GDK_BACKEND=x11 \
    XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/data/config" \
    XDG_CACHE_HOME="$tmp/data/cache" \
    LAUTI_VIDEO=1 LAUTI_WINDOW_SIZE=$logical \
    run_journey dbus-run-session -- flutter test "$test_file" -d linux || status=$?

  if [[ -f $tmp/rec_pid ]]; then
    kill -INT "$(cat "$tmp/rec_pid")" 2>/dev/null || true
    sleep 1
  fi
  return "$status"
}

# -------------------------------------------------------------- Android ----
record_android() {
  local avd=${LAUTI_AVD:-Medium_Phone_API_35}
  local sdk=${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/Android/Sdk}}
  local pkg=com.limonaturan.lauti
  serial=$(adb devices | awk '/^emulator-[0-9]+\tdevice$/ {print $1; exit}')
  if [[ -z $serial ]]; then
    echo "Booting emulator $avd ..."
    # -no-audio: the video gets its own soundtrack; keep the host quiet.
    nohup "$sdk/emulator/emulator" -avd "$avd" -no-audio -no-boot-anim \
      -no-snapshot-save >"$tmp/emulator.log" 2>&1 &
    for _ in $(seq 120); do
      serial=$(adb devices | awk '/^emulator-[0-9]+\tdevice$/ {print $1; exit}')
      [[ -n $serial ]] && break
      sleep 2
    done
    [[ -n $serial ]] || { echo "Emulator did not come up" >&2; exit 1; }
  fi
  a() { adb -s "$serial" "$@"; }
  until [[ $(a shell getprop sys.boot_completed | tr -d '\r') == 1 ]]; do sleep 2; done
  echo "Recording on $serial"

  # Clean status bar (System UI demo mode).
  a shell settings put global sysui_demo_allowed 1
  demo() { a shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }
  demo enter
  demo clock -e hhmm 1000
  demo battery -e level 100 -e plugged false
  demo network -e wifi show -e level 4
  demo network -e mobile hide
  demo notifications -e visible false
  cleanup_steps+=("adb -s $serial shell am broadcast -a com.android.systemui.demo -e command exit >/dev/null")
  # No "Viewing full screen" hint when Kids Mode goes immersive.
  a shell settings put secure immersive_mode_confirmations confirmed
  a shell pm clear "$pkg" >/dev/null 2>&1 || true
  a shell rm -f /sdcard/journey.mp4

  start_recording() {
    # The device prints its clock right before screenrecord starts, so marks
    # (taken with the same clock) map onto the clip's timeline.
    a shell 'date +%s%3N; exec screenrecord --bit-rate 20000000 --time-limit 180 /sdcard/journey.mp4' \
      >"$tmp/rec_out" 2>&1 &
  }

  local status=0
  run_journey flutter test "$test_file" -d "$serial" --flavor play || status=$?
  a shell pkill -INT screenrecord || true
  sleep 2
  if [[ -f $tmp/rec_out ]]; then
    head -n1 "$tmp/rec_out" | tr -d '\r' >"$tmp/rec_start"
    a pull /sdcard/journey.mp4 "$tmp/raw.mkv" >/dev/null
  fi
  return "$status"
}

# ------------------------------------------------------------------ main ---
status=0
case $target in
  linux) record_linux || status=$? ;;
  --android) record_android || status=$? ;;
  *) echo "Unknown target: $target" >&2; exit 2 ;;
esac
if [[ $status != 0 ]]; then
  # Keep what was recorded, to see where the journey went wrong.
  [[ -s $tmp/raw.mkv ]] && cp "$tmp/raw.mkv" "$out/failed_run.mkv" && echo "Recording so far: $out/failed_run.mkv" >&2
  echo "Journey test failed ($status)" >&2
  exit "$status"
fi
[[ -s $tmp/marks.jsonl ]] || { echo "No @@MARKS line in the test output" >&2; exit 1; }
[[ -s $tmp/raw.mkv ]] || { echo "Nothing was recorded" >&2; exit 1; }

node -e '
const fs = require("fs");
const [file, start, dest] = process.argv.slice(1);
const marks = {};
for (const line of fs.readFileSync(file, "utf8").split("\n").filter(Boolean)) {
  const m = JSON.parse(line);
  const entry = { t: Math.round(m.t - Number(start)) / 1000 };
  if (m.x !== undefined) { entry.x = m.x; entry.y = m.y; }
  marks[m.name] = entry;
}
fs.writeFileSync(dest, JSON.stringify({ clip: "clip.mp4", recordedAt: new Date().toISOString(), marks }, null, 2) + "\n");
' "$tmp/marks.jsonl" "$(cat "$tmp/rec_start")" "$out/marks.json"

# Constant frame rate, plain H.264: what Motion Canvas plays best. Cut 1 s
# after the `end` mark: after that the test runner shows "Test finished.".
cut=$(node -e 'const m = require(process.argv[1]).marks; console.log(m.end ? m.end.t + 1 : 1e9)' "$out/marks.json")
ffmpeg -loglevel error -y -i "$tmp/raw.mkv" -t "$cut" -vf fps=30 -c:v libx264 -crf 14 \
  -pix_fmt yuv420p -an "$out/clip.mp4"

echo "Wrote $out/clip.mp4 and $out/marks.json"
