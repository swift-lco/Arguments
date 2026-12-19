import Arguments
import Foundation
import Testing

extension ArgumentTestSuite {
    static var argumentProgramFlow: TestSuite {
        TestSuite(
            "argument-program",
            tags: [
                "application",
                "program",
                "main",
                "ergonomics",
            ]
        ) {
            Test("a runnable root without children runs itself") {
                let code = await ArgumentProgram.run(
                    arguments: ["2025-01-06", "--through"],
                    command: SingleRootCommand.self
                )
                try Expect.equal(code, 0, "single-root.code")
                try Expect.equal(SingleRootCommand.seen.get(), "2025-01-06 through", "single-root.ran with its options")
            }

            Test("program wrapper runs routed command") {
                let spec = try cmd("agentic") {
                    try cmd("run") {
                        arg(
                            "prompt",
                            as: String.self
                        )
                    }
                }

                final class Box: @unchecked Sendable {
                    var prompt = ""
                }

                let box = Box()

                let code = await ArgumentProgram.run(
                    arguments: [
                        "run",
                        "hello",
                    ],
                    spec: spec
                ) {
                    command("run") { invocation in
                        box.prompt = try invocation.value(
                            "prompt",
                            as: String.self
                        ) ?? ""
                    }
                }

                try Expect.equal(
                    code,
                    0,
                    "argument-program.code"
                )

                try Expect.equal(
                    box.prompt,
                    "hello",
                    "argument-program.prompt"
                )
            }

            Test("program wrapper catches route errors") {
                let spec = try cmd("agentic") {
                    try cmd("run") {
                        flag("json")
                    }
                }

                let code = await ArgumentProgram.run(
                    arguments: [
                        "run",
                    ],
                    spec: spec
                ) {
                    command("run") { _ in
                        throw ArgumentApplicationError.unhandled_command(
                            [
                                "run",
                            ]
                        )
                    }
                }

                try Expect.equal(
                    code,
                    1,
                    "argument-program.error-code"
                )
            }

            Test("program wrapper can use custom error handler") {
                let spec = try cmd("agentic") {
                    try cmd("run") {
                        flag("json")
                    }
                }

                final class Box: @unchecked Sendable {
                    var message = ""
                }

                let box = Box()

                let code = await ArgumentProgram.run(
                    arguments: [
                        "run",
                    ],
                    spec: spec,
                    errorHandler: { error in
                        box.message = (error as? LocalizedError)?.errorDescription
                            ?? String(
                                describing: error
                            )

                        return 7
                    }
                ) {
                    command("run") { _ in
                        throw ArgumentApplicationError.unhandled_command(
                            [
                                "run",
                            ]
                        )
                    }
                }

                try Expect.equal(
                    code,
                    7,
                    "argument-program.custom-error-code"
                )

                try Expect.equal(
                    box.message,
                    "Unhandled command 'run'.",
                    "argument-program.custom-error-message"
                )
            }

            Test("typed program wrapper can use custom error handler") {
                final class Box: @unchecked Sendable {
                    var message = ""
                }

                let box = Box()

                let code = await ArgumentProgram.run(
                    arguments: [
                        "fail",
                    ],
                    command: CustomErrorRootFixture.self,
                    errorHandler: { error in
                        box.message = (error as? LocalizedError)?.errorDescription
                            ?? String(
                                describing: error
                            )

                        return 9
                    }
                )

                try Expect.equal(
                    code,
                    9,
                    "argument-program.typed-custom-error-code"
                )

                try Expect.equal(
                    box.message,
                    "fixture failed",
                    "argument-program.typed-custom-error-message"
                )
            }

            Test("program route builder accepts conditional routes") {
                let spec = try cmd("agentic") {
                    try cmd("run") {
                        flag("json")
                    }

                    try cmd("chat") {
                        flag("ephemeral")
                    }
                }

                let includeChat = true

                final class Box: @unchecked Sendable {
                    var command = ""
                }

                let box = Box()

                let code = await ArgumentProgram.run(
                    arguments: [
                        "chat",
                    ],
                    spec: spec
                ) {
                    command("run") { _ in
                        box.command = "run"
                    }

                    if includeChat {
                        command("chat") { _ in
                            box.command = "chat"
                        }
                    }
                }

                try Expect.equal(
                    code,
                    0,
                    "argument-program.conditional.code"
                )

                try Expect.equal(
                    box.command,
                    "chat",
                    "argument-program.conditional.command"
                )
            }
        }
    }
}

private enum CustomErrorRootFixture: ArgumentCommand {
    static let name = "agentic"

    static let children: [ArgumentCommandType] = [
        CustomErrorFailFixture.self,
    ]
}

private enum CustomErrorFailFixture: RunnableArgumentCommand {
    static let name = "fail"

    static func run(
        _ invocation: ParsedInvocation
    ) async throws {
        throw CustomErrorFixtureError()
    }
}

private struct CustomErrorFixtureError: Error, LocalizedError {
    var errorDescription: String? {
        "fixture failed"
    }
}

/// A program that is one command: `dated 2025-01-06 --through`.
enum SingleRootCommand: BoundArgumentCommand {
    static let name = "dated"
    static let seen = SingleRootSeen()

    struct Options: ArgumentGroup {
        @Args("dates")
        var dates: [String]

        @Flag("through")
        var through: Bool

        init() {}
    }

    static func run(_ options: Options, invocation: ParsedInvocation) async throws {
        seen.set(options.dates.joined(separator: " ") + (options.through ? " through" : ""))
    }
}

final class SingleRootSeen: @unchecked Sendable {
    private var value = ""
    private let lock = NSLock()

    func set(_ text: String) {
        lock.lock()
        value = text
        lock.unlock()
    }

    func get() -> String {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}
