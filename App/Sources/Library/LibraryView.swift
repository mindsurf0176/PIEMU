import SwiftUI
import UniformTypeIdentifiers

/// What to open: a game, optionally restoring one of its save states right after it boots.
struct PlayRequest: Identifiable {
    let game: Game
    var loadSlot: Int? = nil
    var id: String { game.id + "#\(loadSlot ?? 0)" }
}

/// App root: three tabs, and the game screen over all of them.
struct RootView: View {
    enum Tab: Hashable { case games, multiplayer, settings }

    @ObservedObject private var library = GameLibrary.shared
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var tab: Tab = .games
    @State private var playing: PlayRequest?
    @State private var showOnboarding = false

    var body: some View {
        TabView(selection: $tab) {
            LibraryView(play: { playing = $0 })
                .tabItem { Label(L10n.Tabs.library, systemImage: "square.grid.2x2.fill") }
                .tag(Tab.games)
            NavigationStack { MultiplayerView(isTab: true) }
                .tabItem { Label(L10n.Tabs.multiplayer, systemImage: "person.2.wave.2.fill") }
                .tag(Tab.multiplayer)
            NavigationStack { SettingsView(isTab: true) }
                .tabItem { Label(L10n.Tabs.settings, systemImage: "gearshape.fill") }
                .tag(Tab.settings)
        }
        .tint(Theme.accent)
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
    @ObservedObject private var library = GameLibrary.shared
    @ObservedObject private var history = PlayHistory.shared
    @ObservedObject private var meta = LibraryMetadataStore.shared
    @ObservedObject private var store = StoreManager.shared
    @State private var showImporter = false
    @State private var coverTargetGame: Game?
    @State private var showCoverImporter = false
    @State private var cheatTargetGame: Game?
    @State private var paywallFeature: ProFeature?
    @State private var search = ""
    @State private var filter: Filter = .all

    private let columns = [GridItem(.adaptive(minimum: 108, maximum: 156), spacing: 12)]

    private var filtered: [Game] {
        search.isEmpty ? library.games : library.games.filter { $0.title.localizedCaseInsensitiveContains(search) }
    }
    private var favoriteGames: [Game] { meta.sortedGames(filtered.filter { meta.isFavorite($0) }, history: history) }
    private var mine: [Game] { meta.sortedGames(filtered.filter { !$0.isBundled }, history: history) }
    private var bundled: [Game] { meta.sortedGames(filtered.filter { $0.isBundled }, history: history) }
    private var hasOwnGames: Bool { library.games.contains { !$0.isBundled } }
    private var hasFavorites: Bool { library.games.contains { meta.isFavorite($0) } }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if search.isEmpty, filter == .all, let recent = history.mostRecent(in: library.games) {
                            ContinueCard(game: recent, play: play)
                                .padding(.horizontal, 16)
                                .padding(.top, 6)
                                .padding(.bottom, 10)
                        }

                        if search.isEmpty {
                            filterBar
                                .padding(.top, 4)
                                .padding(.bottom, 8)
                        }

                        if !hasOwnGames && !library.isScanning && search.isEmpty && (filter == .all || filter == .mine) {
                            CompactImportBanner(importAction: { showImporter = true })
                                .padding(.horizontal, 16)
                                .padding(.top, 6)
                                .padding(.bottom, 6)
                        }

                        contentSections
                    }
                    .padding(.bottom, 24)
                }
                #if DEBUG
                .onAppear {
                    if UserDefaults.standard.string(forKey: "uiDemo") == "bundledlib" {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { proxy.scrollTo("bundledSection", anchor: .top) }
                    }
                }
                #endif
            }
            .pageBackground()
            .refreshable { library.refresh() }
            .searchable(text: $search, prompt: L10n.Library.search)
            .navigationTitle(L10n.Library.title)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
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
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.body.weight(.medium))
                    }
                    .accessibilityLabel("정렬 및 보기 방식")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Haptics.tap(.light)
                        showImporter = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.hierarchical)
                    }
                    .accessibilityLabel(L10n.Library.importGames)
                }
            }
            .overlay(alignment: .bottom) { banners }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: GameLibrary.importTypes,
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { library.importFiles(urls) }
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
                emptyFilterState("즐겨찾기한 게임이 없습니다", detail: "게임 카드를 길게 눌러 즐겨찾기에 추가할 수 있습니다.")
            } else {
                header("즐겨찾기", count: favoriteGames.count)
                gamesSection(favoriteGames)
            }
        case .mine:
            if !mine.isEmpty {
                header(L10n.Library.myGames, count: mine.count)
                gamesSection(mine)
            }
        case .bundled:
            if !bundled.isEmpty {
                header(L10n.Library.bundledGames, count: bundled.count, note: L10n.Library.bundledDescription)
                    .id("bundledSection")
                gamesSection(bundled)
            }
        case .all:
            if !mine.isEmpty {
                header(bundled.isEmpty ? L10n.Library.allGames : L10n.Library.myGames, count: mine.count)
                gamesSection(mine)
            }
            if !bundled.isEmpty {
                header(L10n.Library.bundledGames, count: bundled.count, note: L10n.Library.bundledDescription)
                    .id("bundledSection")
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
        .padding(.vertical, 48)
        .padding(.horizontal, 24)
    }

    private func header(_ title: String, count: Int, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(.title3, design: .rounded, weight: .bold))
                Spacer()
                Text("\(count)개")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondaryText)
            }
            if let note {
                Text(note).font(.footnote).foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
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
            grid(games)
        }
    }

    private func grid(_ games: [Game]) -> some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(games) { game in
                Button {
                    Haptics.tap(.light)
                    play(PlayRequest(game: game))
                } label: {
                    GameCard(game: game)
                }
                .buttonStyle(TactileCardButtonStyle(pressedScale: 0.96))
                .contextMenu { menu(for: game) }
            }
        }
        .padding(.horizontal, 16)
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
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.75)
                }
                .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
            }
            if let notice = library.notice {
                Label(notice, systemImage: "tray.and.arrow.down.fill")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(maxWidth: 420, alignment: .leading)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.75)
                    }
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
                    .onTapGesture { library.dismissNotice() }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityIdentifier("library.notice")
            }
        }
        .padding()
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: library.notice)
    }
}

