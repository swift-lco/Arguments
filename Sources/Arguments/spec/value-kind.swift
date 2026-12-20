/// What kind of value an argument or option takes, for help, manuals and docs.
/// It describes; it doesn't parse: the value type's parser stays the only check.
public enum ValueKind: Sendable, Hashable {
    case text
    case integer
    case decimal
    case boolean
    case choice([String])
    case path
    case url
    /// A tool's own type; its value name says what it is.
    case custom

    public var name: String {
        switch self {
        case .text: "text"
        case .integer: "integer"
        case .decimal: "decimal"
        case .boolean: "boolean"
        case .choice: "choice"
        case .path: "path"
        case .url: "url"
        case .custom: "custom"
        }
    }

    public var choices: [String]? {
        if case .choice(let choices) = self {
            return choices
        }
        return nil
    }
}
