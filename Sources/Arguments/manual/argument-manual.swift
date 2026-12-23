import Foundation

/// A tool's commands, arguments, options, flags and examples as data: what `help` shows,
/// for docs pages and other tools to read. `<tool> help --json` prints it.
///
/// Empty or unknown fields are left out, except `arguments`, `examples` and `commands`,
/// which are always there. A new field keeps the schema; a renamed or removed one changes it.
public struct ArgumentManual: Codable, Sendable, Hashable {
    public static let currentSchema = 1

    public let schema: Int
    public let tool: String
    public let command: Command

    /// The manual of `command`, which sits under `parents` (the tool first) or is the tool itself.
    public init(
        command: CommandSpec,
        parents: [CommandName] = []
    ) {
        self.schema = Self.currentSchema
        self.tool = (parents.first ?? command.name).rawValue
        self.command = Command(
            command,
            parents: parents
        )
    }

    public func json() throws -> String {
        try Self.json(self)
    }

    private static func json(
        _ value: some Encodable
    ) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return String(
            decoding: try encoder.encode(value),
            as: UTF8.self
        )
    }

    /// One argument and the command it belongs to: `<tool> help <command> --<option> --json`.
    public struct ArgumentPage: Codable, Sendable, Hashable {
        public let schema: Int
        public let tool: String
        public let path: [String]
        public let argument: Argument

        /// `path` is the command's, the tool first.
        init(
            argument: Argument,
            path: [CommandName]
        ) {
            self.schema = ArgumentManual.currentSchema
            self.tool = path.first?.rawValue ?? ""
            self.path = path.map(\.rawValue)
            self.argument = argument
        }

        public func json() throws -> String {
            try ArgumentManual.json(self)
        }
    }

    public struct Command: Codable, Sendable, Hashable {
        public let name: String
        public let path: [String]
        public let aliases: [String]?
        public let abstract: String?
        public let discussion: String?
        public let usage: String
        public let defaultCommand: String?
        public let arguments: [Argument]
        public let examples: [Example]
        public let rules: [Rule]?
        public let commands: [Command]

        enum CodingKeys: String, CodingKey {
            case name, path, aliases, abstract, discussion, usage, arguments, examples, rules, commands
            case defaultCommand = "default_command"
        }

        init(
            _ spec: CommandSpec,
            parents: [CommandName]
        ) {
            let path = parents + [spec.name]
            self.name = spec.name.rawValue
            self.path = path.map(\.rawValue)
            self.aliases = spec.aliases.isEmpty ? nil : spec.aliases.map(\.rawValue)
            self.abstract = spec.abstract.nonEmpty
            self.discussion = spec.discussion.nonEmpty
            self.usage = ArgumentHelpRenderer().usageLine(
                command: spec,
                path: parents
            )
            self.defaultCommand = spec.defaultChild?.rawValue
            self.arguments = Argument.list(
                spec.params,
                group: nil
            )
            self.examples = spec.examples.map {
                Example(
                    text: $0.text,
                    description: $0.description.nonEmpty
                )
            }
            self.rules = spec.rules.isEmpty ? nil : spec.rules.map {
                Rule(
                    name: $0.name,
                    params: $0.params.map(\.rawValue)
                )
            }
            self.commands = spec.children.map {
                Command(
                    $0,
                    parents: path
                )
            }
        }
    }

    public struct Argument: Codable, Sendable, Hashable {
        public enum Kind: String, Codable, Sendable, Hashable {
            case positional
            case option
            case flag
        }

        public let kind: Kind
        public let name: String
        public let aliases: [String]?
        public let short: String?
        public let required: Bool?
        public let repeats: Bool?
        public let value: Value?
        public let `default`: String?
        public let negatable: Bool?
        /// How to mute it (`--/name`): checked, values included, but not applied. Options and flags only.
        public let mute: String?
        public let group: String?
        public let help: String?

        static func list(
            _ params: [ParamSpec],
            group: String?
        ) -> [Argument] {
            params.flatMap { param -> [Argument] in
                switch param {
                case .positional(let spec):
                    [Argument(positional: spec, group: group)]
                case .option(let spec):
                    [Argument(option: spec, group: group)]
                case .flag(let spec):
                    [Argument(flag: spec, group: group)]
                case .group(let spec):
                    list(spec.params, group: spec.name.nonEmpty ?? group)
                }
            }
        }

        init(
            positional spec: PositionalSpec,
            group: String?
        ) {
            self.kind = .positional
            self.name = spec.name.rawValue
            self.aliases = nil
            self.short = nil
            self.required = spec.arity == .required
            self.repeats = spec.arity == .variadic
            self.value = Value(spec.value)
            self.default = spec.defaultValue
            self.negatable = nil
            self.mute = nil
            self.group = group
            self.help = spec.help.nonEmpty
        }

        init(
            option spec: OptionSpec,
            group: String?
        ) {
            self.kind = .option
            self.name = spec.name.rawValue
            self.aliases = spec.aliases.isEmpty ? nil : spec.aliases.map(\.rawValue)
            self.short = spec.short.map(String.init)
            self.required = spec.arity == .required
            self.repeats = spec.take != .one
            self.value = Value(spec.value)
            self.default = spec.defaultValue
            self.negatable = nil
            self.mute = "--/\(spec.name.rawValue)"
            self.group = group
            self.help = spec.help.nonEmpty
        }

        init(
            flag spec: FlagSpec,
            group: String?
        ) {
            self.kind = .flag
            self.name = spec.name.rawValue
            self.aliases = spec.aliases.isEmpty ? nil : spec.aliases.map(\.rawValue)
            self.short = spec.short.map(String.init)
            self.required = nil
            self.repeats = nil
            self.value = nil
            self.default = spec.defaultValue ? "true" : "false"
            self.negatable = spec.negation == .automatic
            self.mute = "--/\(spec.name.rawValue)"
            self.group = group
            self.help = spec.help.nonEmpty
        }
    }

    public struct Value: Codable, Sendable, Hashable {
        public let name: String
        public let type: String
        public let choices: [String]?

        init(
            _ spec: ValueSpec
        ) {
            self.name = spec.name
            self.type = spec.kind.name
            self.choices = spec.kind.choices
        }
    }

    public struct Example: Codable, Sendable, Hashable {
        public let text: String
        public let description: String?
    }

    public struct Rule: Codable, Sendable, Hashable {
        public let name: String
        public let params: [String]
    }
}

private extension Optional where Wrapped == String {
    var nonEmpty: String? {
        guard let self, !self.isEmpty else { return nil }
        return self
    }
}