/// Editorial hero card for the most recently played title: full-bleed scene with crisp
/// scrim typography and one-thumb resume actions.
private struct ContinueCard: View {
    let game: Game
    let play: (PlayRequest) -> Void
    @ObservedObject private var history = PlayHistory.shared

    var body: some View {
        let states = history.saveStates(of: game)
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                scene
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.25), .black.opacity(0.78)],
                    startPoint: .top, endPoint: .bottom
                )

                HStack(spacing: 12) {
                    GameIcon(game: game, size: 46, radius: 11)
                        .overlay {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(.white.opacity(0.25), lineWidth: 0.75)
                        }
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("최근 플레이")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white.opacity(0.75))
                            .textCase(.uppercase)
                        Text(game.title)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if !detail.isEmpty {
                            Text(detail)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.78))
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }

            HStack(spacing: 10) {
                Button {
                    Haptics.tap(.medium)
                    play(PlayRequest(game: game))
                } label: {
                    Label(L10n.Library.continuePlaying, systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle(height: 44))

                if let newest = states.first {
                    Button {
                        Haptics.tap(.light)
                        play(PlayRequest(game: game, loadSlot: newest.slot))
                    } label: {
                        Label(L10n.Library.loadRecentSave, systemImage: "clock.arrow.circlepath")
                    }
                    .buttonStyle(SecondaryButtonStyle(height: 44))
                }
            }
            .padding(12)
            .background(Theme.surface)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 0.75)
        }
        .shadow(color: .black.opacity(0.08), radius: 14, y: 6)
    }

    private var detail: String {
        guard let e = history.entry(for: game) else { return "" }
        return e.seconds > 30 ? "\(e.lastPlayed.shortPlayedText) · \(e.seconds.playTimeText)" : e.lastPlayed.shortPlayedText
    }

    @ViewBuilder private var scene: some View {
        let _ = history.pictureVersion
        if let img = UIImage(contentsOfFile: PlayHistory.lastSceneURL(game.historyKey).path) {
            Image(uiImage: img).resizable().interpolation(.medium).scaledToFill()
        } else {
            ZStack {
                BlurredIcon(game: game)
                GameIcon(game: game, size: 78, radius: 18).shadow(color: .black.opacity(0.35), radius: 10, y: 6)
                    .padding(.bottom, 22)
            }
        }
    }
}

