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
        }
    }
}
