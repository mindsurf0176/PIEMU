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
            // -uiDemo settings|multiplayer: open a tab at launch (UI screenshots).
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

    private let columns = [GridItem(.adaptive(minimum: 104, maximum: 150), spacing: 14)]

    private var filtered: [Game] {
        search.isEmpty ? library.games : library.games.filter { $0.title.localizedCaseInsensitiveContains(search) }
    }
    private var mine: [Game] { meta.sortedGames(filtered.filter { !$0.isBundled }, history: history) }
    private var bundled: [Game] { meta.sortedGames(filtered.filter { $0.isBundled }, history: history) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if search.isEmpty, let recent = history.mostRecent(in: library.games) {
                        ContinueCard(game: recent, play: play)
                            .padding(.horizontal, 16)
                            .padding(.top, 4)
                    }
                    let ownGames = library.games.contains { !$0.isBundled }
                    if !ownGames && !library.isScanning && search.isEmpty {
                        EmptyLibraryView { showImporter = true }
                            .padding(.top, library.games.isEmpty ? 40 : 12)
                    }
                    if !mine.isEmpty {
                        header(bundled.isEmpty ? L10n.Library.allGames : L10n.Library.myGames, count: mine.count)
                        gamesSection(mine)
                    }
                    if !bundled.isEmpty {
                        header(L10n.Library.bundledGames, count: bundled.count,
                               note: L10n.Library.bundledDescription)
                            .id("bundledSection")
                        gamesSection(bundled)
                    }
                }
            }
            #if DEBUG
            .onAppear {
                // -uiDemo bundledlib: scroll to the bundled games (UI screenshots).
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
                        Image(systemName: "arrow.up.arrow.down.circle")
                    }
                    .accessibilityLabel("정렬 및 보기 방식")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showImporter = true } label: { Image(systemName: "plus") }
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

    private func header(_ title: String, count: Int, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 20, weight: .heavy, design: .rounded))
                Spacer()
                Text("\(count)개").font(.subheadline).foregroundStyle(Theme.secondaryText)
            }
            if let note { Text(note).font(.footnote).foregroundStyle(Theme.secondaryText) }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 10)
    }

    @ViewBuilder private func gamesSection(_ games: [Game]) -> some View {
        if meta.viewMode == .list {
            LazyVStack(spacing: 10) {
                ForEach(games) { game in
                    Button { play(PlayRequest(game: game)) } label: { GameListRow(game: game) }
                        .buttonStyle(.plain)
                        .contextMenu { menu(for: game) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        } else {
            grid(games)
        }
    }

    private func grid(_ games: [Game]) -> some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(games) { game in
                Button { play(PlayRequest(game: game)) } label: { GameCard(game: game) }
                    .buttonStyle(.plain)
                    .contextMenu { menu(for: game) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    @ViewBuilder private func menu(for game: Game) -> some View {
        Button {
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
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
            }
            if let notice = library.notice {
                // A banner rather than an alert: an alert presented by a background
                // import would block opening a game the user just tapped.
                Label(notice, systemImage: "tray.and.arrow.down.fill")
                    .font(.subheadline)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .frame(maxWidth: 420, alignment: .leading)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                    .onTapGesture { library.dismissNotice() }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityIdentifier("library.notice")
            }
        }
        .padding()
        .animation(.easeOut(duration: 0.2), value: library.notice)
    }
}

/// The game the player was last in, with where they left off.
private struct ContinueCard: View {
    let game: Game
    let play: (PlayRequest) -> Void
    @ObservedObject private var history = PlayHistory.shared

    var body: some View {
        let states = history.saveStates(of: game)
        VStack(spacing: 0) {
            scene
                .frame(maxWidth: .infinity)
                .aspectRatio(5 / 3, contentMode: .fit)
                .clipped()
            Hinge(height: 12)
            HStack(spacing: 12) {
                GameIcon(game: game, size: 52, radius: 12)
                VStack(alignment: .leading, spacing: 3) {
                    Text(game.title).font(.system(size: 17, weight: .bold, design: .rounded)).lineLimit(1)
                    Text(detail).font(.footnote).foregroundStyle(Theme.secondaryText).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            HStack(spacing: 10) {
                Button(L10n.Library.continuePlaying) { play(PlayRequest(game: game)) }
                    .buttonStyle(PrimaryButtonStyle(height: 46))
                if let newest = states.first {
                    Button(L10n.Library.loadRecentSave) { play(PlayRequest(game: game, loadSlot: newest.slot)) }
                        .buttonStyle(SecondaryButtonStyle(height: 46))
                }
            }
            .padding(16)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private var detail: String {
        guard let e = history.entry(for: game) else { return "" }
        return e.seconds > 30 ? "\(e.lastPlayed.shortPlayedText) · 플레이 \(e.seconds.playTimeText)" : e.lastPlayed.shortPlayedText
    }

    @ViewBuilder private var scene: some View {
        let _ = history.pictureVersion
        if let img = UIImage(contentsOfFile: PlayHistory.lastSceneURL(game.historyKey).path) {
            Image(uiImage: img).resizable().interpolation(.medium).scaledToFill()
        } else {
            ZStack {
                BlurredIcon(game: game)
                GameIcon(game: game, size: 96, radius: 20).shadow(color: .black.opacity(0.35), radius: 10, y: 6)
            }
        }
    }
}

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
                    GameIcon(game: game, size: nil, radius: 12)
                        .padding(18)
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipped()
            .overlay(alignment: .topLeading) {
                if meta.isFavorite(game) {
                    Image(systemName: "star.fill").font(.caption2.bold()).foregroundStyle(.yellow)
                        .padding(5).background(.black.opacity(0.5), in: Circle()).padding(6)
                        .accessibilityLabel("즐겨찾기")
                }
            }
            .overlay(alignment: .bottomLeading) {
                if game.isBundled {
                    Text("기본").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2.5)
                        .background(.black.opacity(0.45), in: Capsule())
                        .padding(6)
                }
            }
            .overlay(alignment: .topTrailing) {
                if game.encrypted {
                    Image(systemName: "lock.fill").font(.caption2.bold()).foregroundStyle(.white)
                        .padding(6).background(Theme.danger, in: Circle()).padding(6)
                        .accessibilityLabel("암호화됨")
                }
            }
            Hinge(height: 7, knuckleInset: 0.22)
            VStack(alignment: .leading, spacing: 2) {
                Text(game.title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let sub = subtitle {
                    Text(sub).font(.caption2).foregroundStyle(Theme.secondaryText).lineLimit(1)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
    }

    private var subtitle: String? {
        let parts = [game.updateVersion.map { "업데이트 \(Game.versionString($0))" }, game.hasDLC ? "DLC" : nil].compactMap { $0 }
        if !parts.isEmpty { return parts.joined(separator: "  ") }
        if let b = game.bundled { return b.author }
        return game.isInstalledTitle ? nil : game.fileType
    }
}

private struct GameListRow: View {
    let game: Game
    @ObservedObject private var meta = LibraryMetadataStore.shared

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
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(game.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    if meta.isFavorite(game) {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow)
                    }
                }
                Text(game.bundled?.author ?? game.fileType)
                    .font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.secondaryText)
        }
        .padding(12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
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
                    .frame(width: geo.size.width * 1.4, height: geo.size.height * 1.4)
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    .blur(radius: 18).saturation(1.3).opacity(0.85)
            } else {
                Theme.raised
            }
        }
        .background(Theme.raised)
    }
}

private struct EmptyLibraryView: View {
    let importAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.EmptyState.title).font(.system(size: 24, weight: .heavy, design: .rounded))
            Text(L10n.EmptyState.message)
                .foregroundStyle(Theme.secondaryText)
            VStack(alignment: .leading, spacing: 10) {
                Label("이 기기에서: 「파일」 앱 › 나의 iPhone / iPad › PIEMU", systemImage: "folder.fill")
                Label("컴퓨터에서: Finder(Mac) 또는 Apple 기기/iTunes(Windows) 파일 공유", systemImage: "laptopcomputer")
                Label(".cia 파일은 게임 업데이트와 DLC를 포함해 자동으로 설치됩니다", systemImage: "shippingbox.fill")
            }
            .font(.subheadline)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
            Button(L10n.EmptyState.chooseFiles, action: importAction).buttonStyle(PrimaryButtonStyle())
        }
        .padding(.horizontal, 20)
    }
}