/// Cover-art-first game card without visual hinge clutter.
private struct GameCard: View {
    let game: Game
    @ObservedObject private var meta = LibraryMetadataStore.shared

    var body: some View {
        let _ = meta.coverVersion
        let customCover = meta.coverImage(for: game)
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                if let customCover {
                    Image(uiImage: customCover).resizable().scaledToFill()
                } else {
                    BlurredIcon(game: game)
                    GameIcon(game: game, size: nil, radius: 13)
                        .padding(16)
                        .shadow(color: .black.opacity(0.28), radius: 8, y: 4)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipped()
            .overlay(alignment: .topLeading) {
                if meta.isFavorite(game) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.led)
                        .padding(5)
                        .background(.ultraThinMaterial, in: Circle())
                        .padding(7)
                        .accessibilityLabel("즐겨찾기")
                }
            }
            .overlay(alignment: .bottomLeading) {
                if game.isBundled {
                    Text("홈브류")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(.black.opacity(0.52), in: Capsule())
                        .padding(7)
                }
            }
            .overlay(alignment: .topTrailing) {
                if game.encrypted {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(Theme.danger, in: Circle())
                        .padding(7)
                        .accessibilityLabel("암호화됨")
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(game.title)
                    .font(.system(.footnote, design: .rounded, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let sub = subtitle {
                    Text(sub)
                        .font(.caption2)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.tileRadius + 4, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.tileRadius + 4, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 0.75)
        }
        .contentShape(RoundedRectangle(cornerRadius: Theme.tileRadius + 4, style: .continuous))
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
                    GameIcon(game: game, size: 52, radius: 12)
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 0.5)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(game.title).font(.system(.subheadline, design: .rounded, weight: .semibold)).lineLimit(1)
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
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.tertiaryText)
        }
        .padding(11)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.tileRadius + 2, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.tileRadius + 2, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 0.75)
        }
    }
}

/// The game's 48×48 SMDH icon, or a placeholder.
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

/// The icon blown up and blurred: a colour field that belongs to the game.
private struct BlurredIcon: View {
    let game: Game
    var body: some View {
        GeometryReader { geo in
            if let icon = game.icon {
                Image(uiImage: icon).resizable().scaledToFill()
                    .frame(width: geo.size.width * 1.45, height: geo.size.height * 1.45)
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    .blur(radius: 20).saturation(1.25).opacity(0.82)
            } else {
                Theme.raised
            }
        }
        .background(Theme.raised)
    }
}

/// Compact import banner so bundled playable games remain immediately visible above the fold.
private struct CompactImportBanner: View {
    let importAction: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            IconTile(systemName: "folder.badge.plus", color: Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("내 게임 가져오기")
                    .font(.subheadline.weight(.semibold))
                Text(".3ds · .cia · .3dsx 파일을 추가하거나 파일 앱에 복사하세요")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Button {
                Haptics.tap(.light)
                importAction()
            } label: {
                Text("추가")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 34)
                    .background(Theme.actionFill, in: Capsule())
            }
            .buttonStyle(TactileCardButtonStyle(pressedScale: 0.94))
        }
        .padding(13)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.tileRadius + 4, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.tileRadius + 4, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 0.75)
        }
    }
}
