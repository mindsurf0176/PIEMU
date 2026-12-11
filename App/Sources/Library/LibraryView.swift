import SwiftUI
import UniformTypeIdentifiers

/// What to open: a game, optionally restoring one of its save states right after it boots.
struct PlayRequest: Identifiable {
    let game: Game
    var loadSlot: Int? = nil
    var id: String { game.id + "#\(loadSlot ?? 0)" }
}

/// App root: full-bleed spatial canvas with custom floating frosted glass dock (no legacy TabView).
struct RootView: View {
    enum Tab: Hashable { case games, multiplayer, settings }

    @ObservedObject private var library = GameLibrary.shared
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var tab: Tab = .games
    @State private var playing: PlayRequest?
    @State private var showOnboarding = false
    @State private var showQuickImporter = false

    private let dockItems: [PIEMUFloatingDock<Tab>.Item] = [
        .init(tag: .games, title: "보관함", icon: "square.grid.2x2.fill"),
        .init(tag: .multiplayer, title: "멀티", icon: "dot.radiowaves.left.and.right"),
        .init(tag: .settings, title: "스튜디오", icon: "slider.horizontal.3"),
    ]

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .games:
                    LibraryView(
                        play: { playing = $0 },
                        requestImport: { showQuickImporter = true }
                    )
                case .multiplayer:
                    NavigationStack { MultiplayerView(isTab: true) }
                case .settings:
                    NavigationStack { SettingsView(isTab: true) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            PIEMUFloatingDock(
                selection: $tab,
                items: dockItems,
                trailingIcon: tab == .games ? "plus" : nil,
                trailingLabel: L10n.Library.importGames,
                trailingAction: tab == .games ? { showQuickImporter = true } : nil
            )
        }
        .tint(Theme.accent)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .fileImporter(isPresented: $showQuickImporter, allowedContentTypes: GameLibrary.importTypes,
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { library.importFiles(urls) }
        }
        .fullScreenCover(item: $playing, onDismiss: { library.refresh() }) { req in
            EmulationScreen(game: req.game, loadSlot: req.loadSlot)
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView {
                hasCompletedOnboarding = true
                showOnboarding = false
            }
        }
        .onAppear {
            #if DEBUG
            AutoTest.waitForBootGame(in: library) { playing = PlayRequest(game: $0) }
            RemotePlay.startIfRequested()
            let demoMode = UserDefaults.standard.string(forKey: "uiDemo")
            switch demoMode {
            case "settings", "bundled", "licenses", "licensedetail": tab = .settings
            case "multiplayer": tab = .multiplayer
            default: break
            }
            if demoMode == nil, !hasCompletedOnboarding { showOnboarding = true }
            #else
            if !hasCompletedOnboarding { showOnboarding = true }
            #endif
        }
    }
}

struct LibraryView: View {
    private enum Filter: String, CaseIterable, Identifiable {
        case all = "전체"
        case favorites = "즐겨찾기"
        case mine = "내 게임"
        case bundled = "홈브류"
        var id: String { rawValue }
    }

    let play: (PlayRequest) -> Void
    let requestImport: () -> Void

    @ObservedObject private var library = GameLibrary.shared
    @ObservedObject private var history = PlayHistory.shared
    @ObservedObject private var meta = LibraryMetadataStore.shared
    @ObservedObject private var store = StoreManager.shared
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var coverTargetGame: Game?
    @State private var showCoverImporter = false
    @State private var cheatTargetGame: Game?
    @State private var paywallFeature: ProFeature?
    @State private var showSearch = false
    @State private var search = ""
    @State private var filter: Filter = .all

