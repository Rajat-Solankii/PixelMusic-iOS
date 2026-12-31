# PixelMusic for iOS

Native SwiftUI port of **PixelMusic** designed to build completely on **GitHub Actions (`macos-15`)** from Windows — no local Mac required.

## What's included
- **Expressive UI & Themes:** Exact PixelMusic **Sage**, **Sunset Orange**, and **Purple Pink** light/dark palettes, dynamic album-art tinting, native frosted glass blur, **Expressive / Default / Full Width** nav bar styles, collapse-on-scroll with **Inline Dock Mini Player** (title/artist in compact mode only), and **Expressive / Classic / Kinetic** Full Player layouts.
- **Real Audio Playback:** `AVPlayer` with background audio mode, lock-screen / Dynamic Island / AirPods controls (`MPNowPlayingInfoCenter` + `MPRemoteCommandCenter`), **AirPlay** picker, shuffle, repeat, sleep timer, and editable **Next up** queue.
- **Online Streaming + Offline Downloads:** Direct JioSaavn API integration (with native `CommonCrypto` DES-ECB decryption for 96/160/320 kbps AAC streams), auto-queue refills with duplicate prevention, and offline download caching.
- **Local Music Import:** Import MP3, M4A, AAC, FLAC, WAV, or ALAC via the Files app picker, or drop files directly into `On My iPhone / PixelMusic / Music`.
- **Synced Lyrics:** Primary `lrc.red` TTML lyrics with automatic `LRCLIB` fallback, tap-to-seek, and auto-scroll.
- **PixelWrapped & Stats:** Listening stats with weekday bar chart, Queue History replay, monthly/yearly/all-time **PixelWrapped** hub, swipeable story viewer, and shareable poster card export via `ImageRenderer`.
- **What's New & Deep Links:** Reads live team announcements from `www.pixelmusic.me/api/wishes?config=1`, and routes `pixelmusic://wrapped`, `https://pixelmusic.me/wrapped`, `https://www.pixelmusic.me/wrapped`, and `/listen?v=...` links.

## Build on GitHub Actions (no Mac required)
1. Push this folder to a **new GitHub repository** (e.g., `ianshulyadav/PixelMusic-iOS`) — keep it separate from the Android repo so `phone-release.yml` isn't triggered.
2. Open the **Actions** tab → **Build iOS IPA** (runs automatically on pushes to `main` and `v*` tags).
3. Download the **`PixelMusic-iOS-unsigned-ipa`** artifact.
4. On Windows, sideload `PixelMusic-iOS-unsigned.ipa` onto your iPhone using **Sideloadly**, **AltStore**, or **SideStore**.
   - Free Apple ID signing expires every 7 days (SideStore auto-refreshes on Wi-Fi).
   - A paid Apple Developer account ($99/yr) removes the 7-day limit.
