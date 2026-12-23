import Arguments
import Foundation
import Testing

enum ManualModeFixture: String, ArgumentValue, CaseIterable {
    case debug
    case release
}

struct ManualOptionsFixture: ArgumentGroup {
    @Opt("limit", default: nil, help: "At most this many")
    var limit: Int?

    @Opt("label", default: "all")
    var label: String

    init() {}
}

extension ArgumentTestSuite {
    static func manualToolFixture() throws -> CommandSpec {
        try cmd("tool") {
            about("Looks after things.")

            try cmd("renew") {
                about("Renew what is due, or one thing by name.")

                arg(
                    "name",
                    as: String.self,
                    arity: .optional,
                    help: "A name from the list"
                )

                opt(
                    "jobs",
                    short: "j",
                    as: Int.self,
                    default: 4,
                    help: "How many at once"
                )

                opt(
                    "mode",
                    as: ManualModeFixture.self
                )

                opt(
                    "ratio",
                    as: Double.self
                )

                flag(
                    "dry-run",
                    help: "Change nothing"
                )

                example(
                    "tool renew \"two words\" --jobs 2",
                    description: "Renew one thing."
                )

                example(
                    "tool renew --mode release | tee log"
                )
            }

            try cmd("status") {
                try params(
                    ManualOptionsFixture.self
                )
            }
        }
    }

    static func argumentHelpFixture() throws -> CommandSpec {
        try cmd("tool") {
            try cmd("compile") {
                opt(
                    "detail",
                    alias: "level",
                    short: "d",
                    as: ManualModeFixture.self,
                    default: .debug,
                    help: "How much to show"
                )

                opt(
                    "period",
                    as: String.self
                )

                flag("trace")

                try cmd("period") {
                    arg(
                        "year",
                        as: Int.self
                    )
                }
            }

            try cmd("list") {
                defaultChild("all")

                try cmd("all") {
                    opt(
                        "limit",
                        as: Int.self
                    )
                }
            }
        }
    }