    private var gridColumns: [GridItem] {
        let count = horizontalSizeClass == .regular ? 4 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 14), count: count)
    }

    private var filtered: [Game] {
        search.isEmpty ? library.games : library.games.filter { $0.title.localizedCaseInsensitiveContains(search) }
    }
    private var favoriteGames: [Game] { meta.sortedGames(filtered.filter { meta.isFavorite($0) }, history: history) }
    private var mine: [Game] { meta.sortedGames(filtered.filter { !$0.isBundled }, history: history) }
    private var bundled: [Game] { meta.sortedGames(filtered.filter { $0.isBundled }, history: history) }
    private var hasOwnGames: Bool { library.games.contains { !$0.isBundled } }
    private var hasFavorites: Bool { library.games.contains { meta.isFavorite($0) } }

    /// Featured deck: most recently played first, then top titles for immediate showcase.
    private var heroGames: [Game] {
        var result: [Game] = []
        if let recent = history.mostRecent(in: library.games) {
            result.append(recent)
        }
        let ordered = meta.sortedGames(library.games, history: history)
        for g in ordered where !result.contains(where: { $0.id == g.id }) {
            result.append(g)
            if result.count >= 5 { break }
        }
        return result
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    topHeader

                    if showSearch {
                        searchBar
                            .padding(.horizontal, 16)
                            .padding(.bottom, 12)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    if search.isEmpty, filter == .all, !heroGames.isEmpty {
                        heroCarousel
                            .padding(.top, 4)
                            .padding(.bottom, 14)
                    }

                    if search.isEmpty {
                        filterBar
                            .padding(.bottom, 12)
                    }

                    if !hasOwnGames && !library.isScanning && search.isEmpty && (filter == .all || filter == .mine) {
                        ImportCalloutStrip(action: requestImport)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 12)
                    }

                    contentSections
                }
                .padding(.bottom, Theme.dockClearance)
            }
            .pageBackground()
            .refreshable { library.refresh() }
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottom) {
                banners.padding(.bottom, 76)
            }
            .fileImporter(isPresented: $showCoverImporter, allowedContentTypes: [.image],
                          allowsMultipleSelection: false) { result in
                guard let game = coverTargetGame,
                      case .success(let urls) = result,
                      let url = urls.first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                    do {
                        try meta.setCover(image, for: game)
                        Haptics.notify(.success)
                        library.post("표지 이미지를 변경했습니다: \(game.title)")
                    } catch {
                        library.post(error.localizedDescription)
                    }
                }
            }
            .sheet(item: $cheatTargetGame) { game in
                CheatSheetView(titleIDString: game.titleIDString, gameTitle: game.title)
            }
            .sheet(item: $paywallFeature) { feature in
                ProPaywallView(highlightedFeature: feature)
            }
            .onAppear { library.refresh() }
        }
    }

    private var topHeader: some View {
        HStack(spacing: 10) {
            HStack(spacing: 9) {
                PIEMULogoMark(size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text("PIEMU")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .tracking(-0.4)
                        if store.isPro {
                            PIEMUBadge(title: "PRO", systemImage: "crown.fill", tint: Theme.led)
                        }
                    }
                    Text("\(library.games.count)개 타이틀 · \(settings.performancePreset.title)")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .monospacedDigit()
                }
            }

            Spacer(minLength: 0)

            Button {
                Haptics.tap(.light)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                    showSearch.toggle()
                    if !showSearch { search = "" }
                }
            } label: {
                Image(systemName: showSearch ? "xmark" : "magnifyingglass")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .background(Theme.surface, in: Circle())
                    .overlay { Circle().strokeBorder(Theme.hairline, lineWidth: 0.75) }
            }
            .buttonStyle(TactileCardButtonStyle(pressedScale: 0.90))
            .accessibilityLabel(L10n.Library.search)

            Menu {
                Picker("정렬", selection: $meta.sortOrder) {
                    ForEach(LibrarySortOrder.allCases) { order in
                        Text(order.title).tag(order)
                    }
                }
                Picker("보기 방식", selection: $meta.viewMode) {
                    ForEach(LibraryViewMode.allCases) { mode in
                        Label(mode.title, systemImage: mode == .grid ? "square.grid.2x2" : "list.bullet").tag(mode)
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .background(Theme.surface, in: Circle())
                    .overlay { Circle().strokeBorder(Theme.hairline, lineWidth: 0.75) }
            }
            .accessibilityLabel("정렬 및 보기 방식")
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            TextField(L10n.Library.search, text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.tertiaryText)
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Theme.surface, in: Capsule())
        .overlay { Capsule().strokeBorder(Theme.hairline, lineWidth: 0.75) }
    }

    private var heroCarousel: some View {
        let mostRecentID = history.mostRecent(in: library.games)?.id
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(heroGames) { game in
                    HeroShowcaseCard(
                        game: game,
                        isMostRecent: game.id == mostRecentID,
                        play: play
                    )
                    .frame(width: horizontalSizeClass == .regular ? 360 : 312)
                    .contextMenu { menu(for: game) }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                PIEMUFilterChip(title: Filter.all.rawValue, count: library.games.count, isSelected: filter == .all) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { filter = .all }
                }
                if hasFavorites {
                    PIEMUFilterChip(title: Filter.favorites.rawValue, count: favoriteGames.count, isSelected: filter == .favorites) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { filter = .favorites }
                    }
                }
                if hasOwnGames {
                    PIEMUFilterChip(title: Filter.mine.rawValue, count: mine.count, isSelected: filter == .mine) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { filter = .mine }
                    }
                }
                if !bundled.isEmpty {
                    PIEMUFilterChip(title: Filter.bundled.rawValue, count: bundled.count, isSelected: filter == .bundled) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { filter = .bundled }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder private var contentSections: some View {
        switch filter {
        case .favorites:
            if favoriteGames.isEmpty {
                emptyFilterState("즐겨찾기 없음", detail: "게임 카드를 길게 눌러 즐겨찾기에 추가할 수 있습니다.")
            } else {
                sectionHeader("즐겨찾기", count: favoriteGames.count)
                gamesSection(favoriteGames)
            }
        case .mine:
            if !mine.isEmpty {
                sectionHeader(L10n.Library.myGames, count: mine.count)
                gamesSection(mine)
            }
        case .bundled:
            if !bundled.isEmpty {
                sectionHeader(L10n.Library.bundledGames, count: bundled.count, note: L10n.Library.bundledDescription)
                gamesSection(bundled)
            }
        case .all:
            if !mine.isEmpty {
                sectionHeader(bundled.isEmpty ? L10n.Library.allGames : L10n.Library.myGames, count: mine.count)
                gamesSection(mine)
            }
            if !bundled.isEmpty {
                sectionHeader(L10n.Library.bundledGames, count: bundled.count, note: L10n.Library.bundledDescription)
                gamesSection(bundled)
            }
            if !search.isEmpty && mine.isEmpty && bundled.isEmpty {
                emptyFilterState("검색 결과 없음", detail: "'\(search)'와 일치하는 게임이 없습니다.")
            }
        }
    }

    private func emptyFilterState(_ title: String, detail: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundStyle(Theme.tertiaryText)
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(Theme.secondaryText).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .padding(.horizontal, 24)
    }

    private func sectionHeader(_ title: String, count: Int, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(.title3, design: .rounded, weight: .bold))
                Spacer()
                Text("\(count)개")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondaryText)
            }
            if let note {
                Text(note).font(.caption).foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    @ViewBuilder private func gamesSection(_ games: [Game]) -> some View {
        if meta.viewMode == .list {
            LazyVStack(spacing: 10) {
                ForEach(games) { game in
                    Button {
                        Haptics.tap(.light)
                        play(PlayRequest(game: game))
                    } label: {
                        GameListRow(game: game)
                    }
                    .buttonStyle(TactileCardButtonStyle(pressedScale: 0.98))
                    .contextMenu { menu(for: game) }
                }
            }
            .padding(.horizontal, 16)
        } else {
            LazyVGrid(columns: gridColumns, spacing: 14) {
                ForEach(games) { game in
                    Button {
                        Haptics.tap(.light)
                        play(PlayRequest(game: game))
                    } label: {
                        CartridgeCard(game: game)
                    }
                    .buttonStyle(TactileCardButtonStyle(pressedScale: 0.965))
                    .contextMenu { menu(for: game) }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder private func menu(for game: Game) -> some View {
        Button {
            Haptics.select()
            meta.toggleFavorite(game)
        } label: {
            Label(meta.isFavorite(game) ? "즐겨찾기 해제" : "즐겨찾기 추가",
                  systemImage: meta.isFavorite(game) ? "star.slash" : "star.fill")
        }
        Button {
            if store.isUnlocked(.customCovers) {
                coverTargetGame = game
                showCoverImporter = true
            } else {
                paywallFeature = .customCovers
            }
        } label: {
            Label(store.isUnlocked(.customCovers) ? "표지 이미지 설정…" : "표지 이미지 설정 (Pro)",
                  systemImage: "photo")
        }
        if meta.coverImage(for: game) != nil {
            Button {
                try? meta.removeCover(for: game)
            } label: {
                Label("기본 표지로 복원", systemImage: "arrow.uturn.backward")
            }
        }
        if game.supportsSaveStates {
            Button {
                if store.isUnlocked(.cheats) {
                    cheatTargetGame = game
                } else {
                    paywallFeature = .cheats
                }
            } label: {
                Label(store.isUnlocked(.cheats) ? "치트 코드…" : "치트 코드 (Pro)",
                      systemImage: "slider.horizontal.3")
            }
        }
        Divider()
        if let b = game.bundled {
            Text("\(b.author) · \(b.license)")
            if let url = URL(string: b.source) {
                Link(destination: url) { Label("소스 코드", systemImage: "chevron.left.forwardslash.chevron.right") }
            }
            Button(role: .destructive) { library.delete(game) } label: { Label(L10n.Library.hideFromLibrary, systemImage: "eye.slash") }
        } else {
            Text(game.titleIDString)
            Text(game.fileType)
            if let v = game.updateVersion { Text("업데이트 설치됨 \(Game.versionString(v))") }
            if game.hasDLC { Text("DLC 설치됨") }
            if !game.isInstalledTitle {
                Button(L10n.Common.delete, role: .destructive) { library.delete(game) }
            }
        }
    }

    private var banners: some View {
        VStack(spacing: 10) {
            if let p = library.installProgress {
                VStack(alignment: .leading, spacing: 8) {
                    Text("설치 중: \(library.installingName ?? "CIA")").font(.subheadline.weight(.semibold)).lineLimit(1)
                    ProgressView(value: p).tint(Theme.accent)
                }
                .padding(14)
                .frame(maxWidth: 420)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.75) }
                .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
            }
            if let notice = library.notice {
                Label(notice, systemImage: "tray.and.arrow.down.fill")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(maxWidth: 420, alignment: .leading)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.75) }
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
                    .onTapGesture { library.dismissNotice() }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityIdentifier("library.notice")
            }
        }
        .padding(.horizontal, 16)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: library.notice)
    }
}

