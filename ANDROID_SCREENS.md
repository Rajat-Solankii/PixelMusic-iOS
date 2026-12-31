# PixelMusic Android screens and iOS equivalents

Android phone source at 3c091106. Routes come from Screen.kt and AppNavigation.kt. Additional tables include named Compose screens, pages, tabs, overlays, activities and dialogs. Some entries share a destination or require a feature flag. Registration does not imply that a menu currently links to a screen. Inline alerts, individual controls and third-party system UI are outside the count.

An iOS entry identifies the closest implementation and its scope. Missing means no working destination.

## Scope of the port

All 54 phone routes have an entry below. Shared views and substitutes are intentional. Local podcast organization, provider websites, the iOS 17 shortcut widget and global crossfading have narrower functionality than Android. The browser pages do not authorize streaming or import account sessions. A row marked Missing has no iOS implementation in this build.

| Entry point | How to reach it |
|---|---|
| Setup | First launch or Settings → Setup |
| History and chart details | Home → Your music and mixes → Listening insights |
| Playlist builder | Library → Playlists → + → Build from description |
| DJ Space | Enable Settings → Experimental, then open Explore |
| Cover cropping | Song menu → Song information → Edit details |
| EQ profiles | Settings → Equalizer → turn on EQ → Custom presets |
| Widget editor | Settings → Widget Studio shows a preview. Use Edit Widget on the Home Screen to apply changes. |
| Game | Settings → About PixelMusic → tap the waveform |

## Navigation destinations (54)

| Android screen | Route | iOS implementation |
|---|---|---|
| Home | `home` | HomeView |
| Search | `search` | SearchView |
| Library | `library` | LibraryView |
| Explore | `explore` | ExploreView – mood and featured shelves |
| Settings | `settings` | SettingsView with search |
| Accounts | `settings_accounts` | AccountPage – ListenBrainz plus provider websites |
| SettingsCategory | `settings_category/{categoryId}?highlight={highlight}` | PreferenceDetail – shared category pages |
| PlayerLayoutStyle | `player_layout_settings` | PreferenceDetail – previews and saved preferences |
| NavBarStyle | `nav_bar_style_settings` | PreferenceDetail – previews and saved preferences |
| PaletteStyle | `palette_style_settings` | PreferenceDetail – previews and saved preferences |
| Experimental | `experimental_settings` | PreferenceDetail – DJ Space toggle |
| NavBarCrRad | `nav_bar_corner_radius` | PreferenceDetail – previews and saved preferences |
| PlaylistDetail | `playlist_detail/{playlistId}` | TrackCollectionDetailView and PlaylistEditor |
| FeedPlaylistDetail | `feed_playlist_detail/{playlistId}?browseId={browseId}&browseParams={browseParams}` | ExploreView → View all – mood collection only |
| PodcastHome | `podcast_home` | Explore → Podcasts – imported episodes only |
| PodcastSearch | `podcast_search?query={query}` | Explore → Podcasts – imported episodes only |
| PodcastCategory | `podcast_category/{title}` | Explore → Podcasts – imported episodes only |
| PodcastShow | `podcast_show/{browseId}` | Explore → Podcasts – imported episodes only |
| SmartMix | `smart_mix` | Home → Your music and mixes → Smart Mix – library only |
| DailyMixScreen | `daily_mix` | HomeCollections – based on artist history |
| RecentlyPlayed | `recently_played` | HomeCollections → CollectionPage |
| QuickPicksAll | `quick_picks_all` | HomeCollections → CollectionPage |
| Stats | `stats` | StatsSheetView |
| ListeningInsights | `listening_insights` | ListeningInsights |
| MostListened | `most_listened?kind={kind}&range={range}` | MostListenedView – songs, artists, albums |
| ListenedCollection | `listened_collection?artist={artist}&title={title}&subtitle={subtitle}&image={image}&avatar={avatar}&ids={ids}` | MostListenedView → CollectionPage |
| Wrapped | `wrapped` | WrappedStoryView – up to 12 chapters |
| WrappedHub | `wrapped_hub` | WrappedHubView |
| DJSpace | `dj_space` | DeckMixer – enable in Experimental, then Explore. Imported files only |
| AlbumDetail | `album_detail/{albumId}?editions={editions}` | TrackCollectionDetailView – library only |
| ArtistDetail | `artist_detail/{artistId}` | ArtistPage and CollectionPage – library only |
| ArtistAlbumsAll | `artist_albums_all/{artistId}/{type}` | ArtistPage and CollectionPage – library only |
| ArtistSongsAll | `artist_songs_all/{artistId}` | ArtistPage and CollectionPage – library only |
| EditTransition | `edit_transition?playlistId={playlistId}` | PreferenceDetail → Edit transition – global crossfade only |
| About | `about` | PreferenceDetail – About and license links |
| Licenses | `licenses` | PreferenceDetail – About and license links |
| EasterEgg | `easter_egg` | About → tap the waveform for PulseGame |
| BlurSettings | `blur_settings` | PreferenceDetail – previews and saved preferences |
| CustomizeHome | `customize_home` | HomeEditor – order and visibility |
| WidgetStudio | `widget_studio` | WidgetStudioPage – shortcut preview |
| WidgetEditor | `widget_editor?widgetStyle={widgetStyle}` | Native Edit Widget via ShortcutIntent, iOS 17+ – shortcut target and color |
| ArtistSettings | `artist_settings` | ArtistRulesPage – applies to library artist groups |
| DelimiterConfig | `delimiter_config` | ArtistRulesPage – applies to library artist groups |
| WordDelimiterConfig | `word_delimiter_config` | ArtistRulesPage – applies to library artist groups |
| FilterKeywordsConfig | `filter_keywords_config` | ArtistRulesPage – applies to library artist groups |
| Equalizer | `equalizer` | SoundEditor – 10 bands on local files plus stream details |
| DeviceCapabilities | `device_capabilities` | PreferenceDetail → Device capabilities |
| YoutubeAuth | `youtube_auth` | ProviderPage / AccountBrowser – website only, no PixelMusic session or sync |
| SpotifyAuth | `spotify_auth` | ProviderPage / AccountBrowser – website only, no PixelMusic session or sync |
| TidalLogin | `lossless_tidal_login` | ProviderPage / AccountBrowser – website only, no PixelMusic session or sync |
| DeezerLogin | `lossless_deezer_login` | ProviderPage / AccountBrowser – website only, no PixelMusic session or sync |
| QobuzLogin | `lossless_qobuz_login` | ProviderPage / AccountBrowser – website only, no PixelMusic session or sync |
| CloudDownloads | `cloud_downloads` | Downloads – existing offline tracks only, no cloud transfer manager |
| SmartStorage | `smart_storage` | StoragePage – size, duplicates and cleanup |

