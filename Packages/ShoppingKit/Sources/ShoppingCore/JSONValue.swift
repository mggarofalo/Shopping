import Foundation

/// A JSON value. Records are compared and patched field by field in this form, so undo
/// and Restore can put back one field and leave the rest of a record alone.
public enum JSONValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    init?(record: some Encodable) {
        guard let data = try? JSONEncoder().encode(record),
              let value = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        self = value
    }

    func decoded<T: Decodable>(as type: T.Type) -> T? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    func value(at path: ArraySlice<String>) -> JSONValue? {
        guard let key = path.first else { return self }
        guard case .object(let fields) = self else { return nil }
        return fields[key]?.value(at: path.dropFirst())
    }

    /// Sets or removes the field at `path`. A path whose parent is missing changes nothing,
    /// which is how an edit to a listing never recreates a listing that is gone.
    func setting(_ value: JSONValue?, at path: ArraySlice<String>) -> JSONValue {
        guard let key = path.first, case .object(var fields) = self else { return self }
        if path.count == 1 {
            fields[key] = value
        } else if let child = fields[key] {
            fields[key] = child.setting(value, at: path.dropFirst())
        }
        return .object(fields)
    }

    /// The leaf fields that differ between two versions of a record.
    static func fieldChanges(from before: JSONValue, to after: JSONValue, path: [String] = []) -> [FieldChange] {
        guard before != after else { return [] }
        guard case .object(let old) = before, case .object(let new) = after else {
            return [FieldChange(path: path, before: before, after: after)]
        }
        return Set(old.keys).union(new.keys).sorted().flatMap { key -> [FieldChange] in
            if let oldValue = old[key], let newValue = new[key] {
                return fieldChanges(from: oldValue, to: newValue, path: path + [key])
            }
            return [FieldChange(path: path + [key], before: old[key], after: new[key])]
        }
    }
}

struct FieldChange: Equatable {
    let path: [String]
    let before: JSONValue?
    let after: JSONValue?
}
