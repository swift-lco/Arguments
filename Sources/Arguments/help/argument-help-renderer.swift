public struct ArgumentHelpRendererConfiguration: Sendable {
    public var width: Int
    public var descriptionColumn: Int

    public init(
        width: Int = 78,
        descriptionColumn: Int = 28
    ) {
        self.width = width
        self.descriptionColumn = descriptionColumn
    }
}

public struct ArgumentHelpRenderer: Sendable {
    public var configuration: ArgumentHelpRendererConfiguration

    public init(
        configuration: ArgumentHelpRendererConfiguration = .init()
    ) {
        self.configuration = configuration
    }

    public func render(
        command: CommandSpec,
        path: [CommandName] = []
    ) -> String {
        let components = commandPathComponents(
            command: command,
            path: path
        )

        var lines: [String] = []

        appendOverview(
            command.abstract,
            to: &lines
        )

        appendUsage(
            command: command,
            components: components,
            to: &lines
        )

        appendRowsSection(
            "ARGUMENTS:",
            rows: positionalRows(command),
            to: &lines
        )

        appendRowsSection(
            "OPTIONS:",
            rows: optionRows(command) + flagRows(command) + helpRows(),
            footer: mutingFooter(command),
            to: &lines
        )

        appendRowsSection(
            "SUBCOMMANDS:",
            rows: commandRows(command),
            footer: subcommandFooter(
                components: components,
                command: command
            ),
            to: &lines
        )

        appendTextSection(
            "DISCUSSION:",
            text: command.discussion,
            to: &lines
        )

        appendExamples(
            command.examples,
            to: &lines
        )

        return lines
            .trimmingTrailingEmptyLines()
            .joined(
                separator: "\n"
            )
    }
}

private extension ArgumentHelpRenderer {
    struct HelpRow {
        var name: String
        var description: String?

        init(
            _ name: String,
            _ description: String? = nil
        ) {
            self.name = name
            self.description = description
        }
    }

    func commandPathComponents(
        command: CommandSpec,
        path: [CommandName]
    ) -> [String] {
        (path + [command.name]).map(\.rawValue)
    }

    func commandPath(
        _ components: [String]
    ) -> String {
        components.joined(
            separator: " "
        )
    }

    func appendOverview(
        _ overview: String?,
        to lines: inout [String]
    ) {
        guard let overview,
              !overview.isEmpty else {
            return
        }

        appendPrefixedParagraph(
            prefix: "OVERVIEW:",
            text: overview,
            to: &lines
        )
    }

    func appendUsage(
        command: CommandSpec,
        components: [String],
        to lines: inout [String]
    ) {
        appendBlankIfNeeded(
            to: &lines
        )

        appendPrefixedParagraph(
            prefix: "USAGE:",
            text: "\(commandPath(components))\(usageSuffix(for: command))",
            to: &lines
        )
    }

    func usageSuffix(
        for command: CommandSpec
    ) -> String {
        var parts: [String] = []

        if hasUserFacingOptions(command) {
            parts.append("[<options>]")
        }

        for positional in positionals(command) {
            parts.append(
                usageName(
                    for: positional
                )
            )
        }

        if !command.children.isEmpty {
            parts.append("<subcommand>")
        }

        guard !parts.isEmpty else {
            return ""
        }

        return " " + parts.joined(
            separator: " "
        )
    }

    func hasUserFacingOptions(
        _ command: CommandSpec
    ) -> Bool {
        !options(command).isEmpty || !flags(command).isEmpty
    }

    /// Muting (`--/name`, `-/n`) works for every option and flag, so it is told once per page.
    func mutingFooter(
        _ command: CommandSpec
    ) -> String? {
        guard hasUserFacingOptions(command) else {
            return nil
        }

        return "Write --/name or -/n to mute an option or flag: it is checked, values included, but not applied."
    }

    func usageName(
        for positional: PositionalSpec
    ) -> String {
        switch positional.arity {
        case .required:
            "<\(positional.name.rawValue)>"

        case .optional:
            "[<\(positional.name.rawValue)>]"

        case .variadic:
            "[<\(positional.name.rawValue)> ...]"
        }
    }

