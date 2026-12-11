import SwiftUI
import UniformTypeIdentifiers

/// What to open: a game, optionally restoring one of its save states right after it boots.
struct PlayRequest: Identifiable {
    let game: Game
    var loadSlot: Int? = nil
    var id: String { game.id + "#\(loadSlot ?? 0)" }
}

/// App root: single-screen Library-first architecture (zero tab clutter, zero launch friction).
struct RootView: View {
    @ObservedObject private var library = GameLibrary.shared
    @State private var playing: PlayRequest?
    @State private var showImporter = false
    @State private var showSettings = false
    @State private var showMultiplayer = false
    @State private var showBackup = false

    var body: some View {
        NavigationStack {
            LibraryView(
                play: { playing = $0 },
                requestImport: { showImporter = true },
                openSettings: { showSettings = true },
                openMultiplayer: { showMultiplayer = true },
                openBackup: { showBackup = true }
            )
        }
        .tint(Theme.accent)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: GameLibrary.importTypes,
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { library.importFiles(urls) }
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack { SettingsView(isTab: false) }
        }
        .sheet(isPresented: $showMultiplayer) {
            NavigationStack { MultiplayerView(isTab: false) }
        }
        .sheet(isPresented: $showBackup) {
            NavigationStack {
                SaveBackupView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("완료") { showBackup = false }
                        }
                    }
            }
        }
        .fullScreenCover(item: $playing, onDismiss: { library.refresh() }) { req in
            EmulationScreen(game: req.game, loadSlot: req.loadSlot)
        }
        .onAppear {
            #if DEBUG
            AutoTest.waitForBootGame(in: library) { playing = PlayRequest(game: $0) }
            RemotePlay.startIfRequested()
            let demoMode = UserDefaults.standard.string(forKey: "uiDemo")
            switch demoMode {
            case "settings", "licenses", "licensedetail": showSettings = true
            case "multiplayer": showMultiplayer = true
            default: break
            }
            #endif
        }
    }
}

struct LibraryView: View {
    let play: (PlayRequest) -> Void
    let requestImport: () -> Void
    let openSettings: () -> Void
    let openMultiplayer: () -> Void
    let openBackup: () -> Void

    @ObservedObject private var library = GameLibrary.shared
    @ObservedObject private var history = PlayHistory.shared
    @ObservedObject private var meta = LibraryMetadataStore.shared
    @ObservedObject private var store = StoreManager.shared
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var coverTargetGame: Game?
    @State private var showCoverImporter = false
    @State private var cheatTargetGame: Game?
    @State private var paywallFeature: ProFeature?
    @State private var search = ""
    @State private var favoritesOnly = false

