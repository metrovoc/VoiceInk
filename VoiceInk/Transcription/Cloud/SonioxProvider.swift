import Foundation
import SwiftData
import LLMkit

struct SonioxProvider: CloudProvider {
    let modelProvider: ModelProvider = .soniox
    let providerKey: String = "Soniox"
    let usesStreamingVocabulary = true
    let languageCodes: [String]? = [
        "af", "sq", "ar", "az", "eu", "be", "bn", "bs", "bg", "ca",
        "zh", "hr", "cs", "da", "nl", "en", "et", "fi", "fr", "gl",
        "de", "el", "gu", "he", "hi", "hu", "id", "it", "ja", "kn",
        "kk", "ko", "lv", "lt", "mk", "ms", "ml", "mr", "no", "fa",
        "pl", "pt", "pa", "ro", "ru", "sr", "sk", "sl", "es", "sw",
        "sv", "tl", "ta", "te", "th", "tr", "uk", "ur", "vi", "cy"
    ]
    let includesAutoDetect: Bool = true

    static func requestTerms(_ terms: [String]) -> [String] {
        // Leave room for the surrounding context and JSON separators.
        var used = 0
        return terms.filter { term in
            let length = term.utf8.count + 3
            guard used + length <= 8_000 else { return false }
            used += length
            return true
        }
    }

    var models: [CloudModel] {[
        CloudModel(
            name: "stt-async-v6",
            displayName: "Soniox V6",
            description: "Soniox V6 with improved dictation accuracy, multilingual recognition, and context handling",
            provider: .soniox,
            speed: 0.99,
            accuracy: 0.98,
            isMultilingual: true,
            supportsStreaming: true,
            supportedLanguages: LanguageDictionary.forProvider(isMultilingual: true, provider: .soniox)
        )
    ]}

    func transcribe(audioData: Data, fileName: String, apiKey: String, model: String, language: String?, prompt: String?, customVocabulary: [String]) async throws -> String {
        return try await SonioxClient.transcribe(
            audioData: audioData,
            fileName: fileName,
            apiKey: apiKey,
            model: model,
            language: language,
            customVocabulary: Self.requestTerms(customVocabulary)
        )
    }

    func makeStreamingProvider(customVocabulary: [String]) -> (any StreamingTranscriptionProvider)? {
        SonioxStreamingProvider(customVocabulary: Self.requestTerms(customVocabulary))
    }

    func verifyAPIKey(_ key: String) async -> (isValid: Bool, errorMessage: String?) {
        return await SonioxClient.verifyAPIKey(key)
    }
}
