# PixelMusic for iOS

Native SwiftUI port of **PixelMusic** designed to build completely on **GitHub Actions (`macos-15`)** from Windows — no local Mac required.

[Android screen inventory and iOS coverage](ANDROID_SCREENS.md)

## Finding the new screens

- Home > Your music and mixes opens history, rankings and full collections.
- Library > Artists opens discographies. Library > Playlists supports editing and JSON metadata exchange.
- Explore > Podcasts organizes imported episodes. Turn on DJ Space in Settings > Experimental to mix imported files.
- Settings > Accounts connects ListenBrainz. Other music sites open in Safari without transferring account sessions to the app.
- Settings > Widget Studio previews the iOS 17+ shortcut widget. Configure the installed widget with Edit Widget. Sign the extension along with the app.
- The player menu opens song details, share cards, timed LRC input, equalizer and saved presets.

## What's included
- **Expressive UI & Themes:** Exact PixelMusic **Sage**, **Sunset Orange**, and **Purple Pink** light/dark palettes, dynamic album-art tinting, native frosted glass blur, **Expressive / Default / Full Width** nav bar styles, collapse-on-scroll with **Inline Dock Mini Player** (title/artist in compact mode only), and **Expressive / Classic / Kinetic** Full Player layouts.
- **Real Audio Playback:** `AVPlayer` with background audio mode, lock-screen / Dynamic Island / AirPods controls (`MPNowPlayingInfoCenter` + `MPRemoteCommandCenter`), **AirPlay** picker, shuffle, repeat, sleep timer, and editable **Next up** queue.
- **Online Streaming + Offline Downloads:** Direct JioSaavn API integration (with native `CommonCrypto` DES-ECB decryption for 96/160/320 kbps AAC streams), auto-queue refills with duplicate prevention, and offline download caching.
- **Local Music Import:** Import MP3, M4A, AAC, FLAC, WAV, or ALAC via the Files app picker, or drop files directly into `On My iPhone / PixelMusic / Music`.
- **Synced Lyrics:** Primary `lrc.red` TTML lyrics with automatic `LRCLIB` fallback, tap-to-seek, and auto-scroll.
- **PixelWrapped & Stats:** Listening stats with weekday bar chart, Queue History replay, monthly/yearly/all-time **PixelWrapped** hub, swipeable story viewer, and shareable poster card export via `ImageRenderer`.
- **What's New & Deep Links:** Reads live team announcements from `www.pixelmusic.me/api/wishes?config=1`, and routes `pixelmusic://wrapped`, `https://pixelmusic.me/wrapped`, `https://www.pixelmusic.me/wrapped`, and `/listen?v=...` links.

## Library and audio tools

- Open Settings > Customize Home to reorder or hide shelves. Smart Mix ranks library tracks by mood and listening history. Daily mixes group tracks by frequently played artist.
- Open the player menu > Stream info and equalizer to inspect playback, choose a preset or adjust individual bands. Equalization uses imported and downloaded files. Crossfade applies when switching between playing AVPlayer items.
- Settings > Library backup and duplicates exports personal library metadata and listening history. Keep exports private. The merge action preserves existing settings and entries. Back up audio separately.
- Wrapped shows up to twelve chapters depending on available history. Sound profiles are estimates from titles and listening times.

## Build and verification

The [iOS workflow](../../actions/workflows/ios-build.yml) generates the Xcode project, tests on an available iPhone simulator and packages an unsigned device build. Download PixelMusic-iOS-unsigned-ipa from a successful run. The IPA needs signing before installation.

The simulator tests cover model and parser behavior. Verify background playback, lock screen controls, EQ, transitions and AirPlay on a physical device. Website links require associated domains and site configuration. The account and additional provider services are incomplete and are not part of the tested playback paths.
