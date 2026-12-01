import Foundation
import SwiftData
import LLMkit

struct AssemblyAIProvider: CloudProvider {
    static let stt37RealtimeModel = "assemblyai-stt-3-7-realtime-agent"

    private static let realtimeLanguageCodes = [
        "af", "ar", "yue", "ca", "da", "nl", "en", "et", "fi", "fr", "gl",
        "de", "he", "hi", "it", "ja", "ko", "zh", "mr", "no", "nn", "fa",
        "pt", "ro", "ru", "es", "sv", "tr", "ur", "vi", "xh", "zu",
    ]
    private static let englishVariantCodes = ["en_au", "en_uk", "en_us"]
    private static let universal2LanguageCodes = [
        "en", "en_au", "en_uk", "en_us", "es", "fr", "de", "it", "pt", "nl",
        "hi", "ja", "zh", "fi", "ko", "pl", "ru", "tr", "uk", "vi", "af",
        "sq", "am", "ar", "hy", "as", "az", "ba", "eu", "be", "bn", "bs",
        "br", "bg", "my", "ca", "hr", "cs", "da", "et", "fo", "gl", "ka",
        "el", "gu", "ht", "ha", "haw", "he", "hu", "is", "id", "jw", "kn",
        "kk", "km", "lo", "la", "lv", "ln", "lt", "lb", "mk", "mg", "ms",
        "ml", "mt", "mi", "mr", "mn", "ne", "no", "nn", "oc", "pa", "ps",
        "fa", "ro", "sa", "sr", "sn", "sd", "si", "sk", "sl", "so", "su",
        "sw", "sv", "de_ch", "tl", "tg", "ta", "tt", "te", "th", "bo",
        "tk", "ur", "uz", "cy", "yi", "yo",
    ]

    let modelProvider: ModelProvider = .assemblyAI
    let providerKey: String = "AssemblyAI"
    let usesStreamingVocabulary = true
    let languageCodes: [String]? = Self.realtimeLanguageCodes
    let includesAutoDetect: Bool = true

    var models: [CloudModel] {[
        CloudModel(
            name: Self.stt37RealtimeModel,
            displayName: "STT-3.7",
            description: "AssemblyAI's newest model for realtime and recorded transcription.",
            provider: .assemblyAI,
            speed: 0.94,
            accuracy: 0.98,
            isMultilingual: true,
            supportsStreaming: true,
            supportedLanguages: Self.realtimeLanguages,
            recordedOnlyLanguages: Self.recordedOnlyLanguages
        ),
        CloudModel(
            name: "universal-3-6-pro",
            displayName: "Universal-3.6 Pro",
            description: "AssemblyAI's flagship realtime model across 30+ languages.",
            provider: .assemblyAI,
            speed: 0.96,
            accuracy: 0.97,
            isMultilingual: true,
            supportsStreaming: true,
            supportedLanguages: Self.realtimeLanguages,
            recordedOnlyLanguages: Self.recordedOnlyLanguages
        )
    ]}

    func transcribe(audioData: Data, fileName: String, apiKey: String, model: String, language: String?, prompt: String?, customVocabulary: [String]) async throws -> String {
        let recordedModel = try Self.recordedModel(for: model, language: language)
        return try await AssemblyAIClient.transcribe(
            audioData: audioData,
            fileName: fileName,
            apiKey: apiKey,
            model: recordedModel,
            language: language,
            prompt: prompt,
            customVocabulary: customVocabulary
        )
    }

    func makeStreamingProvider(customVocabulary: [String]) -> (any StreamingTranscriptionProvider)? {
        AssemblyAIStreamingProvider(customVocabulary: customVocabulary)
    }

    func verifyAPIKey(_ key: String) async -> (isValid: Bool, errorMessage: String?) {
        return await AssemblyAIClient.verifyAPIKey(key)
    }

    static func recordedModel(for model: String, language: String?) throws -> String {
        guard model == stt37RealtimeModel || model == "universal-3-6-pro" else {
            return model
        }
        guard let language, !language.isEmpty, language != "auto" else {
            return "assemblyai-stt-3-7"
        }
        if realtimeLanguageCodes.contains(language) || englishVariantCodes.contains(language) {
            return "assemblyai-stt-3-7"
        }
        if universal2LanguageCodes.contains(language) {
            return "universal-2"
        }
        throw LLMKitError.networkError("AssemblyAI does not support this language for recorded audio.")
    }

    private static let realtimeLanguages = LanguageDictionary.forCodes(
        realtimeLanguageCodes,
        includesAutoDetect: true
    )

    private static let recordedOnlyLanguages: [String: String] = {
        let stt37Recorded = Set(realtimeLanguageCodes + englishVariantCodes)
        let universal2Only = universal2LanguageCodes.filter { !stt37Recorded.contains($0) }
        return LanguageDictionary.forCodes(englishVariantCodes).merging(
            LanguageDictionary.forCodes(universal2Only).mapValues { "\($0) (Universal-2)" }
        ) { current, _ in current }
    }()
}
