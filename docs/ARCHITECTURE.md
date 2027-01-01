# Architecture

How Lauti is put together: a map of the code and the reasons behind the non-obvious parts. Names here (files, types, methods) can be searched for; for the details, read the code. Commands and must-follow rules are in [`CLAUDE.md`](../CLAUDE.md).

## Bird's-eye view

Lauti is a Flutter app (Android, with Linux desktop for development) that plays audio when a child holds an NFC tag to the phone. Parents assign media to cards in **parent mode**; **Kids Mode** is a locked full-screen overlay where attaching a card plays its playlist.

## Code map

### Domain model — `lib/datamodel/`

```
Lauti (root)
 ├── LautiSetOverview  (loads/manages all sets)
 │    └── LautiSet     (named collection of cards, e.g. "Bedtime stories")
 │         └── LautiCard  (one NFC tag, or a virtual card without one)
 │              └── LautiPlaylist  (media assigned to the card)
 │                   └── LautiMedia (one audio item: local file, RSS feed, music server track, or recording)
 ├── LautiAudio        (audio player via just_audio)
 └── History           (recently played playlists)
```

The classes use a **callback-based observer pattern**, with no Provider/Riverpod/Bloc. Domain objects expose `onModify(callback)` / `offModify(callback)`, and widgets call `setState` inside those callbacks.

### Storage — `lib/storage/`

- `LautiDb` opens `lauti_domain.db` (SQLite) with these tables: `lauti_sets`, `lauti_cards`, `lauti_playlists`, `lauti_media`, `lauti_history`, `lauti_feeds`, plus (v6) `lauti_couplings` and `lauti_file_hashes` for coupled sets (v7/v8 added coupling columns). v9 added the resume columns to `lauti_playlists`, v10 the music-server `artist` to `lauti_media`, v11 deleted the curated podcast list that v4–v10 seeded into `lauti_feeds` (rows with `is_seed = 1`; the column is unused now), so `lauti_feeds` only holds podcasts the user added; repeat reuses its old, previously unused `play_mode` column (`'repeat'`, anything else is play once). Desktop uses `sqflite_common_ffi`, Android the standard `sqflite` driver.
- `LautiRepository` is a singleton with CRUD methods for all entities. It uses record DTOs (`SetRecord`, `CardRecord`, `PlaylistRecord`, `MediaRecord`, `HistoryRecord`).
- Startup order: `LautiDb.initialize()` → `Lauti()` → `Lauti.initialize()` (loads sets and history).

**Persistence rules:** each domain object has a `_isPersistedToDb` flag (except `LautiMedia`, which always saves). Setters call `unawaited(_save())` only when the flag is set. A new object becomes persisted via `markPersistedToDb()` after its first insert.

- New card: `LautiSet._saveNewCard()` saves the playlist, then the card, then calls `card.markPersistedToDb()`.
- Sets are persisted by `LautiSetOverview.addSet()` and loaded via `LautiSetOverview.load()`.
- History entries are written in `History.addPlaylist()` and pruned to 200 rows.

### NFC

`Nfc` is abstract (`lib/datamodel/lauti.dart`). On Android, `_NfcImpl` wraps `nfc_manager` and reads the ISO 14443 UID as a hex string (`aa:bb:cc:dd`). On Linux, `NfcLinuxImpl` exposes `simulateCardAttached(cardId)`. `NfcFactory` is a singleton, so tests can inject their own implementation.

On Android, `startSession` turns on reader mode, which belongs to the foreground activity. Android drops it when the activity pauses (for example, screen off) and doesn't reliably restore it. So `LautiApp.didChangeAppLifecycleState` calls `Nfc.restart()` (stop, then start the session) on every resume. This also starts scanning if NFC was off when the app launched.

The manifest declares `android.hardware.nfc` as optional (`required="false"`), so Google Play also offers Lauti to devices without NFC. There `_NfcImpl` never starts a session, and `NfcStatusBanner` says that cards can't be scanned and points to virtual cards. Those, imported or joined (coupled) sets and the card-list Kids Mode still work.

