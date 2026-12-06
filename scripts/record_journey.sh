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
# A two-phone journey has a second test for phone B (Linux only).
b_test="integration_test/video/${journey}_b_journey_test.dart"
out="$root/video/recordings/$journey/${LAUTI_VIDEO_LANG:-en}"

cd "$root"
# Podcast Index key for the podcast sheet's online search (not in the public
# repo; without it the journeys can't find their podcasts).
defines=()
[[ -f $root/secrets/podcast_index.json ]] &&
  defines=(--dart-define-from-file="$root/secrets/podcast_index.json")
[[ -f $test_file ]] || { echo "No such journey: $test_file" >&2; exit 1; }
mkdir -p "$out"

# The website's demo sets (Bedtime, Car trips, Big kids) for journeys that
# start with cards set up: built once from lauti-pages' generator, with
# 60 s silent tracks and without the Recorder card. Only en and de exist;
# other languages use en.
demo="$root/video/demo"
pages=${LAUTI_PAGES:-$root/../lauti-pages}
if [[ ! -f $demo/en/bedtime.lauti && -f $pages/tools/make_demo_sets.py ]]; then
  echo "Building demo sets into $demo ..."
  mkdir -p "$demo"
  # No Recorder cards: the recorder feature is going away.
  sed -e 's/seconds=8)/seconds=60)/' -e 's/"durationInSeconds": 8.0/"durationInSeconds": 60.0/' \
    -e '/^ *(None, ".*", \[\], "record"),$/d' \
    "$pages/tools/make_demo_sets.py" >"$demo/make_demo_sets.py"
  python3 "$demo/make_demo_sets.py" "$demo" >/dev/null
fi
demo_lang=${LAUTI_VIDEO_LANG:-en}
[[ -d $demo/$demo_lang ]] || demo_lang=en
export LAUTI_VIDEO_DEMO="$demo/$demo_lang"

