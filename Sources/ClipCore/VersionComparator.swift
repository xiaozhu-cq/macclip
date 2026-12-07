import Foundation

/// Compares dotted version strings ("1.2.3", "1.10", "2") numerically.
///
/// Kept dependency-free and total: anything unparsable degrades to 0 so a broken
/// update manifest can never look "newer" by accident.
public enum VersionComparator {
    public static func components(_ version: String) -> [Int] {
        let parts = version
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ".")
            .map { part in
                let digits = part.prefix { $0.isNumber }
                return Int(digits) ?? 0
            }
        // An empty version is "0", not "no version": keeps the function total.
        return parts.isEmpty ? [0] : parts
    }

    /// `true` when `candidate` is a strictly newer version than `current`.
    public static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let lhs = components(candidate)
        let rhs = components(current)
        let count = max(lhs.count, rhs.count)
        for index in 0..<count {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            if left != right { return left > right }
        }
        return false
    }
}
