import Carbon
import Darwin
import Foundation

enum Action: String {
    case toggle
    case ja
    case en
    case current
    case list
}

struct Options {
    var quiet = false
    var japaneseSourceQuery: String?
    var action: Action
}

let preferredEnglishSourceIDs = [
    "com.apple.keylayout.ABC",
    "com.apple.keylayout.US"
]

let preferredJapaneseModeIDs = [
    "com.google.inputmethod.Japanese.Hiragana",
    "com.apple.inputmethod.Japanese.Hiragana"
]

let preferredJapaneseSourceIDs = [
    "com.google.inputmethod.Japanese.base",
    "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese",
    "com.apple.inputmethod.Kotoeri.KanaTyping.Japanese"
]

func usage() -> Never {
    let name = URL(fileURLWithPath: CommandLine.arguments[0]).lastPathComponent
    fputs(
        """
        Usage: \(name) [--quiet] [--ja-source SOURCE] toggle|ja|en|current|list

          toggle   Switch between Japanese and English
          ja       Select Japanese Hiragana input
          en       Select English input
          current  Print the current input source
          list     Print installed input sources

        Options:
          -q, --quiet
                   Suppress output
          --ja-source SOURCE, --japanese-source SOURCE
                   Select Japanese input source by source ID, mode ID, or localized name

        """,
        stderr
    )
    exit(64)
}

func parseOptions() -> Options {
    var quiet = false
    var japaneseSourceQuery: String?
    var action: Action?
    var arguments = CommandLine.arguments.dropFirst().makeIterator()

    while let argument = arguments.next() {
        switch argument {
        case "-q", "--quiet":
            quiet = true
        case "-h", "--help":
            usage()
        case "--ja-source", "--japanese-source":
            guard japaneseSourceQuery == nil,
                  let value = arguments.next(),
                  !value.hasPrefix("-") else {
                usage()
            }
            japaneseSourceQuery = value
        default:
            if let value = argument.optionValue(for: "--ja-source") ??
                argument.optionValue(for: "--japanese-source") {
                guard japaneseSourceQuery == nil, !value.isEmpty else {
                    usage()
                }
                japaneseSourceQuery = value
                continue
            }

            guard action == nil, let parsedAction = Action(rawValue: argument) else {
                usage()
            }
            action = parsedAction
        }
    }

    guard let action else {
        usage()
    }

    return Options(quiet: quiet, japaneseSourceQuery: japaneseSourceQuery, action: action)
}

extension String {
    func optionValue(for option: String) -> String? {
        let prefix = "\(option)="

        guard hasPrefix(prefix) else {
            return nil
        }

        return String(dropFirst(prefix.count))
    }
}

func silenceStandardError() {
    let fileDescriptor = open("/dev/null", O_WRONLY)
    guard fileDescriptor >= 0 else {
        return
    }

    _ = dup2(fileDescriptor, STDERR_FILENO)
    close(fileDescriptor)
}

func propertyValue(_ source: TISInputSource, _ key: CFString) -> CFTypeRef? {
    guard let pointer = TISGetInputSourceProperty(source, key) else {
        return nil
    }

    return Unmanaged<CFTypeRef>
        .fromOpaque(pointer)
        .takeUnretainedValue()
}

func propertyString(_ source: TISInputSource, _ key: CFString) -> String? {
    propertyValue(source, key) as? String
}

func propertyBool(_ source: TISInputSource, _ key: CFString) -> Bool? {
    guard let value = propertyValue(source, key) else {
        return nil
    }

    if CFGetTypeID(value) == CFBooleanGetTypeID() {
        return CFBooleanGetValue((value as! CFBoolean))
    }

    return (value as? NSNumber)?.boolValue
}

func sourceID(_ source: TISInputSource) -> String? {
    propertyString(source, kTISPropertyInputSourceID)
}

func inputModeID(_ source: TISInputSource) -> String? {
    propertyString(source, kTISPropertyInputModeID)
}

func localizedName(_ source: TISInputSource) -> String? {
    propertyString(source, kTISPropertyLocalizedName)
}

func category(_ source: TISInputSource) -> String? {
    propertyString(source, kTISPropertyInputSourceCategory)
}

func isEnabled(_ source: TISInputSource) -> Bool {
    propertyBool(source, kTISPropertyInputSourceIsEnabled) ?? true
}