tmp=$(mktemp -d)
cleanup_steps=("rm -rf '$tmp'")
cleanup() { for ((i = ${#cleanup_steps[@]} - 1; i >= 0; i--)); do eval "${cleanup_steps[i]}" || true; done; }
trap cleanup EXIT

# Runs the journey test; calls start_recording on @@REC, saves @@MARKS.
# $sfx tells the phones of a two-phone journey apart ("" = A, "_b" = B).
run_journey() {
  set +e
  "$@" --reporter expanded --dart-define=VIDEO_LANG="${LAUTI_VIDEO_LANG:-en}" 2>&1 | while IFS= read -r line; do
    echo "$line"
    if [[ $line == *"@@REC"* ]]; then start_recording; fi
    if [[ $line == *"@@MARKS "* ]]; then
      echo "${line#*@@MARKS }" | tr -d '\r ' | base64 -d >"$tmp/marks${sfx:-}.jsonl"
    fi
  done
  local status=${PIPESTATUS[0]}
  set -e
  return "$status"
}

# ---------------------------------------------------------------- Linux ----
# Phone-like logical size at 2x, so the clip is 824x1830.
logical=412x915 scale=2
w=$((${logical%x*} * scale)) h=$((${logical#*x} * scale))

record_linux() {
  command -v Xvfb >/dev/null || { echo "Xvfb missing: sudo apt install xvfb" >&2; exit 1; }
  local b_pid=
  if [[ -f $b_test ]]; then
    # Two phones: B runs from a copy of the tree (two `flutter test` builds
    # can't share one), on its own screen and with its own data. The phones
    # wait for each other through $LAUTI_VIDEO_SYNC and couple over the LAN.
    export LAUTI_VIDEO_SYNC="$tmp/sync"
    mkdir -p "$LAUTI_VIDEO_SYNC"
    echo "Copying the tree for phone B ..."
    rsync -a --exclude=/build --exclude=/video --exclude=/.git --exclude=/android \
      --exclude=/ios --exclude=/.dart_tool/flutter_build "$root/" "$tmp/tree_b/"
    phone_linux _b "${LAUTI_XVFB_DISPLAY_B:-78}" "$tmp/tree_b" "$b_test" >"$tmp/phone_b.log" 2>&1 &
    b_pid=$!
    cleanup_steps+=("kill $b_pid")
  fi
  local status=0
  phone_linux "" "${LAUTI_XVFB_DISPLAY:-77}" "$root" "$test_file" || status=$?
  if [[ -n $b_pid ]]; then
    wait "$b_pid" || { status=$?; echo "Phone B failed, log: $out/phone_b.log" >&2; }
    cp "$tmp/phone_b.log" "$out/phone_b.log"
  fi
  return "$status"
}

# phone_linux <sfx> <display number> <tree> <test file>
phone_linux() {
  local sfx=$1 display=:$2 tree=$3 test=$4
  local data="$tmp/data$sfx"
  Xvfb "$display" -screen 0 "$((w + 16))x$((h + 16))x24" -nolisten tcp >"$tmp/xvfb$sfx.log" 2>&1 &
  local xvfb_pid=$!
  cleanup_steps+=("kill $xvfb_pid")
  sleep 1

  start_recording() {
    date +%s%3N >"$tmp/rec_start$sfx"
    ffmpeg -loglevel error -y -f x11grab -draw_mouse 0 -framerate 30 \
      -video_size "${w}x${h}" -i "$display.0+0,0" \
      -c:v libx264 -preset ultrafast -qp 0 "$tmp/raw$sfx.mkv" </dev/null &
    echo $! >"$tmp/rec_pid$sfx"
  }

  mkdir -p "$data/config" "$data/docs"
  # Documents (imported and coupled audio, recordings) stay in the scratch
  # folder too; without this, xdg-user-dir falls back to $HOME.
  echo "XDG_DOCUMENTS_DIR=\"$data/docs\"" >"$data/config/user-dirs.dirs"
  local status=0
  (cd "$tree" && DISPLAY=$display GDK_SCALE=$scale GDK_BACKEND=x11 \
    XDG_DATA_HOME="$data" XDG_CONFIG_HOME="$data/config" \
    XDG_CACHE_HOME="$data/cache" \
    LAUTI_VIDEO=1 LAUTI_WINDOW_SIZE=$logical \
    run_journey dbus-run-session -- flutter test "$test" -d linux "${defines[@]}") || status=$?

  if [[ -f $tmp/rec_pid$sfx ]]; then
    kill -INT "$(cat "$tmp/rec_pid$sfx")" 2>/dev/null || true
    sleep 1
  fi
  kill "$xvfb_pid" 2>/dev/null || true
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
  run_journey flutter test "$test_file" -d "$serial" --flavor play "${defines[@]}" || status=$?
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

# marks<sfx>.json: mark times in seconds from the start of A's clip; B's
# clip is shifted to start at the same moment, so one timeline fits both.
write_marks() {
  local sfx=$1
  node -e '
const fs = require("fs");
const [file, start, dest, clip] = process.argv.slice(1);
const marks = {};
for (const line of fs.readFileSync(file, "utf8").split("\n").filter(Boolean)) {
  const m = JSON.parse(line);
  const entry = { t: Math.round(m.t - Number(start)) / 1000 };
  if (m.x !== undefined) { entry.x = m.x; entry.y = m.y; }
  marks[m.name] = entry;
}
fs.writeFileSync(dest, JSON.stringify({ clip, recordedAt: new Date().toISOString(), marks }, null, 2) + "\n");
' "$tmp/marks$sfx.jsonl" "$(cat "$tmp/rec_start")" "$out/marks$sfx.json" "clip$sfx.mp4"
}
write_marks ""

# Constant frame rate, plain H.264: what Motion Canvas plays best. Cut 1 s
# after the `end` mark: after that the test runner shows "Test finished.".
cut=$(node -e 'const m = require(process.argv[1]).marks; console.log(m.end ? m.end.t + 1 : 1e9)' "$out/marks.json")
ffmpeg -loglevel error -y -i "$tmp/raw.mkv" -t "$cut" -vf fps=30 -c:v libx264 -crf 14 \
  -pix_fmt yuv420p -an "$out/clip.mp4"
echo "Wrote $out/clip.mp4 and $out/marks.json"

if [[ -f $b_test ]]; then
  [[ -s $tmp/marks_b.jsonl && -s $tmp/raw_b.mkv ]] || { echo "Phone B recorded nothing" >&2; exit 1; }
  write_marks _b
  # B started recording `late` seconds after A: hold its first frame that
  # long (or skip in, if it started earlier).
  late=$(node -e 'console.log((Number(process.argv[1]) - Number(process.argv[2])) / 1000)' \
    "$(cat "$tmp/rec_start_b")" "$(cat "$tmp/rec_start")")
  if node -e 'process.exit(Number(process.argv[1]) >= 0 ? 0 : 1)' "$late"; then
    shift_in=(); pad="tpad=start_duration=${late}:start_mode=clone,"
  else
    shift_in=(-ss "${late#-}"); pad=
  fi
  ffmpeg -loglevel error -y "${shift_in[@]}" -i "$tmp/raw_b.mkv" -t "$cut" -vf "${pad}fps=30" \
    -c:v libx264 -crf 14 -pix_fmt yuv420p -an "$out/clip_b.mp4"
  echo "Wrote $out/clip_b.mp4 and $out/marks_b.json (B started ${late} s after A)"
fi
