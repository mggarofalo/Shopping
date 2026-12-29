import CloudKit
import ShoppingCore
import ShoppingStore

/// The CloudKit schema: where the Home lives and how each record's JSON form maps to a
/// `CKRecord`. `docs/sync-schema.md` and `cloudkit/schema.ckdb` describe the same fields;
/// a test holds the three together. Production never drops a record type or a field, so
/// nothing is added here without a reader.
public enum Schema {
    public static let containerID = "iCloud.com.mggarofalo.milkandbananas"
    /// The one zone, in the owner's private database, shared whole.
    public static let zoneName = "Home"
    /// The record name of the one `Home` record.
    public static let homeRecordName = "home"

    enum FieldType {
        case string, int, date, strings
        /// Stored as 0 or 1.
        case bool

        /// The type as the schema file names it.
        var schemaName: String {
            switch self {
            case .string: "STRING"
            case .int, .bool: "INT64"
            case .date: "TIMESTAMP"
            case .strings: "LIST<STRING>"
            }
        }
    }

    /// One CloudKit field and where its value sits in the record's JSON form.
    struct Field {
        let key: String
        let path: [String]
        let type: FieldType

        init(_ key: String, _ type: FieldType = .string, at path: [String]? = nil) {
            self.key = key
            self.path = path ?? [key]
            self.type = type
        }
    }

    static let kinds: [RecordKind] = [.home, .member, .store, .category, .person, .item, .cart]

    static func recordType(_ kind: RecordKind) -> String {
        switch kind {
        case .home: "Home"
        case .member: "Member"
        case .store: "Store"
        case .category: "Category"
        case .person: "Person"
        case .item: "Item"
        case .cart: "CartEntry"
        }
    }

    static func kind(recordType: String) -> RecordKind? {
        kinds.first { recordType == Self.recordType($0) }
    }

    static func fields(_ kind: RecordKind) -> [Field] {
        switch kind {
        case .home:
            [Field("name")]
        case .member:
            [Field("name"), Field("participantID"), Field("userID")]
        case .store, .category, .person:
            [Field("name"), Field("order", .int)]
        case .item:
            [
                Field("name"), Field("categoryRef"), Field("storeRefs", .strings), Field("note"),
                Field("oneTime", .bool),
                Field("listingID", at: ["listing", "id"]),
                Field("quantity", .int, at: ["listing", "quantity"]),
                Field("listNote", at: ["listing", "note"]),
                Field("personRef", at: ["listing", "personRef"]),
                Field("purchasedAt", .date), Field("purchasedBy"),
            ]
        case .cart:
            [Field("itemRef"), Field("memberRef"), Field("listingID")]
        }
    }

    /// CloudKit's own record types for an iCloud user and for a share, exactly as the
    /// Development environment exports them. The app never reads or writes their fields.
    /// The file names them so that an import keeps them, and so that Production has the
    /// share's type before anyone is invited.
    private static let systemTypes = [
        """
            RECORD TYPE Users (
                "___createTime" TIMESTAMP,
                "___createdBy"  REFERENCE,
                "___etag"       STRING,
                "___modTime"    TIMESTAMP,
                "___modifiedBy" REFERENCE,
                "___recordID"   REFERENCE,
                roles           LIST<INT64>,
                GRANT WRITE TO "_creator",
                GRANT READ TO "_world"
            );

        """,
        """
            RECORD TYPE "cloudkit.share" (
                "___createTime"               TIMESTAMP,
                "___createdBy"                REFERENCE,
                "___etag"                     STRING,
                "___modTime"                  TIMESTAMP,
                "___modifiedBy"               REFERENCE,
                "___recordID"                 REFERENCE,
                "cloudkit.thumbnailImageData" BYTES,
                "cloudkit.title"              STRING,
                "cloudkit.type"               STRING,
                GRANT WRITE TO "_creator",
                GRANT CREATE TO "_icloud",
                GRANT READ TO "_world"
            );

        """,
    ]

    /// The schema in CloudKit's schema language: the text of `cloudkit/schema.ckdb`. No
    /// field is indexed, because the app never queries; it reads the zone's changes.
    static var schemaFile: String {
        let types = kinds.map { kind in
            let lines = fields(kind).map { "        \($0.key) \($0.type.schemaName)" }
            return "    RECORD TYPE \(recordType(kind)) (\n\(lines.joined(separator: ",\n"))\n    );\n"
        }
        return "DEFINE SCHEMA\n\n" + (systemTypes + types).joined(separator: "\n")
    }
}

// MARK: - Records

