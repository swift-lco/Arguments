import Foundation

public enum ArgumentApplicationError: Error, LocalizedError, Sendable, Equatable {
    case unhandled_command([String])
    case broken_examples([ArgumentExampleProblem])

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
        }
    }
}
