import Arguments
import Testing

extension ArgumentTestSuite {
    static var mutedArgumentsFlow: TestSuite {
        TestSuite(
            "muted-arguments",
            tags: [
                "argv",
                "parser",
                "muted",
            ]
        ) {
            Test("muted flags are checked but not applied") {
                let invocation = try ArgumentParser.parse(
                    [
                        "--/push",
                        "-/d",
                    ],
                    command: try MutedFixture.spec()
                )

                try Expect.equal(
                    invocation.flags,
                    [:],
                    "muted.flags.absent"
                )

                try Expect.true(
                    try invocation.flag(
                        "push",
                        default: true
                    ),
                    "muted.flags.default-kept"
                )

                try Expect.equal(
                    invocation.muted,
                    [
                        MutedArgument(
                            name: "push",
                            token: "--/push"
                        ),
                        MutedArgument(
                            name: "debug",
                            token: "-/d"
                        ),
                    ],
                    "muted.flags.recorded"
                )
            }

            Test("muted options take and record their values") {
                let invocation = try ArgumentParser.parse(
                    [
                        "--/out",
                        "a.txt",
                        "--/count=3",
                        "-/o",
                        "b.txt",
                        "--/tag",
                        "x",
                        "y",
                    ],
                    command: try MutedFixture.spec()
                )

                try Expect.equal(
                    invocation.values,
                    [
                        "count": "1",
                    ],
                    "muted.options.only-default"
                )

                try Expect.equal(
                    invocation.muted.map(\.values),
                    [
                        [
                            "a.txt",
                        ],
                        [
                            "3",
                        ],
                        [
                            "b.txt",
                        ],
                        [
                            "x",
                            "y",
                        ],
                    ],
                    "muted.options.values"
                )
            }

            Test("muted and live arguments mix") {
                let invocation = try ArgumentParser.parse(
                    [
                        "--/out",
                        "a.txt",
                        "--out",
                        "b.txt",
                        "--/push",
                        "--debug",
                        "file",
                    ],
                    command: try MutedFixture.spec()
                )

                try Expect.equal(
                    invocation.values["out"],
                    "b.txt",
                    "muted.mix.live-value"
                )

                try Expect.equal(
                    invocation.flags,
                    [
                        "debug": true,
                    ],
                    "muted.mix.flags"
                )

                try Expect.equal(
                    invocation.values["input"],
                    "file",
                    "muted.mix.positional"
                )
            }

            Test("muted negation does not set false") {
                let invocation = try ArgumentParser.parse(
                    [
                        "--/no-push",
                    ],
                    command: try MutedFixture.spec()
                )

                try Expect.equal(
                    invocation.flags,
                    [:],
                    "muted.negation.absent"
                )

                try Expect.equal(
                    invocation.muted.map(\.name),
                    [
                        "push",
                    ],
                    "muted.negation.recorded"
                )
            }

            Test("muted unknown names are rejected") {
                try expectParseError(
                    [
                        "--/pussh",
                    ],
                    .unknown_option("--/pussh"),
                    "muted.unknown.long"
                )

                try expectParseError(
                    [
                        "-/z",
                    ],
                    .unknown_option("-/z"),
                    "muted.unknown.short"
                )
            }

            Test("muted values are validated") {
                try expectParseError(
                    [
                        "--/count",
                        "nope",
                    ],
                    .invalid_value(
                        "count",
                        "nope",
                        "Invalid integer value 'nope'."
                    ),
                    "muted.invalid.value",
                    matchReason: false
                )

                try expectParseError(
                    [
                        "--/out",
                    ],
                    .missing_value("--/out"),
                    "muted.invalid.missing"
                )

                try expectParseError(
                    [
                        "--/push=maybe",
                    ],
                    .unknown_option("--/push=maybe"),
                    "muted.invalid.flag-value"
                )
            }

            Test("muted required option is still missing") {
                let spec = try cmd("run") {
                    opt(
                        "name",
                        as: String.self,
                        arity: .required
                    )
                }

                try Expect.throwsError("muted.required.missing") {
                    _ = try ArgumentParser.parse(
                        [
                            "--/name",
                            "x",
                        ],
                        command: spec
                    )
                }
            }

            Test("muted tokens after terminator stay passthrough") {
                let invocation = try ArgumentParser.parse(
                    [
                        "--",
                        "--/push",
                    ],
                    command: try MutedFixture.spec()
                )

                try Expect.equal(
                    invocation.passthrough,
                    [
                        "--/push",
                    ],
                    "muted.terminator.passthrough"
                )

                try Expect.equal(
                    invocation.muted,
                    [],
                    "muted.terminator.not-muted"
                )
            }

            Test("muted parent option does not pick the default child") {
                let spec = try cmd("tool") {
                    defaultChild("build")

                    flag("verbose")

                    try cmd("build") {
                        flag("release")
                    }
                }

                let resolution = try CommandResolver.resolve(
                    [
                        "--/verbose",
                    ],
                    root: spec
                )

                try Expect.equal(
                    resolution.path.map(\.rawValue),
                    [
                        "tool",
                    ],
                    "muted.resolver.parent"
                )

                let child = try CommandResolver.resolve(
                    [
                        "--/release",
                    ],
                    root: spec
                )

                try Expect.equal(
                    child.path.map(\.rawValue),
                    [
                        "tool",
                        "build",
                    ],
                    "muted.resolver.child"
                )
            }
        }
    }
}

private enum MutedFixture {
    static func spec() throws -> CommandSpec {
        try cmd("run") {
            arg(
                "input",
                as: String.self,
                arity: .optional
            )

            flag("push")

            flag(
                "debug",
                short: "d"
            )

            opt(
                "out",
                short: "o",
                as: String.self
            )

            opt(
                "count",
                as: Int.self,
                default: 1
            )

            opt(
                "tag",
                as: String.self,
                take: .many
            )
        }
    }
}

private func expectParseError(
    _ argv: [String],
    _ expected: ArgumentParseError,
    _ label: String,
    matchReason: Bool = true
) throws {
    do {
        _ = try ArgumentParser.parse(
            argv,
            command: try MutedFixture.spec()
        )
    } catch let error as ArgumentParseError {
        if !matchReason,
           case .invalid_value(let name, let value, _) = error,
           case .invalid_value(let expectedName, let expectedValue, _) = expected {
            try Expect.equal(
                [
                    name.rawValue,
                    value,
                ],
                [
                    expectedName.rawValue,
                    expectedValue,
                ],
                label
            )

            return
        }

        try Expect.equal(
            error,
            expected,
            label
        )

        return
    }

    try Expect.true(
        false,
        "\(label).should-throw"
    )
}
