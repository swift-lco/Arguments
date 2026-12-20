import Foundation

public struct AnyArgumentValueParser<Value: Sendable>: Sendable {
    private let parseBody: @Sendable (String) throws -> Value

    public init(
        _ parseBody: @escaping @Sendable (String) throws -> Value
    ) {
        self.parseBody = parseBody
    }

    public func parse(
        _ rawValue: String
    ) throws -> Value {
        try parseBody(rawValue)
    }
}

public protocol ArgumentBindingValue: Sendable {
    static var argumentValueName: String { get }
    static var argumentValueValidator: AnyArgumentValueValidator { get }
    static var argumentValueKind: ValueKind { get }

    static func parseArgumentValue(
        _ rawValue: String
    ) throws -> Self

    static func rawArgumentValue(
        _ value: Self
    ) -> String?
}

public protocol ArgumentValue: ArgumentBindingValue {
    static var parser: AnyArgumentValueParser<Self> { get }
    static var valueName: String { get }
    static var valueKind: ValueKind { get }

    static func raw(
        _ value: Self
    ) -> String
}

public extension ArgumentBindingValue {
    static var argumentValueKind: ValueKind {
        .custom
    }
}

public extension ArgumentValue {
    static var argumentValueName: String {
        valueName
    }

    static var valueKind: ValueKind {
        .custom
    }

    static var argumentValueKind: ValueKind {
        valueKind
    }

    static var argumentValueValidator: AnyArgumentValueValidator {
        AnyArgumentValueValidator(
            parser
        )
    }

    static func parseArgumentValue(
        _ rawValue: String
    ) throws -> Self {
        try parser.parse(
            rawValue
        )
    }

    static func rawArgumentValue(
        _ value: Self
    ) -> String? {
        raw(
            value
        )
    }

    static func raw(
        _ value: Self
    ) -> String {
        String(
            describing: value
        )
    }
}

extension Optional: ArgumentBindingValue where Wrapped: ArgumentValue {
    public static var argumentValueName: String {
        Wrapped.valueName
    }

    public static var argumentValueValidator: AnyArgumentValueValidator {
        AnyArgumentValueValidator(
            Wrapped.parser
        )
    }

    public static var argumentValueKind: ValueKind {
        Wrapped.valueKind
    }

    public static func parseArgumentValue(
        _ rawValue: String
    ) throws -> Optional<Wrapped> {
        .some(
            try Wrapped.parser.parse(
                rawValue
            )
        )
    }

    public static func rawArgumentValue(
        _ value: Optional<Wrapped>
    ) -> String? {
        switch value {
        case .some(let wrapped):
            Wrapped.raw(
                wrapped
            )

        case .none:
            nil
        }
    }
}

public enum ArgumentValueParseError: Error, LocalizedError, Sendable, Equatable {
    case invalid_value(
        value: String,
        type: String
    )

    public var errorDescription: String? {
        switch self {
        case .invalid_value(let value, let type):
            "Invalid value '\(value)' for \(type)."
        }
    }
}

extension String: ArgumentValue {
    public static var valueKind: ValueKind {
        .text
    }

    public static var parser: AnyArgumentValueParser<String> {
        .init { rawValue in
            rawValue
        }
    }

    public static var valueName: String {
        "string"
    }
}

extension Int: ArgumentValue {
    public static var valueKind: ValueKind {
        .integer
    }

    public static var parser: AnyArgumentValueParser<Int> {
        .init { rawValue in
            guard let value = Int(rawValue) else {
                throw ArgumentValueParseError.invalid_value(
                    value: rawValue,
                    type: valueName
                )
            }

            return value
        }
    }

    public static var valueName: String {
        "int"
    }
}

extension Bool: ArgumentValue {
    public static var valueKind: ValueKind {
        .boolean
    }

    public static var parser: AnyArgumentValueParser<Bool> {
        .init { rawValue in
            switch rawValue.lowercased() {
            case "true", "yes", "y", "1":
                return true
            case "false", "no", "n", "0":
                return false
            default:
                throw ArgumentValueParseError.invalid_value(
                    value: rawValue,
                    type: valueName
                )
            }
        }
    }

    public static var valueName: String {
        "bool"
    }
}

extension Double: ArgumentValue {
    public static var valueKind: ValueKind {
        .decimal
    }

    public static var parser: AnyArgumentValueParser<Double> {
        .init { rawValue in
            guard let value = Double(rawValue) else {
                throw ArgumentValueParseError.invalid_value(
                    value: rawValue,
                    type: valueName
                )
            }

            return value
        }
    }

    public static var valueName: String {
        "double"
    }
}

extension Float: ArgumentValue {
    public static var valueKind: ValueKind {
        .decimal
    }

    public static var parser: AnyArgumentValueParser<Float> {
        .init { rawValue in
            guard let value = Float(rawValue) else {
                throw ArgumentValueParseError.invalid_value(
                    value: rawValue,
                    type: valueName
                )
            }

            return value
        }
    }

    public static var valueName: String {
        "float"
    }
}

extension Decimal: ArgumentValue {
    public static var valueKind: ValueKind {
        .decimal
    }

    public static var parser: AnyArgumentValueParser<Decimal> {
        .init { rawValue in
            guard let value = Decimal(
                string: rawValue,
                locale: Locale(identifier: "en_US_POSIX")
            ) else {
                throw ArgumentValueParseError.invalid_value(
                    value: rawValue,
                    type: valueName
                )
            }

            return value
        }
    }

    public static var valueName: String {
        "decimal"
    }
}

public extension ArgumentValue where Self: RawRepresentable, RawValue == String {
    static var parser: AnyArgumentValueParser<Self> {
        .init { rawValue in
            guard let value = Self(rawValue: rawValue) else {
                throw ArgumentValueParseError.invalid_value(
                    value: rawValue,
                    type: valueName
                )
            }

            return value
        }
    }

    static var valueName: String {
        String(
            describing: Self.self
        )
    }

    static func raw(
        _ value: Self
    ) -> String {
        value.rawValue
    }
}

public extension ArgumentValue where Self: RawRepresentable & CaseIterable, RawValue == String {
    static var valueKind: ValueKind {
        .choice(
            allCases.map(\.rawValue)
        )
    }
}