## Settings categories (15)

| Category | iOS implementation |
|---|---|
| library | PreferenceDetail – iOS subset |
| content | PreferenceDetail – iOS subset |
| appearance | PreferenceDetail – iOS subset |
| now_playing | PreferenceDetail – iOS subset |
| playback | PreferenceDetail – iOS subset |
| behavior | PreferenceDetail – iOS subset |
| ai | PlaylistBuilder – local matching and optional English word embeddings, no generative service |
| backup_restore | LibraryTools – JSON metadata merge and export |
| developer | PreferenceDetail – iOS subset |
| storage | StoragePage – size, duplicates and cleanup |
| equalizer | SoundEditor – 10 bands on local files plus stream details |
| device_capabilities | PreferenceDetail → Device capabilities |
| about | PreferenceDetail – iOS subset |
| listenbrainz | AccountPage – Keychain and opt-in history sharing |
| lossless_sources | PreferenceDetail – iOS subset |

## Manifest activities

| Android activity | iOS implementation |
|---|---|
| `.MainActivity` | RootView |
| `com.discord.socialsdk.AuthenticationActivity` | Missing |
| `.presentation.telegram.auth.TelegramLoginActivity` | Missing |
| `.presentation.netease.auth.NeteaseLoginActivity` | Missing |
| `.presentation.gdrive.auth.GDriveLoginActivity` | GDriveAccountView – Drive REST v3 folder browser, Keychain token & import/play |
| `.presentation.qqmusic.auth.QqMusicLoginActivity` | QQMusicCrypto (`musics.fcg` AES-128-GCM + XOR) ported; Android has no Kotlin login activity |
| `.presentation.navidrome.auth.NavidromeLoginActivity` | NavidromeAccountView – OpenSubsonic login, Keychain auth & streaming |
| `.presentation.jellyfin.auth.JellyfinLoginActivity` | JellyfinAccountView – Jellyfin login, Keychain token & streaming |
| `.ExternalPlayerActivity` | Open an audio document in PixelMusic → import and open the full player |

