/// An example in a command's help that doesn't do what it shows.
public struct ArgumentExampleProblem: Sendable, Hashable, CustomStringConvertible {
    /// The command the example belongs to, the tool first.
    public let command: [String]
    public let example: String
    public let reason: String

    public var description: String {
        "\(command.joined(separator: " ")): \(example)\n  \(reason)"
    }
}

public extension CommandSpec {
    /// Parses every example in this tool against the tool itself. An example has to start with
    /// the tool's name, parse, and land on the command it is listed under (or its default command).
    /// Only the first command of an example is checked: it stops at `|`, `&&`, `||`, `;`, `>` and `<`.
    /// Call it from a tool's tests, so a stale example fails the build.
    func exampleProblems() -> [ArgumentExampleProblem] {
        var problems: [ArgumentExampleProblem] = []
        collectExampleProblems(
            in: self,
            parents: [],
            into: &problems
        )
        return problems
    }
}

private extension CommandSpec {
    func collectExampleProblems(
        in command: CommandSpec,
        parents: [CommandName],
        into problems: inout [ArgumentExampleProblem]
    ) {
        let path = (parents + [command.name]).map(\.rawValue)

        for example in command.examples {
            if let reason = exampleProblem(example.text, at: path) {
                problems.append(
                    ArgumentExampleProblem(
                        command: path,
                        example: example.text,
                        reason: reason
                    )
                )
            }
        }

        for child in command.children {
            collectExampleProblems(
                in: child,
                parents: parents + [command.name],
                into: &problems
            )
        }
    }

    func exampleProblem(
        _ text: String,
        at path: [String]
    ) -> String? {
        let words: [String]
        switch ExampleWords.split(text) {
        case .words(let split):
            words = split
        case .unbalanced:
            return "Its quotes don't close."
        }

        let toolNames = [name.rawValue] + aliases.map(\.rawValue)
        guard let first = words.first, toolNames.contains(first) else {
            return "It doesn't start with '\(name.rawValue)'."
        }

        let invocation: ParsedInvocation
        do {
            invocation = try Arguments.parse(
                Array(words.dropFirst()),
                spec: self
            )
        } catch {
            return "It doesn't parse: \(error.localizedDescription)"
        }

        let landed = invocation.commandPath.map(\.rawValue)
        guard landed.starts(with: path) else {
            return "It runs '\(landed.joined(separator: " "))', not '\(path.joined(separator: " "))'."
        }

        return nil
    }
}

enum ExampleWords {
    enum Result: Equatable {
        case words([String])
        case unbalanced
    }

    static let stops: Set<String> = ["|", "||", "&&", ";", ">", ">>", "<", "&"]

    /// Shell-like words: single quotes keep everything, double quotes and backslashes the usual way.
    static func split(
        _ text: String
    ) -> Result {
        var words: [String] = []
        var current = ""
        var inWord = false
        var quote: Character?
        var escaped = false

        for character in text {
            if escaped {
                current.append(character)
                escaped = false
                continue
            }

            if let open = quote {
                if character == open {
                    quote = nil
                } else if character == "\\" && open == "\"" {
                    escaped = true
                } else {
                    current.append(character)
                }
                continue
            }

            switch character {
            case "\"", "'":
                quote = character
                inWord = true
            case "\\":
                escaped = true
                inWord = true
            case " ", "\t", "\n":
                if inWord {
                    if stops.contains(current) {
                        return .words(words)
                    }
                    words.append(current)
                    current = ""
                    inWord = false
                }
            default:
                current.append(character)
                inWord = true
            }
        }

        if quote != nil || escaped {
            return .unbalanced
        }

        if inWord && !stops.contains(current) {
            words.append(current)
        }

        return .words(words)
    }
}
