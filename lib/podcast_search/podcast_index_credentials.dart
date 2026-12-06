/// API credentials for https://podcastindex.org, used by the online podcast
/// search in the "add RSS feed" sheet.
///
/// They are not in the source: they come in at build time from
/// `secrets/podcast_index.json` (see `secrets/README.md`), e.g.
/// `flutter run --dart-define-from-file=secrets/podcast_index.json`.
/// That file is kept out of the public repo. A build without it has empty
/// values, and the online search is then switched off.
library;

const String kPodcastIndexKey = String.fromEnvironment('PODCASTINDEX_KEY');
const String kPodcastIndexSecret =
    String.fromEnvironment('PODCASTINDEX_SECRET');