    private var gridColumns: [GridItem] {
        let count = horizontalSizeClass == .regular ? 4 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 14), count: count)
    }

    private var hasFavorites: Bool {
        library.games.contains { meta.isFavorite($0) }
    }

    private var displayedGames: [Game] {
        var list = library.games
        if favoritesOnly && hasFavorites {
            list = list.filter { meta.isFavorite($0) }
        }
        if !search.isEmpty {
            list = list.filter { $0.title.localizedCaseInsensitiveContains(search) }
        }
        return meta.sortedGames(list, history: history)
    }

    private var recentGame: Game? {
        guard search.isEmpty, !favoritesOnly else { return nil }
        return history.mostRecent(in: library.games)
    }

    var body: some View {
        Group {
            if library.games.isEmpty && !library.isScanning {
                emptyState
            } else {
                libraryScroll
            }
        }
        .pageBackground()
        .navigationTitle("PIEMU")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    Haptics.tap(.light)
                    openSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 16, weight: .medium))
                }
                .accessibilityLabel("설정")
            }

            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Picker("정렬", selection: $meta.sortOrder) {
                        ForEach(LibrarySortOrder.allCases) { order in
                            Text(order.title).tag(order)
                        }
                    }
                    Picker("보기", selection: $meta.viewMode) {
                        ForEach(LibraryViewMode.allCases) { mode in
                            Label(mode.title, systemImage: mode == .grid ? "square.grid.2x2" : "list.bullet").tag(mode)
                        }
                    }
                    Divider()
                    Button {
                        Haptics.tap(.light)
                        openMultiplayer()
                    } label: {
                        Label("멀티플레이", systemImage: "wifi")
                    }
                    Button {
                        Haptics.tap(.light)
                        openBackup()
                    } label: {
                        Label("세이브 백업 및 복원", systemImage: "archivebox")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 16, weight: .medium))
                }
                .accessibilityLabel("더 보기")

                Button {
                    Haptics.tap(.light)
                    requestImport()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                }
                .accessibilityLabel("게임 추가")
            }
        }
        .overlay(alignment: .bottom) { banners }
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
                    library.post("표지 이미지를 변경했습니다.")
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

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 20) {
            Spacer()

            PIEMULogoMark(size: 46, color: Theme.accent)
                .frame(width: 84, height: 84)
                .cleanSurface(radius: 22)

            VStack(spacing: 8) {
                Text("게임을 추가하세요")
                    .font(.title3.weight(.bold))
                Text(".3ds, .cci, .cxi, .cia 파일을 가져오면\n바로 플레이할 수 있습니다.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }

            Button {
                Haptics.tap(.medium)
                requestImport()
            } label: {
                Label("게임 파일 추가", systemImage: "plus")
            }
            .buttonStyle(PrimaryButtonStyle(height: 50))
            .frame(maxWidth: 260)
            .padding(.top, 4)

            Text("파일 앱 › 나의 iPhone › PIEMU › Games 폴더에 넣어도 자동으로 나타납니다.")
                .font(.caption)
                .foregroundStyle(Theme.tertiaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Library Content

    private var libraryScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let recent = recentGame {
                    ResumeBar(game: recent, play: play)
                        .contextMenu { menu(for: recent) }
                }

                if hasFavorites && search.isEmpty {
                    HStack(spacing: 8) {
                        PIEMUFilterChip(title: "전체", count: library.games.count, isSelected: !favoritesOnly) {
                            withAnimation(.easeOut(duration: 0.18)) { favoritesOnly = false }
                        }
                        PIEMUFilterChip(
                            title: "즐겨찾기",
                            count: library.games.filter { meta.isFavorite($0) }.count,
                            isSelected: favoritesOnly
                        ) {
                            withAnimation(.easeOut(duration: 0.18)) { favoritesOnly = true }
                        }
                        Spacer()
                    }
                }

                if displayedGames.isEmpty {
                    VStack(spacing: 6) {
                        Text("검색 결과가 없습니다")
                            .font(.subheadline.weight(.semibold))
                        Text("다른 검색어로 다시 찾아보세요.")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 52)
                } else if meta.viewMode == .list {
                    LazyVStack(spacing: 10) {
                        ForEach(displayedGames) { game in
                            Button {
                                Haptics.tap(.light)
                                play(PlayRequest(game: game))
                            } label: {
                                GameListRow(game: game)
                            }
                            .buttonStyle(TactileCardButtonStyle(pressedScale: 0.985))
                            .contextMenu { menu(for: game) }
                        }
                    }
                } else {
                    LazyVGrid(columns: gridColumns, spacing: 18) {
                        ForEach(displayedGames) { game in
                            Button {
                                Haptics.tap(.light)
                                play(PlayRequest(game: game))
                            } label: {
                                GameTile(game: game)
                            }
                            .buttonStyle(TactileCardButtonStyle(pressedScale: 0.97))
                            .contextMenu { menu(for: game) }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .refreshable { library.refresh() }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "게임 검색")
    }

    // MARK: - Context Menu

    @ViewBuilder private func menu(for game: Game) -> some View {
        Button {
            Haptics.select()
            meta.toggleFavorite(game)
        } label: {
            Label(meta.isFavorite(game) ? "즐겨찾기 해제" : "즐겨찾기 추가",
                  systemImage: meta.isFavorite(game) ? "star.slash" : "star")
        }
        Button {
            if store.isUnlocked(.customCovers) {
                coverTargetGame = game
                showCoverImporter = true
            } else {
                paywallFeature = .customCovers
            }
        } label: {
            Label(store.isUnlocked(.customCovers) ? "표지 이미지 변경…" : "표지 이미지 변경 (Pro)",
                  systemImage: "photo")
        }
        if meta.coverImage(for: game) != nil {
            Button {
                try? meta.removeCover(for: game)
            } label: {
                Label("기본 아이콘으로 복원", systemImage: "arrow.uturn.backward")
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
        Text(game.titleIDString)
        if let v = game.updateVersion { Text("업데이트 \(Game.versionString(v))") }
        if game.hasDLC { Text("DLC 설치됨") }
        if !game.isInstalledTitle {
            Button("삭제", role: .destructive) { library.delete(game) }
        }
    }

    // MARK: - Import / Status Banners

    private var banners: some View {
        VStack(spacing: 8) {
            if let p = library.installProgress {
                VStack(alignment: .leading, spacing: 6) {
                    Text("설치 중: \(library.installingName ?? "CIA")")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    ProgressView(value: p).tint(Theme.accent)
                }
                .padding(14)
                .frame(maxWidth: 420)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            if let notice = library.notice {
                Text(notice)
                    .font(.subheadline)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: 420, alignment: .leading)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .onTapGesture { library.dismissNotice() }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityIdentifier("library.notice")
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .animation(.easeOut(duration: 0.2), value: library.notice)
    }
}

/// Compact one-row resume bar for the most recently played game.
private struct ResumeBar: View {
    let game: Game
    let play: (PlayRequest) -> Void

    @ObservedObject private var history = PlayHistory.shared
    @ObservedObject private var meta = LibraryMetadataStore.shared

    var body: some View {
        let states = history.saveStates(of: game)
        let _ = meta.coverVersion

        HStack(spacing: 12) {
            Group {
                if let cover = meta.coverImage(for: game) {
                    Image(uiImage: cover).resizable().scaledToFill()
                } else {
                    GameIcon(game: game, size: 48, radius: 11)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(game.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let e = history.entry(for: game) {
                    Text("최근 플레이 · \(e.lastPlayed.shortPlayedText)")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            if let newest = states.first {
                Button {
                    Haptics.tap(.light)
                    play(PlayRequest(game: game, loadSlot: newest.slot))
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 34, height: 34)
                        .background(Theme.raised, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("최근 저장 불러오기")
            }

            Button {
                Haptics.tap(.medium)
                play(PlayRequest(game: game))
            } label: {
                Text("이어하기")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .cleanSurface(radius: 16)
    }
}

/// Crisp, legible 2-column game card: clean artwork above, high-contrast title below.
private struct GameTile: View {
    let game: Game
    @ObservedObject private var meta = LibraryMetadataStore.shared
    @ObservedObject private var history = PlayHistory.shared

    var body: some View {
        let _ = meta.coverVersion
        let customCover = meta.coverImage(for: game)

        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                if let customCover {
                    Image(uiImage: customCover)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                } else {
                    Theme.surface
                    GameIcon(game: game, size: 68, radius: 15)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 0.6)
            }
            .overlay(alignment: .topTrailing) {
                if game.encrypted {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(Theme.danger, in: Circle())
                        .padding(8)
                } else if meta.isFavorite(game) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.led)
                        .padding(6)
                        .background(Theme.background.opacity(0.85), in: Circle())
                        .padding(8)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(game.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if let metaText {
                    Text(metaText)
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var metaText: String? {
        var parts: [String] = []
        if let e = history.entry(for: game), e.seconds > 60 {
            parts.append(e.seconds.playTimeText)
        }
        if let v = game.updateVersion { parts.append("업데이트 \(Game.versionString(v))") }
        if game.hasDLC { parts.append("DLC") }
        if parts.isEmpty, !game.isInstalledTitle { parts.append(game.fileType) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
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
                    GameIcon(game: game, size: 48, radius: 11)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(game.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if meta.isFavorite(game) {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(Theme.led)
                    }
                }
                HStack(spacing: 6) {
                    Text(game.fileType)
                    if let entry = history.entry(for: game), entry.seconds > 60 {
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
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .cleanSurface(radius: 14)
    }
}

struct GameIcon: View {
    let game: Game
    var size: CGFloat?
    var radius: CGFloat

    var body: some View {
        Group {
            if let img = game.icon {
                Image(uiImage: img).resizable().interpolation(.high).scaledToFill()
            } else {
                ZStack {
                    Theme.raised
                    Image(systemName: "gamecontroller")
                        .font(.system(size: (size ?? 48) * 0.4))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
