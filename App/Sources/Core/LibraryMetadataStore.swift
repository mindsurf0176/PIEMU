import Combine
import UIKit

enum LibrarySortOrder: String, CaseIterable, Identifiable {
    case recent, title, favoritesFirst

    var id: Self { self }

    var title: String {
        switch self {
        case .recent: return "최근 플레이순"
        case .title: return "제목순"
        case .favoritesFirst: return "즐겨찾기 우선"
        }
    }
}

enum LibraryViewMode: String, CaseIterable, Identifiable {
    case grid, list

    var id: Self { self }

    var title: String {
        switch self {
        case .grid: return "격자"
        case .list: return "목록"
        }
    }
}

@MainActor
final class LibraryMetadataStore: ObservableObject {
    static let shared = LibraryMetadataStore()

    @Published var sortOrder: LibrarySortOrder {
        didSet { defaults.set(sortOrder.rawValue, forKey: "librarySortOrder") }
    }
    @Published var viewMode: LibraryViewMode {
        didSet { defaults.set(viewMode.rawValue, forKey: "libraryViewMode") }
    }
    @Published private(set) var favorites: Set<String> {
        didSet { defaults.set(favorites.sorted(), forKey: "libraryFavorites") }
    }
    @Published private(set) var coverVersion = 0

    private let defaults: UserDefaults
    private let coversDirectory: URL

    init(defaults: UserDefaults = .standard, coreDirectory: URL? = nil) {
        self.defaults = defaults
        coversDirectory = (coreDirectory ?? EmulatorCore.shared.userDirectory)
            .appendingPathComponent("covers", isDirectory: true)
        sortOrder = LibrarySortOrder(rawValue: defaults.string(forKey: "librarySortOrder") ?? "") ?? .recent
        viewMode = LibraryViewMode(rawValue: defaults.string(forKey: "libraryViewMode") ?? "") ?? .grid
        favorites = Set(defaults.stringArray(forKey: "libraryFavorites") ?? [])
    }

    func isFavorite(_ game: Game) -> Bool { favorites.contains(game.historyKey) }

    func toggleFavorite(_ game: Game) {
        if isFavorite(game) {
            favorites.remove(game.historyKey)
        } else {
            favorites.insert(game.historyKey)
        }
    }

    func coverImage(for game: Game) -> UIImage? {
        UIImage(contentsOfFile: coverURL(for: game).path)
    }

    func setCover(_ image: UIImage, for game: Game) throws {
        let longestSide = max(image.size.width, image.size.height)
        guard longestSide.isFinite, longestSide > 0 else { throw CoverError.invalidImage }
        let scale = min(image.scale, 1024 / longestSide)
        let size = CGSize(width: max(1, (image.size.width * scale).rounded()),
                          height: max(1, (image.size.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.86) { context in
            let rect = CGRect(origin: .zero, size: size)
            context.cgContext.setFillColor(UIColor.black.cgColor)
            context.cgContext.fill(rect)
            image.draw(in: rect)
        }
        guard !data.isEmpty else { throw CoverError.invalidImage }
        try FileManager.default.createDirectory(at: coversDirectory, withIntermediateDirectories: true)
        try data.write(to: coverURL(for: game), options: .atomic)
        coverVersion += 1
    }

    func removeCover(for game: Game) throws {
        do {
            try FileManager.default.removeItem(at: coverURL(for: game))
            coverVersion += 1
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return
        }
    }

    func sortedGames(_ games: [Game], history: PlayHistory) -> [Game] {
        games.sorted { lhs, rhs in
            if sortOrder == .favoritesFirst, isFavorite(lhs) != isFavorite(rhs) {
                return isFavorite(lhs)
            }
            if sortOrder != .title {
                let lhsDate = history.entry(for: lhs)?.lastPlayed ?? .distantPast
                let rhsDate = history.entry(for: rhs)?.lastPlayed ?? .distantPast
                if lhsDate != rhsDate { return lhsDate > rhsDate }
            }
            let order = lhs.title.localizedStandardCompare(rhs.title)
            return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
        }
    }

    private func coverURL(for game: Game) -> URL {
        coversDirectory.appendingPathComponent(game.historyKey).appendingPathExtension("jpg")
    }

    private enum CoverError: LocalizedError {
        case invalidImage
        var errorDescription: String? { "표지로 사용할 수 없는 이미지입니다." }
    }
}
