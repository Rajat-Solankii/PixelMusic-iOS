import SwiftUI

struct BottomChromeView: View {
    @Binding var selectedTab: AppTab
    let isCollapsedByScroll: Bool
    let onExpandPillTap: () -> Void

    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme

    private var prefs: UserPreferences { store.preferences }
    private var isExpressive: Bool { prefs.navBarStyle == .expressivePill }
    private var isEffectivelyCollapsed: Bool {
        isExpressive && player.currentTrack != nil && (prefs.navBarAlwaysCollapsed || isCollapsedByScroll)
    }

    var body: some View {
        VStack(spacing: 8) {
            if let track = player.currentTrack, !isEffectivelyCollapsed {
                StackedMiniPlayerView(track: track)
                    .padding(.horizontal, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            switch prefs.navBarStyle {
            case .expressivePill:
                expressiveRow
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
            case .floatingBar:
                floatingBar
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
            case .fullWidth:
                fullWidthBar
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.86), value: isEffectivelyCollapsed)
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: player.currentTrack?.id)
    }

    private var expressiveRow: some View {
        let barHeight: CGFloat = prefs.navBarCompactMode ? 50 : 64
        let searchRadius: CGFloat = prefs.navBarCompactMode ? 16 : 20
        let mainTabs: [AppTab] = [.home, .explore, .library]

        return HStack(spacing: 10) {
            if isEffectivelyCollapsed, let track = player.currentTrack {
                // Collapsed single-icon Home/Active pill
                Button {
                    Haptics.tick()
                    onExpandPillTap()
                } label: {
                    Image(systemName: selectedTab == .search ? AppTab.home.selectedSystemImage : selectedTab.selectedSystemImage)
                        .font(.system(size: prefs.navBarCompactMode ? 19 : 21, weight: .semibold))
                        .foregroundColor(scheme.onSurface)
                        .frame(width: barHeight, height: barHeight)
                        .background(
                            FrostedGlassBackground(
                                tint: scheme.surfaceContainerHigh,
                                enabled: prefs.frostedGlassEnabled
                            )
                        )
                        .clipShape(Circle())
                }
                .buttonStyle(RoundedPillPressStyle())

                // Inline docked mini player (text shown only in compact mode to match Android PixelMusic)
                InlineDockMiniPlayerView(
                    track: track,
                    height: barHeight,
                    compact: prefs.navBarCompactMode
                )
            } else {
                // Expanded 3-item pill
                HStack(spacing: 0) {
                    ForEach(mainTabs) { tab in
                        let isSelected = selectedTab == tab
                        Button {
                            Haptics.tick()
                            selectedTab = tab
                        } label: {
                            ZStack {
                                if isSelected {
                                    Capsule()
                                        .fill(scheme.secondaryContainer)
                                        .padding(.horizontal, 6)
                                        .frame(height: prefs.navBarCompactMode ? 34 : 38)
                                }
                                Image(systemName: isSelected ? tab.selectedSystemImage : tab.systemImage)
                                    .font(.system(size: prefs.navBarCompactMode ? 18 : 20, weight: isSelected ? .bold : .medium))
                                    .foregroundColor(isSelected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(RoundedPillPressStyle(pressedScale: 0.92))
                    }
                }
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
                .frame(height: barHeight)
                .background(
                    FrostedGlassBackground(
                        tint: scheme.surfaceContainerHigh,
                        enabled: prefs.frostedGlassEnabled
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: prefs.navBarCornerRadius, style: .continuous))
            }

            // Disconnected Search rounded-square FAB
            let searchSelected = selectedTab == .search
            Button {
                Haptics.tick()
                selectedTab = .search
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: prefs.navBarCompactMode ? 20 : 22, weight: .semibold))
                    .foregroundColor(searchSelected ? scheme.onSecondaryContainer : scheme.onPrimary)
                    .frame(width: barHeight, height: barHeight)
                    .background(searchSelected ? scheme.secondaryContainer : scheme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: searchRadius, style: .continuous))
            }
            .buttonStyle(RoundedPillPressStyle())
        }
    }

    private var floatingBar: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    Haptics.tick()
                    selectedTab = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: isSelected ? tab.selectedSystemImage : tab.systemImage)
                            .font(.system(size: 18, weight: isSelected ? .bold : .medium))
                        if !prefs.navBarCompactMode {
                            Text(tab.label)
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        }
                    }
                    .foregroundColor(isSelected ? scheme.primary : scheme.onSurfaceVariant)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, prefs.navBarCompactMode ? 12 : 10)
                    .background(isSelected ? scheme.primaryContainer.opacity(0.65) : Color.clear)
                    .clipShape(Capsule())
                }
                .buttonStyle(RoundedPillPressStyle(pressedScale: 0.94))
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            FrostedGlassBackground(
                tint: scheme.surfaceContainerHigh,
                enabled: prefs.frostedGlassEnabled
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: prefs.navBarCornerRadius, style: .continuous))
    }

    private var fullWidthBar: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    Haptics.tick()
                    selectedTab = tab
                } label: {
                    VStack(spacing: 3) {
                        ZStack {
                            if isSelected {
                                Capsule()
                                    .fill(scheme.secondaryContainer)
                                    .frame(width: 56, height: 30)
                            }
                            Image(systemName: isSelected ? tab.selectedSystemImage : tab.systemImage)
                                .font(.system(size: 18, weight: isSelected ? .bold : .medium))
                                .foregroundColor(isSelected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant)
                        }
                        if !prefs.navBarCompactMode {
                            Text(tab.label)
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundColor(isSelected ? scheme.onSurface : scheme.onSurfaceVariant)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
                }
                .buttonStyle(RoundedPillPressStyle(pressedScale: 0.95))
            }
        }
        .background(
            FrostedGlassBackground(
                tint: scheme.surfaceContainer,
                enabled: prefs.frostedGlassEnabled
            )
            .ignoresSafeArea(edges: .bottom)
        )
    }
}

