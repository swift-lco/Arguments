public typealias ArgumentCommandHandler = @Sendable (ParsedInvocation) async throws -> Void

public struct ArgumentApplication: Sendable {
    public var spec: CommandSpec
    public var showsHelpForUnhandledCommand: Bool

    private var routes: [ArgumentRoute]
    private var defaultHandler: ArgumentCommandHandler?
    private var fallbackHandler: ArgumentCommandHandler?

    public init(
        spec: CommandSpec,
        showsHelpForUnhandledCommand: Bool = true,
        fallbackHandler: ArgumentCommandHandler? = nil,
        @ArgumentApplicationBuilder _ build: () -> [ArgumentApplicationComponent]
    ) {
        self.spec = spec
        self.showsHelpForUnhandledCommand = showsHelpForUnhandledCommand
        self.routes = []
        self.defaultHandler = nil
        self.fallbackHandler = fallbackHandler

        for component in build() {
            switch component {
            case .route(let route):
                routes.append(
                    route
                )

            case .defaultCommand(let handler):
                defaultHandler = handler
            }
        }
    }

    public func run(
        _ arguments: [String] = Array(CommandLine.arguments.dropFirst())
    ) async throws {
        if try renderHelpIfRequested(
            arguments
        ) {
            return
        }

        let invocation = try Arguments.parse(
            arguments,
            spec: spec
        )

        let relativePath = relativeCommandPath(
            for: invocation
        )

        if relativePath.isEmpty,
           let defaultHandler {
            try await defaultHandler(
                invocation
            )
            return
        }

        if let route = routes.first(where: { $0.path == relativePath }) {
            try await route.run(
                invocation
            )
            return
        }

        if let fallbackHandler {
            try await fallbackHandler(
                invocation
            )
            return
        }

        if showsHelpForUnhandledCommand {
            print(
                ArgumentHelpRenderer().render(
                    command: spec
                )
            )
            return
        }

        throw ArgumentApplicationError.unhandled_command(
            invocation.commandPath.map(\.rawValue)
        )
    }
}

public extension ArgumentApplication {
    /// What `help`, `--help` or `-h` prints for these arguments, or nil when they don't ask for help.
    /// Naming one argument (`help compile --detail`, `help compile detail`, `compile --detail --help`)
    /// gives that argument's page.
    /// With `--json` it is the manual (`ArgumentManual`) of the tool or of the command asked about,
    /// or an `ArgumentManual.ArgumentPage`.
    /// With `--check-examples` it checks every example in the tool (`CommandSpec.exampleProblems()`)
    /// and throws `broken_examples` when one doesn't work, so the process fails.
    func helpOutput(
        for arguments: [String]
    ) throws -> String? {
        let asksFirst = arguments.first == "help"

        guard asksFirst || arguments.contains("--help") || arguments.contains("-h") else {
            return nil
        }

        var rest = arguments.dropFirst(asksFirst ? 1 : 0).filter {
            $0 != "--help" && $0 != "-h"
        }

        if rest.contains("--check-examples") {
            let problems = spec.exampleProblems()
            guard problems.isEmpty else {
                throw ArgumentApplicationError.broken_examples(problems)
            }
            let count = Self.exampleCount(spec)
            return "\(count) example\(count == 1 ? "" : "s") checked; all work."
        }

        let json = rest.contains("--json")
        rest.removeAll {
            $0 == "--json"
        }

        guard !rest.isEmpty else {
            return json
                ? try ArgumentManual(command: spec).json()
                : ArgumentHelpRenderer().render(command: spec)
        }

        let request = try ArgumentHelpRequest.resolve(
            rest,
            root: spec,
            form: asksFirst ? .command : .option
        )

        switch request {
        case .command(let command, let parents):
            return json
                ? try ArgumentManual(command: command, parents: parents).json()
                : ArgumentHelpRenderer().render(command: command, path: parents)

        case .argument(let argument, let path):
            return json
                ? try ArgumentManual.ArgumentPage(argument: argument, path: path).json()
                : ArgumentHelpRenderer().render(argument: argument, path: path)
        }
    }
}

private extension ArgumentApplication {
    static func exampleCount(
        _ command: CommandSpec
    ) -> Int {
        command.examples.count + command.children.map(exampleCount).reduce(0, +)
    }

    func relativeCommandPath(
        for invocation: ParsedInvocation
    ) -> [String] {
        var path = invocation.commandPath.map(\.rawValue)

        if path.first == spec.name.rawValue {
            path.removeFirst()
        }

        return path
    }

    func renderHelpIfRequested(
        _ arguments: [String]
    ) throws -> Bool {
        guard let output = try helpOutput(
            for: arguments
        ) else {
            return false
        }

        print(
            output
        )

        return true
    }
}