/// Editorial horizontal hero showcase card with full-bleed backdrop, glass badges, and instant play CTA.
private struct HeroShowcaseCard: View {
    let game: Game
    let isMostRecent: Bool
    let play: (PlayRequest) -> Void

    @ObservedObject private var history = PlayHistory.shared
    @ObservedObject private var meta = LibraryMetadataStore.shared

    var body: some View {
        let states = history.saveStates(of: game)
        let _ = meta.coverVersion
        let _ = history.pictureVersion
        let sceneImg = UIImage(contentsOfFile: PlayHistory.lastSceneURL(game.historyKey).path)
        let customCover = meta.coverImage(for: game)

        ZStack(alignment: .bottomLeading) {
            Group {
                if let sceneImg {
                    Image(uiImage: sceneImg).resizable().interpolation(.medium).scaledToFill()
                } else if let customCover {
                    Image(uiImage: customCover).resizable().scaledToFill()
                } else {
                    ZStack {
                        BlurredIcon(game: game)
                        GameIcon(game: game, size: 78, radius: 18)
                            .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
                            .padding(.bottom, 42)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            LinearGradient(
                colors: [.black.opacity(0.15), .black.opacity(0.25), .black.opacity(0.86)],
                startPoint: .top, endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(isMostRecent ? "최근 플레이" : (game.isBundled ? "기본 탑재" : game.fileType))
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay { Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.5) }
                    Spacer()
                    if let e = history.entry(for: game), e.seconds > 30 {
                        Text(e.seconds.playTimeText)
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.black.opacity(0.45), in: Capsule())
                    }
                }

                Spacer(minLength: 0)

                HStack(alignment: .bottom, spacing: 10) {
                    GameIcon(game: game, size: 46, radius: 11)
                        .overlay {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(.white.opacity(0.25), lineWidth: 0.75)
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(game.title)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(game.bundled?.author ?? (history.entry(for: game)?.lastPlayed.shortPlayedText ?? game.fileType))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if let newest = states.first, isMostRecent {
                        Button {
                            Haptics.tap(.light)
                            play(PlayRequest(game: game, loadSlot: newest.slot))
                        } label: {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .background(.ultraThinMaterial, in: Circle())
                                .overlay { Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.6) }
                        }
                        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.90))
                        .accessibilityLabel(L10n.Library.loadRecentSave)
                    }

                    Button {
                        Haptics.tap(.medium)
                        play(PlayRequest(game: game))
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "play.fill").font(.caption.weight(.bold))
                            Text(isMostRecent ? "이어하기" : "플레이").font(.caption.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .background(
                            LinearGradient(colors: [Theme.actionFillTop, Theme.actionFill],
                                           startPoint: .top, endPoint: .bottom),
                            in: Capsule()
                        )
                        .shadow(color: Theme.actionFill.opacity(0.45), radius: 8, y: 3)
                    }
                    .buttonStyle(TactileCardButtonStyle(pressedScale: 0.92))
                }
            }
            .padding(14)
        }
        .frame(height: 204)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 0.75)
        }
        .shadow(color: .black.opacity(0.16), radius: 16, y: 8)
    }
}

