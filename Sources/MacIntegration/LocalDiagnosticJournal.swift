import Application
import Foundation
import Darwin

public final class LocalDiagnosticJournal: DiagnosticJournal {
    private let directory: URL
    private let limit: Int
    private let lock = NSLock()
    private let fm = FileManager.default
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(directory: URL? = nil, segmentBytes: Int = 1 << 20) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LightGrammar/Diagnostics", isDirectory: true)
        limit = segmentBytes
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    private func segments() throws -> [URL] {
        guard fm.fileExists(atPath: directory.path) else { return [] }
        return try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "jsonl" && Int($0.deletingPathExtension().lastPathComponent) != nil }
            .sorted { Int($0.deletingPathExtension().lastPathComponent)! < Int($1.deletingPathExtension().lastPathComponent)! }
    }
    private func write(_ data: Data, to file: URL) throws {
        try data.write(to: file, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
    // The file lock also protects a second launched instance during rotation and export.
    private func locked<T>(_ action: () throws -> T) throws -> T {
        lock.lock(); defer { lock.unlock() }
        try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let fd = Darwin.open(directory.appendingPathComponent(".journal-lock").path, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw POSIXError(.EACCES) }
        defer { Darwin.close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw POSIXError(.EIO) }
        defer { flock(fd, LOCK_UN) }
        return try action()
    }

    public func append(_ event: DiagnosticEvent) throws {
        try locked {
            var files = try segments()
            var row = try encoder.encode(event)
            row.append(10)
            if let last = files.last {
                var bytes = try Data(contentsOf: last)
                // A truncated trailing record must not absorb the next valid event.
                if !bytes.isEmpty, bytes.last != 10 { bytes.append(10) }
                if bytes.count + row.count <= limit { bytes.append(row); try write(bytes, to: last); return }
            }
            let next = (files.last.flatMap { Int($0.deletingPathExtension().lastPathComponent) } ?? 0) + 1
            while files.count >= 3 { try fm.removeItem(at: files.removeFirst()) }
            try write(row, to: directory.appendingPathComponent("\(next).jsonl"))
        }
    }
    public func read(since cutoff: Date) throws -> [DiagnosticEvent] {
        try locked {
            var events: [DiagnosticEvent] = []
            for file in try segments() {
                let rows = try Data(contentsOf: file).split(separator: 10)
                let kept = rows.compactMap { try? decoder.decode(DiagnosticEvent.self, from: Data($0)) }.filter { $0.at >= cutoff }
                if kept.isEmpty { try fm.removeItem(at: file) }
                else if kept.count != rows.count {
                    var data = Data()
                    for event in kept { data.append(try encoder.encode(event)); data.append(10) }
                    try write(data, to: file)
                }
                events.append(contentsOf: kept)
            }
            return events
        }
    }
    public func clear() throws {
        try locked {
            for file in try segments() { try fm.removeItem(at: file) }
        }
    }
}

public enum DiagnosticExport {
    public static func data(_ events: [DiagnosticEvent]) throws -> Data {
        struct Header: Encodable {
            let schema = 1
            let kind = "diagnostics"
            let exportedAt = Date()
            let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
            let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "development"
            let count: Int
            let os = ProcessInfo.processInfo.operatingSystemVersionString
            #if arch(arm64)
            let cpu = "arm64"
            #else
            let cpu = "x86_64"
            #endif
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        var result = try encoder.encode(Header(count: events.count))
        result.append(10)
        for event in events { result.append(try encoder.encode(event)); result.append(10) }
        return result
    }
}
