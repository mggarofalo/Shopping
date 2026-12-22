import CoreData
import CryptoKit
import Foundation
import os

enum PersonalCartCoding {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ data: Data?) throws -> T {
        #if DEBUG
        PersonalCartWorkCounts.countDecode()
        #endif
        guard let data else { throw PersonalCartError.incompleteImport }
        return try JSONDecoder().decode(type, from: data)
    }

    static func stableID(_ components: String...) -> UUID {
        let bytes = Array(SHA256.hash(data: Data(components.joined(separator: "|").utf8)).prefix(16))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // Set encoding order is unspecified. Semantic JSON equality canonicalizes nested arrays
    // only where the typed value declares them as Set, by round-tripping through Equatable.
    static func equivalent<T: Codable & Equatable>(_ value: T, _ data: Data?) throws -> Bool {
        try decode(T.self, data) == value
    }
}

#if DEBUG
/// How much work cart reads have done in this process, so tests can gate how that
/// work grows with a home's history without timing anything. Background work
/// counts too: take the difference across a quiet interval. Compiled out of Release.
struct PersonalCartWorkCounts: Equatable, Sendable {
    /// Calls to `PersonalCartCoding.decode`.
    var decodes = 0
    /// Calls to `PersonalCartService.transact`.
    var transactions = 0
    /// Calls to `NSManagedObjectContext.cartFetch`: every fetch the cart's records and rules make.
    var fetches = 0

    private static let counts = OSAllocatedUnfairLock(initialState: PersonalCartWorkCounts())

    static var current: PersonalCartWorkCounts { counts.withLock { $0 } }
    static func countDecode() { counts.withLock { $0.decodes += 1 } }
    static func countTransaction() { counts.withLock { $0.transactions += 1 } }
    static func countFetch() { counts.withLock { $0.fetches += 1 } }

    /// The work between two readings of `current`.
    static func - (after: PersonalCartWorkCounts, before: PersonalCartWorkCounts) -> PersonalCartWorkCounts {
        PersonalCartWorkCounts(decodes: after.decodes - before.decodes, transactions: after.transactions - before.transactions,
                               fetches: after.fetches - before.fetches)
    }

    /// Each count's smaller value. Background work can only add, so the least of
    /// several samples of the same work is that work's own.
    func least(_ other: PersonalCartWorkCounts) -> PersonalCartWorkCounts {
        PersonalCartWorkCounts(decodes: min(decodes, other.decodes), transactions: min(transactions, other.transactions),
                               fetches: min(fetches, other.fetches))
    }
}
#endif

extension NSManagedObjectContext {
    /// `fetch` for the cart's records and the rules over them. Debug builds count the
    /// calls, so a test can see a read that fetches once per receipt or per checkout.
    func cartFetch<T: NSFetchRequestResult>(_ request: NSFetchRequest<T>) throws -> [T] {
        #if DEBUG
        PersonalCartWorkCounts.countFetch()
        #endif
        return try fetch(request)
    }
}
