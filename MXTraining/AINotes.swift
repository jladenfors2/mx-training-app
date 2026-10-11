import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Writes the description with Apple Intelligence (on the phone, offline).
/// Falls back to the template text if the model is missing, doesn't support the language or invents times.
enum AINotes {
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            let model = SystemLanguageModel.default
            return model.availability == .available && model.supportsLocale(AppLanguage.locale)
        }
        #endif
        return false
    }

    static func write(facts: [String]) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), isAvailable {
            let session = LanguageModelSession(
                model: SystemLanguageModel.default,
                instructions: AppLanguage.isSwedish ? swedishInstructions : englishInstructions
            )
            let heading = AppLanguage.isSwedish ? "Fakta om dagens träning:" : "Facts about today's session:"
            let ask = AppLanguage.isSwedish ? "Skriv beskrivningen." : "Write the description."
            let prompt = heading + "\n" + facts.map { "- \($0)" }.joined(separator: "\n") + "\n\n" + ask
            do {
                let response = try await session.respond(
                    to: prompt,
                    options: GenerationOptions(temperature: 0.6, maximumResponseTokens: 180)
                )
                return validated(response.content, facts: facts)
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }

    /// Kept in Swedish on purpose: the model writes in the language it is instructed in.
    private static let swedishInstructions = """
        Du skriver korta beskrivningar på svenska till en träningslogg i en tidtagningsapp för enduro och motocross. \
        Skriv 2–3 meningar, högst 55 ord, med en peppig men saklig ton som får åkarna att vilja slå tiderna. \
        Om det finns fakta om dagens snabbaste tider ska de nämnas, och nya banrekord ska lyftas fram. \
        Använd bara fakta du får. Hitta aldrig på tider, namn, platser eller förhållanden. \
        Skriv tider exakt som de står. Inga rubriker, inga listor, inga emojis och inga citattecken.
        """

    private static let englishInstructions = """
        You write short descriptions in English for a training log in a timing app for enduro and motocross. \
        Write 2–3 sentences, at most 55 words, in an upbeat but factual tone that makes the riders want to beat the times. \
        If there are facts about today's fastest times, mention them, and highlight new track records. \
        Use only the facts you are given. Never invent times, names, places or conditions. \
        Write times exactly as given. No headings, no lists, no emojis and no quotation marks.
        """

    /// Cleans up the response and discards it if it contains a time that isn't in the facts.
    static func validated(_ text: String, facts: [String]) -> String? {
        // The model sometimes adds a heading – remove heading lines and markdown.
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in
                !line.isEmpty && !line.hasPrefix("#") && !(line.hasPrefix("**") && line.hasSuffix("**"))
            }
        let cleaned = lines.joined(separator: " ")
            .replacingOccurrences(of: "**", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"”“' "))
        guard cleaned.count >= 20 else { return nil }

        // No invented times or years.
        let allFacts = facts.joined(separator: " ")
        let numbers = cleaned.matches(of: #/\d+:\d{2}\.\d|\b\d{1,2}\.\d\b|\b(?:19|20)\d{2}\b/#).map { String($0.output) }
        guard numbers.allSatisfy({ allFacts.contains($0) }) else { return nil }
        return shortened(cleaned, maxWords: 60)
    }

    /// Keeps whole sentences as long as the text stays under `maxWords` words.
    static func shortened(_ text: String, maxWords: Int) -> String {
        var sentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            if let sentence { sentences.append(sentence.trimmingCharacters(in: .whitespaces)) }
        }
        var kept: [String] = []
        var words = 0
        for sentence in sentences {
            let count = sentence.split(separator: " ").count
            if !kept.isEmpty && words + count > maxWords { break }
            kept.append(sentence)
            words += count
        }
        return kept.isEmpty ? text : kept.joined(separator: " ")
    }
}
