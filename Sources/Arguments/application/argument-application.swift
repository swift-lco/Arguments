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
    /// With `--json` it is the manual (`ArgumentManual`) of the tool or of the command asked about.
    /// With `--check-examples` it checks every example in the tool (`CommandSpec.exampleProblems()`)
    /// and throws `broken_examples` when one doesn't work, so the process fails.
    func helpOutput(
        for arguments: [String]
    ) throws -> String? {
        var rest: [String]

        if arguments.first == "help" {
            rest = Array(arguments.dropFirst())
        } else if arguments.contains("--help") || arguments.contains("-h") {
            rest = arguments.filter {
                $0 != "--help" && $0 != "-h"
            }
        } else {
            return nil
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

        let resolution = try CommandResolver.resolve(
            rest,
            root: spec
        )

        let parentPath = Array(
            resolution.path.dropLast()
        )

        return json
            ? try ArgumentManual(command: resolution.command, parents: parentPath).json()
            : ArgumentHelpRenderer().render(command: resolution.command, path: parentPath)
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