struct StackedMiniPlayerView: View {
    let track: Track
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme

    private var accent: Color { Color(uiColor: player.dominantColor) }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                ArtworkView(url: track.resolvedArtworkURL(), cornerRadius: 23)
                    .frame(width: 46, height: 46)
                if player.isBuffering {
                    Circle().fill(Color.black.opacity(0.35)).frame(width: 46, height: 46)
                    ProgressView().tint(.white)
                }
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(track.title)
                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    .foregroundColor(scheme.onSurface)
                    .lineLimit(1)
                Text(track.displayArtist)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundColor(scheme.onSurfaceVariant)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                Button {
                    Haptics.tick()
                    player.previous()
                } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(scheme.onSurface)
                        .frame(width: 34, height: 34)
                }

                Button {
                    Haptics.tick()
                    player.togglePlayPause()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .background(accent)
                        .clipShape(Circle())
                }
                .buttonStyle(RoundedPillPressStyle())

                Button {
                    Haptics.tick()
                    player.next()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(scheme.onSurface)
                        .frame(width: 34, height: 34)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(
            FrostedGlassBackground(
                tint: accent.opacity(scheme.isDark ? 0.34 : 0.24),
                enabled: store.preferences.frostedGlassEnabled
            )
            .overlay(alignment: .bottom) {
                GeometryReader { geo in
                    let progress = player.duration > 0 ? min(max(player.currentTime / player.duration, 0), 1) : 0
                    Rectangle()
                        .fill(accent.opacity(0.65))
                        .frame(width: geo.size.width * progress, height: 2.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 2.5)
            }
        )
        .clipShape(Capsule())
        .contentShape(Capsule())
        .onTapGesture {
            Haptics.tick()
            player.isPlayerExpanded = true
        }
        .gesture(
            DragGesture(minimumDistance: 18)
                .onEnded { value in
                    if value.translation.height < -24 {
                        Haptics.tick()
                        player.isPlayerExpanded = true
                    }
                }
        )
    }
}

struct InlineDockMiniPlayerView: View {
    let track: Track
    let height: CGFloat
    let compact: Bool

    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme

    private var accent: Color { Color(uiColor: player.dominantColor) }

    var body: some View {
        let artSize: CGFloat = compact ? 36 : 40
        let playSize: CGFloat = compact ? 32 : 40
        let skipSize: CGFloat = compact ? 24 : 32

        HStack(spacing: compact ? 6 : 0) {
            ZStack {
                ArtworkView(url: track.resolvedArtworkURL(), cornerRadius: artSize / 2)
                    .frame(width: artSize, height: artSize)
                if player.isBuffering {
                    Circle().fill(Color.black.opacity(0.35)).frame(width: artSize, height: artSize)
                    ProgressView().scaleEffect(0.7).tint(.white)
                }
            }

            if compact {
                VStack(alignment: .leading, spacing: 0) {
                    Text(track.title)
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundColor(scheme.onSurface)
                        .lineLimit(1)
                    Text(track.displayArtist)
                        .font(.system(size: 10.5, weight: .regular, design: .rounded))
                        .foregroundColor(scheme.onSurfaceVariant)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 4)
            }

            HStack(spacing: compact ? 2 : 5) {
                Button {
                    Haptics.tick()
                    player.previous()
                } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: compact ? 13 : 14, weight: .semibold))
                        .foregroundColor(accent)
                        .frame(width: skipSize, height: skipSize)
                        .background(compact ? Color.clear : accent.opacity(0.18))
                        .clipShape(Circle())
                }

                Button {
                    Haptics.tick()
                    player.togglePlayPause()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: compact ? 13 : 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: playSize, height: playSize)
                        .background(accent)
                        .clipShape(Circle())
                }
                .buttonStyle(RoundedPillPressStyle())

                Button {
                    Haptics.tick()
                    player.next()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: compact ? 13 : 14, weight: .semibold))
                        .foregroundColor(accent)
                        .frame(width: skipSize, height: skipSize)
                        .background(compact ? Color.clear : accent.opacity(0.18))
                        .clipShape(Circle())
                }
            }
        }
        .padding(.horizontal, compact ? 7 : 8)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background(
            FrostedGlassBackground(
                tint: accent.opacity(scheme.isDark ? 0.30 : 0.20),
                enabled: store.preferences.frostedGlassEnabled
            )
        )
        .clipShape(Capsule())
        .contentShape(Capsule())
        .onTapGesture {
            Haptics.tick()
            player.isPlayerExpanded = true
        }
        .gesture(
            DragGesture(minimumDistance: 16)
                .onEnded { value in
                    if value.translation.height < -22 {
                        Haptics.tick()
                        player.isPlayerExpanded = true
                    }
                }
        )
    }
}