    func displayName(
        for positional: PositionalSpec
    ) -> String {
        "<\(positional.name.rawValue)>"
    }

    func positionals(
        _ command: CommandSpec
    ) -> [PositionalSpec] {
        command.params.flattenedParams.compactMap { param in
            if case .positional(let positional) = param {
                return positional
            }

            return nil
        }
    }

    func options(
        _ command: CommandSpec
    ) -> [OptionSpec] {
        command.params.flattenedParams.compactMap { param in
            if case .option(let option) = param {
                return option
            }

            return nil
        }
    }

    func flags(
        _ command: CommandSpec
    ) -> [FlagSpec] {
        command.params.flattenedParams.compactMap { param in
            if case .flag(let flag) = param {
                return flag
            }

            return nil
        }
    }

    func positionalRows(
        _ command: CommandSpec
    ) -> [HelpRow] {
        positionals(command).map { positional in
            HelpRow(
                displayName(for: positional),
                described(
                    help: positional.help,
                    choices: positional.value.kind.choices,
                    defaultValue: positional.defaultValue
                )
            )
        }
    }

    func optionRows(
        _ command: CommandSpec
    ) -> [HelpRow] {
        options(command).map { option in
            HelpRow(
                "\(optionNames(option)) <\(option.name.rawValue)>",
                described(
                    help: option.help,
                    choices: option.value.kind.choices,
                    defaultValue: option.defaultValue
                )
            )
        }
    }

    func optionNames(
        _ option: OptionSpec
    ) -> String {
        names(
            canonical: option.name,
            aliases: option.aliases,
            short: option.short
        )
    }

    func flagRows(
        _ command: CommandSpec
    ) -> [HelpRow] {
        flags(command).map { flag in
            HelpRow(
                flagNames(flag),
                described(
                    help: flag.help,
                    defaultValue: flag.defaultValue ? "true" : nil
                )
            )
        }
    }

    func flagNames(
        _ flag: FlagSpec
    ) -> String {
        names(
            canonical: flag.name,
            aliases: flag.aliases,
            short: flag.short
        )
    }

    func names(
        canonical: ParamName,
        aliases: [ParamName],
        short: Character?
    ) -> String {
        let longNames = ([canonical] + aliases).map {
            "--\($0.rawValue)"
        }

        if let short {
            return (["-\(short)"] + longNames).joined(
                separator: ", "
            )
        }

        return longNames.joined(
            separator: ", "
        )
    }

    func helpRows() -> [HelpRow] {
        [
            HelpRow(
                "-h, --help",
                "Show help information."
            ),
        ]
    }

    func commandRows(
        _ command: CommandSpec
    ) -> [HelpRow] {
        command.children.map { child in
            HelpRow(
                commandNames(child),
                child.abstract
            )
        }
    }

    func commandNames(
        _ command: CommandSpec
    ) -> String {
        ([command.name.rawValue] + command.aliases.map(\.rawValue))
            .joined(separator: ", ")
    }

    func subcommandFooter(
        components: [String],
        command: CommandSpec
    ) -> String? {
        guard !command.children.isEmpty,
              let root = components.first else {
            return nil
        }

        let tail = components.dropFirst()
        let helpPath = ([root, "help"] + tail + ["<subcommand>"]).joined(
            separator: " "
        )

        return "See '\(helpPath)' for detailed help."
    }

    func appendExamples(
        _ examples: [CommandExample],
        to lines: inout [String]
    ) {
        guard !examples.isEmpty else {
            return
        }

        appendBlankIfNeeded(
            to: &lines
        )

        lines.append("EXAMPLES:")

        for example in examples {
            lines.append(
                "  \(example.text)"
            )

            if let description = example.description,
               !description.isEmpty {
                for line in wrapped(
                    description,
                    width: max(
                        20,
                        configuration.width - 4
                    )
                ) {
                    lines.append(
                        "    \(line)"
                    )
                }
            }
        }
    }