## Additional screens (15)

| Android component | Source | iOS implementation |
|---|---|---|
| AddonsSettingsScreen | `presentation/screens/addons/AddonsSettingsScreen.kt` | AddonsSettingsView – HTTP JSON manifest install & toggle (no QuickJS) |
| AppleMusicModuleScreen | `presentation/screens/lossless/MusicModuleScreens.kt` | ProviderPage / AccountBrowser – website only, no PixelMusic session or sync |
| ArchiveTunePoolScreen | `presentation/screens/lossless/LosslessSourcesSettings.kt` | ArchiveTunePoolView – Keychain API key & `/api/sources` health check |
| AuthWebViewScreen | `presentation/screens/lossless/AuthWebViewScreen.kt` | ProviderPage / AccountBrowser – website only, no PixelMusic session or sync |
| GDriveLoginScreen | `presentation/gdrive/auth/GDriveLoginActivity.kt` | GDriveAccountView – Drive REST v3 folder browser, Keychain token & import/play |
| InnerTubeXModuleScreen | `presentation/screens/lossless/MusicModuleScreens.kt` | InnerTubeXModuleView – region/language & live charts probe |
| JioSaavnModuleScreen | `presentation/screens/lossless/LosslessSourcesSettings.kt` | JioSaavnModuleView – quality, explicit filter & connectivity check |
| ModulesHubScreen | `presentation/screens/lossless/LosslessSourcesSettings.kt` | LosslessPage – full module hub & provider priority |
| MonochromeModuleScreen | `presentation/screens/lossless/MusicModuleScreens.kt` | MonochromeModuleView – mirror failover & live FLAC resolver test |
| NoInternetScreen | `presentation/components/NoInternetComponents.kt` | Explore inline retry and offline list |
| SetupGateLoadingScreen | `MainActivity.kt` | Native launch screen |
| SetupScreen | `presentation/screens/SetupScreen.kt` | SetupFlow – combined setup checklist |
| StringListConfigScreen | `presentation/screens/StringListConfigScreen.kt` | ArtistRulesPage – shared text editor |
| TelegramDashboardScreen | `presentation/telegram/dashboard/TelegramDashboardScreen.kt` | Missing |
| TelegramLoginScreen | `presentation/telegram/auth/TelegramLoginActivity.kt` | Missing |

## Pages, tabs, overlays and player layouts (38)

