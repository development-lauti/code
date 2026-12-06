# Build-time secrets

The online podcast search in the "Add RSS feed" sheet uses the
[Podcast Index](https://podcastindex.org) API, which needs an API key and
secret. They are passed in at build time and are not part of the public source.

To turn the search on in your own build:

1. Get a free key at <https://api.podcastindex.org/signup>.
2. Copy `podcast_index.example.json` to `podcast_index.json` and fill in both values.
3. Build or run with `--dart-define-from-file=secrets/podcast_index.json`, e.g.

   ```bash
   flutter run --dart-define-from-file=secrets/podcast_index.json
   ```

Without it the app works as usual, just without the online search.