func allInputSources(includeAllInstalled: Bool = true) -> [TISInputSource] {
    guard let unmanaged = TISCreateInputSourceList(nil, includeAllInstalled) else {
        return []
    }

    return unmanaged.takeRetainedValue() as! [TISInputSource]
}

func describe(_ source: TISInputSource) -> String {
    let enabled = isEnabled(source) ? "enabled" : "disabled"
    let name = localizedName(source) ?? "-"
    let id = sourceID(source) ?? "-"
    let mode = inputModeID(source) ?? "-"
    let category = category(source) ?? "-"

    return "\(name) / sourceID=\(id) / modeID=\(mode) / category=\(category) / \(enabled)"
}

func isKeyboardLayout(_ source: TISInputSource) -> Bool {
    let id = sourceID(source) ?? ""

    return id.contains("keylayout")
}

func isJapaneseHiraganaSource(_ source: TISInputSource) -> Bool {
    let id = sourceID(source) ?? ""
    let mode = inputModeID(source) ?? ""
    let name = localizedName(source) ?? ""

    if preferredJapaneseModeIDs.contains(mode) {
        return true
    }

    if preferredJapaneseSourceIDs.contains(id), !mode.localizedCaseInsensitiveContains("Roman") {
        return true
    }

    if mode.localizedCaseInsensitiveContains("Japanese") &&
        mode.localizedCaseInsensitiveContains("Hiragana") {
        return true
    }

    if id.localizedCaseInsensitiveContains("Japanese") &&
        id.localizedCaseInsensitiveContains("Hiragana") {
        return true
    }

    if name.contains("ひらがな") ||
        name.localizedCaseInsensitiveContains("Hiragana") {
        return true
    }

    return false
}

func isCurrentJapaneseOn(_ source: TISInputSource) -> Bool {
    let id = sourceID(source) ?? ""
    let mode = inputModeID(source) ?? ""
    let name = localizedName(source) ?? ""
    let combined = "\(id) \(mode) \(name)"

    if preferredEnglishSourceIDs.contains(id) || isKeyboardLayout(source) {
        return false
    }

    if combined.localizedCaseInsensitiveContains("Roman") ||
        combined.localizedCaseInsensitiveContains("Alphanumeric") ||
        combined.contains("英数") {
        return false
    }

    if combined.localizedCaseInsensitiveContains("Japanese") ||
        combined.contains("ひらがな") ||
        combined.contains("カタカナ") {
        return true
    }

    return false
}

func firstSource(
    in sources: [TISInputSource],
    enabledOnly: Bool,
    where predicate: (TISInputSource) -> Bool
) -> TISInputSource? {
    sources.first { source in
        (!enabledOnly || isEnabled(source)) && predicate(source)
    }
}

func findPreferredJapaneseSource(
    in sources: [TISInputSource],
    enabledOnly: Bool,
    where predicate: (TISInputSource) -> Bool
) -> TISInputSource? {
    for preferredID in preferredJapaneseSourceIDs {
        if let source = firstSource(
            in: sources,
            enabledOnly: enabledOnly,
            where: { predicate($0) && sourceID($0) == preferredID }
        ) {
            return source
        }
    }

    for preferredModeID in preferredJapaneseModeIDs {
        if let source = firstSource(
            in: sources,
            enabledOnly: enabledOnly,
            where: { predicate($0) && inputModeID($0) == preferredModeID }
        ) {
            return source
        }
    }

    return firstSource(in: sources, enabledOnly: enabledOnly, where: predicate)
}

func normalizedJapaneseSourceQuery(_ query: String?) -> String? {
    guard let query else {
        return nil
    }

    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

    return trimmed.isEmpty ? nil : trimmed
}

func exactlyMatchesJapaneseSourceQuery(_ source: TISInputSource, query: String) -> Bool {
    sourceID(source) == query ||
        inputModeID(source) == query ||
        localizedName(source) == query
}

func containsJapaneseSourceQuery(_ source: TISInputSource, query: String) -> Bool {
    let values = [
        sourceID(source),
        inputModeID(source),
        localizedName(source)
    ].compactMap { $0 }

    return values.contains { value in
        value.localizedCaseInsensitiveContains(query)
    }
}

