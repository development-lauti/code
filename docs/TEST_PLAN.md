# BDD test coverage plan

Status (tick when the step's commit lands; one step per session):

- [x] Step 0
- [x] Step 1
- [x] Step 2
- [x] Step 3
- [x] Step 4
- [x] Step 5a – Cards page & playlist editor
- [x] Step 5b – Extras page, music-server settings, RSS dialog errors
- [x] Step 5c – Player page, audio bar, history page
- [x] Step 5d – Localisation smoke (en/de/es/fr)
- [x] Step 6


## Context
~9.2k lines of app code in `lib/`, ~1.8k lines of tests across 13 files. Existing tests cover the data layer
(DB migration, media, playlist, set, history, RSS parser, caches, stats) but almost no UI/user flows
(only 3 widget-test files, 5 `testWidgets` total). Fakes (`FakeNfc`, `FakeLautiAudio`) are copy-pasted per test file.
`test/tmp_password_layout_test.dart` looks like a leftover. Goal: behaviour-driven tests that describe what a
parent / child does and sees, with good coverage, delivered in small independent steps (one context each).

## Approach (BDD without extra tooling)
- **No Gherkin/codegen dependency.** Use plain `flutter_test` with Given/When/Then structure:
  `group('Feature: Kids mode')` → `testWidgets('Scenario: child attaches a card → its playlist plays at the set volume')`,
  with comments/helpers named `given…`, `when…`, `then…`. Zero build_runner cost (RAM-limited box), reads as specs.
- **Test through behaviour, not internals**: drive via `FakeNfc.attachCard`, widget taps, DB state; assert on what the
  user sees, what the fake audio was asked to play, and what is persisted.
- **Pyramid**: domain/scenario tests (fast, majority) → widget tests for screens → one thin `integration_test/` smoke
  flow later (optional). Coverage measured with `flutter test --coverage` + `lcov`.
- **No production changes needed** for HTTP: wrap tests in `http.runWithClient(..., () => MockClient(...))` since code
  calls top-level `http.get`. Singletons (`NavidromeService`, `StatsService`, …) get reset via existing
  `@visibleForTesting` hooks; add small hooks only where missing.

## Working agreement (session handoff)
- **Execute only Step 0 in this session, commit it, then STOP** and wait; the user clears context and continues
  each later step in a fresh session.
- As the first action of Step 0, copy this plan into the repo as `docs/TEST_PLAN.md` with a status checklist
  (`- [ ] Step N`) so fresh sessions can find it; tick each step in the same commit that completes it.
  Also add one line to `CLAUDE.md` ("Testing → BDD plan lives in docs/TEST_PLAN.md; shared fakes in test/support/").
- One commit per step. Never start the next step without being asked.

## Steps (each is self-contained; do in order, commit per step)

### Step 0 – Foundation & baseline
- Create `test/support/` : `fakes.dart` (FakeNfc, ControllableFakeLautiAudio, FakeLautiRecorder, extracted from
  `test/lauti_set_test.dart`), `harness.dart` (`setUpLauti()` / tearDown: `LautiDb.initForTest`, factories,
  `SharedPreferences.setMockInitialValues`, singleton resets), `pump_app.dart` (MaterialApp with l10n delegates +
  `pumpLauti(tester)`), `builders.dart` (`aSet()`, `aCard()`, `aLocalMedia()`, `aSubsonicMedia()`, `anRssMedia()`).
- Migrate existing tests to the shared fakes; delete/fold `tmp_password_layout_test.dart`.
- Run `flutter test --coverage`, record per-file baseline (`lcov --summary`/`--list`) into `test/COVERAGE.md`
  with target thresholds. Add `coverage/` to `.gitignore` if missing.

### Step 1 – Core domain scenarios (`lib/datamodel/*`, ~2.3k lines)
Features: card scanning (parent adds/updates card; kids mode plays at `maxVolume`; unknown/duplicate card),
playlist rules (sort/play mode, Record item exclusive, speed-dial options), set management (add/rename/delete, undo),
history (recent, pruned to 50), `Lauti.setMode`, NFC unavailable. Gap-fill in existing
`lauti_set_test`, `lauti_playlist_test`, `lauti_media_test`, `history_test`; add `lauti_card_test`, `lauti_set_overview_test`,
`lauti_audio_test` (source building / pling fallback / cached-vs-stream choice via injectable seams).

### Step 2 – Persistence & import/export (`lib/storage/*`, `lib/export_import/*`)
Scenarios: everything created in-app survives restart (reload `Lauti.initialize()`), cascading deletes,
migrations from each old schema (extend `lauti_db_migration_test`), removal of the old default feeds (v11), export → import round-trip
(including music-server items triggering `cacheAll`), malformed import file rejected without data loss.

### Step 3 – Networking services (`lib/navidrome/*`, `lib/rss_parser.dart`, `lib/support/*`)
MockClient-based scenarios: ping ok/fail/timeout, token auth params, search3 parsing, getSong backfill of
duration/album/cover, cache on/off semantics and `pruneUnused`, cover cache (`http…` ids vs Subsonic ids),
RSS latest/random episode, channel image parsing, bad feed. Support service: purchase → 30-day thank-you → expiry
(non-Android guard, injectable clock). Extend `rss_parser_test`, `subsonic_cache_test`; add `navidrome_service_test`,
`subsonic_cover_cache_test`, `support_service_test`.

### Step 4 – Kids Mode & password UI (`kids_mode.dart`, `pages/kids_mode.dart`, `extras_password.dart`, onboarding)
Widget scenarios: kids overlay shows 4 buttons only; correct sequence exits, wrong sequence doesn’t; each index only
once when setting password; record button visible only when audio control on, start/pause/resume/stop, file persisted
(FakeLautiRecorder); card attach in kids mode plays playlist; onboarding progress persists. Replace the
tmp password test with real scenarios.

### Step 5 (split into 5a–5d, see checklist) – Parent screens (`pages/*`, `lauti_tile.dart`, `lauti_media_selection.dart`, `lauti_rss_dialog.dart`, `navidrome_*`)
Widget scenarios: Cards page (header, empty state, swipe-to-delete + undo, no-NFC notice), card/playlist editor
(add local/rss/music-server/record via speed dial, reorder, remove), RSS dialog (valid, invalid → snackbar),
music-server settings (test connection, save, cache switch), Extras page sections, player page/audio bar
(play/pause/seek/next states), history page, localisation smoke (en/de/es/fr render without missing keys).

### Step 6 – Gaps, thresholds, CI hook
Re-run coverage, fill the lowest files, exclude pure platform glue (`kiosk_util`, `wakelock_util`, `permission_util`,
`main.dart`) via `// coverage:ignore-file`. Add `scripts/coverage.sh` (test + lcov filter excluding generated/l10n/
third_party + threshold check). Optional: one `integration_test/` happy path (create set → scan card → kids mode → exit).

## Targets
Domain/storage/services ≥ 90% line coverage; UI screens ≥ 70%; overall ≥ 80% (excluding generated, l10n, third_party).

## Verification
After each step: `flutter analyze` and `flutter test` green; `flutter test --coverage` then
`lcov --list coverage/lcov.info` to confirm the step’s files moved toward target. No Android device or network
required (all HTTP mocked, in-memory SQLite). Run on Linux host; keep test runs single-process if memory is tight
(`flutter test -j 1`).

## Critical files
`lib/datamodel/{lauti,lauti_set,lauti_audio,lauti_recorder}.dart` (factories/seams), `lib/storage/lauti_db.dart`
(`initForTest`), `test/lauti_set_test.dart` (source of current fakes), `lib/navidrome/navidrome_service.dart`,
`lib/rss_parser.dart` (http calls).

## Step 1 notes
- History is capped at **200** entries (not 50 as earlier docs said); tests assert 200.
- `lauti_audio` source-building tests were **not** added: `LautiAudio` constructs `AudioPlayer` directly, so they need
  an injectable player seam (production change). Deferred; revisit with Step 6 if wanted.
- Harness now closes the ffi in-memory DB between tests (it is shared by path) and points the Subsonic caches at a temp dir.

## Step 2 notes
- New `test/lauti_repository_test.dart` (restart, cascading deletes, record round-trips) and
  `test/export_import_test.dart` (round-trip, audio bundling, `cacheAll` on import via `http.runWithClient`,
  malformed files rejected); `lauti_db_migration_test` now also runs the **real** `_onUpgrade` from v1–v4 fixtures and
  compares the migrated schema to a fresh one.
- Two small test seams (no behaviour change): `LautiDb.openFileForTest(path)` / `currentVersion`, and
  `LautiExporter.buildArchiveBytes(set)` split out of `exportSet` (which also shelled out to `xdg-open`/share).
- `path_provider` is mocked through its method channel (no extra dependency).
- Known quirk (not fixed): playlist ids are `DateTime.now().millisecondsSinceEpoch`, so two cards created in the same
  millisecond would share a playlist id. Unreachable by a human scanning tags; tests space scans by 5 ms.
- Coverage now: `lauti_repository` 100%, `lauti_importer` 96%, `lauti_exporter` 83%, `lauti_db` 84%.

## Step 3 notes
- New: `navidrome_service_test`, `subsonic_cover_cache_test`, `support_service_test`, `lauti_media_network_test`
  (getSong / RSS cover backfill, `getNextRssUrl`); extended `rss_parser_test` (latest/random, date formats, bad feeds,
  title/cover loading) and `subsonic_cache_test` (downloads with the switch on/off, `cacheAll` progress, failed download
  retried, switching off mid-pass). All HTTP via `http.runWithClient` + `MockClient` / a `BaseClient` stub; no production
  behaviour changed.
- Only seam added: `SupportService.resetForTest()`. No injectable clock was needed: expiry is tested by seeding the
  stored timestamp (29 vs 31 days ago).
- `SupportService` stays at ~56%: the real `in_app_purchase` path (`_onPurchaseUpdate`, `_handleSuccess`, product
  queries) is behind `kDebugMode` + `Platform.isAndroid/isIOS`, so tests run the debug "dummy" path only. Covering it
  needs an injectable store seam (production change); deferred.
- The ping-timeout scenario waits the real 8 s (the service's own timeout); everything else is instant.
- Coverage now: `navidrome_service` 99%, `rss_parser` 99%, `subsonic_cache` 90%, `subsonic_cover_cache` 90%.

## Step 4 notes
- New: `kids_mode_test` (overlay buttons, exit code right/wrong/slip/expiry/custom code, onboarding persisted, card attach
  plays at set volume, record start/pause/resume/stop/permission denied/dispose-while-recording) and
  `password_settings_test` (default 1-2-3-4, edit/cancel/rollback, each button once, save on 4th, restart, list tile).
  `tmp_password_layout_test.dart` was already gone; `onboarding_password_test` kept as-is.
- **Widget-test pattern:** anything that writes to SQLite or starts `PasswordService`'s 1 s timer must run inside
  `tester.runAsync` (sqflite's ffi isolate never completes under `testWidgets`' fake clock, leaving pending timers).
  `kids_mode_test.dart` has `real()` / `tap()` / `attachCard()` helpers; reuse them in Step 5.
- `PasswordService`'s half-typed buffer is **static** but its reset timers are per instance, so a previous test's real
  1 s timer can wipe the next test's input; tests that press code buttons wait 1.1 s real time afterwards.
- Quirks found here were fixed afterwards: `PasswordSettingsBody` now deregisters its `onPasswordChanged` callback, and the
  dead `lib/pages/kids_mode.dart` was deleted.
- Coverage now: `kids_mode` 93%, `extras_password` 90%.

## Step 5a notes
- New `parent_screens_test.dart` (15 scenarios): Cards page (empty state, scanned card, media summary, no-NFC notice,
  swipe-delete with/without Undo, tapping a card plays it at set volume, the chevron area opens the playlist, swipe-right
  does nothing, an empty card opens on tap) and playlist editor (speed-dial options, Record slot
  add / permission denied / exclusivity both ways, swipe-remove + Undo, shuffle toggle, tapping an item plays from it,
  swipe-right does nothing, long press + drag reorders, a tap with the trash box open only closes it).
- Bug found and fixed: `_LautiSetWidgetState._updateUi` called `setState` after dispose when the async set load
  finished late; now guarded with `mounted`.
- Pattern: preload with `lauti.currentSet.load()` inside `runAsync`; undo-snackbar timeout = `pumpAndSettle()` then
  `pump(3s)` then `pumpAndSettle()` (the 2 s timer only starts once the enter animation finished). Label strings differ
  from intuition ("Local audio file", "Recorder", "Tap to assign media."); `CardProperty` text has a leading space.
- Music-server settings and Extras page scenarios moved to 5b (a draft exists in git history of this session only).

## Step 5b notes
- New `extras_screens_test.dart` (18 scenarios): Extras page (sections, kiosk switch persists, music-server tile for
  unconfigured / reachable / unreachable, tap opens settings), music-server settings (prefill + probe on open, test ok/fail,
  edit clears result, Save trims + persists + snackbar, password reveal, cache switch persists) and RSS dialog outcomes
  in the playlist editor (valid feed added under its title, 404 and non-feed → error snackbar and item dropped, cancel).
- Pattern: for flows that fetch after a dialog, wrap the **whole** flow (including the tap that opens the dialog) in
  `http.runWithClient`, because the continuation runs in the zone of that first tap. Wrapping only the final "Add" tap
  silently hits the real network and makes the failure scenarios pass for the wrong reason.
- Section headers are upper-cased (`SUPPORT`, `SETTINGS`); `CardProperty` text has a leading space; at the default test
  viewport the floating Save button covers the cache `Switch`, so tap its label instead.

## Step 5c notes
- New `player_screens_test.dart` (25 scenarios): History page (empty state, newest-first with relative times, unnamed
  playlist, Top 5 this week counts, dedupe in Last Played, live add, "deleted" / "changed" flags, tap opens playlist /
  deleted row does not navigate, load-more on scroll), lifetime stats (hidden until first play, cards / time, cost per
  hour hidden, live update) and the audio bar (hidden when nothing loaded, title + time incl. hours format,
  play/pause icon, skip/seek calls, title change on index, callbacks released on dispose).
- Pattern: seed history rows through `LautiRepository.addHistory` + `history.loadFromDb()` to control `playedAt`. The
  audio bar needs a fake with **sync** broadcast controllers (`_BarAudio`, local to the test file); async ones never
  reached the widget under the fake clock. `CardProperty` text has a leading space (`' 3'`). "changed" is only flagged
  when the playlist is edited *after* the history entry and the page re-checks (history or stats change / reopen).
- Flaky, not from this step: `extras_screens_test` "an unreadable feed shows a snackbar and is dropped" failed once in a
  full `flutter test -j 1` run and passed in three isolated runs. Worth a look in Step 6.

## Step 5d notes
- New `localisation_test.dart` (12 scenarios): en/de/es/fr ARB files have identical keys, non-empty texts and matching
  `{placeholders}`; `supportedLocales` is exactly those four; the Extras page renders in each language with its translated
  section headers and no exceptions; parameterised messages resolve in every language.
- Pure key/placeholder checks read `lib/l10n/*.arb` directly, so a missing translation fails without any widget pumping.

## Step 6 notes
- `scripts/coverage.sh` runs `flutter test -j 1 --coverage` and checks line coverage with plain `awk` (lcov isn't installed
  on this box). It skips generated code, `l10n/` and `third_party/`; `MIN_OVERALL` defaults to 80; `--no-test` re-reads an
  existing `coverage/lcov.info`. Not wired to CI (there is none in the repo).
- `// coverage:ignore-file` added to `kiosk_util`, `wakelock_util`, `permission_util` (platform glue). `main.dart` is not
  imported by any test, so it never appears in lcov.
- `set_overview_screen_test` also covers the set avatar: no, one, shared and more than five covers, and the nested layout of the covers (tiling, halving areas, one layout per set).
- New: `set_overview_screen_test` (overview list, add/duplicate/cancel, swipe-delete ± Undo, import via a fake `FilePicker`,
  set page menu → move to cards), `home_page_test` (drawer navigation, per-page FAB/menu, inline product tour for each
  progress state, save-as-set, Start Kids Mode hints/overlay), `navidrome_search_dialog_test`, `media_selection_test`.
- Bug found and fixed: `LautiSetOverviewWidgetState._load` called `setState` after dispose.
- Flakes fixed: `pumpEventQueue()` does not wait for SQLite's isolate. Added `settleDb()` to `test/support/harness.dart` and
  used it in `history_test`, `lauti_card_test`, `lauti_set_overview_test`, `lauti_repository_test`. The
  `extras_screens_test` RSS flake from 5c was the same thing (fixed 50 ms wait → 250 ms).
- Pattern: a callback that continues after a dialog/menu (`onSelected`, `await showDialog`) runs in the zone of the tap that
  *opened* it, so for flows that then hit SQLite open the menu/dialog inside `tester.runAsync` and add a short real wait.
- Coverage: **81.7 % overall** (3182 / 3896 lines; was 69 % before this step). Domain/storage/services are ≥ 90 % except the
  gaps below; UI screens ≥ 70 %.
- Known gaps (not closed): `lauti_audio` ~1 % (needs an injectable `AudioPlayer` seam — production change),
  `support_service` 56 % (store seam), `lauti_recorder` 47 % (real `record` plugin), `lauti_tile` 72 %,
  `lauti` 74 % (real `Nfc` impl). `lauti_media_selection.dart` is 4 % because it contains unused Flutter-sample code
  (`ExampleExpandableFab`, `ExpandableFab`, `ActionButton`, `FakeItem`) — safe to delete in a cleanup.
- Optional `integration_test/` happy path was not added (needs a device/desktop driver; the widget scenarios cover the flow).

## Coupled sets notes
- `test/sync/coupling_service_test.dart` covers two or three simulated phones on one DB, each owning its own set ids via `ownsSet`. Scenarios:
  - join receives cards and audio
  - "joined" event
  - edit → announce → pull with diff
  - taps are not edits
  - up to date
  - conflict: no overwrite, overwrite, uncouple, cancel
  - third phone pulls from the second while the first is gone
  - direct (Wi-Fi) announcements
  - offline/unreachable
  - made-up couple code is refused
  - one-time codes: a used code lets no second phone in, a closed code stops working, denying couples nothing, a second request while the first waits is refused, members are remembered
  - new key on uncouple (real keypairs): the remaining phones switch to the same new key and keep syncing, the old tag is refused; a phone that was away gets the key when it is back (also across a restart of the leaving phone); a member the leaving phone never met gets it from another member; a rekey from a non-member is ignored
  - uncouple/delete
- `test/sync/lan_link_test.dart` runs the same flow over real local HTTP. It needs `HttpOverrides.global` reset, because flutter_test answers every request with 400. It also tests frame decoding and the limits for strangers: join progress is reported per frame, unknown tag → 404, oversized body → 413, repeated bad requests → 429.
- `test/sync/coupling_ui_test.dart` covers the menu entries, the QR sheet, joining from the overview (name asked, set listed right away) and from Cards (only the replace question), the Allow/Deny question (Deny → joiner gets `isDenied`, a fresh code is shown, closing withdraws it), title icon states, and the pull-to-refresh snackbar. A pull runs real IO from the fake zone, so the test pumps and `runAsync`s in a loop until the snackbar shows.
- Not covered automatically: mDNS discovery and the music-server download on the receiving phone (manual two-device test).


## Kids Mode controls notes
- The set's Kids Mode controls are a choice of three (`KidsModeControls`: none / buttons / list), not a checkbox.
- `test/kids_mode_controls_test.dart`:
  - DB values 0/1/2 and unknown values.
  - Legacy manifests that only carry the boolean.
  - Snapshot JSON round-trip.
  - Signatures for none/buttons are unchanged from before the list existed.
  - The list counts as a settings change.
- `test/kids_mode_test.dart`, "Kids Mode with the card list":
  - Cards with media are listed, empty ones are hidden.
  - Layout: password, then list, then controls; the controls are upright.
  - Always dark.
  - A tap plays the card like attaching it, with the set's volume, counter and `currentlyPlayingCard`, and opens nothing.
  - Alphabetical order (ignoring case and accents, numbers by value), stable while playing.
  - A swipe does nothing.
  - The transport buttons work.
- `home_page_test`: the pinned `KidsModeSettingsPanel` (hidden on an empty set). The collapsed summary shows the choice and the volume. When opened, the panel floats over the cards (they don't move), switches between all three choices and changes `maxVolume`. Tapping beside it closes it. The ⋮ menu has no slider anymore. `export_import_test` round-trips the list choice.

## Playlist playback settings notes
- Order (`PlaylistSort`), repeat (`PlaylistRepeat`) and resume (`LautiPlaylist.resumeEnabled`) live in the pinned `PlaylistSettingsPanel`. The playlist page has no ⋮ menu anymore.
- `parent_screens_test`, playlist editor: no ⋮; the panel is hidden for an empty playlist and for a Record slot; it sets all three, and the closed header shows the new values.
- `lauti_playlist_test`: the content signature ignores all three and the resume point; turning resume off or clearing the point starts from the top; `fromRecord` loads them.
- `lauti_repository_test`: repeat, resume and the resume point round-trip; `saveResumePoint` fires no `changes` (no sync publish); the legacy `play_mode = 'all'` reads as play once.
- `lauti_db_migration_test`: v8 is also upgraded; playlists come out as play once, resume off.
- `lauti_set_test`: a Kids Mode double-tap restart plays `fromStart`; a normal attach doesn't.
- `export_import_test` and `sync/playlist_settings_snapshot_test`: both round-trip repeat and resume; defaults keep the old snapshot signature.
- Not unit-tested: the resume bookkeeping inside `LautiAudio` (needs a real `AudioPlayer`); check it by hand on a device.

## Virtual cards notes
- New `virtual_cards_test.dart`: adding and reloading, linking (playlist, counter and history kept; used tag refused;
  cancelled), removing a tag, the plus button and mark, the link sheet, no NFC, and the Kids Mode sheet for sets with
  only virtual cards.
- The waves in `NfcWaves` never settle: while the link sheet is open, use `pump(duration)` instead of `pumpAndSettle()`.
