import Foundation
import os

public struct LogContext: Sendable {
    private let logger: Logger
    public let metadata: [String: String]

    public init(
        subsystem: String = "com.johannessarpola.windowmanager",
        category: String,
        metadata: [String: String] = [:]
    ) {
        self.logger = Logger(subsystem: subsystem, category: category)
        self.metadata = metadata
    }

    private init(logger: Logger, metadata: [String: String]) {
        self.logger = logger
        self.metadata = metadata
    }

    public func with(_ extra: [String: String]) -> LogContext {
        var merged = metadata
        for (key, value) in extra {
            merged[key] = value
        }
        return LogContext(logger: logger, metadata: merged)
    }

    public func debug(_ message: String) {
        let prefix = formattedMetadata()
        logger.debug("\(prefix, privacy: .public)\(message, privacy: .public)")
    }

    public func info(_ message: String) {
        let prefix = formattedMetadata()
        logger.info("\(prefix, privacy: .public)\(message, privacy: .public)")
    }

    public func warning(_ message: String) {
        let prefix = formattedMetadata()
        logger.warning("\(prefix, privacy: .public)\(message, privacy: .public)")
    }

    public func error(_ message: String) {
        let prefix = formattedMetadata()
        logger.error("\(prefix, privacy: .public)\(message, privacy: .public)")
    }

    private func formattedMetadata() -> String {
        guard !metadata.isEmpty else { return "" }
        let pairs = metadata
            .sorted(by: { $0.key < $1.key })
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: " ")
        return "[\(pairs)] "
    }
}