    func appendTextSection(
        _ title: String,
        text: String?,
        to lines: inout [String]
    ) {
        guard let text,
              !text.isEmpty else {
            return
        }

        appendBlankIfNeeded(
            to: &lines
        )

        lines.append(title)

        for line in wrapped(
            text,
            width: max(
                20,
                configuration.width - 2
            )
        ) {
            lines.append(
                "  \(line)"
            )
        }
    }

    func appendRowsSection(
        _ title: String,
        rows: [HelpRow],
        footer: String? = nil,
        to lines: inout [String]
    ) {
        guard !rows.isEmpty else {
            return
        }

        appendBlankIfNeeded(
            to: &lines
        )

        lines.append(title)

        for row in rows {
            appendRow(
                row,
                to: &lines
            )
        }

        if let footer,
           !footer.isEmpty {
            lines.append("")

            for line in wrapped(
                footer,
                width: max(
                    20,
                    configuration.width - 2
                )
            ) {
                lines.append(
                    "  \(line)"
                )
            }
        }
    }

    func appendRow(
        _ row: HelpRow,
        to lines: inout [String]
    ) {
        let namePrefix = "  \(row.name)"

        guard let description = row.description,
              !description.isEmpty else {
            lines.append(namePrefix)
            return
        }

        let column = configuration.descriptionColumn

        if namePrefix.count + 1 >= column {
            lines.append(namePrefix)

            for line in wrapped(
                description,
                width: max(
                    20,
                    configuration.width - column
                )
            ) {
                lines.append(
                    "\(spaces(column))\(line)"
                )
            }

            return
        }

        let initialPrefix = namePrefix + spaces(
            column - namePrefix.count
        )

        let descriptionLines = wrapped(
            description,
            width: max(
                20,
                configuration.width - column
            )
        )

        guard let first = descriptionLines.first else {
            lines.append(namePrefix)
            return
        }

        lines.append(
            "\(initialPrefix)\(first)"
        )

        for line in descriptionLines.dropFirst() {
            lines.append(
                "\(spaces(column))\(line)"
            )
        }
    }

    func appendPrefixedParagraph(
        prefix: String,
        text: String,
        to lines: inout [String]
    ) {
        let firstLineWidth = max(
            20,
            configuration.width - prefix.count - 1
        )

        let textLines = wrapped(
            text,
            width: firstLineWidth
        )

        guard let first = textLines.first else {
            lines.append(prefix)
            return
        }

        lines.append(
            "\(prefix) \(first)"
        )

        let continuationPrefix = spaces(
            prefix.count + 1
        )

        for line in textLines.dropFirst() {
            lines.append(
                "\(continuationPrefix)\(line)"
            )
        }
    }

    func appendBlankIfNeeded(
        to lines: inout [String]
    ) {
        guard !lines.isEmpty,
              lines.last != "" else {
            return
        }

        lines.append("")
    }

    func described(
        help: String?,
        choices: [String]? = nil,
        defaultValue: String?
    ) -> String? {
        var parts: [String] = []

        if let help,
           !help.isEmpty {
            parts.append(help)
        }

        if let choices,
           !choices.isEmpty {
            parts.append(
                listed(choices)
            )
        }

        if let defaultValue {
            parts.append(
                "(default: \(defaultValue))"
            )
        }

        return parts.isEmpty ? nil : parts.joined(
            separator: " "
        )
    }

    /// `a | b | c`. A long list is cut; the argument's own page has all of it.
    func listed(
        _ choices: [String]
    ) -> String {
        let limit = 8

        guard choices.count > limit else {
            return choices.joined(
                separator: " | "
            )
        }

        return choices.prefix(limit).joined(
            separator: " | "
        ) + " | … (\(choices.count) values)"
    }

