/// A variadic positional: every remaining positional word, in order.
/// `notes add buy milk --tag home` binds ["buy", "milk"].
@propertyWrapper
public struct Args<Value: ArgumentValue>: ArgumentField {
    private let storage: ArgumentFieldStorage<[Value]>

    private var name: ParamName
    private var help: String?

    public var wrappedValue: [Value] {
        get {
            storage.value
        }
        nonmutating set {
            storage.value = newValue
        }
    }

    public init(
        _ name: String,
        help: String? = nil
    ) {
        self.storage = ArgumentFieldStorage(
            []
        )
        self.name = ParamName(name)
        self.help = help
    }

    public func lowerParam() throws -> ParamSpec {
        .positional(
            .init(
                name: name,
                value: ValueSpec(
                    name: Value.valueName,
                    parser: Value.parser
                ),
                arity: .variadic,
                help: help
            )
        )
    }

    public mutating func bind(
        _ invocation: ParsedInvocation
    ) throws {
        let values = try invocation.values(
            name,
            as: Value.self
        )

        guard !values.isEmpty else {
            return
        }

        wrappedValue = values
    }
}
