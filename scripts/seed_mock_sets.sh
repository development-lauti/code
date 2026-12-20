#!/usr/bin/env bash
#
# Dev only: adds sets "Mock covers 1" … "Mock covers 6" to the Linux debug
# database, whose cards have numbered, coloured local covers, to look at the
# nested cover avatars on the Sets page. Set "Mock covers N" has N cards;
# card 1 was attached last, so its cover is the biggest.
#
#   scripts/seed_mock_sets.sh            # add (or re-create) the mock sets
#   scripts/seed_mock_sets.sh --remove   # delete them again
#
# Only touches rows of the mock sets (and their media) and the files
# subsonic_covers/local_mock<N>.img. Backs up the database first. Run it while
# the app is closed; start the app afterwards (flutter run -d linux).
# Needs sqlite3 and ImageMagick (convert).
set -euo pipefail
cd "$(dirname "$0")/.."

db=.dart_tool/sqflite_common_ffi/databases/lauti_domain.db
[[ -f $db ]] || { echo "seed_mock_sets: $db not found; start the app once first" >&2; exit 1; }
if pgrep -f 'build/linux/.*/lauti$' >/dev/null; then
  echo "seed_mock_sets: the Linux app is running; close it first" >&2; exit 1
fi

# Where the app keeps its covers (path_provider's support dir; under a snap
# when launched from a snap VS Code).
covers=""
for d in ~/.local/share/com.example.lauti ~/snap/code/current/.local/share/com.example.lauti; do
  [[ -d $d/subsonic_covers ]] && { covers=$d/subsonic_covers; break; }
done
[[ -n $covers ]] || covers=~/.local/share/com.example.lauti/subsonic_covers
mkdir -p "$covers"

cp "$db" "$db.bak-mock"

# Remove earlier mock rows first, so the script can run repeatedly.
sqlite3 "$db" <<'SQL'
DELETE FROM lauti_media WHERE playlist_id IN
  (SELECT playlist_id FROM lauti_playlists WHERE set_id LIKE 'Mock covers %');
DELETE FROM lauti_playlists WHERE set_id LIKE 'Mock covers %';
DELETE FROM lauti_cards WHERE set_id LIKE 'Mock covers %';
DELETE FROM lauti_sets WHERE set_id LIKE 'Mock covers %';
SQL
if [[ ${1:-} == --remove ]]; then
  rm -f "$covers"/local_mock*.img
  echo "seed_mock_sets: removed (backup: $db.bak-mock)"; exit 0
fi

# Six 300x300 covers: a colour, a big number and a diagonal stripe, so every
# crop of one is told apart from the others.
colors=(tomato goldenrod seagreen steelblue orchid slategray)
for n in 1 2 3 4 5 6; do
  convert -size 300x300 "xc:${colors[n-1]}" \
    -fill 'rgba(255,255,255,0.35)' -draw 'polygon 0,300 0,200 200,0 300,0' \
    -gravity center -fill white -stroke black -strokewidth 4 \
    -pointsize 220 -annotate 0 "$n" "PNG:$covers/local_mock$n.img"
done

now=$(date +%s)
pid=$(sqlite3 "$db" 'SELECT COALESCE(MAX(playlist_id), 0) FROM lauti_playlists')
{
  echo 'BEGIN;'
  for count in 1 2 3 4 5 6; do
    set="Mock covers $count"
    echo "INSERT INTO lauti_sets (set_id) VALUES ('$set');"
    for n in $(seq 1 "$count"); do
      pid=$((pid + 1))
      at=$(date -u -d "@$((now - n * 60))" +%Y-%m-%dT%H:%M:%S.000)
      echo "INSERT INTO lauti_playlists (playlist_id, card_id, set_id, name) VALUES ($pid, 'mock-$count-$n', '$set', 'Mock $n');"
      echo "INSERT INTO lauti_cards (card_id, set_id, last_attached, card_attach_counter, playlist_id) VALUES ('mock-$count-$n', '$set', '$at', 1, $pid);"
      echo "INSERT INTO lauti_media (media_id, playlist_id, position, type, url, name, duration_seconds, cover_art_id) VALUES (1, $pid, 0, 'local', '/mock/$n.mp3', 'Mock song $n', 180, 'local_mock$n');"
    done
  done
  echo 'COMMIT;'
} | sqlite3 "$db"
echo "seed_mock_sets: added 6 sets (backup: $db.bak-mock). Covers in $covers"