What happens when a tag is scanned:
- **Parent mode:** `LautiSet._digestCard()` adds the card to the set or updates it, and fires `_saveNewCard` async. While a virtual card waits for its tag, `_linkCard()` gets the scan instead.
- **Kids mode:** `LautiSet._playMedia()` plays the card's playlist at the set's `maxVolume` (see [Pling](#pling) for re-attach and edge cases).

**Virtual cards** (`LautiCard.isVirtual`) have no tag. The plus button (`AddVirtualCardButton`, on the Cards page and on a set's page) adds an empty one with a random id (`virtual-<hex>`, so cards added on different phones don't clash in a coupled set). Apart from that they are ordinary cards, but a child can only start them from the Kids Mode card list. So `startKidsMode()` offers to switch the controls to `list` when no physical card of the set has media.

The settings panel on a card's page shows the type as a choice between NFC and virtual card; picking the other one switches (`lib/widgets/nfc_link.dart`):
- **Link** (`linkCardToTag`): a sheet with running waves (`NfcWaves`) waits for a tag. `LautiSet.startLinking()` is active for as long as the sheet is open, and the next tag becomes the card's id (`LautiCard.linkToTag`). A tag another card of the set already uses is refused, and the sheet names that card and keeps waiting. `Lauti._onCardAttached` sends the scan to the waiting set even if it isn't the current one, because the page can be opened from the history. Without NFC a message appears instead of the sheet.
- **Remove the tag** (`unlinkCardFromTag`): after a confirmation the card gets a random virtual id (`LautiCard.unlinkFromTag`). The tag is free again, so attaching it adds a new card.

In both directions the playlist object and its id stay. `LautiRepository.relinkCard()` swaps the card row and updates the playlist and history rows, and `History.relinkCard()` the entries in memory, since History looks cards up by id. Only this set changes: a copy of the card in another set keeps its id.

On Linux the keys E, R (fixed tags) and T (new tag) stand in for scans, on the card list and in the link sheet (`NfcLinuxImpl.onKeyEvent`).

### Mode switching and password

`Lauti.setMode(LautiMode)` toggles between `parent` and `kid`. Kids Mode shows a full-screen black overlay (`KidsModeCard`) with 4 circular buttons. To exit, the parent presses them in the saved sequence.

What else the overlay shows is the set's `LautiSet.kidsModeControls` (`KidsModeControls` in `enums.dart`). Parents choose it in `KidsModeSettingsPanel`, which is pinned above the card list:
- `none`: only the 4 buttons; NFC cards start playback.
- `buttons`: sideways transport buttons (previous, play/pause, next, record) above the 4 buttons.
- `list`: for older kids. Always dark (`lautiTheme(Brightness.dark)`, `theme_settings.dart`). From top to bottom: a read-only list of the set's cards with media, the parent mode's `AudioPlayerBar` on black (`alwaysVisible`: shown with disabled buttons before anything has played), and the 4 buttons. A thin divider separates the list from the controls, like below the Kids Mode settings header in parent mode. Rows show only the cover and the card's name. A card with a Record slot gets its record button above the bar; while recording, pause/resume and stop sit there and the bar is disabled (`enabled: false`) so playback can't start over the recording. Tapping a row calls `LautiSet.playCard()`, which is the same path as attaching the tag (counters, history, re-attach pling). Rows can't be opened, swiped or edited, and they are sorted alphabetically by the name shown (ignoring case and accents, numbers by value: "Folge 2" before "Folge 10"), not by last attach as in parent mode, so a tapped card doesn't jump to the top.

`isAudioControlEnabled` is derived (`!= none`). The choice is stored in the old boolean column `lauti_sets.is_audio_control_enabled` as 0/1/2, so no migration was needed. Exports and sync snapshots write `kidsModeControls` by name and keep the boolean `isAudioControlEnabled` for older versions (reading falls back to it). The snapshot signature only gains a `controls=list` line for the list, so sets coupled before it existed keep their signatures.

`PasswordService` (`lib/extras_password.dart`) has three internal states: `display`, `edit`, `kids`. The password is exactly 4 distinct button indices, stored via `shared_preferences`. Until the user saves one (`isPasswordUserDefined`), the default 1-2-3-4 applies, and an info box at the top of the password page says so.

### Audio — `lib/datamodel/lauti_audio.dart`

`LautiAudio` wraps `just_audio`'s `AudioPlayer` (plus a second player for sound effects). `playPlaylist()` builds a `ConcatenatingAudioSource` and respects the playlist's playback settings: `PlaylistSort` (inOrder / shuffle) and `PlaylistRepeat` (once / repeat, as just_audio's `LoopMode.off` / `all`).

**Resume** (`LautiPlaylist.resumeEnabled`): while such a playlist plays, `LautiAudio` keeps its resume point (media id and position) up to date: on pause, stop, track change, every 5 s while playing, and before another request replaces it. Saves start only once the request has really played, so loading a source can't overwrite the point it's resuming from. `playPlaylist()` without `startMedia` then starts at that item and position (RSS items at the item only, as the episode may change). Finishing the playlist clears the point; so does a double-tap restart (`fromStart: true`), from a tag or a card row. The point is written with `LautiRepository.saveResumePoint()`, which doesn't fire `changes`, so it never publishes coupled sets. Exports and sync snapshots carry `repeat` and `resumeEnabled` but not the point; the snapshot signature adds them only when not at their defaults. On Linux it needs `JustAudioMediaKit.ensureInitialized()`.

**Now playing:** `LautiAudio.nowPlaying` (`ValueNotifier<NowPlaying?>`, a record of `playlistId` and `mediaId`) is non-null only while `isPlaying()`. It's updated on every player state change, on track changes and when a request starts, and becomes null on pause, stop and completion. It's separate from `registerOnPlayPause` because that only fires when the play/pause bool changes, not on a track change. Card and playlist item rows listen to it for their play indicator.

For RSS media, `LautiMedia.getNextRssEpisode()` fetches the feed at play time (latest or random episode). `LautiAudio` keeps the picked episode's title next to its URI, and `currentTitle` returns it (the item's name for everything else): the audio bar and the lock screen show it, with the podcast's name as the artist. `CustomRssFeed` (`lib/rss_parser.dart`) does the HTTP fetch and XML parsing.

**Finding a podcast:** the "Add RSS feed" sheet (`LautiRssSheet`, `lib/datamodel/lauti_rss_sheet.dart`) suggests, as the user types a title or URL, the feeds they added before under an "Added before" header (`LautiRepository.searchFeeds`, newest first; the cover comes from a `lauti_media` row with the same URL, since `lauti_feeds` stores none). A typed title of 3+ characters is also searched on Podcast Index (`PodcastIndexClient`, `lib/podcast_search/`; `search/byterm`, signed with the app's key and secret, which `podcast_index_credentials.dart` reads with `String.fromEnvironment` from `--dart-define-from-file=secrets/podcast_index.json` (that file stays in the private repo; `github_release.sh` and `record_journey.sh` pass it), 600 ms debounce, stale responses dropped). Those results follow under a "Found online" header (users don't know the name Podcast Index), without URLs already listed, feeds in the app's language first. Without a key the online part is off; on an error the sheet says the online search isn't available and keeps the local results. Picking any suggestion fills title and URL; the feed is validated on add as before and then remembered in `lauti_feeds` (a feed that fails to load is deleted there).

The main player is published to the Android MediaSession (`initSystemMediaControls`), which gives the lock screen, notification and headset buttons their controls.

**Cold-start retry:** on some devices the first playback after a cold start fails asynchronously (the audio HAL isn't warm yet). The error can even arrive a few hundred ms *after* the player reported ready/playing: on a Pixel 8a, media3 1.4.1 throws `IllegalArgumentException` from `DefaultAudioSink.getFramesPerEncodedSample`. Until a request has played for `_earlyFailureWindow` (3 s), `_handlePlaybackError` retries the request up to 2 times instead of skipping the item with a pling.

#### Pling

`assets/sounds/pling.wav`, played on the effects player so main playback isn't interrupted. It plays when:

- **A playing card is re-attached.** A quick second re-attach within the restart window restarts the playlist instead (`LautiSet._playMedia`). Taps on the playing card in the Kids Mode list and the parent Cards list (`previewCard`) go through the same gate (`_plingInsteadOfPlay`), so a card started in one list plings when tapped in the other.
- **Kids Mode sees an unknown card or a card without media.** The child still gets feedback that the tag was read.
- **An item is unplayable.** Failing or empty feeds and missing local/recorded files are dropped before playback. Stream errors (404, server down) are skipped at runtime by reloading the sequence at the next index, but only once the cold-start retries are used up. On Android the same error can arrive both from `setAudioSource` and on `playbackEventStream`, so failures are de-duplicated by index.
- **A Record slot has nothing recorded yet.** The pling is the dummy tone, so a Record card never plays silence.

`FailurePlingGate` limits a run of failures to one pling. It is re-armed only when something has actually played.

#### Record media type (voice messages)

**Switched off:** `Features.recorder` (`lib/features.dart`) is false, so the speed dial doesn't offer "Recorder" and Kids Mode has no record button (not even an empty slot). Existing Record cards still play their recording. The microphone permission is removed: `RECORD_AUDIO` is stripped with `tools:node="remove"` in `AndroidManifest.xml` (the `record` plugin declares it itself) and `NSMicrophoneUsageDescription` is commented out in `ios/Runner/Info.plist`. To re-enable, flip the flag and restore both. Tests switch the flag on in `setUp`.

`LautiMediaType.record` is the fourth media type, alongside `local`/`rss`/`subsonic`. A playlist with a Record slot may contain **only** that one item: `LautiSpeedDial` (`lib/datamodel/lauti_playlist.dart`) offers "Record" only while the playlist is empty, and hides the other add-options once a Record item exists.

- Adding one creates an empty placeholder via `LautiMedia.markAsRecordPlaceholder()`.
- Recording happens live in Kids Mode (`lib/kids_mode.dart`), not in the playlist editor. When the card is attached, a red-dot button starts/pauses/resumes/stops a recording via `LautiRecorder` (`lib/datamodel/lauti_recorder.dart`, wrapping the `record` package). The button only shows when `LautiSet.isAudioControlEnabled` is on. On stop, `LautiMedia.recordedFileUrl =` persists the path.
- `LautiSet.currentlyPlayingCard` tells the record button which card is attached, so it acts on that card's Record slot.
- Recording on Linux needs `parecord`, `pactl` and `ffmpeg` installed.

### Music server (Subsonic) — `lib/navidrome/`

`NavidromeService` (singleton) talks to any Subsonic-compatible server (Navidrome, Airsonic, Gonic, …) with token auth (MD5 + salt). Endpoints: `/rest/ping`, `/rest/search3`, `/rest/getSong`, `/rest/stream`, `/rest/getCoverArt`. API version `1.16.1`.

- `MusicServerListTile` (Extras page) shows the hostname and live connection status. `MusicServerSettingsPage` has URL/user/password, "Test connection" / "Save", and a "Keep songs on device" switch.
- Durations come from `search3`. Rows saved with `0` are backfilled via `getSong` when first shown (`LautiMedia.refreshSubsonicDurationIfMissing()`).

**Offline cache** (`subsonic_cache.dart`): songs are stored as `<songId>.mp3` under `getApplicationSupportDirectory()/subsonic_cache/`. Downloads only happen while `NavidromeService.isCacheEnabled` is on (pref `navidrome_cache_enabled`, default off). Turning it on, or importing a set with music-server items, calls `cacheAll()`. Playback (`LautiAudio._subsonicUri`) uses a cached file whenever one exists, even with the switch off. Otherwise it streams and triggers a background download. `pruneUnused()` deletes files no `lauti_media` row references anymore, and runs after deleting a music-server item, a card or a set.

**Covers** (`subsonic_cover_cache.dart`): music-server rows store `album_id` and `cover_art_id`, taken from `search3` or backfilled by `refreshSubsonicInfoIfMissing()`. `SubsonicCoverCache` downloads covers into `subsonic_covers/` on first display. This is always on and pruned together with the song cache. `cacheAll()` runs after a set import (once `refreshSubsonicInfoIfMissing()` has backfilled missing album/cover ids, which retries if the server was unreachable), at startup, and when the song-download switch is turned on, so imported sets get covers even if the first attempt failed. Exports carry cover ids only, never image bytes. For podcasts, an rss row stores the feed's channel image URL (`CustomRssFeed.channelImageUrl`) in the same `cover_art_id` column. Ids starting with `http` are downloaded directly (`u_<md5>.img`), and older rows are backfilled by `refreshRssInfoIfMissing()`. Local files store the cover embedded in their tags (ID3v2 APIC, MP4 covr, FLAC/OGG picture, read with `audio_metadata_reader` in an isolate) as `local_<md5 of image>`. The image goes into the same cache dir, so the tracks of one album share an id. Local ids are never downloaded and never exported. `localUrl` extracts the cover, and `refreshLocalCoverIfMissing()` backfills older and imported rows, or rows whose cached image is gone. **Local titles and artists:** `localUrl` names a local item after its title tag (`readTrackTags` in `lauti_media.dart`, `audio_metadata_reader`; blank or whitespace-only tags count as missing), falling back to the file name without extension. `refreshLocalTitleIfMissing()` renames older items that are still named after their file once, and the playlist too if it carries that name; a name that differs from the file name (user edited) is kept. A local file's artist isn't stored: `LautiAudio.currentArtist` reads it from the file's tags. Music-server items store theirs (`artist` column on `lauti_media`, DB v10), set by `setSubsonicSong` and backfilled for older rows by `refreshSubsonicInfoIfMissing()` from `getSong`; it travels in exports and sync snapshots (only when non-empty, not part of the signature). If it's still empty, a downloaded track's tags are used. An episode uses the podcast's name. The audio bar shows `title · artist`, and the lock screen sets it as the artist. `CoverArtAvatar` / `LautiListRow(coverArtId:)` fall back to the pixel-art `CardAvatar`. A card shows a cover only if all its items share one (`LautiPlaylist.singleAlbumCoverArtId`: one music-server album, or all rss items or all local items with the same cover). A row on the Sets page shows those covers of its set (`SetCoverAvatar`, from `LautiSet.coverArtIds`: cards in list order, so most recently attached first, each cover once). One is shown whole; two to five are nested in the 60×60 square (`nestedCoverRects`): the first (most recent) takes half of it, each next one half of what is left, cutting vertically and horizontally in turn, and the last takes the rest, so the areas are 16:8:4:2:2 for five covers (8:4:2:2, 4:2:2, 1:1 for fewer) and the square is always filled. Each cover is cropped (`BoxFit.cover`) to its cell. The direction of the first cut and the side of every cell come from the set id (`coverLayoutVariant`), so each set looks different but always the same; further covers are left out, and covers that can't be fetched are skipped. `scripts/seed_mock_sets.sh` adds sets "Mock covers 1" to "Mock covers 6" with numbered covers to the Linux database for looking at this. With none, the row keeps the tinted pixel-art avatar. The row re-reads them when returning from the set page, since playlist edits don't notify the set.

### Coupled sets — `lib/sync/`

Two or more phones that use the **same physical NFC cards** can share one set. Cards are matched by tag UID, so different tags don't match. Virtual cards are matched by their random id; linking or removing a tag reaches the other phones as one card deleted and one added. Phones only sync with each other on the same Wi-Fi, with lauti open on both; there is no internet relay.

- **Pairing.** "Couple this Set" (⋮ menu on the Cards tab and on a set page) calls `CouplingService.couple(setId, approve: …)`. For an uncoupled set this creates a couple group (`coupleId` plus a random 32-byte `groupKey`). It always creates a **one-time** `InviteCode` (`LAUTI-COUPLE|2|token|hostDeviceId|setName`), shown as a QR code with a "Copy code" button. The code doesn't contain the group key.
  - The token is 32 random bytes. The joiner sends `{op: join, device}`, sealed with the token, under `inviteTag` = sha256(`lauti-invite:<token>`). Phone A then asks its user "Allow this phone to join?" (`approve`, capped at 2 min). Allow or Deny, the code is used up and the sheet shows a fresh one; a second request while the question is open gets `busy`. Only on Allow does phone A reply with `coupleId` and `groupKey`, sealed with the token. Open codes live in memory (`_invites`) and `closeInvite()` withdraws them when the sheet closes.
  - The group stays pending (in memory only, no title icon, not announced) until the first phone joins with `hello`. Closing the sheet before a phone was allowed in leaves the set uncoupled.
  - The other phone uses "Join another phone's Set" to scan (`ScanCodePage`, `flutter_zxing`: zxing-cpp, no ML Kit, so it's F-Droid-clean) or paste the code, waits for the approval and fetches the manifest. Where the set goes depends on where "Join another phone's Set" was opened (`JoinTarget`):
    - From Cards ⋮ (while the Cards tab isn't coupled), it always goes to the Cards tab, after confirming to replace existing cards.
    - From the Sets speed dial, it is always a new named set; the name is prefilled from phone 1. `LautiSetOverview.reload()` notifies the overview (`registerOnChanged`), so the set shows right away.
  - A refusal shows its own message (`SyncException.isDenied`). While receiving, the sheet says "Preparing…" until the files this phone lacks are known (it hashes its local audio first), then shows the percentage.
  - In the ⋮ menu sheets, Export and the coupling entries form their own block (`showMenuSheet(sharing: …)`), between the set actions and the Kids Mode settings.
  - Any member can show a code, so a third phone can join from any of them.
- **Identity and crypto.** Each phone has a secp256k1 keypair (`DeviceIdentity`, in shared_preferences); its x-only public key is the device id. Everything exchanged is sealed under the group key (`SyncCrypto`: AES-256-CTR plus HMAC-SHA256, encrypt-then-MAC, with keys derived from the group key; not AES-GCM, because pointycastle's GCM runs at ~1 MB/s and blocked the UI while receiving songs). Groups are found by `coupleTag` = sha256 of the couple id.
- **Members and new keys.** `lauti_couplings.members` (v8) lists the other phones known to be in the group: the inviting phone adds a phone it allowed in, the joiner adds the inviting phone, and anyone sending a valid announcement is added.
  - When a phone uncouples, it makes a new `coupleId`/`groupKey` and seals it once per remaining member with a key only the two can derive (sha256 of `lauti-rekey:` + their ECDH secret, `sharedSecret` in `device_ecdh.dart`), then forgets the group.
  - The `{left: true, rekey}` announcement under the old tag is kept as a *leave notice* (`_LeaveNotice`, shared_preferences `lauti.sync.pending_leaves.<deviceId>`) until every member it names got it: it is delivered whenever such a member shows up on the Wi-Fi (`onDeviceReachable`, `refresh`). Notices expire after 90 days. Links keep running while notices are pending.
  - A remaining phone accepts the new key only from a device in its member list, then switches (`SetCoupling.rekey`) and announces under the new tag. A request is answered with the key it came with, even if it moved the group.
  - Members the leaving phone didn't know (it never met them on the Wi-Fi) get the new key from a phone that switched: it queues a `{moved: true, gone, rekey}` notice of its own, sealed per pair the same way and accepted only from a known member.
  - This needs the device's private key (`CouplingService.privateKey`, from `DeviceIdentity`); without it (most tests) keys stay. A phone that is lost, rather than uncoupled, can't be cut off this way.
- **Versions.**
  - A version is a UTC millisecond datetime. `lauti_couplings` stores, per set:
    - `base_version`: what this phone has.
    - `lineage`: the versions it builds on.
    - `base_signature`: `SetSnapshot.signature`. It covers settings, card UIDs, playlist names and sort, and item type/url/rss option. Files are identified by sha256, not by path; music-server songs by their song id. Attach counters and play times are excluded.
    - `head_version` / `head_author`: the newest version another phone announced.
  - v7 added `base_files_signature` (unused since songs aren't sent between phones) and `own_content_pending`: this phone published content that others may not have pulled yet. v8 added `members` (see above).
  - When the announced head has the same content signature as this phone's base, it is taken in the background without a transfer and never counts as a conflict.
  - A conflict needs content changes here: unpublished edits, or a published version (`own_content_pending`) that is missing from the remote lineage.
  - Every repository write emits `LautiRepository.changes`. `CouplingService` debounces this for 3 s, recomputes the signature and, if it changed, publishes a new version and announces it. If another phone is already ahead, it doesn't publish; the set shows the conflict icon instead.
  - `SetCoupling.state` drives the title icon: `link` when up to date, `cloud_download` when changes are available, `sync_problem` for a conflict.
- **Pull** (pull-to-refresh on the card list, or tapping the title icon): `CouplingService.pull()`.
  1. Asks phones on the same Wi-Fi for their head version.
  2. Fetches the manifest from a phone that has the newest version. The original author doesn't need to be online.
  3. If this phone has unpublished edits, or its version isn't in the remote lineage, asks the user: "Overwrite my changes" or "Uncouple".
  4. Downloads the missing files and verifies their hashes.
  5. Replaces the set (`SetApplier`), keeping this phone's attach counters.
  6. Shows "x modified, y added, z deleted" (`SetDiff`).
- **Files.**
  - Audio of local and recorded items is received into `<docs>/audio/sync/<sha256><ext>` (`BlobStore`, pruned when no longer referenced). A file this phone already has anywhere (any local or recorded item, found by its cached hash, `BlobStore.localAudioByHash`) is reused in place and never transferred.
  - Music-server songs and their covers are never sent between phones. After a pull or join, the receiver downloads them from its own server (`SetApplier.downloadFromServer`, forced even with the cache switch off). Without access to that server, they stay unplayable until it has access. Song ids are server-specific, so coupled phones should use the same server.
  - Covers extracted from local audio (`local_` ids) can't be downloaded; they travel with the snapshot into `SubsonicCoverCache`.
  - File hashes are cached in `lauti_file_hashes`, keyed by path, size and mtime.
- **Transport** (`SyncLink`):
  - `LanLink` (Wi-Fi, the only link): an HTTP server on an ephemeral port with `POST /sync` (length-prefixed sealed frames), discovered via mDNS `_lauti._tcp` (bonsoir) with TXT `id=<deviceId>`. Announcements are pushed directly to discovered phones; a phone that shows up later asks for heads (`onDeviceReachable`). After joining, a phone also asks, which is how it learns the other members.
    - The server is open to the whole network, so it limits strangers. A request whose tag the host doesn't accept (`SyncHost.acceptsTag`) is refused before its body is read. Bodies are capped at 64 KB and must arrive within 10 s. At most 16 requests (6 per address) run at once, and 503 is returned beyond that.
    - Refused requests and requests nobody answers (bad seal) count as strikes. Once an address has 60 strikes within a minute, it is blocked for a minute (429). Valid traffic is never throttled.
- **Lifecycle.** `main()` builds the service (`load()`, then `connect()` without awaiting it). Links only start once a set is coupled or a join begins. `refresh()` runs when the app resumes. Sync only happens while lauti is open; there's no background service.
- **Tests.** Pass `ownsSet` so several in-process "phones" can share one database. `FakeSyncHub`/`FakeSyncLink` (`test/support/fake_sync.dart`) simulate the Wi-Fi; `FakeSyncLink.away` takes one phone off it. `LanLink(useMdns: false)` + `addPeerForTest` exercises real HTTP.

### Support / in-app purchases — `lib/support/`

`SupportService` (singleton) sells one-time consumable donations (€1, €2, €5, €10) through a `StoreBackend` (`store_backend.dart`). `store_backend_select.dart` picks the backend at compile time: `store_backend_play.dart` (Play Billing via `in_app_purchase`, the only file importing that plugin) or `store_backend_none.dart` (never available). The service only starts the store on Android/iOS, because the plugin isn't registered on desktop. Debug builds skip the store and record donations locally (`buyDummy`). After a purchase, the thank-you state shows for 30 days. The service is initialized lazily from `SupportWidget.initState()`.

`SupportWidget` sits on the Extras page: the description text and a right-aligned "Support Lauti" FAB-style button. In the Play build the button opens a bottom sheet with one FAB-style button per amount; tapping one closes the sheet and starts the purchase. In the F-Droid build (`useDonateLink` in `donate_link.dart`, i.e. `appFlavor == 'fdroid'`) the button opens `donateUrl` in the browser instead.

### Build flavors (Android)

`android/app/build.gradle` has two flavors in the `store` dimension, both with `applicationId com.limonaturan.lauti`:

- **`play`** (the default via `default-flavor: play` in `pubspec.yaml`, so plain `flutter run`/`flutter build apk` use it): Play Billing donations. The BILLING permission comes from the `in_app_purchase` plugin's manifest.
- **`fdroid`**: no proprietary libraries. F-Droid rejects Play Billing, and Flutter can't drop a Dart plugin per flavor, so `scripts/fdroid_prepare.sh` runs first: it removes `in_app_purchase` from `pubspec.yaml`, points `store_backend_select.dart` at the stub and deletes the Play backend. It changes the working tree, so run it only in F-Droid's build checkout or a scratch clone. Then `flutter build apk --release --flavor fdroid`. Recipe draft: `docs/fdroid.md`.

The QR scanner is `flutter_zxing` in both flavors, so only Play Billing differs.

### Onboarding — `lib/onboarding/`

`OnboardingService` persists `onboarding_kids_mode_started`. While `tourActive` (Kids Mode never started), the Cards page and the playlist editor reserve a `TourStepArea` (`lib/lauti_tile.dart`) at the bottom. Its text is derived from live state: no cards → hold an NFC tag or add a virtual card; no media → add audio; media present → start Kids Mode. `startKidsMode()` ends the tour for good. There are no dialogs.

### UI

- **Cards page** (`LautiSetWidget`, `lib/datamodel/lauti_set.dart`): the pinned `KidsModeSettingsPanel` above a `ListView` of `LautiCardWidget`s. A row shows the cover, the playlist name and, below it, the total length of all items (`MM:SS` or `HH:MM:SS`, `formatDuration` in `lauti_media.dart`; always shown, `00:00` for an empty card) followed by ` · N tracks` when there is more than one track. With *Show card ID* on (Extras, `CardIdSettings` in `lib/card_id_settings.dart`, `shared_preferences` key `show_card_id`, off by default) the line starts with an outlined cookie icon (as on the setting) and a seven-character pseudo ID (`shortCardId`: FNV-1a hash of the card ID in base 36), e.g. `🍪 203js9d · 12:34 · 3 tracks`; rows listen to `CardIdSettings.visible` and update live. Podcast length is unknown (the episode is picked at play time), so a playlist containing any podcast shows no length: just "Podcast" for a single podcast, otherwise only the track count. Local files report their length asynchronously and then notify the playlist so the total updates. Tapping it plays the card at the set volume (a parent preview via `LautiSet.previewCard`, not counted as a play); tapping the card that is playing plings, and a second tap within the restart window restarts it from the top, as with re-attaching in Kids Mode; a chevron area on the right, set off by a vertical line as tall as the cover, opens the playlist. The line sits 72 px from the row's right edge, where the swiped-open trash box starts, and the chevron is centred between line and edge. A card without media has no line (a 1 px gap keeps the chevron in place) and opens from anywhere on the row. Swiping left reveals delete; there is no swipe-to-play. A virtual card shows a phone icon and "Virtual" at the start of the line below its name. As the trash box opens, that row's line and chevron fade out (`SwipeRevealFade`). While a trash box is open (`SwipeActionListItem`, shared with the set and playlist lists), no row takes taps, and a tap anywhere but the trash box (`TapRegion`) slides it shut. Collapsed, it shows the title "Kindermodus" over two captioned values: *Bedienung* (the Kids Mode controls) and *Lautstärke* (the max volume, in a fixed width so the row doesn't shift). Tapping it opens a panel with radio buttons (icon, label and one-line explanation each) and the volume slider. The panel floats over the list in a `Stack` instead of pushing it down, and tapping the list behind it closes it. Attaching a card in parent mode moves it to the top (`_digestCard`), and `LautiSet.onCardDigested` makes the list glide up to it (`animateTo(0)`, 350 ms, ease-out cubic). The same widget is used on the Cards tab and on a set page. An empty set hides the panel: there is nothing to play in Kids Mode yet. While a card's playlist is playing, its avatar carries a `PlayingIndicator` (white play icon on a dark circle, `LautiListRow.playing`), driven by `LautiAudio.nowPlaying`.
- **Sets page** (`LautiSetOverviewItemWidget`, `lib/datamodel/lauti_set_overview.dart`): a row shows the set name with its coupling icon and, below it, the card count ("49 cards"). It does not show the last-played time, though `LautiSet.lastPlayedAt` is still saved and synced. Its avatar is made of the set's covers (`SetCoverAvatar`, see **Covers**). The whole row opens the set and ends in the same `RowChevron` as an empty card row, at the same spot, fading out on swipe.
- **History tab** (`HistoryWidget`, `lib/pages/lauti_player_page.dart`): rows that open their playlist end in a `RowChevron` (60 px high, so the row keeps its height). A row whose card was deleted has no chevron and no tap. *Top 5 – This Week* and *Last Played* both cover only the last 7 days (`_thisWeek()`, rolling, re-checked by the 1-minute refresh). With no play in that window the tab shows the lifetime stats (if any) as the `header` of the `NoHistoryYet.png` empty state (`LautiEmptyState.header`: the image keeps its position from the page without stats), with "Nothing has been played this week so far." (`historyNothingThisWeek`); "No media has been played yet." is only for a history and stats that are both empty.
- **Audio player bar** (`AudioPlayerBar`, `lib/widgets/audio_player_bar.dart`): the footer on every page once something is loaded. Title (`LautiAudio.currentTitle`: the episode title for a podcast) and position / length, a seek slider (`LautiAudio.seek`, disabled while the length is unknown; while dragging, the time shows the drag point and player position updates are ignored), then previous, -15 s, play/pause, +15 s, next. `enabled: false` disables all of it.
- **Pinned settings** (`PinnedSettingsPanel`, `lib/widgets/pinned_settings_panel.dart`): the collapsible header + floating panel shared by the Kids Mode settings and the playlist settings. `SettingsPanelValue` is one captioned value in its header. While the panel is open, the page's FAB is hidden (no animation): the page owns a `SettingsPanelOpen` notifier, passes it to the panel and wraps the FAB in `HideWhileSettingsOpen`. The FAB stays mounted, because the playlist's speed dial still handles files and podcasts that are loading.
- **Playlist page** (`PlaylistWidget`, `lib/datamodel/lauti_playlist.dart`): `PlaylistSettingsPanel` is pinned above the items. Titled "Card". Collapsed, it shows *Type* (NFC or virtual, see **Virtual cards**), *Order*, *Repeat* and *Resume*, each a heading over an icon and a short value. Each label is as wide as its widest value (`SettingsPanelValue.labelOptions`), so the icons don't move. Open, it has radio buttons for type, order and repeat under the same headings and a switch for resume. An empty playlist and a Record slot only have the type. There is no overflow menu. An item row (`LautiMediaWidget`, `lib/datamodel/lauti_media.dart`) shows the name and, below it, plain text joined with ` · `: the type (file extension, `Subsonic`, or the Record label), then the length or "Not recorded yet". A podcast shows just "Podcast". The only icon is the download indicator on Subsonic items (on the device or streamed). Tapping an item plays the playlist from that item at the set volume (`playPlaylist(..., startMedia:)`, a parent preview like tapping a card). Swiping left reveals delete (`SwipeActionListItem`); there is no swipe-to-play. A long press and drag reorders the items (`ReorderableListView`). The item that is playing right now shows the `PlayingIndicator` on its avatar; it moves with the track and goes away on pause, stop or end.
- **Extras page** (`lib/pages/lauti_extras_page.dart`): Support → `SupportWidget`; General → `PasswordListTile`; Advanced → `MusicServerListTile`. Right above About, the *Show card ID* switch (`CardIdListTile`). Rows use `kSettingsRowPadding` (8 px sides, like the card rows' `LautiListRow`). Rows that open a page end in the same `RowChevron` as an empty card row (faded chevron in a 56×64 box, `kRowChevronGap` before it), so the chevrons line up. The debug language row uses the same chevron; About keeps its `open_in_new` icon (it opens the website), drawn by `RowChevron` in the same faded square so it lines up too.
- **Shared widgets** (`lib/lauti_tile.dart`): `LautiEmptyState` (image, message, optional pinned `header`; laid out by `_EmptyStateLayout`: the image box is 60 % of the width and of the height above the message, centred there, and left out on small screens: when it would be shorter than 120 dp or run into the header; always left out in dark mode), `LautiTile`, `SetCoverAvatar` (cover slices for a set), `LautiSectionHeader` (small-caps separator used on Extras, Cards and History), `CardAvatar` (60×60 colour grid seeded by card id, via `generateColorPaletteFromString`).
- **Controllers** (`lib/controller.dart`): static handler classes (`ScaffoldAudioController`, `SaveSetController`, …) let widgets talk across the tree without threading callbacks through constructors. Each has a single `static Function?` handler.

### Localization

ARB files are in `lib/l10n/` (English, German). The generated code is `lib/l10n/app_localizations*.dart`.
