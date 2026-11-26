# Coverage

**Current (end of Step 6): 81.7 % (3182 / 3896 lines)** — run `scripts/coverage.sh` (threshold 80 %, excludes generated code,
l10n, third_party and `coverage:ignore-file` platform glue). Per-file numbers and known gaps: `docs/TEST_PLAN.md` → Step 6 notes.
The table below is the historical Step 0 baseline.

# Coverage baseline (end of Step 0)

Measured with `flutter test -j 1 --coverage` (line coverage, from `coverage/lcov.info`).
**Overall: 20% (921 / 4502 lines)** across the 45 files that tests import. Files no test imports
(e.g. `main.dart`, `onboarding/`, `lauti_list_item.dart`) are absent from lcov, so the true baseline is lower.

Targets: domain/storage/services ≥ 90%, UI screens ≥ 70%, overall ≥ 80% (excluding generated, l10n, third_party,
platform glue marked `coverage:ignore-file`).

| File | Lines | Covered |
|---|---|---|
| `lib/card_settings.dart` | 8 | 0% |
| `lib/datamodel/lauti.dart` | 154 | 50% |
| `lib/datamodel/lauti_audio.dart` | 265 | 0% |
| `lib/datamodel/lauti_card.dart` | 121 | 24% |
| `lib/datamodel/lauti_media.dart` | 230 | 48% |
| `lib/datamodel/lauti_playlist.dart` | 296 | 27% |
| `lib/datamodel/lauti_recorder.dart` | 15 | 0% |
| `lib/datamodel/lauti_rss_sheet.dart` | 79 | 97% |
| `lib/datamodel/lauti_set.dart` | 185 | 32% |
| `lib/datamodel/lauti_set_overview.dart` | 301 | 0% |
| `lib/export_import/lauti_exporter.dart` | 52 | 0% |
| `lib/export_import/lauti_importer.dart` | 67 | 0% |
| `lib/extras_password.dart` | 183 | 34% (90% after Step 4) |
| `lib/kids_mode.dart` | 112 | 0% (93% after Step 4) |
| `lib/kiosk_util.dart` | 40 | 2% |
| `lib/l10n/app_localizations.dart` | 21 | 66% |
| `lib/l10n/app_localizations_de.dart` | 135 | 0% |
| `lib/l10n/app_localizations_en.dart` | 135 | 7% |
| `lib/l10n/app_localizations_es.dart` | 135 | 0% |
| `lib/l10n/app_localizations_fr.dart` | 135 | 0% |
| `lib/lauti_media_selection.dart` | 113 | 0% |
| `lib/lauti_tile.dart` | 210 | 0% |
| `lib/message/msg.dart` | 16 | 100% |
| `lib/navidrome/navidrome_search_sheet.dart` | 47 | 2% |
| `lib/navidrome/navidrome_service.dart` | 119 | 15% |
| `lib/navidrome/navidrome_settings_card.dart` | 165 | 0% |
| `lib/navidrome/subsonic_cache.dart` | 61 | 88% |
| `lib/navidrome/subsonic_cover_cache.dart` | 58 | 56% |
| `lib/onboarding/onboarding_service.dart` | 22 | 72% |
| `lib/pages/lauti_card_page.dart` | 14 | 0% |
| `lib/pages/lauti_extras_page.dart` | 11 | 0% |
| `lib/pages/lauti_page.dart` | 187 | 0% |
| `lib/pages/lauti_player_page.dart` | 192 | 0% |
| `lib/pages/lauti_set_page.dart` | 8 | 0% |
| `lib/permission_util.dart` | 23 | 0% |
| `lib/relative_time_util.dart` | 8 | 0% |
| `lib/rss_parser.dart` | 77 | 31% |
| `lib/stats/stats_service.dart` | 34 | 100% |
| `lib/storage/default_feeds.dart` | 1 | 100% |
| `lib/storage/lauti_db.dart` | 56 | 62% |
| `lib/storage/lauti_repository.dart` | 211 | 75% |
| `lib/support/support_service.dart` | 68 | 0% |
| `lib/support/support_widget.dart` | 66 | 1% |
| `lib/wakelock_util.dart` | 6 | 0% |
| `lib/widgets/audio_player_bar.dart` | 60 | 0% |
