import Testing
@testable import ClipCore

@Suite("Version comparison")
struct VersionTests {
    @Test("newer patch, minor and major versions are detected")
    func newer() {
        #expect(VersionComparator.isVersion("1.0.1", newerThan: "1.0"))
        #expect(VersionComparator.isVersion("1.1", newerThan: "1.0.9"))
        #expect(VersionComparator.isVersion("2", newerThan: "1.99"))
        #expect(VersionComparator.isVersion("1.10", newerThan: "1.9"))
    }

    @Test("same or older versions are not newer")
    func notNewer() {
        #expect(!VersionComparator.isVersion("1.0", newerThan: "1.0"))
        #expect(!VersionComparator.isVersion("1.0", newerThan: "1.0.0"))
        #expect(!VersionComparator.isVersion("1.0.9", newerThan: "1.1"))
        #expect(!VersionComparator.isVersion("0.9", newerThan: "1"))
    }

    @Test("junk input degrades to zero instead of crashing")
    func junk() {
        #expect(VersionComparator.components("abc") == [0])
        #expect(VersionComparator.components("") == [0])
        #expect(VersionComparator.components("1.x.3") == [1, 0, 3])
        #expect(!VersionComparator.isVersion("", newerThan: "1.0"))
    }
}