func findJapaneseSource(matching query: String? = nil) -> TISInputSource? {
    let sources = allInputSources(includeAllInstalled: true)

    if let query = normalizedJapaneseSourceQuery(query) {
        let exactMatch: (TISInputSource) -> Bool = {
            isJapaneseHiraganaSource($0) && exactlyMatchesJapaneseSourceQuery($0, query: query)
        }
        let partialMatch: (TISInputSource) -> Bool = {
            isJapaneseHiraganaSource($0) && containsJapaneseSourceQuery($0, query: query)
        }

        for predicate in [exactMatch, partialMatch] {
            if let source = findPreferredJapaneseSource(in: sources, enabledOnly: true, where: predicate) {
                return source
            }

            if let source = findPreferredJapaneseSource(in: sources, enabledOnly: false, where: predicate) {
                return source
            }
        }

        return nil
    }

    if let source = findPreferredJapaneseSource(in: sources, enabledOnly: true, where: isJapaneseHiraganaSource) {
        return source
    }

    return findPreferredJapaneseSource(in: sources, enabledOnly: false, where: isJapaneseHiraganaSource)
}

func findEnglishSource() -> TISInputSource? {
    let sources = allInputSources(includeAllInstalled: true)

    for preferredID in preferredEnglishSourceIDs {
        if let source = firstSource(in: sources, enabledOnly: true, where: { sourceID($0) == preferredID }) {
            return source
        }
    }

    for preferredID in preferredEnglishSourceIDs {
        if let source = firstSource(in: sources, enabledOnly: false, where: { sourceID($0) == preferredID }) {
            return source
        }
    }

    if let unmanaged = TISCopyCurrentASCIICapableKeyboardInputSource() {
        let source = unmanaged.takeRetainedValue()
        if !isCurrentJapaneseOn(source) {
            return source
        }
    }

    return firstSource(in: sources, enabledOnly: true, where: isKeyboardLayout) ??
        firstSource(in: sources, enabledOnly: false, where: isKeyboardLayout)
}

func currentInputSource() -> TISInputSource? {
    TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
}

// TISSelectInputSource can update the menu bar before the focused app's text
// input context observes the change. Posting this distributed notification
// synchronously prevents the selected source from taking effect only after
// focus leaves and returns to the window.
func notifySelectedInputSourceChanged() {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDistributedCenter(),
        CFNotificationName(kTISNotifySelectedKeyboardInputSourceChanged),
        nil,
        nil,
        true
    )

    usleep(20_000)
}

func select(_ source: TISInputSource, quiet: Bool) {
    let status = TISSelectInputSource(source)

    guard status == noErr else {
        fputs("Failed to select input source. OSStatus=\(status)\n", stderr)
        exit(1)
    }

    notifySelectedInputSourceChanged()

    if !quiet {
        print("Selected: \(describe(source))")
    }
}

func requireJapaneseSource(matching query: String?) -> TISInputSource {
    guard let source = findJapaneseSource(matching: query) else {
        if let query = normalizedJapaneseSourceQuery(query) {
            fputs("Japanese Hiragana input source matching \"\(query)\" was not found.\n", stderr)
        } else {
            fputs("Japanese Hiragana input source was not found.\n", stderr)
        }
        exit(1)
    }

    return source
}

func requireEnglishSource() -> TISInputSource {
    guard let source = findEnglishSource() else {
        fputs("English input source was not found.\n", stderr)
        exit(1)
    }

    return source
}

let options = parseOptions()

if options.quiet {
    silenceStandardError()
}

switch options.action {
case .ja:
    select(requireJapaneseSource(matching: options.japaneseSourceQuery), quiet: options.quiet)

case .en:
    select(requireEnglishSource(), quiet: options.quiet)

case .toggle:
    guard let current = currentInputSource() else {
        fputs("Current input source was not found.\n", stderr)
        exit(1)
    }

    if isCurrentJapaneseOn(current) {
        select(requireEnglishSource(), quiet: options.quiet)
    } else {
        select(requireJapaneseSource(matching: options.japaneseSourceQuery), quiet: options.quiet)
    }

case .current:
    guard let current = currentInputSource() else {
        fputs("Current input source was not found.\n", stderr)
        exit(1)
    }
    print(describe(current))

case .list:
    allInputSources(includeAllInstalled: true)
        .map(describe)
        .sorted()
        .forEach { print($0) }
}
