/// An option or flag written with a `/` after its dashes (`--/name`, `-/n`):
/// checked like a live argument, values included, then left out of the invocation.
public struct MutedArgument: Sendable, Hashable {
    public var name: ParamName
    public var token: String
    public var values: [String]

    public init(
        name: ParamName,
        token: String,
        values: [String] = []
    ) {
        self.name = name
        self.token = token
        self.values = values
    }
}

public struct ParsedInvocation: Sendable {
    public var commandPath: [CommandName]
    public var values: [ParamName: String]
    public var repeatedValues: [ParamName: [String]]
    public var flags: [ParamName: Bool]
    public var passthrough: [String]
    public var muted: [MutedArgument]

    public init(
        commandPath: [CommandName] = [],
        values: [ParamName: String] = [:],
        repeatedValues: [ParamName: [String]] = [:],
        flags: [ParamName: Bool] = [:],
        passthrough: [String] = [],
        muted: [MutedArgument] = []
    ) {
        self.commandPath = commandPath
        self.values = values
        self.repeatedValues = repeatedValues
        self.flags = flags
        self.passthrough = passthrough
        self.muted = muted
    }

    public func value<Value: ArgumentValue>(
        _ name: ParamName,
        as type: Value.Type = Value.self
    ) throws -> Value? {
        guard let rawValue = values[name] else {
            return nil
        }

        return try Value.parser.parse(
            rawValue
        )
    }

    public func value<Value: ArgumentValue>(
        _ name: ParamName,
        as type: Value.Type = Value.self,
        default defaultValue: Value
    ) throws -> Value {
        try value(
            name,
            as: type
        ) ?? defaultValue
    }

    public func require<Value: ArgumentValue>(
        _ name: ParamName,
        as type: Value.Type = Value.self
    ) throws -> Value {
        guard let value = try value(
            name,
            as: type
        ) else {
            throw ArgumentParseError.missing_required(
                name
            )
        }

        return value
    }

    public func values<Value: ArgumentValue>(
        _ name: ParamName,
        as type: Value.Type = Value.self
    ) throws -> [Value] {
        try (repeatedValues[name] ?? []).map {
            try Value.parser.parse(
                $0
            )
        }
    }

    public func flag(
        _ name: ParamName,
        default defaultValue: Bool = false
    ) throws -> Bool {
        flags[name] ?? defaultValue
    }
}