    static var manualFlow: TestSuite {
        TestSuite(
            "manual",
            tags: ["manual", "help", "json", "examples"]
        ) {
            Test("value kinds come from the value types") {
                let renew = try manualToolFixture().children[0]
                let kinds = renew.params.compactMap { param -> String? in
                    switch param {
                    case .positional(let spec): "\(spec.name.rawValue)=\(spec.value.kind.name)"
                    case .option(let spec): "\(spec.name.rawValue)=\(spec.value.kind.name)"
                    default: nil
                    }
                }

                try Expect.equal(
                    kinds,
                    ["name=text", "jobs=integer", "mode=choice", "ratio=decimal"],
                    "manual.kinds"
                )

                guard case .option(let mode) = renew.params[2] else {
                    throw TestFlowAssertionFailure(label: "manual.mode", message: "expected an option", actual: "\(renew.params[2])", expected: "option")
                }

                try Expect.equal(
                    mode.value.kind.choices ?? [],
                    ["debug", "release"],
                    "manual.choices"
                )

                let status = try manualToolFixture().children[1]
                let manual = ArgumentManual(command: status, parents: ["tool"])
                try Expect.equal(
                    manual.command.arguments.map { "\($0.name)=\($0.value?.type ?? "-")" },
                    ["limit=integer", "label=text"],
                    "manual.typed-kinds"
                )
            }

            Test("the manual describes the whole tree") {
                let manual = ArgumentManual(command: try manualToolFixture())

                try Expect.equal(manual.schema, 1, "manual.schema")
                try Expect.equal(manual.tool, "tool", "manual.tool")
                try Expect.equal(manual.command.commands.map(\.name), ["renew", "status"], "manual.children")

                let renew = manual.command.commands[0]
                try Expect.equal(renew.path, ["tool", "renew"], "manual.path")
                try Expect.equal(renew.usage, "tool renew [<options>] [<name>]", "manual.usage")
                try Expect.equal(renew.abstract, "Renew what is due, or one thing by name.", "manual.abstract")

                let name = renew.arguments[0]
                try Expect.equal(name.kind, .positional, "manual.name.kind")
                try Expect.equal(name.required, false, "manual.name.required")

                let jobs = renew.arguments[1]
                try Expect.equal(jobs.short, "j", "manual.jobs.short")
                try Expect.equal(jobs.default, "4", "manual.jobs.default")
                try Expect.equal(jobs.repeats, false, "manual.jobs.repeats")

                let dryRun = renew.arguments[4]
                try Expect.equal(dryRun.kind, .flag, "manual.flag.kind")
                try Expect.equal(dryRun.default, "false", "manual.flag.default")
                try Expect.equal(dryRun.negatable, true, "manual.flag.negatable")
                try Expect.equal(dryRun.mute, "--/dry-run", "manual.flag.mute")
                try Expect.isNil(dryRun.value, "manual.flag.value")

                try Expect.equal(renew.examples.first?.description, "Renew one thing.", "manual.example")
            }

            Test("the JSON leaves out what is empty and reads back") {
                let json = try ArgumentManual(command: try manualToolFixture()).json()

                try Expect.doesNotContain(json, "\"aliases\"", "manual.json.no-aliases")
                try Expect.doesNotContain(json, "\"rules\"", "manual.json.no-rules")
                try Expect.contains(json, "\"commands\" : [", "manual.json.commands")
                try Expect.contains(json, "\"choices\" : [", "manual.json.choices")

                let decoded = try JSONDecoder().decode(ArgumentManual.self, from: Data(json.utf8))
                try Expect.equal(decoded, ArgumentManual(command: try manualToolFixture()), "manual.json.round-trip")
            }

            Test("help --json prints the manual, only when help is asked") {
                let application = ArgumentApplication(spec: try manualToolFixture()) {}

                let whole = try application.helpOutput(for: ["help", "--json"]) ?? ""
                let decoded = try JSONDecoder().decode(ArgumentManual.self, from: Data(whole.utf8))
                try Expect.equal(decoded.command.name, "tool", "help-json.root")

                for arguments in [["help", "renew", "--json"], ["renew", "--help", "--json"]] {
                    let part = try application.helpOutput(for: arguments) ?? ""
                    let renew = try JSONDecoder().decode(ArgumentManual.self, from: Data(part.utf8))
                    try Expect.equal(renew.tool, "tool", "help-json.tool")
                    try Expect.equal(renew.command.path, ["tool", "renew"], "help-json.path")
                }

                try Expect.isNil(try application.helpOutput(for: ["renew", "--json"]), "help-json.not-asked")
                try Expect.contains(try application.helpOutput(for: ["help"]) ?? "", "USAGE: tool", "help-json.text")
            }

            Test("examples are checked against the tool") {
                try Expect.isEmpty(try manualToolFixture().exampleProblems(), "examples.good")

                let broken = try cmd("tool") {
                    try cmd("renew") {
                        opt("jobs", as: Int.self)
                        example("tool renew --jobs four")
                        example("tool status")
                        example("other renew")
                        example("tool renew \"unclosed")
                        example("tool renew --nope")
                    }

                    try cmd("status") {}
                }

                let reasons = broken.exampleProblems().map(\.reason)
                try Expect.equal(reasons.count, 5, "examples.count")
                try Expect.hasPrefix(reasons[0], "It doesn't parse", "examples.bad-value")
                try Expect.equal(reasons[1], "It runs 'tool status', not 'tool renew'.", "examples.wrong-command")
                try Expect.equal(reasons[2], "It doesn't start with 'tool'.", "examples.wrong-tool")
                try Expect.equal(reasons[3], "Its quotes don't close.", "examples.quotes")
                try Expect.hasPrefix(reasons[4], "It doesn't parse", "examples.unknown-option")
            }

            Test("help --check-examples passes or fails the process") {
                let good = ArgumentApplication(spec: try manualToolFixture()) {}
                try Expect.equal(try good.helpOutput(for: ["help", "--check-examples"]), "2 examples checked; all work.", "check.good")

                let broken = ArgumentApplication(spec: try cmd("tool") {
                    try cmd("go") {
                        example("tool go --nope")
                    }
                }) {}
                do {
                    _ = try broken.helpOutput(for: ["help", "--check-examples"])
                    throw TestFlowAssertionFailure(label: "check.broken", message: "expected it to throw", actual: "no error", expected: "broken_examples")
                } catch let error as ArgumentApplicationError {
                    guard case .broken_examples(let problems) = error else { throw error }
                    try Expect.equal(problems.map(\.example), ["tool go --nope"], "check.broken.which")
                    try Expect.contains(error.localizedDescription, "1 example doesn't work", "check.broken.message")
                }
            }

            Test("command help lists the allowed values") {
                let application = ArgumentApplication(spec: try argumentHelpFixture()) {}
                let page = try application.helpOutput(for: ["help", "compile"]) ?? ""

                try Expect.contains(page, "How much to show debug | release (default: debug)", "choices.row")
                try Expect.contains(page, "Write --/name or -/n to mute an option or flag", "options.mute-footer")

                let bare = try application.helpOutput(for: ["help"]) ?? ""
                try Expect.false(bare.contains("--/name"), "options.mute-footer.only-with-options")
            }

            Test("every form of asking gives the argument's page") {
                let application = ArgumentApplication(spec: try argumentHelpFixture()) {}
                let expected = """
                -d, --detail, --level <detail>   (tool compile)

                  How much to show

                  TYPE:      choice
                  VALUES:    debug, release
                  DEFAULT:   debug
                  MUTE:      --/detail, -/d
                """

                for arguments in [
                    ["help", "compile", "--detail"],
                    ["help", "compile", "--detail=release"],
                    ["help", "compile", "--level"],
                    ["help", "compile", "-d"],
                    ["help", "compile", "detail"],
                    ["help", "compile", "detail", "--help"],
                    ["compile", "--detail", "--help"],
                    ["compile", "-h", "-d"],
                    ["help", "compile", "--/detail"],
                    ["help", "compile", "-/d"],
                    ["compile", "--/detail", "--help"],
                ] {
                    try Expect.equal(
                        try application.helpOutput(for: arguments),
                        expected,
                        "argument-page.\(arguments.joined(separator: " "))"
                    )
                }

                let flag = try application.helpOutput(for: ["help", "compile", "--no-trace"]) ?? ""
                try Expect.contains(flag, "TYPE:      flag", "argument-page.flag")
                try Expect.contains(flag, "TURN OFF:  --no-trace", "argument-page.negation")
                try Expect.contains(flag, "MUTE:      --/trace", "argument-page.mute")

                let positional = try application.helpOutput(for: ["help", "compile", "period", "year"]) ?? ""
                try Expect.hasPrefix(positional, "<year>   (tool compile period)", "argument-page.positional")
                try Expect.contains(positional, "REQUIRED:  yes", "argument-page.required")
            }

            Test("argument help reaches default commands and prefers subcommands") {
                let application = ArgumentApplication(spec: try argumentHelpFixture()) {}

                try Expect.hasPrefix(
                    try application.helpOutput(for: ["help", "list", "--limit"]) ?? "",
                    "--limit <limit>   (tool list all)",
                    "argument-help.default-command"
                )
                try Expect.hasPrefix(
                    try application.helpOutput(for: ["help", "compile", "period"]) ?? "",
                    "USAGE: tool compile period",
                    "argument-help.subcommand-wins"
                )
                try Expect.hasPrefix(
                    try application.helpOutput(for: ["help", "compile", "--period"]) ?? "",
                    "--period <period>",
                    "argument-help.dashes-pick-the-option"
                )
            }

            Test("a half-typed line with --help still gets the command's page") {
                let application = ArgumentApplication(spec: try argumentHelpFixture()) {}

                for arguments in [
                    ["compile", "--detail", "release", "--help"],
                    ["compile", "period", "year", "--help"],
                    ["compile", "period", "--", "--help"],
                ] {
                    try Expect.hasPrefix(
                        try application.helpOutput(for: arguments) ?? "",
                        "USAGE: tool compile",
                        "half-typed.\(arguments.joined(separator: " "))"
                    )
                }
            }

            Test("unknown arguments are errors that point to where they exist") {
                let application = ArgumentApplication(spec: try argumentHelpFixture()) {}

                func message(
                    _ arguments: [String]
                ) -> String {
                    do {
                        return try application.helpOutput(for: arguments) ?? "nil"
                    } catch {
                        return error.localizedDescription
                    }
                }

                try Expect.equal(message(["help", "compile", "--nope"]), "Unknown option '--nope'.", "unknown.option")
                try Expect.equal(message(["compile", "--nope", "--help"]), "Unknown option '--nope'.", "unknown.trailing")
                try Expect.equal(message(["help", "nope"]), "Unknown command 'nope'.", "unknown.command")
                try Expect.equal(message(["help", "compile", "period", "nope"]), "Unexpected argument 'nope'.", "unknown.leaf")
                try Expect.equal(message(["help", "compile", "detail", "x"]), "Unexpected argument 'x'.", "unknown.extra")
                try Expect.equal(
                    message(["help", "detail"]),
                    "No 'detail' here. Try:\n  tool help compile detail",
                    "unknown.elsewhere"
                )
            }

            Test("argument help --json has the argument and its command") {
                let application = ArgumentApplication(spec: try argumentHelpFixture()) {}
                let json = try application.helpOutput(for: ["help", "compile", "--detail", "--json"]) ?? ""
                let page = try JSONDecoder().decode(ArgumentManual.ArgumentPage.self, from: Data(json.utf8))

                try Expect.equal(page.tool, "tool", "argument-json.tool")
                try Expect.equal(page.path, ["tool", "compile"], "argument-json.path")
                try Expect.equal(page.argument.value?.choices ?? [], ["debug", "release"], "argument-json.choices")
            }
        }
    }
}