/// Oversized 2-column full-bleed art-forward game cartridge card.
private struct CartridgeCard: View {
    let game: Game
    @ObservedObject private var meta = LibraryMetadataStore.shared

    var body: some View {
        let _ = meta.coverVersion
        let customCover = meta.coverImage(for: game)

        ZStack(alignment: .bottomLeading) {
            if let customCover {
                Image(uiImage: customCover)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                ZStack {
                    BlurredIcon(game: game)
                    // Intentional studio glass pedestal around 48x48 SMDH artwork
                    GameIcon(game: game, size: 74, radius: 17)
                        .padding(8)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(.white.opacity(0.24), lineWidth: 0.75)
                        }
                        .shadow(color: .black.opacity(0.32), radius: 12, y: 6)
                        .padding(.bottom, 34)
                }
            }

            LinearGradient(
                colors: [.clear, .black.opacity(0.12), .black.opacity(0.84)],
                startPoint: .top, endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(game.title)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if let sub = subtitle {
                    Text(sub)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)
                }
            }
            .padding(12)
        }
        .aspectRatio(0.86, contentMode: .fit)
        .overlay(alignment: .topLeading) {
            if meta.isFavorite(game) {
                Image(systemName: "star.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.led)
                    .padding(6)
                    .background(.ultraThinMaterial, in: Circle())
                    .padding(9)
            }
        }
        .overlay(alignment: .topTrailing) {
            if game.encrypted {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(6)
                    .background(Theme.danger, in: Circle())
                    .padding(9)
            } else if game.isBundled {
                Text("홈브류")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 3.5)
                    .background(.black.opacity(0.45), in: Capsule())
                    .padding(9)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 0.75)
        }
        .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
    }

    private var subtitle: String? {
        let parts = [game.updateVersion.map { "업데이트 \(Game.versionString($0))" }, game.hasDLC ? "DLC" : nil].compactMap { $0 }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        if let b = game.bundled { return b.author }
        return game.isInstalledTitle ? nil : game.fileType
    }
}

