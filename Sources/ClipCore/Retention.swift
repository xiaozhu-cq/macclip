import Foundation

/// How much history to keep. Pinned entries are always exempt.
public struct RetentionPolicy: Sendable, Equatable {
    public var maxItems: Int
    public var maxAgeDays: Int

    public init(maxItems: Int = 500, maxAgeDays: Int = 30) {
        self.maxItems = max(1, maxItems)
        self.maxAgeDays = max(0, maxAgeDays)
    }

    public static let `default` = RetentionPolicy()

    public func cutoffDate(now: Date = Date()) -> Date? {
        guard maxAgeDays > 0 else { return nil }
        return Calendar(identifier: .gregorian).date(byAdding: .day, value: -maxAgeDays, to: now)
    }
}