extension Schema {
    /// The record's JSON form, as `ShoppingCore` reads it. A field CloudKit does not hold
    /// is left out, and the record's decoder supplies the default. An item is listed
    /// exactly when it has a `listingID`; listing details without one are ignored.
    static func json(from record: CKRecord, as kind: RecordKind) -> JSONValue {
        var top: [String: JSONValue] = [:]
        var listing: [String: JSONValue] = [:]
        for field in fields(kind) {
            guard let value = value(of: field, in: record) else { continue }
            if field.path.count == 1 { top[field.key] = value } else { listing[field.path[1]] = value }
        }
        if listing["id"] != nil {
            if listing["note"] == nil { listing["note"] = .string("") }
            top["listing"] = .object(listing)
        }
        return .object(top)
    }

    private static func value(of field: Field, in record: CKRecord) -> JSONValue? {
        switch field.type {
        case .string: (record[field.key] as? String).map(JSONValue.string)
        case .int: (record[field.key] as? Int).map { .number(Double($0)) }
        case .bool: (record[field.key] as? Int).map { .bool($0 != 0) }
        case .date: (record[field.key] as? Date).map { .number($0.timeIntervalSinceReferenceDate) }
        case .strings: (record[field.key] as? [String]).map { .array($0.map(JSONValue.string)) }
        }
    }

    /// Empty text and an empty list are stored as no value.
    private static func recordValue(_ value: JSONValue?, _ type: FieldType) -> (any CKRecordValue)? {
        switch (type, value) {
        case (.string, .string(let text)?): text.isEmpty ? nil : text as NSString
        case (.int, .number(let number)?): Int(number) as NSNumber
        case (.bool, .bool(let flag)?): (flag ? 1 : 0) as NSNumber
        case (.date, .number(let seconds)?): Date(timeIntervalSinceReferenceDate: seconds) as NSDate
        case (.strings, .array(let values)?):
            values.isEmpty ? nil : values.compactMap { if case .string(let text) = $0 { text } else { nil } } as NSArray
        default: nil
        }
    }

    /// The kind of the record with this name. The app chooses every record name, so the
    /// name says the kind; a deletion arrives with nothing else.
    static func kind(recordName: String) -> RecordKind {
        if recordName == homeRecordName { return .home }
        let prefixes: [(String, RecordKind)] = [
            ("member-", .member), ("store-", .store), ("category-", .category), ("person-", .person), ("cart-", .cart),
        ]
        return prefixes.first { recordName.hasPrefix($0.0) }?.1 ?? .item
    }

    /// A record the server holds, for the merge rule. `nil` for a record that is not one
    /// of the app's, such as the zone's share.
    /// `acknowledged`: the record is one this device just saved.
    static func serverRecord(_ record: CKRecord, acknowledged: Bool = false) -> ServerRecord? {
        guard let kind = kind(recordType: record.recordType) else { return nil }
        return ServerRecord(
            kind: kind, id: record.recordID.recordName, fields: json(from: record, as: kind),
            tag: systemFields(of: record), modifiedBy: record.lastModifiedUserRecordID?.recordName,
            acknowledged: acknowledged
        )
    }

    /// A record the server no longer holds.
    static func deletion(_ id: CKRecord.ID, acknowledged: Bool = false) -> ServerRecord? {
        id.recordName == CKRecordNameZoneWideShare ? nil : ServerRecord(
            kind: kind(recordName: id.recordName), id: id.recordName, fields: nil, acknowledged: acknowledged
        )
    }

    /// The record to save: the server's last copy when there is one, with every field
    /// written as this device has it, the empty ones cleared. So the record that comes
    /// back acknowledged is whole. `nil` when the record is to be deleted.
    static func record(for outgoing: Outgoing, _ id: CKRecord.ID) -> CKRecord? {
        guard let fields = outgoing.fields else { return nil }
        let record = record(outgoing.kind, id, systemFields: outgoing.tag)
        for field in Self.fields(outgoing.kind) {
            record[field.key] = recordValue(fields.value(at: field.path), field.type)
        }
        return record
    }

    // MARK: System fields

    /// The server's bookkeeping for a record (its change tag among it), kept so the next
    /// save is made against the copy this device last saw.
    static func systemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        return coder.encodedData
    }

    /// The record to save: the server's last copy when there is one, else a new record.
    static func record(_ kind: RecordKind, _ id: CKRecord.ID, systemFields: Data?) -> CKRecord {
        if let systemFields, let coder = try? NSKeyedUnarchiver(forReadingFrom: systemFields) {
            coder.requiresSecureCoding = true
            if let record = CKRecord(coder: coder) { return record }
        }
        return CKRecord(recordType: recordType(kind), recordID: id)
    }
}

extension JSONValue {
    fileprivate func value(at path: [String]) -> JSONValue? {
        var current = self
        for key in path {
            guard case .object(let fields) = current, let next = fields[key] else { return nil }
            current = next
        }
        return current
    }
}
