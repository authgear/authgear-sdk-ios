import Foundation

/// A JSON object passed as the input of a state: string keys, and values that
/// are any `Encodable`, including another `AuthflowInput`.
///
/// ```swift
/// let next = try await state.input(["identification": "email", "login_id": email])
/// ```
///
/// The SDK adds the state token, so the input never includes it.
public struct AuthflowInput: Encodable, ExpressibleByDictionaryLiteral {
    let fields: [String: any Encodable]

    public init(_ fields: [String: any Encodable]) {
        self.fields = fields
    }

    /// Shorthand for `init(_:)`, so an input can be written as a literal. A repeated key keeps its last value.
    public init(dictionaryLiteral elements: (String, any Encodable)...) {
        var fields: [String: any Encodable] = [:]
        for (key, value) in elements {
            fields[key] = value
        }
        self.init(fields)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: JSONKey.self)
        for (key, value) in fields {
            try container.encode(AnyEncodable(value: value), forKey: JSONKey(stringValue: key))
        }
    }
}

private struct JSONKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil

    init(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue _: Int) {
        nil
    }
}

private struct AnyEncodable: Encodable {
    let value: any Encodable

    /// Through a single value container, so JSONEncoder encodes URL, Data and Date as it does elsewhere.
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}
