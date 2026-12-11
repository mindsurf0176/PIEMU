import AzaharCore
import Combine
import Compression
import Foundation

@MainActor
final class SaveBackupManager: ObservableObject {
    static let shared = SaveBackupManager()

    @Published private(set) var iCloudAvailable = false
    @Published private(set) var cloudBackups: [URL] = []
    @Published private(set) var isBusy = false

    private let coreDirectory: URL

    init(coreDirectory: URL? = nil) {
        self.coreDirectory = coreDirectory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Core", isDirectory: true)
    }

    func exportBackupArchive() async throws -> URL {
        guard !az_is_running() else { throw SaveBackupError.emulationRunning }
        let core = coreDirectory
        return try await run { try SaveBackupZIP.export(core: core) }
    }

    func importBackupArchive(from url: URL) async throws -> Int {
        guard !az_is_running() else { throw SaveBackupError.emulationRunning }
        let core = coreDirectory
        return try await run {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            var coordinationError: NSError?
            var result: Result<Int, Error>?
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { file in
                result = Result { try SaveBackupZIP.restore(from: file, core: core) }
            }
            if let coordinationError { throw coordinationError }
            guard let result else { throw SaveBackupError.invalidArchive }
            return try result.get()
        }
    }

    func refreshCloudBackups() async throws {
        do {
            let backups = try await run {
                try Self.cloudDirectory().map(Self.listBackups(in:))
            }
            iCloudAvailable = backups != nil
            cloudBackups = backups ?? []
        } catch {
            cloudBackups = []
            throw error
        }
    }

    func saveToICloud() async throws {
        guard !az_is_running() else { throw SaveBackupError.emulationRunning }
        let core = coreDirectory
        do {
            cloudBackups = try await run {
                guard let directory = Self.cloudDirectory() else { throw SaveBackupError.cloudUnavailable }
                let archive = try SaveBackupZIP.export(core: core)
                defer { try? FileManager.default.removeItem(at: archive.deletingLastPathComponent()) }
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let destination = directory.appendingPathComponent(archive.lastPathComponent)
                // Moving into the ubiquity container queues the upload through iCloud Drive.
                try FileManager.default.setUbiquitous(true, itemAt: archive, destinationURL: destination)
                return try Self.listBackups(in: directory)
            }
            iCloudAvailable = true
        } catch SaveBackupError.cloudUnavailable {
            iCloudAvailable = false
            cloudBackups = []
            throw SaveBackupError.cloudUnavailable
        }
    }

    private func run<Value: Sendable>(_ operation: @escaping @Sendable () throws -> Value) async throws -> Value {
        guard !isBusy else { throw SaveBackupError.busy }
        isBusy = true
        defer { isBusy = false }
        return try await Task.detached(priority: .userInitiated, operation: operation).value
    }

    private nonisolated static func cloudDirectory() -> URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: nil)?
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent("Backups", isDirectory: true)
    }

    private nonisolated static func listBackups(in directory: URL) throws -> [URL] {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey])
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
        let archives = try files.compactMap { file -> URL? in
            guard try file.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == false else { return nil }
            let name = file.lastPathComponent
            // An undownloaded iCloud item can appear as .<filename>.icloud in a directory listing.
            let archive = name.hasPrefix(".") && file.pathExtension == "icloud"
                ? directory.appendingPathComponent(String(name.dropFirst().dropLast(".icloud".count)))
                : file
            return archive.pathExtension.lowercased() == "zip" ? archive : nil
        }
        return Set(archives).sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}

enum SaveBackupError: LocalizedError {
    case invalidArchive, unsafePath, tooLarge, unsupportedCompression, cloudUnavailable, busy, nothingToBackUp, emulationRunning
    case restoreRollbackFailed(URL)

    var errorDescription: String? {
        switch self {
        case .invalidArchive: return "세이브 ZIP 파일이 손상되었거나 올바른 백업 형식이 아닙니다."
        case .unsafePath: return "백업에 안전하게 복원할 수 없는 파일 경로가 포함되어 있습니다."
        case .tooLarge: return "표준 ZIP 크기 또는 파일 수 한도를 초과했습니다."
        case .unsupportedCompression: return "저장 또는 Deflate 방식으로 압축한 ZIP 파일을 선택해 주세요."
        case .cloudUnavailable: return "iCloud Drive를 사용할 수 없습니다. 파일 앱에서 ZIP을 내보내거나 복원할 수 있습니다."
        case .busy: return "백업 또는 복원이 진행 중입니다."
        case .nothingToBackUp: return "아직 백업할 게임 저장 데이터가 없습니다."
        case .emulationRunning: return "게임을 실행하는 동안에는 백업하거나 복원할 수 없습니다. 게임을 종료한 뒤 다시 시도해 주세요."
        case .restoreRollbackFailed(let location):
            return "복원을 마치지 못했습니다. 기존 데이터가 파일 앱의 Core/\(location.lastPathComponent) 폴더에 남아 있습니다."
        }
    }
}

