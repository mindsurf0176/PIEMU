import Foundation

struct CheatEntry: Identifiable, Hashable, Codable {
    let id: UUID
    let name: String
    let notes: String
    let codeLines: [String]
    var isEnabled: Bool
}

@MainActor
struct CheatManager {
    private static let enabledMarker = "*citra_enabled"
    private let textURL: URL
    private let sidecarURL: URL

    init(titleIDString: String, coreDirectory: URL? = nil) throws {
        guard titleIDString.utf8.count == 16, Self.isHex(titleIDString), UInt64(titleIDString, radix: 16) != 0 else {
            throw CheatError.invalidTitleID
        }
        let core = coreDirectory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Core", isDirectory: true)
        let stem = core.appendingPathComponent("cheats", isDirectory: true)
            .appendingPathComponent(titleIDString.uppercased())
        textURL = stem.appendingPathExtension("txt")
        sidecarURL = stem.appendingPathExtension("piemu-cheats.json")
    }

    func load() throws -> [CheatEntry] {
        if let sidecar = try readIfPresent(sidecarURL) {
            return try JSONDecoder().decode([CheatEntry].self, from: sidecar)
        }
        guard let text = try readIfPresent(textURL) else { return [] }
        return try Self.parse(text)
    }

    func save(_ entries: [CheatEntry]) throws {
        let validated = try entries.map { entry in
            try Self.makeEntry(name: entry.name, code: entry.codeLines.joined(separator: "\n"),
                               notes: entry.notes, isEnabled: entry.isEnabled, id: entry.id)
        }
        let sidecar = try JSONEncoder().encode(validated)
        let activeText = validated.filter(\.isEnabled).map { entry in
            let comments = entry.notes.split(whereSeparator: \.isNewline).map { "* " + $0 }
            return (["[\(entry.name)]", Self.enabledMarker] + comments + entry.codeLines)
                .joined(separator: "\n") + "\n\n"
        }.joined()

        try FileManager.default.createDirectory(at: textURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let previousSidecar = try readIfPresent(sidecarURL)
        try sidecar.write(to: sidecarURL, options: .atomic)
        do {
            try Data(activeText.utf8).write(to: textURL, options: .atomic)
        } catch {
            if let previousSidecar {
                try previousSidecar.write(to: sidecarURL, options: .atomic)
            } else {
                try FileManager.default.removeItem(at: sidecarURL)
            }
            throw error
        }
    }

    static func makeEntry(name: String, code: String, notes: String = "",
                          isEnabled: Bool = false, id: UUID = UUID()) throws -> CheatEntry {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.contains(where: { $0.isNewline || $0 == "\0" }) else {
            throw CheatError.invalidName
        }
        let lines = try code.split(whereSeparator: \.isNewline).compactMap { raw -> String? in
            let line = raw.trimmingCharacters(in: .whitespaces)
            return line.isEmpty ? nil : try normalizedCode(line)
        }
        guard !lines.isEmpty else { throw CheatError.invalidCode }
        return CheatEntry(id: id, name: name, notes: notes.replacingOccurrences(of: "\0", with: ""),
                          codeLines: lines, isEnabled: isEnabled)
    }

    static func parse(_ data: Data) throws -> [CheatEntry] {
        guard var text = String(data: data, encoding: .utf8) else { throw CheatError.invalidText }
        if text.first == "\u{FEFF}" { text.removeFirst() }
        var cheats: [CheatEntry] = []
        var name: String?
        var notes: [String] = []
        var codes: [String] = []
        var enabled = false

        func appendEntry() throws {
            guard let name else { return }
            cheats.append(try makeEntry(name: name, code: codes.joined(separator: "\n"),
                                        notes: notes.joined(separator: "\n"), isEnabled: enabled))
        }

        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.first == "[", line.last == "]", line.count >= 2 {
                try appendEntry()
                name = String(line.dropFirst().dropLast())
                notes.removeAll()
                codes.removeAll()
                enabled = false
            } else if line == enabledMarker, name != nil {
                enabled = true
            } else if let first = line.first, first == "*" || first == "#" || first == ";" {
                if name != nil { notes.append(line.dropFirst().trimmingCharacters(in: .whitespaces)) }
            } else if !line.isEmpty {
                guard name != nil else { throw CheatError.invalidText }
                codes.append(line)
            }
        }
        try appendEntry()
        return cheats
    }

    private func readIfPresent(_ url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    private static func normalizedCode(_ line: String) throws -> String {
        let words = line.split(whereSeparator: \.isWhitespace)
        guard words.count == 2, words.allSatisfy({ $0.utf8.count == 8 && isHex($0) }) else {
            throw CheatError.invalidCode
        }
        return words.joined(separator: " ").uppercased()
    }

    private static func isHex(_ value: some StringProtocol) -> Bool {
        value.utf8.allSatisfy { (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }
    }

    private enum CheatError: LocalizedError {
        case invalidTitleID, invalidName, invalidCode, invalidText

        var errorDescription: String? {
            switch self {
            case .invalidTitleID: return "이 게임은 치트 파일을 지원하지 않습니다."
            case .invalidName: return "치트 이름을 한 줄로 입력해 주세요."
            case .invalidCode: return "각 코드 줄에 8자리 16진수 두 개를 공백으로 구분해 입력해 주세요."
            case .invalidText: return "UTF-8로 저장된 Gateway 치트 파일을 선택해 주세요."
            }
        }
    }
}
