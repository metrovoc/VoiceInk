import Foundation
import SwiftData

struct WordReplacementRuleSnapshot: Sendable, Equatable {
    let originalText: String
    let replacementText: String
}

class WordReplacementService {
    static let shared = WordReplacementService()

    private static let boundaryWordCharacterPattern =
        "[[\\p{L}\\p{M}\\p{N}]-[\\p{scx=Han}\\p{scx=Hiragana}\\p{scx=Katakana}\\p{scx=Hangul}\\p{scx=Thai}]]"

    private init() {}

    func applyReplacements(to text: String, using context: ModelContext) -> String {
        Self.applyReplacements(to: text, rules: enabledRules(using: context))
    }

    func enabledRules(using context: ModelContext) -> [WordReplacementRuleSnapshot] {
        let descriptor = FetchDescriptor<WordReplacement>(
            predicate: #Predicate { $0.isEnabled }
        )

        guard let replacements = try? context.fetch(descriptor), !replacements.isEmpty else {
            return []
        }

        return replacements.map {
            WordReplacementRuleSnapshot(
                originalText: $0.originalText,
                replacementText: $0.replacementText
            )
        }
    }

    static func applyReplacements(
        to text: String,
        rules: [WordReplacementRuleSnapshot]
    ) -> String {
        guard !rules.isEmpty else { return text }

        let triggers = rules.flatMap { rule in
            rule.originalText.split(separator: ",").compactMap { token -> WordReplacementRuleSnapshot? in
                let phrase = token.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !phrase.isEmpty else { return nil }
                return WordReplacementRuleSnapshot(originalText: phrase, replacementText: rule.replacementText)
            }
        }.sorted { $0.originalText.count > $1.originalText.count }

        // Match only the original transcript. A replacement is literal output,
        // even if it contains another trigger, a dollar sign or a backslash.
        let source = text as NSString
        var occupied = IndexSet()
        var edits: [(range: NSRange, text: String)] = []
        for trigger in triggers {
            var pattern = NSRegularExpression.escapedPattern(for: trigger.originalText)
            if usesWordBoundaries(for: trigger.originalText) {
                pattern = "(?<!\(boundaryWordCharacterPattern))\(pattern)(?!\(boundaryWordCharacterPattern))"
            }
            guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            for match in expression.matches(in: text, range: NSRange(location: 0, length: source.length)) {
                let span = match.range.location..<NSMaxRange(match.range)
                guard !occupied.intersects(integersIn: span) else { continue }
                occupied.insert(integersIn: span)
                edits.append((match.range, trigger.replacementText))
            }
        }

        guard !edits.isEmpty else { return text }
        let result = NSMutableString(string: text)
        for edit in edits.sorted(by: { $0.range.location > $1.range.location }) {
            result.replaceCharacters(in: edit.range, with: edit.text)
        }
        return result as String
    }

    private static func usesWordBoundaries(for text: String) -> Bool {
        // Returns false for languages without spaces (CJK, Thai), true for spaced languages
        let nonSpacedScripts: [ClosedRange<UInt32>] = [
            0x3040...0x309F, // Hiragana
            0x30A0...0x30FF, // Katakana
            0x4E00...0x9FFF, // CJK Unified Ideographs
            0xAC00...0xD7AF, // Hangul Syllables
            0x0E00...0x0E7F, // Thai
        ]

        for scalar in text.unicodeScalars {
            for range in nonSpacedScripts {
                if range.contains(scalar.value) {
                    return false
                }
            }
        }

        return true
    }
}