/// Standard single-disk ZIP. Exports stored files and imports stored or raw Deflate files.
/// Files are mapped or streamed so a library-sized archive does not need to fit in memory.
enum SaveBackupZIP {
    private static let roots = ["sdmc", "saves", "states", "cheats", "covers"]
    private static let properties: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]

    static func export(core: URL) throws -> URL {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: false)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let destination = work.appendingPathComponent("PIEMU-Backup-\(formatter.string(from: Date())).zip")
        do {
            try create(from: core, at: destination)
            return destination
        } catch {
            try? fm.removeItem(at: work)
            throw error
        }
    }

    static func create(from core: URL, at archive: URL) throws {
        let fm = FileManager.default
        try Data().write(to: archive, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: archive)
        defer { try? output.close() }
        var central = Data()
        var count = 0

        func add(path: String, contents: Data) throws {
            _ = try safePath(path, directory: path.hasSuffix("/"))
            let name = Data(path.utf8)
            guard name.count <= Int(UInt16.max), contents.count < Int(UInt32.max),
                  count < Int(UInt16.max) - 1 else { throw SaveBackupError.tooLarge }
            let offset = try output.offset()
            let footerSpace = central.count + 46 + name.count + 22
            guard offset + UInt64(30 + name.count + contents.count + footerSpace) < UInt64(UInt32.max) else {
                throw SaveBackupError.tooLarge
            }
            var crc = CRC32()
            contents.withUnsafeBytes { crc.update($0) }
            let size = contents.count
            let checksum = Int(crc.value)
            let directory = path.hasSuffix("/")

            var local = Data()
            local.appendZIP32(0x04034B50)
            local.appendZIP16([20, 0x800, 0, 0, 0x21])
            local.appendZIP32(checksum)
            local.appendZIP32(size)
            local.appendZIP32(size)
            local.appendZIP16([name.count, 0])
            local.append(name)
            try output.write(contentsOf: local)
            try output.write(contentsOf: contents)

            central.appendZIP32(0x02014B50)
            central.appendZIP16([0x314, 20, 0x800, 0, 0, 0x21])
            central.appendZIP32(checksum)
            central.appendZIP32(size)
            central.appendZIP32(size)
            central.appendZIP16([name.count, 0, 0, 0, 0])
            central.appendZIP32(directory ? 0x41ED0010 : 0x81A40000)
            central.appendZIP32(Int(offset))
            central.append(name)
            count += 1
        }

        if let values = try? core.resourceValues(forKeys: properties),
           values.isDirectory != true || values.isSymbolicLink == true { throw SaveBackupError.unsafePath }

        func addChildren(in directory: URL, prefix: String) throws {
            for url in try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(properties)) {
                let values = try url.resourceValues(forKeys: properties)
                let path = prefix + url.lastPathComponent
                guard values.isSymbolicLink != true else { throw SaveBackupError.unsafePath }
                if values.isDirectory == true {
                    try add(path: path + "/", contents: Data())
                    try addChildren(in: url, prefix: path + "/")
                } else if values.isRegularFile == true {
                    try add(path: path, contents: Data(contentsOf: url, options: .alwaysMapped))
                } else {
                    throw SaveBackupError.unsafePath
                }
            }
        }

        for root in roots {
            let directory = core.appendingPathComponent(root, isDirectory: true)
            let values: URLResourceValues
            do {
                values = try directory.resourceValues(forKeys: properties)
            } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
                continue
            }
            guard values.isDirectory == true, values.isSymbolicLink != true else { throw SaveBackupError.unsafePath }
            try add(path: root + "/", contents: Data())
            try addChildren(in: directory, prefix: root + "/")
        }
        guard count > 0 else { throw SaveBackupError.nothingToBackUp }

        let offset = try output.offset()
        var footer = Data()
        footer.appendZIP32(0x06054B50)
        footer.appendZIP16([0, 0, count, count])
        footer.appendZIP32(central.count)
        footer.appendZIP32(Int(offset))
        footer.appendZIP16([0])
        try output.write(contentsOf: central)
        try output.write(contentsOf: footer)
        try output.close()
    }

    static func restore(from archive: URL, core: URL) throws -> Int {
        let data = try Data(contentsOf: archive, options: .alwaysMapped)
        let entries = try readDirectory(data)
        let fm = FileManager.default
        try fm.createDirectory(at: core, withIntermediateDirectories: true)
        let coreValues = try core.resourceValues(forKeys: properties)
        guard coreValues.isDirectory == true, coreValues.isSymbolicLink != true else { throw SaveBackupError.unsafePath }
        // Validate content in a staging directory before moving any live saves.
        let work = core.appendingPathComponent("Restore-\(UUID().uuidString)", isDirectory: true)
        let incoming = work.appendingPathComponent("Incoming", isDirectory: true)
        let previous = work.appendingPathComponent("Previous", isDirectory: true)
        try fm.createDirectory(at: incoming, withIntermediateDirectories: true)
        var keepRecovery = false
        defer { if !keepRecovery { try? fm.removeItem(at: work) } }
        try fm.createDirectory(at: previous, withIntermediateDirectories: false)

        for entry in entries {
            let target = entry.parts.reduce(incoming) { $0.appendingPathComponent($1) }
            if entry.directory {
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
            } else {
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data().write(to: target, options: .withoutOverwriting)
                let output = try FileHandle(forWritingTo: target)
                defer { try? output.close() }
                try extract(entry, from: data, to: output)
                try output.close()
            }
        }

        var moved: [String] = []
        var installed: [String] = []
        do {
            for root in roots where entries.contains(where: { $0.parts.first == root }) {
                let target = core.appendingPathComponent(root, isDirectory: true)
                do {
                    let values = try target.resourceValues(forKeys: properties)
                    guard values.isDirectory == true, values.isSymbolicLink != true else { throw SaveBackupError.unsafePath }
                    try fm.moveItem(at: target, to: previous.appendingPathComponent(root))
                    moved.append(root)
                } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
                    // No existing directory to put aside.
                }
                try fm.moveItem(at: incoming.appendingPathComponent(root), to: target)
                installed.append(root)
            }
        } catch {
            do {
                for root in installed.reversed() {
                    try fm.moveItem(at: core.appendingPathComponent(root), to: incoming.appendingPathComponent(root))
                }
                for root in moved.reversed() {
                    try fm.moveItem(at: previous.appendingPathComponent(root), to: core.appendingPathComponent(root))
                }
            } catch {
                keepRecovery = true
                throw SaveBackupError.restoreRollbackFailed(work)
            }
            throw error
        }
        return entries.filter { !$0.directory }.count
    }

    /// Extracts supported ROM files (e.g. .gba, .gbc, .gb, .nds, .3ds) from a standard ZIP archive
    /// into `directory`, ignoring hidden/macOS metadata entries and validating CRC32.
    static func extractROMs(from archive: URL, into directory: URL, allowedExtensions: Set<String>) throws -> [URL] {
        let data = try Data(contentsOf: archive, options: .alwaysMapped)
        guard data.count >= 22, data.count < Int(UInt32.max) else { throw SaveBackupError.invalidArchive }
        guard let end = stride(from: data.count - 22, through: max(0, data.count - 65557), by: -1)
            .first(where: { data.zip32($0) == 0x06054B50 && $0 + 22 + data.zip16($0 + 20) == data.count })
        else { throw SaveBackupError.invalidArchive }
        let count = data.zip16(end + 10)
        let start = data.zip32(end + 16)
        guard data.zip16(end + 4) == 0, data.zip16(end + 6) == 0,
              data.zip16(end + 8) == count, count > 0, count < Int(UInt16.max),
              start + data.zip32(end + 12) == end else { throw SaveBackupError.invalidArchive }

        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        var extracted: [URL] = []
        var cursor = start
        for _ in 0..<count {
            guard cursor + 46 <= end, data.zip32(cursor) == 0x02014B50 else { throw SaveBackupError.invalidArchive }
            let method = data.zip16(cursor + 10)
            let crc = UInt32(data.zip32(cursor + 16))
            let packed = data.zip32(cursor + 20)
            let size = data.zip32(cursor + 24)
            let nameEnd = cursor + 46 + data.zip16(cursor + 28)
            let next = nameEnd + data.zip16(cursor + 30) + data.zip16(cursor + 32)
            let offset = data.zip32(cursor + 42)
            guard next <= end, offset + 30 <= start, data.zip32(offset) == 0x04034B50 else {
                throw SaveBackupError.invalidArchive
            }
            let nameData = data[(cursor + 46)..<nameEnd]
            let localNameEnd = offset + 30 + data.zip16(offset + 26)
            let payload = localNameEnd + data.zip16(offset + 28)
            cursor = next

            guard payload + packed <= start,
                  let rawPath = String(data: nameData, encoding: .utf8) ?? String(data: nameData, encoding: .isoLatin1),
                  !rawPath.hasSuffix("/"), !rawPath.contains("__MACOSX/") else { continue }
            let fileName = URL(fileURLWithPath: rawPath).lastPathComponent
            guard !fileName.isEmpty, !fileName.hasPrefix("."), !fileName.contains("/"), !fileName.contains("\\") else { continue }
            let ext = URL(fileURLWithPath: fileName).pathExtension.lowercased()
            guard allowedExtensions.contains(ext), method == 0 || method == 8 else { continue }

            let entry = Entry(parts: [fileName], directory: false, payload: payload..<(payload + packed),
                              method: method, size: size, crc: crc)
            let dest = directory.appendingPathComponent(fileName)
            let temp = directory.appendingPathComponent(".\(UUID().uuidString).tmp")
            do {
                try Data().write(to: temp, options: .withoutOverwriting)
                let output = try FileHandle(forWritingTo: temp)
                defer { try? output.close() }
                try extract(entry, from: data, to: output)
                try output.close()
                if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
                try fm.moveItem(at: temp, to: dest)
                extracted.append(dest)
            } catch {
                try? fm.removeItem(at: temp)
                throw error
            }
        }
        return extracted
    }

    private struct Entry {
        let parts: [String]
        let directory: Bool
        let payload: Range<Int>
        let method: Int
        let size: Int
        let crc: UInt32
    }

    private static func readDirectory(_ data: Data) throws -> [Entry] {
        guard data.count >= 22 else { throw SaveBackupError.invalidArchive }
        guard data.count < Int(UInt32.max) else { throw SaveBackupError.tooLarge }
        guard let end = stride(from: data.count - 22, through: max(0, data.count - 65557), by: -1)
            .first(where: { data.zip32($0) == 0x06054B50 && $0 + 22 + data.zip16($0 + 20) == data.count })
        else { throw SaveBackupError.invalidArchive }
        let count = data.zip16(end + 10)
        let start = data.zip32(end + 16)
        guard data.zip16(end + 4) == 0, data.zip16(end + 6) == 0,
              data.zip16(end + 8) == count, count > 0, count < Int(UInt16.max),
              start + data.zip32(end + 12) == end else { throw SaveBackupError.invalidArchive }
        var entries: [Entry] = []
        var names: Set<String> = []
        var expandedSize = 0
        var cursor = start
        for _ in 0..<count {
            guard cursor + 46 <= end, data.zip32(cursor) == 0x02014B50 else { throw SaveBackupError.invalidArchive }
            let flags = data.zip16(cursor + 8)
            let method = data.zip16(cursor + 10)
            let crc = UInt32(data.zip32(cursor + 16))
            let packed = data.zip32(cursor + 20)
            let size = data.zip32(cursor + 24)
            let nameEnd = cursor + 46 + data.zip16(cursor + 28)
            let next = nameEnd + data.zip16(cursor + 30) + data.zip16(cursor + 32)
            let offset = data.zip32(cursor + 42)
            let attributes = data.zip32(cursor + 38)
            guard flags & ~0x80E == 0, next <= end, data.zip16(cursor + 34) == 0,
                  offset + 30 <= start, data.zip32(offset) == 0x04034B50,
                  flags == data.zip16(offset + 6), method == data.zip16(offset + 8) else {
                throw SaveBackupError.invalidArchive
            }
            guard method == 0 || method == 8 else { throw SaveBackupError.unsupportedCompression }
            guard method != 0 || packed == size else { throw SaveBackupError.invalidArchive }
            let name = data[(cursor + 46)..<nameEnd]
            let localNameEnd = offset + 30 + data.zip16(offset + 26)
            let payload = localNameEnd + data.zip16(offset + 28)
            guard payload + packed <= start, name.elementsEqual(data[(offset + 30)..<localNameEnd]),
                  let path = String(data: name, encoding: .utf8) else { throw SaveBackupError.invalidArchive }
            let directory = path.hasSuffix("/")
            let unixType = (attributes >> 16) & 0xF000
            guard unixType == 0 || unixType == (directory ? 0x4000 : 0x8000) else { throw SaveBackupError.unsafePath }
            guard !directory || (size == 0 && crc == 0) else { throw SaveBackupError.invalidArchive }
            let parts = try safePath(path, directory: directory)
            let key = parts.joined(separator: "/").precomposedStringWithCanonicalMapping.lowercased()
            guard names.insert(key).inserted else { throw SaveBackupError.unsafePath }
            expandedSize += size
            guard expandedSize < Int(UInt32.max) else { throw SaveBackupError.tooLarge }
            entries.append(Entry(parts: parts, directory: directory, payload: payload..<(payload + packed),
                                 method: method, size: size, crc: crc))
            cursor = next
        }
        guard cursor == end else { throw SaveBackupError.invalidArchive }
        return entries
    }

    private static func safePath(_ path: String, directory: Bool) throws -> [String] {
        let name = directory ? String(path.dropLast()) : path
        let parts = name.components(separatedBy: "/")
        guard !path.contains("\\"), !path.contains("\0"),
              let root = parts.first, roots.contains(root), directory || parts.count > 1,
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { throw SaveBackupError.unsafePath }
        return parts
    }

    private static func extract(_ entry: Entry, from data: Data, to file: FileHandle) throws {
        var crc = CRC32()
        var size = 0
        func write(_ bytes: UnsafeRawBufferPointer) throws {
            size += bytes.count
            guard size <= entry.size else { throw SaveBackupError.invalidArchive }
            guard let base = bytes.baseAddress, !bytes.isEmpty else { return }
            crc.update(bytes)
            // The file write is synchronous and the buffer stays alive for the call.
            try file.write(contentsOf: Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: base),
                                            count: bytes.count, deallocator: .none))
        }
        try data.withUnsafeBytes { buffer in
            let source = UnsafeRawBufferPointer(rebasing: buffer[entry.payload])
            if entry.method == 0 {
                try write(source)
            } else {
                try inflate(source, write: write)
            }
        }
        guard size == entry.size, crc.value == entry.crc else { throw SaveBackupError.invalidArchive }
    }

    private static func inflate(_ input: UnsafeRawBufferPointer,
                                write: (UnsafeRawBufferPointer) throws -> Void) throws {
        guard let source = input.bindMemory(to: UInt8.self).baseAddress, !input.isEmpty else {
            throw SaveBackupError.invalidArchive
        }
        let capacity = 64 * 1024
        let output = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
        defer { output.deallocate() }
        var stream = compression_stream(dst_ptr: output, dst_size: capacity,
                                        src_ptr: source, src_size: input.count, state: nil)
        guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK
        else { throw SaveBackupError.invalidArchive }
        defer { compression_stream_destroy(&stream) }
        stream.src_ptr = source
        stream.src_size = input.count
        while true {
            let remaining = stream.src_size
            stream.dst_ptr = output
            stream.dst_size = capacity
            let status = compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
            let written = capacity - stream.dst_size
            try write(UnsafeRawBufferPointer(start: output, count: written))
            if status == COMPRESSION_STATUS_END, stream.src_size == 0 { return }
            guard status == COMPRESSION_STATUS_OK, written > 0 || stream.src_size < remaining
            else { throw SaveBackupError.invalidArchive }
        }
    }

    private struct CRC32 {
        private static let table: [UInt32] = (0..<256).map { byte in
            (0..<8).reduce(UInt32(byte)) { crc, _ in
                (crc >> 1) ^ (crc & 1 == 0 ? 0 : 0xEDB88320)
            }
        }
        private var checksum: UInt32 = .max
        var value: UInt32 { ~checksum }

        mutating func update(_ bytes: UnsafeRawBufferPointer) {
            for byte in bytes {
                checksum = (checksum >> 8) ^ Self.table[Int((checksum ^ UInt32(byte)) & 0xFF)]
            }
        }
    }
}

private extension Data {
    func zip16(_ offset: Int) -> Int { Int(self[offset]) | (Int(self[offset + 1]) << 8) }
    func zip32(_ offset: Int) -> Int { zip16(offset) | (zip16(offset + 2) << 16) }

    mutating func appendZIP16(_ values: [Int]) {
        for value in values {
            append(UInt8(truncatingIfNeeded: value))
            append(UInt8(truncatingIfNeeded: value >> 8))
        }
    }

    mutating func appendZIP32(_ value: Int) { appendZIP16([value, value >> 16]) }
}
