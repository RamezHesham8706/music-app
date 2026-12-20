# Music

A personal music and podcast player. Your files, your links, podcast feeds.
No account, no ads, no server, nothing sent anywhere.

Flutter, one codebase: Android first, Windows from the same source.

## Build

```bash
flutter pub get

# Android (signed with android/keys/music-release.jks via android/key.properties)
flutter build apk --release --split-per-abi
# -> build/app/outputs/flutter-apk/app-arm64-v8a-release.apk

# Windows (must run on Windows, needs Visual Studio with the C++ workload)
flutter build windows
```

The signing key lives in `android/keys/` and its passwords in
`android/key.properties`. Both are gitignored on purpose: keep them, and every
later build installs over the previous one as an update instead of demanding an
uninstall.

## What is in it

| Area | Where |
| --- | --- |
| Colours, spacing, type, motion tokens | `lib/core/theme/tokens.dart` |
| Cover-art palette (k-means in OKLab + the addendum's rules) | `lib/core/theme/palette.dart` |
| English/Arabic copy, RTL | `lib/core/i18n/l10n.dart` |
| Library document (tracks, playlists, shows, cache, lyrics, settings) | `lib/data/store/app_store.dart` |
| File import and ID3/cover reading | `lib/data/library/local_importer.dart` |
| Direct links: probe, add, title from URL | `lib/data/library/link_importer.dart` |
| Stream-while-caching, downloads, LRU cache | `lib/playback/playback_controller.dart`, `lib/data/cache/` |
| Podcast RSS, conditional GET, new-episode alerts | `lib/data/podcasts/rss_service.dart` |
| Lyrics (LRC + LRCLIB) | `lib/data/lyrics/` |
| Update check / download / install | `lib/data/update/update_service.dart` |
| Screens | `lib/ui/` |

## Tests

```bash
flutter test                       # store and search behaviour
flutter test --update-goldens      # regenerate the screen images in test/goldens
```

The golden test renders the real screens with the bundled fonts, so a layout
regression shows up as a changed image rather than a surprise on the phone.

## Deliberate choices

- The library is one JSON document written atomically, not SQLite: a personal
  library is small, and this keeps every write in one place and easy to back up.
- No background scheduler: feeds refresh every 6 hours while the app is open,
  plus on launch and on demand.
- Nothing is transcoded. "Quality" decides what we are willing to pull over a
  metered connection and what auto-downloads, since there is no server to make a
  second copy at a lower bitrate.
