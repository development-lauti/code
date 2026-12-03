#!/bin/bash
# Records (if needed) and renders the remaining journey videos unattended.
# See video/NEXT.md. Usage, from anywhere:
#   video/scripts/overnight.sh                 # the default list below
#   video/scripts/overnight.sh own_audio:fr    # just these
# Progress goes to video/output/overnight.log, one line per step.
cd "$(dirname "$0")/../.." || exit 1
log=video/output/overnight.log
mkdir -p video/output

todo=("$@")
[[ ${#todo[@]} -gt 0 ]] || todo=(
  kids_controls:en own_audio:en several_phones:en
  kids_controls:es own_audio:es several_phones:es
  kids_controls:fr own_audio:fr several_phones:fr
)

say() { echo "$(date +%T) $*" | tee -a "$log"; }

[[ -f video/audio/music.mp3 ]] || say "WARNING: no video/audio/music.mp3, videos get no music"

for item in "${todo[@]}"; do
  j=${item%%:*} lang=${item##*:}
  rec=video/recordings/$j/$lang
  if [[ -f video/output/${j}_${lang}_lightblur_music.mp4 ]]; then
    say "skip $j $lang, already rendered"; continue
  fi
  if [[ ! -f $rec/clip.mp4 || ! -f $rec/marks.json ]]; then
    # Recording is flaky now and then (mDNS between the two phones, the
    # Navidrome demo server), so retry up to 3 times.
    ok=
    for try in 1 2 3; do
      if LAUTI_VIDEO_LANG=$lang scripts/record_journey.sh "$j" > "video/output/rec_${j}_$lang.log" 2>&1 \
          && grep -q "All tests passed" "video/output/rec_${j}_$lang.log"; then
        ok=1; break
      fi
      say "record $j $lang failed (try $try)"
    done
    [[ -n $ok ]] || { say "FAILED record $j $lang, see video/output/rec_${j}_$lang.log"; continue; }
    say "recorded $j $lang"
  fi
  if (cd video && npm run render -- "$j" --lang "$lang" --light-blur) > "video/output/render_${j}_$lang.log" 2>&1; then
    say "rendered $j $lang"
  else
    say "FAILED render $j $lang, see video/output/render_${j}_$lang.log"
  fi
done
say "done"
