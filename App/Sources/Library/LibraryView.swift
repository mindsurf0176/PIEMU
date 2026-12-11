import SwiftUI
import UniformTypeIdentifiers

/// What to open: a game, optionally restoring one of its save states right after it boots.
struct PlayRequest: Identifiable {
    let game: Game
    var loadSlot: Int? = nil
    var id: String { game.id + "#\(loadSlot ?? 0)" }
}

/// App root: clean single-screen library architecture with instant sheets for settings/tools.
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
        .tint(Theme.ink)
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
                            Button("닫기") { showBackup = false }
                        }
                    }
            }
        }
        .fullScreenCover(item: $playing, onDismiss: { library.refresh() }) { req in
            if req.game.system == .n3ds {
                EmulationScreen(game: req.game, loadSlot: req.loadSlot)
            } else {
                HandheldEmulationScreen(game: req.game, loadSlot: req.loadSlot)
            }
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
    @State private var showSearch = false
    @State private var search = ""
    @State private var favoritesOnly = false
    @State private var selectedSystem: GameSystem?

    private var presentSystems: [GameSystem] {
        GameSystem.allCases.filter { system in library.games.contains { $0.system == system } }
    }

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
        if let selectedSystem { list = list.filter { $0.system == selectedSystem } }
        if !search.isEmpty {
            list = list.filter { $0.title.localizedCaseInsensitiveContains(search) }
        }
        return meta.sortedGames(list, history: history)
    }

    private var recentGame: Game? {
        guard search.isEmpty, !favoritesOnly else { return nil }
        return history.mostRecent(in: library.games.filter { selectedSystem == nil || $0.system == selectedSystem })
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                header

                if library.games.isEmpty && !library.isScanning {
                    emptyState
                } else {
                    if showSearch {
                        searchField
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    if let recent = recentGame {
                        VStack(alignment: .leading, spacing: 10) {
                            PIEMUSectionHeader(title: "이어하기")
                            ContinueCard(game: recent, play: play)
                                .contextMenu { menu(for: recent) }
                        }
                    }

                    if presentSystems.count > 1 || hasFavorites { systemFilters }
                    shelfControls

                    if displayedGames.isEmpty {
                        VStack(spacing: 6) {
                            Text("검색 결과가 없습니다")
                                .font(.subheadline.weight(.semibold))
                            Text("다른 제목으로 다시 검색해 보세요.")
                                .font(.caption)
                                .foregroundStyle(Theme.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 52)
                    } else if meta.viewMode == .list {
                        unifiedListView
                    } else {
                        LazyVGrid(columns: gridColumns, spacing: 18) {
                            ForEach(displayedGames) { game in
                                Button {
                                    Haptics.tap(.light)
                                    play(PlayRequest(game: game))
                                } label: {
                                    CartridgeSleeveTile(game: game)
                                }
                                .buttonStyle(TactileCardButtonStyle(pressedScale: 0.97))
                                .contextMenu { menu(for: game) }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .pageBackground()
        .refreshable { library.refresh() }
        .onChange(of: presentSystems) { systems in
            if let selectedSystem, !systems.contains(selectedSystem) { self.selectedSystem = nil }
        }
        .onChange(of: hasFavorites) { if !$0 { favoritesOnly = false } }
        .toolbar(.hidden, for: .navigationBar)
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

    // MARK: - Editorial Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(spacing: 9) {
                PIEMULogoMark(size: 24, color: Theme.ink)
                Text("PIEMU")
                    .font(.system(size: 24, weight: .bold))
                    .tracking(-0.6)
                if !library.games.isEmpty {
                    Text("\(library.games.count)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Theme.raised, in: Capsule())
                }
            }

            Spacer(minLength: 0)

            if !library.games.isEmpty {
                Button {
                    Haptics.tap(.light)
                    withAnimation(.easeOut(duration: 0.18)) {
                        showSearch.toggle()
                        if !showSearch { search = "" }
                    }
                } label: {
                    Image(systemName: showSearch ? "xmark" : "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 38, height: 38)
                        .background(Theme.surface, in: Circle())
                        .overlay { Circle().strokeBorder(Theme.hairline, lineWidth: 0.6) }
                }
                .buttonStyle(TactileCardButtonStyle(pressedScale: 0.92))
                .accessibilityLabel("검색")
            }

            Button {
                Haptics.tap(.light)
                openSettings()
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 38, height: 38)
                    .background(Theme.surface, in: Circle())
                    .overlay { Circle().strokeBorder(Theme.hairline, lineWidth: 0.6) }
            }
            .buttonStyle(TactileCardButtonStyle(pressedScale: 0.92))
            .accessibilityLabel("설정")

            Button {
                Haptics.tap(.medium)
                requestImport()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.onInk)
                    .frame(width: 38, height: 38)
                    .background(Theme.ink, in: Circle())
            }
            .buttonStyle(TactileCardButtonStyle(pressedScale: 0.92))
            .accessibilityLabel("게임 추가")
        }
        .padding(.top, 4)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.secondaryText)
            TextField("게임 제목 검색", text: $search)
                .font(.subheadline)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
        .cleanSurface(radius: 13)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 14) {
                PIEMULogoMark(size: 36, color: Theme.ink)
                    .frame(width: 64, height: 64)
                    .cleanSurface(radius: 18)

                VStack(alignment: .leading, spacing: 6) {
                    Text("게임을 불러오세요")
                        .font(.system(size: 26, weight: .bold))
                        .tracking(-0.5)
                    Text("보유한 복호화 게임 파일을 추가하면\n바로 듀얼 스크린 플레이를 시작할 수 있습니다.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                        .lineSpacing(3)
                }

                HStack(spacing: 6) {
                    ForEach([".3ds", ".nds", ".gba", ".gbc", ".gb", ".zip"], id: \.self) { ext in
                        Text(ext)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.secondaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Theme.raised, in: Capsule())
                    }
                }

                Button {
                    Haptics.tap(.medium)
                    requestImport()
                } label: {
                    Label("파일에서 게임 추가", systemImage: "plus")
                }
                .buttonStyle(PrimaryButtonStyle(height: 52))
                .padding(.top, 4)
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cleanSurface(radius: 22)

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    IconTile(systemName: "folder", size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("파일 앱 자동 인식")
                            .font(.subheadline.weight(.semibold))
                        Text("나의 iPhone › PIEMU › Games 폴더에 넣어도 표시됩니다")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)

                Divider().overlay(Theme.separator).padding(.leading, 60)

                HStack(spacing: 0) {
                    Button {
                        Haptics.tap(.light)
                        openMultiplayer()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "wifi").font(.subheadline.weight(.medium))
                            Text("멀티플레이").font(.subheadline.weight(.medium))
                        }
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Divider().overlay(Theme.separator).frame(height: 24)

                    Button {
                        Haptics.tap(.light)
                        openBackup()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "archivebox").font(.subheadline.weight(.medium))
                            Text("세이브 백업").font(.subheadline.weight(.medium))
                        }
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .cleanSurface(radius: 18)
        }
        .padding(.top, 12)
    }

    // MARK: - Shelf Controls & Unified List

    private var systemFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                PIEMUFilterChip(title: "전체", isSelected: selectedSystem == nil && !favoritesOnly) { selectedSystem = nil; favoritesOnly = false }
                if hasFavorites {
                    PIEMUFilterChip(title: "즐겨찾기", isSelected: favoritesOnly) { favoritesOnly.toggle() }
                }
                ForEach(presentSystems) { system in
                    PIEMUFilterChip(title: system.displayName, isSelected: selectedSystem == system) { selectedSystem = system }
                }
            }
        }
    }

    private var shelfControls: some View {
        HStack(spacing: 8) {
            PIEMUSectionHeader(title: "보관함", trailing: "\(displayedGames.count)개")

            Spacer(minLength: 0)

            Menu {
                Picker("정렬", selection: $meta.sortOrder) {
                    ForEach(LibrarySortOrder.allCases) { order in
                        Text(order.title).tag(order)
                    }
                }
                Divider()
                Button { openMultiplayer() } label: { Label("멀티플레이", systemImage: "wifi") }
                Button { openBackup() } label: { Label("세이브 백업", systemImage: "archivebox") }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: 34, height: 34)
                    .background(Theme.surface, in: Circle())
                    .overlay { Circle().strokeBorder(Theme.hairline, lineWidth: 0.6) }
            }
            .accessibilityLabel("정렬 및 도구")

            Button {
                Haptics.select()
                withAnimation(.easeOut(duration: 0.16)) {
                    meta.viewMode = meta.viewMode == .grid ? .list : .grid
                }
            } label: {
                Image(systemName: meta.viewMode == .grid ? "list.bullet" : "square.grid.2x2")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: 34, height: 34)
                    .background(Theme.surface, in: Circle())
                    .overlay { Circle().strokeBorder(Theme.hairline, lineWidth: 0.6) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("보기 전환")
        }
    }

    private var unifiedListView: some View {
        VStack(spacing: 0) {
            ForEach(Array(displayedGames.enumerated()), id: \.element.id) { index, game in
                Button {
                    Haptics.tap(.light)
                    play(PlayRequest(game: game))
                } label: {
                    GameListRow(game: game)
                }
                .buttonStyle(.plain)
                .contextMenu { menu(for: game) }

                if index < displayedGames.count - 1 {
                    Divider().overlay(Theme.separator).padding(.leading, 72)
                }
            }
        }
        .cleanSurface(radius: 18)
    }

    // MARK: - Context Menu & Banners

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
            Button { try? meta.removeCover(for: game) } label: {
                Label("기본 아이콘으로 복원", systemImage: "arrow.uturn.backward")
            }
        }
        if game.system == .n3ds && game.supportsSaveStates {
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
        Text(game.system == .n3ds ? game.titleIDString : game.system.fullName)
        if let v = game.updateVersion { Text("업데이트 \(Game.versionString(v))") }
        if game.hasDLC { Text("DLC 설치됨") }
        if !game.isInstalledTitle {
            Button("삭제", role: .destructive) { library.delete(game) }
        }
    }

    private var banners: some View {
        VStack(spacing: 8) {
            if let p = library.installProgress {
                VStack(alignment: .leading, spacing: 6) {
                    Text("설치 중 · \(library.installingName ?? "CIA")")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    ProgressView(value: p).tint(Theme.ink)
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

/// Editorial Continue card with last-scene thumbnail or icon, clean metadata, and monochrome play orb.
private struct ContinueCard: View {
    let game: Game
    let play: (PlayRequest) -> Void

    @ObservedObject private var history = PlayHistory.shared
    @ObservedObject private var meta = LibraryMetadataStore.shared

    var body: some View {
        let states = history.saveStates(of: game)
        let _ = meta.coverVersion
        let _ = history.pictureVersion
        let sceneImg = UIImage(contentsOfFile: PlayHistory.lastSceneURL(game.historyKey).path)

        HStack(spacing: 14) {
            Group {
                if let sceneImg {
                    Image(uiImage: sceneImg).resizable().scaledToFill()
                } else if let cover = meta.coverImage(for: game) {
                    Image(uiImage: cover).resizable().scaledToFill()
                } else {
                    GameIcon(game: game, size: 54, radius: 12)
                }
            }
            .frame(width: sceneImg != nil ? 76 : 54, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 0.6)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(game.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                if let e = history.entry(for: game) {
                    let duration = e.seconds > 60 ? " · \(e.seconds.playTimeText)" : ""
                    Text("\(e.lastPlayed.shortPlayedText)\(duration)")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .monospacedDigit()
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
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 36, height: 36)
                        .background(Theme.raised, in: Circle())
                }
                .buttonStyle(TactileCardButtonStyle(pressedScale: 0.92))
                .accessibilityLabel("최근 저장 불러오기")
            }

            Button {
                Haptics.tap(.medium)
                play(PlayRequest(game: game))
            } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.onInk)
                    .frame(width: 38, height: 38)
                    .background(Theme.ink, in: Circle())
            }
            .buttonStyle(TactileCardButtonStyle(pressedScale: 0.92))
            .accessibilityLabel("이어하기")
        }
        .padding(12)
        .cleanSurface(radius: 18)
    }
}

/// Minimal cartridge sleeve grid tile: refined matte frame + crisp centered icon (or full-bleed cover).
private struct CartridgeSleeveTile: View {
    let game: Game
    @ObservedObject private var meta = LibraryMetadataStore.shared
    @ObservedObject private var history = PlayHistory.shared

    var body: some View {
        let _ = meta.coverVersion
        let customCover = meta.coverImage(for: game)

        VStack(alignment: .leading, spacing: 9) {
            ZStack {
                if let customCover {
                    Image(uiImage: customCover)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                } else if game.icon != nil {
                    Theme.surface
                    GameIcon(game: game, size: 64, radius: 14)
                        .padding(8)
                        .background(Theme.raised.opacity(0.65), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                } else {
                    CartridgeMonogramArtwork(game: game)
                }
            }
            .aspectRatio(0.95, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 0.6)
            }
            .overlay(alignment: .bottomLeading) {
                Text(game.system.displayName)
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(Theme.background.opacity(0.94), in: Capsule())
                    .padding(8)
            }
            .overlay(alignment: .topTrailing) {
                if game.encrypted {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(Theme.danger, in: Circle())
                        .padding(9)
                } else if meta.isFavorite(game) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Theme.led)
                        .padding(6)
                        .background(Theme.background.opacity(0.88), in: Circle())
                        .padding(9)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(game.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if let metaText {
                    Text(metaText)
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .monospacedDigit()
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
                    GameIcon(game: game, size: 46, radius: 11)
                }
            }
            .frame(width: 46, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(game.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if meta.isFavorite(game) {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(Theme.led)
                    }
                }
                HStack(spacing: 6) {
                    Text(game.system.displayName)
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
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.tertiaryText)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

struct GameIcon: View {
    let game: Game
    var size: CGFloat?
    var radius: CGFloat

    var body: some View {
        Group {
            if let img = game.icon {
                Image(uiImage: img).resizable().interpolation(game.system == .nds ? .none : .high).scaledToFill()
            } else {
                CartridgeMonogramBadge(game: game, size: size ?? 48)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Minimal Braun/Analogue-inspired cartridge label for ROMs without embedded icons (GBA/GBC/GB).
private struct CartridgeMonogramArtwork: View {
    let game: Game

    private var accentColor: Color {
        CartridgePalette.color(for: game)
    }

    private var monogram: String {
        let letters = game.title
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        if letters.count >= 2, let a = letters[0].first, let b = letters[1].first {
            return String([a, b]).uppercased()
        }
        return String(game.title.prefix(2)).uppercased()
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.surface
            // Subtle architectural grip lines at top of cartridge sleeve
            VStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule().fill(Theme.hairline).frame(height: 1.5)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            VStack(alignment: .leading, spacing: 6) {
                Spacer()
                Text(monogram)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .tracking(-1)
                    .foregroundStyle(accentColor)
                if !game.publisher.isEmpty && game.publisher.count <= 8 {
                    Text(game.publisher)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.tertiaryText)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 10)
            .padding(.bottom, 16)
        }
    }
}

private struct CartridgeMonogramBadge: View {
    let game: Game
    let size: CGFloat

    var body: some View {
        let accent = CartridgePalette.color(for: game)
        ZStack {
            accent.opacity(0.14)
            Text(String(game.title.prefix(2)).uppercased())
                .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                .foregroundStyle(accent)
        }
    }
}

private enum CartridgePalette {
    private static let swatches: [UInt32] = [
        0x3B82F6, // cobalt
        0x10B981, // emerald
        0xF59E0B, // amber
        0xEF4444, // crimson
        0x8B5CF6, // slate violet
        0x06B6D4, // cyan
    ]

    static func color(for game: Game) -> Color {
        var hash: UInt64 = 1469598103934665603
        for byte in game.title.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        let hex = swatches[Int(hash % UInt64(swatches.count))]
        return Color(UIColor(hex: hex))
    }
}
