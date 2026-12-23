/// What a `help` or `--help` call asks about: a command, or one argument of it.
///
/// `help compile --detail`, `help compile detail` and `compile --detail --help` ask about an argument.
/// A subcommand wins over an argument with the same bare name. After `--help` a bare word is
/// a value, not a name, and anything but a single option is a half-typed line: both get the command's page.
enum ArgumentHelpRequest {
    case command(CommandSpec, parents: [CommandName])
    case argument(ArgumentManual.Argument, path: [CommandName])

    enum Form {
        /// `help …`: every word names something, so what isn't known is an error.
        case command
        /// `… --help`: the words are a command line.
        case option
    }

    static func resolve(
        _ words: [String],
        root: CommandSpec,
        form: Form
    ) throws -> ArgumentHelpRequest {
        let place = HelpPlace.walk(
            words,
            root: root
        )

        guard let word = place.remaining.first else {
            return try commandPage(
                words,
                root: root
            )
        }

        let reference = ArgumentReference(
            word
        )

        if form == .option {
            guard place.remaining.count == 1,
                  let reference,
                  reference.isOption else {
                return try commandPage(
                    words,
                    root: root
                )
            }
        }

        if let reference,
           let found = place.argument(reference) {
            if place.remaining.count > 1 {
                throw ArgumentParseError.unexpected_argument(
                    place.remaining[1]
                )
            }

            return found
        }

        let elsewhere = reference.map {
            root.commandPaths(
                having: $0,
                parents: []
            )
        } ?? []

        guard elsewhere.isEmpty else {
            throw ArgumentApplicationError.argument_of_other_commands(
                word,
                elsewhere
            )
        }

        if word.hasPrefix("-") {
            throw ArgumentParseError.unknown_option(
                word
            )
        }

        throw place.command.children.isEmpty
            ? ArgumentParseError.unexpected_argument(word)
            : ArgumentParseError.unknown_command(word)
    }

    private static func commandPage(
        _ words: [String],
        root: CommandSpec
    ) throws -> ArgumentHelpRequest {
        let resolution = try CommandResolver.resolve(
            words,
            root: root
        )

        return .command(
            resolution.command,
            parents: Array(
                resolution.path.dropLast()
            )
        )
    }
}

/// How a call names an argument: `--detail`, `--detail=concise`, `-p` or `detail`.
/// A muted word (`--/detail`, `-/p`) names the argument it mutes.
private enum ArgumentReference {
    case long(String)
    case short(Character)
    case bare(String)

    init?(
        _ word: String
    ) {
        if let muted = MutedToken(word) {
            switch muted.form {
            case .long(let body):
                self.init("--" + body)

            case .short(let short):
                self = .short(short)
            }

            return
        }

        if word.hasPrefix("--") {
            let name = word
                .dropFirst(2)
                .prefix {
                    $0 != "="
                }

            guard !name.isEmpty else {
                return nil
            }

            self = .long(
                String(name)
            )
        } else if word.hasPrefix("-") {
            guard word.count == 2,
                  let short = word.last else {
                return nil
            }

            self = .short(short)
        } else {
            self = .bare(word)
        }
    }

    var isOption: Bool {
        if case .bare = self {
            return false
        }

        return true
    }

    func names(
        _ argument: ArgumentManual.Argument
    ) -> Bool {
        let longNames = [argument.name] + (argument.aliases ?? [])

        switch self {
        case .long(let name):
            guard argument.kind != .positional else {
                return false
            }

            return longNames.contains(name)
                || (argument.negatable == true && longNames.contains { "no-\($0)" == name })

        case .short(let short):
            return argument.short == String(short)

        case .bare(let name):
            return longNames.contains(name)
        }
    }
}

/// The command that the first words name, and the words after it.
private struct HelpPlace {
    var command: CommandSpec
    var path: [CommandName]
    var remaining: [String]

    static func walk(
        _ words: [String],
        root: CommandSpec
    ) -> HelpPlace {
        var place = HelpPlace(
            command: root,
            path: [root.name],
            remaining: words
        )

        if let first = words.first,
           root.isNamed(first) {
            place.remaining.removeFirst()
        }

        while let word = place.remaining.first,
              let next = place.withDefaults.lazy.compactMap({ $0.child(word) }).first {
            place = next
            place.remaining.removeFirst()
        }

        return place
    }

    /// This place, then the default commands it runs when no subcommand is given.
    var withDefaults: [HelpPlace] {
        var places = [self]

        while let last = places.last,
              let name = last.command.defaultChild,
              let next = last.child(name.rawValue) {
            places.append(next)
        }

        return places
    }

    func child(
        _ word: String
    ) -> HelpPlace? {
        command.children
            .first {
                $0.isNamed(word)
            }
            .map {
                HelpPlace(
                    command: $0,
                    path: path + [$0.name],
                    remaining: remaining
                )
            }
    }

    func argument(
        _ reference: ArgumentReference
    ) -> ArgumentHelpRequest? {
        for place in withDefaults {
            if let argument = place.command.argument(reference) {
                return .argument(
                    argument,
                    path: place.path
                )
            }
        }

        return nil
    }
}

private extension CommandSpec {
    func isNamed(
        _ word: String
    ) -> Bool {
        name.rawValue == word || aliases.contains {
            $0.rawValue == word
        }
    }

    func argument(
        _ reference: ArgumentReference
    ) -> ArgumentManual.Argument? {
        ArgumentManual.Argument
            .list(
                params,
                group: nil
            )
            .first(
                where: reference.names
            )
    }

    func commandPaths(
        having reference: ArgumentReference,
        parents: [String]
    ) -> [[String]] {
        let path = parents + [name.rawValue]
        let own = argument(reference) == nil ? [] : [path]

        return own + children.flatMap {
            $0.commandPaths(
                having: reference,
                parents: path
            )
        }
    }
}
