import CloudKit
import Foundation

/// A field value. Item and CartEntry need nothing beyond text, whole numbers and dates.
enum Value: Codable, Sendable, Equatable, CustomStringConvertible {
    case string(String)
    case int(Int)
    case date(Date)

    init?(_ recordValue: (any CKRecordValue)?) {
        if let text = recordValue as? String {
            self = .string(text)
        } else if let date = recordValue as? Date {
            self = .date(date)
        } else if let number = recordValue as? Int {
            self = .int(number)
        } else {
            return nil
        }
    }

    var recordValue: any CKRecordValue {
        switch self {
        case .string(let text): text as NSString
        case .int(let number): number as NSNumber
        case .date(let date): date as NSDate
        }
    }

    var description: String {
        switch self {
        case .string(let text): "\"\(text)\""
        case .int(let number): "\(number)"
        case .date(let date): Log.stamp(date)
        }
    }
}

/// One record as the device holds it: its fields, which of them the server has not taken yet,
/// and the server's bookkeeping (change tag) from the last copy the server gave us.
struct Rec: Codable, Sendable {
    var type: String
    var fields: [String: Value] = [:]
    var dirty: Set<String> = []
    var system: Data?

    var summary: String {
        fields.keys.sorted().map { "\($0)=\(fields[$0]!)" }.joined(separator: " ")
    }

    /// The design's merge rule. The server's copy wins, except for fields this device changed
    /// and has not uploaded. One exception: an edit never puts a purchased item back on the list;
    /// only a fresh listing (which writes a new `listingID`) does.
    mutating func merge(server record: CKRecord) {
        var merged: [String: Value] = [:]
        for key in record.allKeys() {
            merged[key] = Value(record[key])
        }
        if merged["onList"] == .int(0), !dirty.contains("listingID") {
            dirty.subtract(["onList", "purchasedAt", "purchasedBy"])
        }
        for key in dirty {
            merged[key] = fields[key]
        }
        fields = merged
        system = Self.encodeSystemFields(of: record)
    }

    /// The record to upload: the server's last copy (or a new record) with only my changed fields set.
    func outgoing(id: CKRecord.ID) -> CKRecord {
        let record = system.flatMap(Self.decodeSystemFields) ?? CKRecord(recordType: type, recordID: id)
        for key in dirty {
            record[key] = fields[key]?.recordValue
        }
        return record
    }

    /// Forget the server's copy, so the next upload creates the record again with every field.
    mutating func forgetServerCopy() {
        system = nil
        dirty = Set(fields.keys)
    }

    private static func encodeSystemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        return coder.encodedData
    }

    private static func decodeSystemFields(_ data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        return CKRecord(coder: coder)
    }
}

/// One change to make locally and queue for upload. `fields == nil` deletes the record.
struct Edit: Sendable {
    var name: String
    var type = "Item"
    var fields: [String: Value?]?

    static func delete(_ name: String) -> Edit {
        Edit(name: name, fields: nil)
    }
}

enum Role: String, Codable, Sendable {
    case owner, member
}

/// Everything the device keeps, in one JSON file: the records, where the Home lives, and the engine's saved state.
struct HomeFile: Codable, Sendable {
    var role: Role?
    var zoneName: String?
    var zoneOwner: String?
    var me: String?
    var records: [String: Rec] = [:]
    var engineState: CKSyncEngine.State.Serialization?

    var zoneID: CKRecordZone.ID? {
        guard let zoneName, let zoneOwner else { return nil }
        return CKRecordZone.ID(zoneName: zoneName, ownerName: zoneOwner)
    }

    static let url = URL.documentsDirectory.appending(path: "home.json")

    static func load() -> HomeFile {
        guard let data = try? Data(contentsOf: url) else { return HomeFile() }
        return (try? JSONDecoder().decode(HomeFile.self, from: data)) ?? HomeFile()
    }

    func save() {
        do {
            try JSONEncoder().encode(self).write(to: Self.url, options: .atomic)
        } catch {
            Log.add("file", "SAVE FAILED \(error)")
        }
    }
}