| Android component | Source | iOS implementation |
|---|---|---|
| AlarmsPermissionPage | `presentation/screens/SetupScreen.kt` | Android-specific flow omitted |
| BackupRestorePage | `presentation/screens/SetupScreen.kt` | SetupFlow – combined setup checklist |
| BatteryOptimizationPage | `presentation/screens/SetupScreen.kt` | Android-specific flow omitted |
| BrickBreakerOverlay | `presentation/components/brickbreaker/BrickBreakerOverlay.kt` | About → tap the waveform for PulseGame |
| CarouselCanvasOverlay | `presentation/components/AlbumCarouselSelection.kt` | CarouselCanvasOverlayView – animated ambient artwork backdrop |
| CastControlsTabContent | `presentation/components/CastBottomSheet.kt` | iOS AirPlay route picker and system controls |
| CastDevicesTabContent | `presentation/components/CastBottomSheet.kt` | iOS AirPlay route picker and system controls |
| ClassicFullPlayerContent | `presentation/components/player/ClassicFullPlayerContent.kt` | PlayerSheetView – shared layout with style variants |
| CreatePlaylistDialogRedesigned | `presentation/components/PlaylistContainer.kt` | Library playlist creation alert |
| DirectorySelectionPage | `presentation/screens/SetupScreen.kt` | Files picker – explicit selection only |
| DynamicIslandOverlay | `presentation/components/DynamicIslandOverlay.kt` | System Now Playing controls only |
| ExpressiveFullPlayerContent | `presentation/components/player/ExpressiveFullPlayerContent.kt` | PlayerSheetView – shared layout with style variants |
| ExternalPlayerOverlay | `presentation/components/external/ExternalPlayerOverlay.kt` | Open an audio document in PixelMusic → import and open the full player |
| FinishPage | `presentation/screens/SetupScreen.kt` | SetupFlow – combined setup checklist |
| HomeOptionsTab | `presentation/screens/CustomizeHomeScreen.kt` | HomeEditor – order and visibility |
| ImportPlaylistProgressOverlay | `presentation/screens/LibraryScreen.kt` | Library audio import progress only |
| KineticPlayerLayout | `presentation/components/player/KineticFullPlayerContent.kt` | PlayerSheetView – shared layout with style variants |
| LibraryAlbumsTab | `presentation/screens/LibraryMediaTabs.kt` | LibraryView |
| LibraryArtistsTab | `presentation/screens/LibraryMediaTabs.kt` | LibraryView |
| LibraryFavoritesTab | `presentation/screens/LibrarySongsAndFavoritesTabs.kt` | LibraryView |
| LibraryFoldersTab | `presentation/screens/LibraryScreen.kt` | LibraryView – app folders only |
| LibraryLayoutPage | `presentation/screens/SetupScreen.kt` | SetupFlow – combined setup checklist |
| LibraryOfflineSongsTab | `presentation/screens/LibraryOfflineSongsTab.kt` | LibraryView |
| LibraryPlaylistsTab | `presentation/screens/LibraryMediaTabs.kt` | LibraryView |
| LibrarySongsTab | `presentation/screens/LibrarySongsTab.kt` | LibraryView |
| LibrarySyncOverlay | `presentation/screens/LibraryScreen.kt` | LibrarySyncOverlayView – live import/sync progress banner |
| MediaPermissionPage | `presentation/screens/SetupScreen.kt` | Files picker – explicit selection only |
| NavBarLayoutPage | `presentation/screens/SetupScreen.kt` | SetupFlow – combined setup checklist |
| NotificationsPermissionPage | `presentation/screens/SetupScreen.kt` | Android-specific flow omitted |
| PaletteRegenerateSongSheetContent | `presentation/screens/SettingsCategoryScreen.kt` | PaletteRegenerateSheet – clears and rebuilds cached artwork palettes |
| ReviewTabContent | `presentation/screens/storage/SmartStorageScreen.kt` | StoragePage – downloaded copies and duplicates only |
| RulesTabContent | `presentation/screens/storage/SmartStorageScreen.kt` | StoragePage – review rules and recover deleted downloads |
| ShareCardContent | `presentation/components/ShareBottomSheet.kt` | SongCardStudio – custom caption and color |
| ThemeSelectionPage | `presentation/screens/SetupScreen.kt` | SetupFlow – combined setup checklist |
| TrashTabContent | `presentation/screens/storage/SmartStorageScreen.kt` | StoragePage – review rules and recover deleted downloads |
| UnifiedPlayerSheetV2 | `presentation/components/UnifiedPlayerSheetV2.kt` | PlayerSheetView – shared layout with style variants |
| WelcomePage | `presentation/screens/SetupScreen.kt` | SetupFlow – combined setup checklist |
| WrappedShareOverlay | `presentation/screens/wrapped/WrappedCards.kt` | WrappedPosterCard and iOS share sheet |

## Sheets and dialogs (72)

