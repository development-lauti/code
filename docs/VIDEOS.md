# Journey videos (YouTube)

Landscape 1920×1080 videos of user journeys, made from code so that an app change only needs a re-record. Each video shows the real app: a portrait clip in a phone frame, the same clip blurred as the background, and short captions beside it.

```
integration_test/video/<journey>_journey_test.dart   drives the app, prints marks
        │  [LAUTI_VIDEO_LANG=de] scripts/record_journey.sh <journey>
        ▼
video/recordings/<journey>/<lang>/clip.mp4 + marks.json     (gitignored)
        │  cd video && npm run render -- <journey> [--lang de]
        ▼
video/output/<journey>_<lang>.mp4  (+ _music.mp4)           (gitignored)
```

## Make a video

```bash
scripts/record_journey.sh kids_mode            # ~1 min: build, run, record
cd video && npm install                        # once
npm run check -- kids_mode                     # captions long enough to read?
npm run render -- kids_mode                    # ~30 min, headless (runs the check first)
npm start                                      # optional: editor with live preview
```

- **Recording** runs the Linux desktop build off-screen on Xvfb (`sudo apt install xvfb`). The window is 412×915 logical px at 2× (`LAUTI_WINDOW_SIZE`, read in `linux/runner/my_application.cc`), so the clip is 824×1830. All app data goes into a temp folder (`XDG_DATA_HOME`, and the DB via `databaseFactoryFfi.setDatabasesPath`), so your own Linux dev data stays untouched. The harness refuses to run on Linux without `LAUTI_VIDEO=1`, which the script sets. Test audio plays on your speakers; it isn't recorded.
- `--android` records on the emulator instead (AVD `Medium_Phone_API_35`, `LAUTI_AVD` to override), with System UI demo mode for a clean status bar. Never use a real phone that has the release app installed: the debug signature forces an uninstall, which deletes the app's data.
- **Language**: `LAUTI_VIDEO_LANG=de scripts/record_journey.sh …` sets the app language through `DebugLocale` and records into `recordings/<journey>/de/`. Journey tests find widgets by their text: take UI labels from `lookupAppLocalizations(Locale(videoLanguage))`, and keep what the user types or picks (card names, the podcast) in a per-language table in the test (`journeyTexts` in the Kids Mode journey). The scene needs `text.<lang>.json`. `render.mjs --lang de` passes the language as `VITE_LANG`; the scene loads every language's recording and texts with `import.meta.glob` and picks one with `forLanguage` (`video/src/lib/language.ts`).
- **Render options**: `--light-blur` (background pre-blurred by ffmpeg, about a third faster, slightly less smooth) and `--no-shadow` reach the scene the same way (`renderOptions()`). The defaults are the heavy blur and the phone shadow.
- **Music**: put a royalty-free track at `video/audio/music.mp3` (gitignored; e.g. from the YouTube Audio Library). The render script lays it under the video with fades. Playback audio from the app is never used: podcasts such as "Die Maus" are third-party content.

## How the timing works

Nothing is timed by hand. The journey test calls `mark('name')` (or `tap('name', finder)`, which also stores the tapped widget's centre as screen fractions). At the end, `finish()` prints all marks in one base64 `@@MARKS` line, because the test runner's progress output mangles normal prints. The script turns them into seconds from the clip start, using the moment `@@REC` started the screen grab.

In the scene, `Timeline.until('name', lead)` waits until the clip reaches that mark. Overlays (`tapAt`, `nfcTap`, captions) hang off marks, so after a UI change, re-recording moves them along automatically.

## Reading time

Each caption stays up from its mark until the next caption's mark (the last one until `end`). It needs at least **2 s + 0.4 s per word** of headline and body. `scripts/check_reading.mjs <journey> [lang]` (`npm run check`) prints that per caption and fails if one is short. `render.mjs` runs it before rendering. To fix a short caption, lengthen the `hold`/`after` in the journey test before the next caption's mark, then re-record. Where a caption belongs to a quick interaction (starting Kids Mode, entering the parent code), give it its own `mark` a few seconds before the taps. Other languages run longer than English, so check each `text.<lang>.json`.

Name marks after what happens, not after the content (`search_feed`, not `search_maus`), so one journey test serves every language.

## Add a journey

1. `integration_test/video/<journey>_journey_test.dart`: `initVideoBinding()`, then `VideoJourney`: `boot()`, `show()`, the steps, and `finish()` at the end. Copy `kids_mode_journey_test.dart`, which sets up everything through the real UI, starting from an empty app:
   - `attachCard` holds a tag to the phone; `tap`, `back`, `type(…, submit: true)` and `unfocus` drive the UI; `hold` lets time pass; `mark` adds a beat without a tap.
   - `demoTone` writes a generated WAV, and `pickFilesInOrder` makes "Local audio file" return those files, since the system file dialog can't be driven.
   - For journeys that start with cards already set up: `seedCard`, `seedLocalTone`, `seedPodcast`.
   - Onboarding is left as it is for a new user, so the tour hints show. Only the parent code is preset, so Kids Mode doesn't show the default-lock hint.
2. `video/src/<journey>.ts` and `<journey>.meta` (copy the kids_mode pair), and add the file to `project` in `video/vite.config.ts`.
3. `video/src/journeys/<journey>/scene.tsx` and `text.<lang>.json`, using the components in `video/src/components/`:
   - `Backdrop`, `Phone`: the blurred background and the phone with the clip. `Phone.overlay` and `screenPoint(x, y)` place effects on the screen.
   - `Caption`: kicker, headline and body beside the phone. `show()` swaps them.
   - `lib/drivers.ts`: `tapRipples` puts a ripple on every mark that has a position, and `captions` shows `text.captions[<mark>]` at its mark. Spawn both with `yield`; the scene then only needs code for special beats (NFC cards, now playing).
   - `tapAt`, `nfcTap`, `NowPlaying`: a finger tap, a card held to the phone with NFC pulses, and a "now playing" pill with an equalizer.
   - `TitleCard`: intro and outro.
4. Record, render, and check frames: `ffmpeg -ss <t> -i output/<journey>_en.mp4 -frames:v 1 frame.png`.

## Gotchas

- `tester.tap` makes the live test binding draw a crosshair at each tap. The harness sends taps as "device" pointer events instead (`_tapWithoutCrosshair`), which the binding doesn't decorate.
- Find widgets by English text only after `boot()`: the harness sets the app language through `DebugLocale`, independent of the system locale.

- Motion Canvas cancels a thread's spawned tasks (`yield task`) when that thread finishes. A helper thread that spawns an animation as its last step must wait for it (see `lib/drivers.ts`), or the animation is cut off.
- Motion Canvas `Video.seek()`/`pause()` fail before the video has loaded (in the pre-calculation pass). Set the start frame with the `time` prop and only call `play()`.
- With a single project, the editor lives at `/`; with several, at `/<journey>`. `render.mjs` tries both.
- Rendering runs in software in headless Chrome. The large backdrop blur makes it run at about 2–3 frames per second.
