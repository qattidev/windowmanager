import Foundation

public final class JSONConfigAndPresetStore: ConfigAndPresetStoring, @unchecked Sendable {
    private static let configFilename = "config.json"
    private static let presetsFilename = "presets.json"

    private let baseDirectory: URL
    private let lock = NSLock()

    public init(baseDirectory: URL = JSONConfigAndPresetStore.defaultBaseDirectory()) {
        self.baseDirectory = baseDirectory
    }

    public static func defaultBaseDirectory() -> URL {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport.appendingPathComponent("WindowManager", isDirectory: true)
    }

    public var configFileURL: URL {
        baseDirectory.appendingPathComponent(Self.configFilename)
    }

    public var presetsFileURL: URL {
        baseDirectory.appendingPathComponent(Self.presetsFilename)
    }

    public func loadConfig(log: LogContext) throws -> AppConfig {
        let scopedLog = log.with(["operation": "loadConfig"])
        lock.lock()
        defer { lock.unlock() }

        guard FileManager.default.fileExists(atPath: configFileURL.path) else {
            scopedLog.info("No config.json found; returning default AppConfig")
            return .default
        }

        let data = try Data(contentsOf: configFileURL)
        let config = try makeDecoder().decode(AppConfig.self, from: data)
        scopedLog.debug("Loaded AppConfig from disk")
        return config
    }

    public func saveConfig(_ config: AppConfig, log: LogContext) throws {
        let scopedLog = log.with(["operation": "saveConfig"])
        lock.lock()
        defer { lock.unlock() }

        try ensureBaseDirectoryExists()
        let data = try makeEncoder().encode(config)
        try data.write(to: configFileURL, options: .atomic)
        scopedLog.info("Saved AppConfig atomically")
    }

    public func loadPresets(log: LogContext) throws -> [WindowPreset] {
        let scopedLog = log.with(["operation": "loadPresets"])
        lock.lock()
        defer { lock.unlock() }

        guard FileManager.default.fileExists(atPath: presetsFileURL.path) else {
            scopedLog.info("No presets.json found; returning empty preset list")
            return []
        }

        let data = try Data(contentsOf: presetsFileURL)
        let presets = try makeDecoder().decode([WindowPreset].self, from: data)
        let sorted = presets.sorted(by: { $0.slot < $1.slot })
        scopedLog.debug("Loaded \(sorted.count) preset(s) from disk")
        return sorted
    }

    public func savePresets(_ presets: [WindowPreset], log: LogContext) throws {
        let scopedLog = log.with(["operation": "savePresets"])
        lock.lock()
        defer { lock.unlock() }

        try ensureBaseDirectoryExists()
        let sorted = presets.sorted(by: { $0.slot < $1.slot })
        let data = try makeEncoder().encode(sorted)
        try data.write(to: presetsFileURL, options: .atomic)
        scopedLog.info("Saved \(sorted.count) preset(s) atomically")
    }

    private func ensureBaseDirectoryExists() throws {
        if !FileManager.default.fileExists(atPath: baseDirectory.path) {
            try FileManager.default.createDirectory(
                at: baseDirectory,
                withIntermediateDirectories: true
            )
        }
    }

    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
