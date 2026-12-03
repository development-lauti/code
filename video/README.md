# Journey videos

YouTube videos (1920×1080) of Lauti user journeys, made from code: the real app is recorded, then composed with [Motion Canvas](https://motioncanvas.io) (phone frame, blurred background, captions, title cards). After an app change, re-record and re-render; nothing is timed by hand.

How it works inside (marks, timeline, components, adding a journey): [`../docs/VIDEOS.md`](../docs/VIDEOS.md).

What is still to do: [NEXT.md](NEXT.md).

## Setup (once)

```bash
sudo apt install xvfb ffmpeg pulseaudio-utils   # recording on Linux
cd video && npm install
```

## Make a video

From the repo root:

```bash
scripts/record_journey.sh kids_mode     # ~2 min: builds and runs the journey test on Xvfb
cd video
npm run check -- kids_mode              # are all captions long enough to read?
npm run render -- kids_mode             # ~30 min, headless → output/kids_mode_en.mp4
```

### Languages

English, German, Spanish and French. Each language is recorded separately (the app's screens are in that language, and the timing differs):

```bash
LAUTI_VIDEO_LANG=de scripts/record_journey.sh kids_mode   # → recordings/kids_mode/de/
cd video
npm run check -- kids_mode de
npm run render -- kids_mode --lang de                      # → output/kids_mode_de.mp4
```

Per language there is `src/journeys/<journey>/text.<lang>.json` (captions) and an entry in `journeyTexts` in the journey test (card name, song titles, and the podcast to search for and pick: Circle Round, Die Maus zum Hören, Cuentos Increíbles, Une histoire et… Oli). App labels like "Add" come from the app's own translations. The podcast must be a built-in feed of that language (`lib/storage/default_feeds.dart`).

| Command | What it does |
|---|---|
| `[LAUTI_VIDEO_LANG=xx] scripts/record_journey.sh <journey>` | Records `recordings/<journey>/<lang>/clip.mp4` and `marks.json` (default `en`). `--android` uses the emulator instead. |
| `npm run check -- <journey> [lang]` | Prints each caption's reading time against how long it is shown; fails if one is too short. |
| `npm run render -- <journey> [--lang xx]` | Runs the check, then renders `output/<journey>_<lang>.mp4`. |
| `… --light-blur` | Background blurred once by ffmpeg instead of every frame: ~18 instead of ~28 min, slightly less smooth. Adds `_lightblur` to the name. |
| `… --no-shadow` | No soft shadow under the phone. Adds `_noshadow`. |
| `npm start` | Motion Canvas editor with live preview (http://localhost:5173). |
| `npm run typecheck` | TypeScript check. |

**Music:** `audio/music.mp3` (in the private repo only, see NEXT.md; otherwise put a royalty-free track there, e.g. from the YouTube Audio Library; credit the composer in the description if its license asks for it). Each render then also writes `output/<journey>_<lang>_music.mp4`. For videos that are already rendered, `npm run music` adds it in seconds without rendering again (all of `output/`, or `npm run music -- output/kids_mode_de.mp4`; `--track file` for another track). The track fades in and out and loops if it is shorter than the video. App audio is never in the video.

**Check a frame:** `ffmpeg -ss 30 -i output/kids_mode_en.mp4 -frames:v 1 frame.png`

## Change texts

Captions, intro and outro are in `src/journeys/<journey>/text.<lang>.json`. Each caption is keyed by the mark at which it appears and stays until the next caption's mark.

- **Changing words only:** edit the JSON, run `npm run check`, render. No re-recording needed, unless the check says a caption is now too short.
- **Caption too short:** lengthen the `hold`/`after` before the next caption's mark in `integration_test/video/<journey>_journey_test.dart`, then re-record. Rule: at least 2 s + 0.4 s per word of the headline.

## Folders

```
src/<journey>.ts, .meta          Motion Canvas project and render settings
src/journeys/<journey>/          scene.tsx and text.<lang>.json
src/components/, src/lib/        shared building blocks (phone, captions, effects, timeline,
                                 language.ts: render options and per-language file picking)
scripts/render.mjs               headless render
scripts/check_reading.mjs        reading-time check
recordings/<journey>/<lang>/     clip.mp4, marks.json, backdrop.mp4  (gitignored)
output/                          rendered videos                    (gitignored)
```

Never use a real phone with the release app for `--android` recordings: the debug signature forces an uninstall and deletes its data.