private struct GameListRow: View {
    let game: Game
    @ObservedObject private var meta = LibraryMetadataStore.shared
    @ObservedObject private var history = PlayHistory.shared

    var body: some View {
        let _ = meta.coverVersion
        HStack(spacing: 12) {
            Group {
                if let cover = meta.coverImage(for: game) {
                    Image(uiImage: cover).resizable().scaledToFill()
                } else {
                    GameIcon(game: game, size: 54, radius: 13)
                }
            }
            .frame(width: 54, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 0.5)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(game.title).font(.system(.subheadline, design: .rounded, weight: .bold)).lineLimit(1)
                    if meta.isFavorite(game) {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(Theme.led)
                    }
                }
                HStack(spacing: 6) {
                    Text(game.bundled?.author ?? game.fileType)
                    if let entry = history.entry(for: game), entry.seconds > 30 {
                        Text("·")
                        Text(entry.seconds.playTimeText).monospacedDigit()
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "play.circle.fill")
                .font(.title2)
                .foregroundStyle(Theme.accent)
        }
        .padding(11)
        .bentoSurface(radius: 18)
    }
}

struct GameIcon: View {
    let game: Game
    var size: CGFloat?
    var radius: CGFloat

    var body: some View {
        Group {
            if let icon = game.icon {
                Image(uiImage: icon).resizable().interpolation(.high).scaledToFit()
            } else {
                ZStack {
                    Theme.raised
                    Image(systemName: "gamecontroller.fill").font(.title2).foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .frame(width: size, height: size)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

private struct BlurredIcon: View {
    let game: Game
    var body: some View {
        GeometryReader { geo in
            if let icon = game.icon {
                Image(uiImage: icon).resizable().scaledToFill()
                    .frame(width: geo.size.width * 1.6, height: geo.size.height * 1.6)
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    .blur(radius: 28).saturation(1.35).opacity(0.9)
            } else {
                LinearGradient(colors: [Color(UIColor(hex: 0x1B253A)), Color(UIColor(hex: 0x0D121D))],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .background(Color(UIColor(hex: 0x101520)))
    }
}

private struct ImportCalloutStrip: View {
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap(.light)
            action()
        } label: {
            HStack(spacing: 12) {
                IconTile(systemName: "folder.badge.plus", color: Theme.accent, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("내 게임 파일 가져오기").font(.system(.subheadline, design: .rounded, weight: .bold))
                    Text(".3ds · .cia · .3dsx · 파일 앱 공유 지원").font(.caption).foregroundStyle(Theme.secondaryText)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.tertiaryText)
            }
            .padding(13)
            .bentoSurface(radius: 18)
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.98))
    }
}
