import Foundation

public enum ArgumentApplicationError: Error, LocalizedError, Sendable, Equatable {
    case unhandled_command([String])
    case broken_examples([ArgumentExampleProblem])
    /// Help was asked for an argument that only these commands (paths, the tool first) have.
    case argument_of_other_commands(String, [[String]])

    public var errorDescription: String? {
        switch self {
        case .unhandled_command(let path):
            let renderedPath = path.joined(
                separator: " "
            )

            return "Unhandled command '\(renderedPath)'."

        case .broken_examples(let problems):
            return "\(problems.count) example\(problems.count == 1 ? " doesn't" : "s don't") work:\n"
                + problems.map(\.description).joined(separator: "\n")

        case .argument_of_other_commands(let word, let paths):
            let shown = paths.prefix(5).map { path in
                let help = [path[0], "help"] + path.dropFirst() + [word]
                return "\n  \(help.joined(separator: " "))"
            }
            let more = paths.count - shown.count

            return "No '\(word)' here. Try:"
                + shown.joined()
                + (more > 0 ? "\n  and \(more) more" : "")
        }
    }
}