| Android component | Source | iOS implementation |
|---|---|---|
| AddonSettingsBottomSheet | `presentation/screens/addons/AddonsSettingsScreen.kt` | AddonSettingsSheet – toggle, downloads & manifest option editors |
| AiPlaylistSheet | `presentation/components/AiPlaylistSheet.kt` | PlaylistBuilder – local matching and optional English word embeddings, no generative service |
| AlbumMultiSelectionOptionSheet | `presentation/components/AlbumMultiSelectionOptionSheet.kt` | CollectionSelection – combine, play or queue multiple collections |
| AllFilesAccessDialog | `presentation/components/AllFilesAccessDialog.kt` | Files picker – explicit selection only |
| AnnouncementsInboxSheet | `presentation/components/AnnouncementsInboxSheet.kt` | WhatsNewSheetView – Team, recently added songs and default tab |
| AppAnnouncementDialog | `presentation/components/AppAnnouncementDialog.kt` | WhatsNewSheetView – Team, recently added songs and default tab |
| AppUpdateBottomSheet | `presentation/components/AppUpdateBottomSheet.kt` | AppUpdateSheet – GitHub Releases API check & changelog |
| AppleMusicLoginSheet | `presentation/screens/lossless/AppleMusicLoginScreen.kt` | ProviderPage / AccountBrowser – website only, no PixelMusic session or sync |
| AppleTokensSimpleDialog | `presentation/screens/lossless/LosslessSourcesSettings.kt` | AppleTokensDialog – Keychain developer & media user tokens |
| AudioFormatInfoSheet | `presentation/components/AudioFormatInfoSheet.kt` | SoundEditor – 10 bands on local files plus stream details |
| BackupModuleSelectionDialog | `presentation/components/BackupModuleSelectionDialog.kt` | LibraryTools → Choose backup and restore sections |
| BackupSectionSelectionDialog | `presentation/screens/SettingsCategoryScreen.kt` | LibraryTools → Choose backup and restore sections |
| BackupTransferProgressDialog | `presentation/screens/SettingsCategoryScreen.kt` | LibraryTools – backup preparation and import progress |
| BetaInfoBottomSheet | `presentation/components/BetaInfoBottomSheet.kt` | About → What changed in this build |
| BirthdaySurpriseDialog | `presentation/components/BirthdaySurpriseDialog.kt` | BirthdaySurpriseView – remote config, wish POST & gift sheet |
| CastBottomSheet | `presentation/components/CastBottomSheet.kt` | AirPlayButton – iOS output picker |
| CatalogPickerDialog | `presentation/screens/addons/AddonsSettingsScreen.kt` | CatalogPickerSheet – search & play from installed HTTP add-on |
| ChangelogBottomSheet | `presentation/components/ChangelogBottomSheet.kt` | About → What changed in this build |
| ChannelActionsBottomSheet | `presentation/telegram/dashboard/TelegramDashboardScreen.kt` | Missing |
| CoverArtCropperDialog | `presentation/components/EditSongSheet.kt` | SongInspector → Edit details → Change cover artwork |
| CrashReportDialog | `presentation/components/CrashReportDialog.kt` | CrashReportSheet – persisted diagnostics, copy & share |
| CreateAiPlaylistDialog | `presentation/components/PlaylistCreationDialogs.kt` | PlaylistBuilder – local matching and optional English word embeddings, no generative service |
| CreatePlaylistDialog | `presentation/screens/CreatePlaylistScreen.kt` | LibraryView → Playlists → + |
| CustomPresetsSheet | `presentation/components/CustomPresetsSheet.kt` | SoundEditor → PresetManager |
| DonateOptionsDialog | `presentation/screens/AboutScreen.kt` | DonateOptionsView – UPI & Ko-fi links |
| EditPlaylistDialog | `presentation/screens/CreatePlaylistScreen.kt` | PlaylistEditor and LibraryPicker – select and order songs |
| EditSongSheet | `presentation/components/EditSongSheet.kt` | SongInspector – library metadata only |
| ExploreListSheet | `presentation/components/explore/ExploreTintedCards.kt` | ExploreView → View all – mood collection only |
| ExportPlaylistSheet | `presentation/screens/PlaylistDetailScreen.kt` | PlaylistTransfer – PixelMusic iOS metadata JSON |
| ExpressiveOfflineDialog | `presentation/components/ExpressiveOfflineState.kt` | Explore inline retry and offline list |
| FetchLyricsDialog | `presentation/components/subcomps/FetchLyricsDialog.kt` | LocalLyricsTools – supplied LRC. Optional online lookup in Content |
| FileExplorerDialog | `presentation/components/FileExplorerBottomSheet.kt` | Files picker – explicit selection only |
| GenerationProgressDialog | `presentation/screens/SmartMixScreen.kt` | PlaylistBuilder – local matching and optional English word embeddings, no generative service |
| HomeOptionsBottomSheet | `presentation/components/HomeOptionsBottomSheet.kt` | HomeEditor – order and visibility |
| ImportFileSelectionDialog | `presentation/screens/SettingsCategoryScreen.kt` | LibraryTools – JSON backup picker |
| ImportModuleSelectionDialog | `presentation/screens/SettingsCategoryScreen.kt` | LibraryTools → Choose backup and restore sections |
| ImportPlaylistFileDialog | `presentation/screens/LibraryScreen.kt` | PlaylistTransfer – PixelMusic iOS metadata JSON |
| ImportPlaylistSheet | `presentation/screens/LibraryScreen.kt` | PlaylistTransfer – PixelMusic iOS metadata JSON |
| InboxTabsEditorDialog | `presentation/components/AnnouncementsInboxSheet.kt` | WhatsNewSheetView – Team, recently added songs and default tab |
| LibrarySortBottomSheet | `presentation/components/LibrarySortBottomSheet.kt` | LibraryView – song sort menu |
| LibraryTabSwitcherSheet | `presentation/screens/LibraryScreen.kt` | LibraryView – scrolling category pills |
| LicenseDetailDialog | `presentation/screens/LicensesScreen.kt` | External project license links |
| LyricsMoreBottomSheet | `presentation/components/subcomps/LyricsMoreBottomSheet.kt` | LocalLyricsTools – timing and supplied LRC |
| LyricsSheet | `presentation/components/LyricsSheet.kt` | LyricsPanelView – synced lyrics and word highlighting |
| MixComposerSheet | `presentation/components/MixComposerSheet.kt` | Home → Your music and mixes → Smart Mix – library only |
| MonochromeServersDialog | `presentation/screens/lossless/LosslessSourcesSettings.kt` | MonochromeServersDialog – custom HiFi/Relay mirror list |
| MultiSelectionBottomSheet | `presentation/components/MultiSelectionBottomSheet.kt` | PlaylistEditor and LibraryPicker – select and order songs |
| NoInternetDialog | `presentation/components/NoInternetComponents.kt` | Explore inline retry and offline list |
| PlayStoreAnnouncementDialog | `presentation/components/PlayStoreAnnouncementDialog.kt` | Android-specific flow omitted |
| PlayerArtistPickerBottomSheet | `presentation/components/player/PlayerArtistPickerBottomSheet.kt` | ArtistPicker – library credits |
| PlayerOptionsSheet | `presentation/components/player/PlayerOptionsSheet.kt` | PlayerSheetView – actions menu |
| PlaylistBottomSheet | `presentation/components/PlaylistBottomSheet.kt` | AddToPlaylistSheet |
| PlaylistCreationTypeDialog | `presentation/components/PlaylistCreationDialogs.kt` | Library → Playlists → + menu |
| PlaylistMultiSelectionBottomSheet | `presentation/components/PlaylistMultiSelectionBottomSheet.kt` | CollectionSelection – combine, play or queue multiple collections |
| PoolUrlSimpleDialog | `presentation/screens/lossless/LosslessSourcesSettings.kt` | PoolUrlDialog – pool endpoint & Keychain API read key |
| PrivacyPolicyDialog | `presentation/screens/AboutScreen.kt` | About → Data and privacy – local data summary |
| ProviderOrderBottomSheet | `presentation/screens/lossless/LosslessSourcesSettings.kt` | ProviderOrderSheet – reorderable priority & toggles |
| QueueBottomSheet | `presentation/components/QueueBottomSheet.kt` | QueueSheetView |
| RenamePlaylistDialog | `presentation/screens/PlaylistDetailScreen.kt` | PlaylistEditor and LibraryPicker – select and order songs |
| RenamePresetDialog | `presentation/components/SavePresetDialog.kt` | SoundEditor → PresetManager |
| ReorderPresetsSheet | `presentation/components/ReorderPresetsSheet.kt` | SoundEditor → PresetManager |
| ReorderTabsSheet | `presentation/components/ReorderTabsSheet.kt` | LibraryOrderPage |
| SavePresetDialog | `presentation/components/SavePresetDialog.kt` | SoundEditor → PresetManager |
| SaveQueueAsPlaylistSheet | `presentation/components/QueueBottomSheet.kt` | QueueSheetView |
| SongInfoBottomSheet | `presentation/components/SongInfoBottomSheet.kt` | SongInspector – library metadata only |
| SongPickerBottomSheet | `presentation/components/SongPickerBottomSheet.kt` | PlaylistEditor and LibraryPicker – select and order songs |
| SongPickerSheet | `presentation/screens/MashupScreen.kt` | DeckMixer – local file picker |
| StreamingProviderSheet | `presentation/components/StreamingProviderSheet.kt` | StreamingProviderSheet – online, self-hosted & web sources |
| TelegramChannelSearchSheet | `presentation/telegram/channel/TelegramChannelSearchSheet.kt` | Missing |
| TimerOptionsBottomSheet | `presentation/components/TimerOptionsBottomSheet.kt` | PlayerSheetView – sleep timer |
| UpiPaymentDialog | `presentation/screens/AboutScreen.kt` | UpiPaymentSheet – QR code, copy UPI ID & `upi://` deep link |
| WhyThisSongDialog | `presentation/components/WhyThisSongDialog.kt` | PlaylistBuilder – local matching and optional English word embeddings, no generative service |