    func wrapped(
        _ text: String,
        width: Int
    ) -> [String] {
        let targetWidth = max(
            1,
            width
        )

        var lines: [String] = []

        for paragraph in text.split(
            separator: "\n",
            omittingEmptySubsequences: false
        ) {
            if paragraph.isEmpty {
                lines.append("")
                continue
            }

            lines.append(
                contentsOf: wrappedParagraph(
                    String(paragraph),
                    width: targetWidth
                )
            )
        }

        return lines
    }

    func wrappedParagraph(
        _ text: String,
        width: Int
    ) -> [String] {
        var lines: [String] = []
        var current = ""

        for rawWord in text.split(separator: " ") {
            let word = String(rawWord)

            if current.isEmpty {
                current = word
                continue
            }

            if current.count + 1 + word.count <= width {
                current += " \(word)"
                continue
            }

            lines.append(current)
            current = word
        }

        if !current.isEmpty {
            lines.append(current)
        }

        return lines
    }

    func spaces(
        _ count: Int
    ) -> String {
        String(
            repeating: " ",
            count: max(
                0,
                count
            )
        )
    }
}

private extension Array where Element == String {
    func trimmingTrailingEmptyLines() -> [String] {
        var result = self

        while result.last == "" {
            result.removeLast()
        }

        return result
    }
}

extension ArgumentHelpRenderer {
    /// The usage line without its `USAGE:` prefix, as the manual carries it.
    func usageLine(
        command: CommandSpec,
        path: [CommandName]
    ) -> String {
        let components = commandPathComponents(
            command: command,
            path: path
        )

        return "\(commandPath(components))\(usageSuffix(for: command))"
    }

    /// The page of one argument; `path` is its command's, the tool first.
    func render(
        argument: ArgumentManual.Argument,
        path: [CommandName]
    ) -> String {
        var lines = [
            "\(title(argument))   (\(commandPath(path.map(\.rawValue))))",
        ]

        if let help = argument.help {
            lines.append("")
            lines.append(
                contentsOf: wrapped(
                    help,
                    width: configuration.width - 2
                ).map {
                    "  \($0)"
                }
            )
        }

        lines.append("")

        for (label, text) in facts(argument) {
            let prefix = "  \(label):"
            let column = 13

            for (index, line) in wrapped(
                text,
                width: configuration.width - column
            ).enumerated() {
                lines.append(
                    index == 0
                        ? prefix + spaces(column - prefix.count) + line
                        : spaces(column) + line
                )
            }
        }

        return lines.joined(
            separator: "\n"
        )
    }

    private func title(
        _ argument: ArgumentManual.Argument
    ) -> String {
        guard argument.kind != .positional else {
            return "<\(argument.name)>"
        }

        let names = names(
            canonical: ParamName(argument.name),
            aliases: (argument.aliases ?? []).map {
                ParamName($0)
            },
            short: argument.short?.first
        )

        return argument.kind == .option ? "\(names) <\(argument.name)>" : names
    }

    private func facts(
        _ argument: ArgumentManual.Argument
    ) -> [(String, String)] {
        var facts: [(String, String)] = []

        if let value = argument.value {
            facts.append(
                ("TYPE", value.type == ValueKind.custom.name ? value.name : value.type)
            )

            if let choices = value.choices,
               !choices.isEmpty {
                facts.append(
                    ("VALUES", choices.joined(separator: ", "))
                )
            }
        } else {
            facts.append(
                ("TYPE", "flag")
            )
        }

        if let defaultValue = argument.default {
            facts.append(
                ("DEFAULT", defaultValue.isEmpty ? "\"\"" : defaultValue)
            )
        } else if argument.required == true {
            facts.append(
                ("REQUIRED", "yes")
            )
        }

        if argument.repeats == true {
            facts.append(
                ("REPEATS", "yes")
            )
        }

        if argument.negatable == true {
            facts.append(
                ("TURN OFF", "--no-\(argument.name)")
            )
        }

        if let mute = argument.mute {
            facts.append(
                ("MUTE", ([mute] + (argument.short.map { ["-/\($0)"] } ?? [])).joined(separator: ", "))
            )
        }

        return facts
    }
}
