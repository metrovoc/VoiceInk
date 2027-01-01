import AppKit
import AVFoundation
import CoreGraphics
import Carbon.HIToolbox
import Foundation
import Testing
@testable import VoiceInk_CE

struct UpstreamAdoptionTests {
    @Test func partialBackupsPreserveAbsentSectionsAcrossRoundTrips() throws {
        let decoder = JSONDecoder()
        for json in ["{}", #"{"version":"1"}"#, #"{"customPrompts":null,"modeConfigs":null}"#] {
            let backup = try decoder.decode(BackupFile.self, from: Data(json.utf8))
            #expect(backup.availableCategories.isEmpty)
        }

        let dictionary = try decoder.decode(BackupFile.self, from: Data(#"{"wordReplacements":{"one":"two"}}"#.utf8))
        #expect(dictionary.availableCategories == [.dictionary])
        let restored = try decoder.decode(BackupFile.self, from: JSONEncoder().encode(dictionary))
        #expect(restored.customPrompts == nil)
        #expect(restored.modeConfigs == nil)
        #expect(restored.availableCategories == [.dictionary])

        let legacy = try decoder.decode(BackupFile.self, from: Data(#"{"powerModeConfigs":[],"customPrompts":[]}"#.utf8))
        #expect(legacy.availableCategories == [.prompts, .modes])
        #expect(legacy.modeConfigs?.isEmpty == true)
    }

    @Test func shortcutTimeoutsBackOffAndRecoverAfterAQuietPeriod() {
        var history = ShortcutMonitor.TimeoutHistory()
        #expect(history.record(at: 10) == nil)
        #expect(history.record(at: 12) == nil)
        #expect(history.record(at: 16) == 15)
        #expect(history.record(at: 16.1) == nil)
        #expect(history.record(at: 32) == nil)
        #expect(history.record(at: 33) == nil)
        #expect(history.record(at: 34) == 30)
        #expect(history.record(at: 130) == nil)
        #expect(history.record(at: 131) == nil)
        #expect(history.record(at: 132) == 15)
    }

    @Test func functionKeysKeepRecordingThroughAppSwitches() {
        let tab = UInt16(kVK_Tab)
        let f16 = UInt16(kVK_F16)
        let record = Shortcut.key(keyCode: f16, modifierFlags: [.function])
        #expect(!record.isInterruptedByAdditionalKeyDown(keyCode: tab))
        #expect(Shortcut.key(keyCode: f16, modifierFlags: .command).isInterruptedByAdditionalKeyDown(keyCode: tab))
        #expect(Shortcut.rightCommand.isInterruptedByAdditionalKeyDown(keyCode: tab))
        #expect(Shortcut.key(keyCode: UInt16(kVK_ANSI_V), modifierFlags: []).isInterruptedByAdditionalKeyDown(keyCode: tab))
    }

    @MainActor
    @Test func blankPasteCannotTriggerAutoSend() async {
        for text in ["", "   ", "\t\n\u{3000}"] {
            let result = await CursorPaster.startPasteAtCursor(text, autoSendKey: .enter).value
            #expect(result == .commandNotPosted)
        }
    }

    @MainActor
    @Test func onlyTemporaryPastesCarryPrivacyMarkers() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let watcher = PasteReadWatcher(text: "private dictation")
        #expect(watcher.write(to: board, transient: true, sessionID: "test"))
        #expect(board.types?.contains(ClipboardManager.concealedType) == true)
        #expect(board.types?.contains(ClipboardManager.transientType) == true)
        #expect(board.string(forType: .string) == "private dictation")
        #expect(board.string(forType: ClipboardManager.pasteSessionType) == "test")
        let persistent = PasteReadWatcher(text: "saved")
        #expect(persistent.write(to: board, transient: false, sessionID: nil))
        #expect(board.types?.contains(ClipboardManager.concealedType) == false)
        #expect(board.string(forType: .string) == "saved")
    }

    @Test func vocabularyFitsBothStreamingAndFileRequestBudgets() {
        let terms = (1...1_001).map { "word-\($0)" }
        #expect(SpeechmaticsProvider.requestTerms(terms) == Array(terms.prefix(1_000)))
        let full = String(repeating: "a", count: 7_997)
        #expect(SonioxProvider.requestTerms([full, "b"]) == [full])
        #expect(SonioxProvider.requestTerms([String(repeating: "字", count: 4_000), "CE"]) == ["CE"])
    }

    @Test func soundVolumePreservesRelativeLevels() {
        #expect(SoundPlaybackEngine.playbackVolume(base: 0.4, gain: 0.5) == 0.2)
        #expect(SoundPlaybackEngine.playbackVolume(base: 1, gain: 1) == 1)
        #expect(SoundPlaybackEngine.playbackVolume(base: 0.3, gain: 0) == 0)
    }

    @Test func cartesiaProviderUsesInk2EnglishOnly() {
        let provider = CartesiaProvider()
        let model = provider.models[0]

        #expect(provider.languageCodes == ["en"])
        #expect(provider.includesAutoDetect == false)
        #expect(model.name == "ink-2")
        #expect(model.displayName == "Ink 2")
        #expect(model.isMultilingualModel == false)
        #expect(model.supportedLanguages == ["en": "English"])
    }

    @Test func languageDictionaryFiltersExplicitCodesAndAutoDetect() {
        let languages = LanguageDictionary.forCodes(["en-US", "en-GB"], includesAutoDetect: true)

        #expect(languages["auto"] == "Auto-detect")
        #expect(languages["en-US"] == "English (United States)")
        #expect(languages["en-GB"] == "English (United Kingdom)")
        #expect(languages["fr"] == nil)
    }

    @Test func automaticCleanupScheduleRequiresAudioOnlyCleanup() {
        #expect(
            AutomaticCleanupSchedule.shouldRun(
                isAudioCleanupEnabled: true,
                isTranscriptionCleanupEnabled: false,
                lastCleanupDate: nil
            )
        )

        #expect(
            !AutomaticCleanupSchedule.shouldRun(
                isAudioCleanupEnabled: false,
                isTranscriptionCleanupEnabled: false,
                lastCleanupDate: nil
            )
        )

        #expect(
            !AutomaticCleanupSchedule.shouldRun(
                isAudioCleanupEnabled: true,
                isTranscriptionCleanupEnabled: true,
                lastCleanupDate: nil
            )
        )
    }

    @Test func automaticCleanupScheduleWaitsForFullInterval() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let interval: TimeInterval = 86_400

        #expect(
            !AutomaticCleanupSchedule.shouldRun(
                isAudioCleanupEnabled: true,
                isTranscriptionCleanupEnabled: false,
                lastCleanupDate: now.addingTimeInterval(-(interval - 1)),
                now: now,
                interval: interval
            )
        )

        #expect(
            AutomaticCleanupSchedule.shouldRun(
                isAudioCleanupEnabled: true,
                isTranscriptionCleanupEnabled: false,
                lastCleanupDate: now.addingTimeInterval(-interval),
                now: now,
                interval: interval
            )
        )
    }

    @Test func mainWindowClosePolicyOnlyHidesMainWindow() {
        let mainIdentifier = NSUserInterfaceItemIdentifier("main")

        #expect(
            MainWindowLifecyclePolicy.shouldHideInsteadOfClose(
                windowIdentifier: mainIdentifier,
                mainIdentifier: mainIdentifier
            )
        )
        #expect(
            !MainWindowLifecyclePolicy.shouldHideInsteadOfClose(
                windowIdentifier: NSUserInterfaceItemIdentifier("secondary"),
                mainIdentifier: mainIdentifier
            )
        )
    }

    @Test func accessoryPolicyRestorationRequiresMenuBarOnlyAndNoWindows() {
        #expect(
            MainWindowLifecyclePolicy.shouldRestoreAccessoryPolicy(
                isMenuBarOnly: true,
                hasVisibleNormalWindows: false,
                currentPolicy: .regular
            )
        )
        #expect(
            !MainWindowLifecyclePolicy.shouldRestoreAccessoryPolicy(
                isMenuBarOnly: false,
                hasVisibleNormalWindows: false,
                currentPolicy: .regular
            )
        )
        #expect(
            !MainWindowLifecyclePolicy.shouldRestoreAccessoryPolicy(
                isMenuBarOnly: true,
                hasVisibleNormalWindows: true,
                currentPolicy: .regular
            )
        )
        #expect(
            !MainWindowLifecyclePolicy.shouldRestoreAccessoryPolicy(
                isMenuBarOnly: true,
                hasVisibleNormalWindows: false,
                currentPolicy: .accessory
            )
        )
    }

    @Test func appDiscoveryDoesNotRecurseThroughDirectorySymlinks() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("VoiceInkAppDiscovery-\(UUID().uuidString)", isDirectory: true)
        let appDirectory = rootURL.appendingPathComponent("Applications", isDirectory: true)
        let linkedDirectory = rootURL.appendingPathComponent("LinkedApplications", isDirectory: true)
        let directApp = appDirectory.appendingPathComponent("Direct.app", isDirectory: true)
        let symlinkedDirectoryApp = linkedDirectory.appendingPathComponent("Hidden.app", isDirectory: true)
        let symlinkTargetApp = linkedDirectory.appendingPathComponent("LinkedTarget.app", isDirectory: true)
        let directorySymlink = appDirectory.appendingPathComponent("LinkedApplications", isDirectory: true)
        let appSymlink = appDirectory.appendingPathComponent("LinkedTarget.app", isDirectory: true)

        try FileManager.default.createDirectory(at: directApp, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: symlinkedDirectoryApp, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: symlinkTargetApp, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: directorySymlink, withDestinationURL: linkedDirectory)
        try FileManager.default.createSymbolicLink(at: appSymlink, withDestinationURL: symlinkTargetApp)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let discoveredPaths = Set(
            InstalledApps.applicationURLs(in: [appDirectory]).map { $0.standardizedFileURL.path }
        )

        #expect(discoveredPaths.contains(directApp.standardizedFileURL.path))
        #expect(discoveredPaths.contains(symlinkTargetApp.standardizedFileURL.path))
        #expect(!discoveredPaths.contains(symlinkedDirectoryApp.standardizedFileURL.path))
    }

    @Test func inputChannelSelectionUsesPreferredStereoChannels() {
        #expect(
            AudioInputChannelSelection.resolve(
                deviceChannelCount: 8,
                preferredStereoChannels: [3, 4]
            ).deviceChannelIndices == [2, 3]
        )

        #expect(
            AudioInputChannelSelection.resolve(
                deviceChannelCount: 4,
                preferredStereoChannels: [3, 3, 4]
            ).deviceChannelIndices == [2, 3]
        )
    }

    @Test func inputChannelSelectionFallsBackForMissingOrInvalidPreferences() {
        #expect(
            AudioInputChannelSelection.resolve(
                deviceChannelCount: 4,
                preferredStereoChannels: nil
            ).deviceChannelIndices == [0, 1]
        )
        #expect(
            AudioInputChannelSelection.resolve(
                deviceChannelCount: 1,
                preferredStereoChannels: nil
            ).deviceChannelIndices == [0]
        )
        #expect(
            AudioInputChannelSelection.resolve(
                deviceChannelCount: 4,
                preferredStereoChannels: [0, 1]
            ).deviceChannelIndices == [0, 1]
        )
        #expect(
            AudioInputChannelSelection.resolve(
                deviceChannelCount: 0,
                preferredStereoChannels: [1, 2]
            ).deviceChannelIndices.isEmpty
        )
    }

    @Test func manualInputChannelOverridesAutomaticStereoSelection() {
        #expect(
            AudioInputChannelSelection.resolve(
                deviceChannelCount: 8,
                preferredStereoChannels: [3, 4],
                selectedChannels: [6]
            ).deviceChannelIndices == [5]
        )
        #expect(
            AudioInputChannelSelection.resolve(
                deviceChannelCount: 8,
                preferredStereoChannels: [3, 4],
                selectedChannels: [9]
            ).deviceChannelIndices == [2, 3]
        )
    }

    @Test func audioCaptureRecoveryDetectsStaleFormatsAndShortCapture() {
        #expect(
            AudioCaptureRecoveryPolicy.capturedTooLittleAudio(
                frameCount: 2_399,
                sampleRate: 16_000
            )
        )
        #expect(
            !AudioCaptureRecoveryPolicy.capturedTooLittleAudio(
                frameCount: 2_400,
                sampleRate: 16_000
            )
        )
        #expect(
            AudioCaptureRecoveryPolicy.preparedFormatMatches(
                preparedSampleRate: 48_000,
                preparedChannelCount: 2,
                currentSampleRate: 48_000,
                currentChannelCount: 2,
                currentFrameCapacity: 512,
                allocatedFrameCapacity: 4_096
            )
        )
        #expect(
            !AudioCaptureRecoveryPolicy.preparedFormatMatches(
                preparedSampleRate: 48_000,
                preparedChannelCount: 2,
                currentSampleRate: 44_100,
                currentChannelCount: 2,
                currentFrameCapacity: 512,
                allocatedFrameCapacity: 4_096
            )
        )
        #expect(
            !AudioCaptureRecoveryPolicy.preparedFormatMatches(
                preparedSampleRate: 48_000,
                preparedChannelCount: 2,
                currentSampleRate: 48_000,
                currentChannelCount: 2,
                currentFrameCapacity: 8_192,
                allocatedFrameCapacity: 4_096
            )
        )
    }

    @Test func directTypingPlanPreservesUnicodeScalarsAndSeparatesControls() throws {
        let chunks = try #require(
            TextTypingPlan.unicodeChunks(for: "ab🙂\ncd\t", maximumUTF16Units: 4)
        )
        let strings = chunks.map { String(utf16CodeUnits: $0, count: $0.count) }

        #expect(strings == ["ab🙂", "\r", "cd", "\t"])
        #expect(TextTypingPlan.unicodeChunks(for: "unsafe\u{0007}") == nil)
    }

    @Test func remoteTypingPlanFoldsTypographyAndReportsOmissions() {
        let available = Set("Cafe -'hello\n".map { $0 })
        let result = TextTypingPlan.physicalKeyboardText(
            for: "Café — hello 你好",
            canType: { available.contains($0) }
        )

        #expect(result.text == "Cafe - hello ")
        #expect(result.omittedCharacters)
    }

    @Test func nonClipboardTypingMethodsPreserveClipboard() {
        #expect(PasteMethod.standard.usesClipboard)
        #expect(PasteMethod.appleScript.usesClipboard)
        #expect(!PasteMethod.directTyping.usesClipboard)
        #expect(!PasteMethod.remoteTyping.usesClipboard)
    }

    @Test func coreMLArchivePolicyRejectsTraversalLinksAndOversizedEntries() {
        var accepted = CoreMLArchiveEntryPolicy()
        let acceptedFile = accepted.accept(
            path: "model.mlmodelc/data.bin",
            kind: .file,
            uncompressedSize: 128
        )
        let acceptedDirectory = accepted.accept(
            path: "model.mlmodelc/weights/",
            kind: .directory,
            uncompressedSize: 0
        )
        #expect(acceptedFile)
        #expect(acceptedDirectory)

        var traversal = CoreMLArchiveEntryPolicy()
        let acceptedTraversal = traversal.accept(
            path: "../outside",
            kind: .file,
            uncompressedSize: 1
        )
        #expect(!acceptedTraversal)

        var link = CoreMLArchiveEntryPolicy()
        let acceptedLink = link.accept(
            path: "model.mlmodelc/link",
            kind: .symbolicLink,
            uncompressedSize: 1
        )
        #expect(!acceptedLink)

        var oversized = CoreMLArchiveEntryPolicy()
        let acceptedOversizedFile = oversized.accept(
            path: "model.mlmodelc/data.bin",
            kind: .file,
            uncompressedSize: CoreMLArchiveEntryPolicy.maximumEntrySize + 1
        )
        #expect(!acceptedOversizedFile)
    }

    @Test func mistralCatalogIncludesSeparateVoxtral3Models() throws {
        let models = MistralProvider().models
        let realtime = try #require(
            models.first { $0.name == "voxtral-mini-transcribe-realtime-3-0" }
        )

        #expect(models.contains { $0.name == "voxtral-small-transcribe-3-0" })
        #expect(models.contains { $0.name == "voxtral-mini-transcribe-3-0" })
        #expect(realtime.supportsStreaming)
        #expect(realtime.supportedLanguages["tl"] != nil)
    }

    @Test func voxtralMigrationPreservesPerModeRealtimeChoice() throws {
        let suiteName = "VoiceInkTests.VoxtralMigration.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(true, forKey: "streaming-keys-migrated")
        defaults.set("voxtral-mini-latest", forKey: "CurrentTranscriptionModel")
        let modes: [[String: Any]] = [
            [
                "selectedTranscriptionModelName": "voxtral-mini-latest",
                "isRealtimeTranscriptionEnabled": false,
            ],
            [
                "selectedWhisperModel": "voxtral-mini-transcribe-realtime-2602",
                "isRealtimeTranscriptionEnabled": true,
            ],
        ]
        defaults.set(
            try JSONSerialization.data(withJSONObject: modes),
            forKey: "modeConfigurationsV2"
        )

        StreamingKeysMigration.run(in: defaults)

        #expect(
            defaults.string(forKey: "CurrentTranscriptionModel")
                == "voxtral-mini-transcribe-realtime-3-0"
        )
        let migratedData = try #require(defaults.data(forKey: "modeConfigurationsV2"))
        let migrated = try #require(
            try JSONSerialization.jsonObject(with: migratedData) as? [[String: Any]]
        )
        #expect(migrated[0]["selectedTranscriptionModelName"] as? String == "voxtral-mini-transcribe-3-0")
        #expect(migrated[1]["selectedTranscriptionModelName"] as? String == "voxtral-mini-transcribe-realtime-3-0")
    }

    @Test func enhancementCatalogIncludesNewAnthropicAndMistralModels() {
        #expect(AIProvider.anthropic.defaultModel == "claude-sonnet-5-5")
        #expect(AIProvider.anthropic.availableModels.prefix(2) == [
            "claude-sonnet-5-5",
            "claude-haiku-5-5",
        ])
        #expect(AIProvider.mistral.availableModels.contains("mistral-large-4"))
    }

    @MainActor
    @Test func modeResolutionDoesNotSubstituteFallbackModelForMissingSelection() {
        let fallback = testTranscriptionModel(name: "fallback", displayName: "Fallback")
        let mode = ModeConfig(
            name: "Dictation",
            isAIEnhancementEnabled: false,
            selectedTranscriptionModelName: "removed-model"
        )

        let resolution = ModeRuntimeResolver.transcriptionModelResolution(
            mode: mode,
            allAvailableModels: [fallback],
            usableModels: [fallback]
        )

        guard case .modelNotFound(_, let modelName) = resolution else {
            Issue.record("Expected missing model resolution")
            return
        }
        #expect(modelName == "removed-model")
        #expect(ModeRuntimeResolver.transcriptionConfiguration(from: resolution) == nil)
    }

    @MainActor
    @Test func modeResolutionRejectsKnownButUnavailableSelectedModel() {
        let selected = testTranscriptionModel(name: "selected", displayName: "Selected")
        let fallback = testTranscriptionModel(name: "fallback", displayName: "Fallback")
        let mode = ModeConfig(
            name: "Dictation",
            isAIEnhancementEnabled: false,
            selectedTranscriptionModelName: selected.name
        )

        let resolution = ModeRuntimeResolver.transcriptionModelResolution(
            mode: mode,
            allAvailableModels: [selected, fallback],
            usableModels: [fallback]
        )

        guard case .unavailable(_, let model) = resolution else {
            Issue.record("Expected unavailable model resolution")
            return
        }
        #expect(model.name == selected.name)
        #expect(ModeRuntimeResolver.transcriptionConfiguration(from: resolution) == nil)
    }

    @MainActor
    @Test func modeResolutionReturnsSelectedUsableModel() throws {
        let selected = testTranscriptionModel(name: "selected", displayName: "Selected")
        let mode = ModeConfig(
            name: "Dictation",
            isAIEnhancementEnabled: false,
            selectedTranscriptionModelName: selected.name,
            selectedLanguage: "fr"
        )

        let resolution = ModeRuntimeResolver.transcriptionModelResolution(
            mode: mode,
            allAvailableModels: [selected],
            usableModels: [selected]
        )
        let configuration = try #require(ModeRuntimeResolver.transcriptionConfiguration(from: resolution))

        #expect(configuration.model.name == selected.name)
        #expect(configuration.language == "fr")
    }

    @Test func enhancementFailureFormatterUsesLocalizedDescription() {
        let description = EnhancementFailureFormatter.description(for: LocalizedEnhancementFailure())

        #expect(description == "Detailed enhancement failure")
        #expect(
            EnhancementFailureFormatter.reEnhancementMessage(description: description)
                == "Re-enhancement failed: Detailed enhancement failure"
        )
    }

    @Test func whisperPromptResolutionUsesSelectedLanguagePrompt() {
        let defaults = UserDefaults.standard
        let key = "CustomLanguagePrompts"
        let original = defaults.object(forKey: key)
        defer { restoreUserDefault(original, forKey: key) }

        defaults.set(["fr": "Bonjour, ceci est un prompt personnalisé."], forKey: key)

        #expect(WhisperPrompt.resolvedPrompt(for: "fr") == "Bonjour, ceci est un prompt personnalisé.")
        #expect(WhisperPrompt.resolvedPrompt(for: "ja").contains("こんにちは"))
        #expect(WhisperPrompt.resolvedPrompt(for: nil).isEmpty)
    }

    @Test func transcriptionRuntimeConfigurationScopesPromptToWhisper() {
        let whisperModel = WhisperModel(
            name: "ggml-test",
            displayName: "Whisper Test",
            size: "1 MB",
            supportedLanguages: ["de": "German"],
            description: "Test model",
            speed: 1,
            accuracy: 1,
            ramUsage: 1
        )
        let whisperConfiguration = TranscriptionRuntimeConfiguration(
            mode: nil,
            model: whisperModel,
            language: "de",
            isRealtimeEnabled: false
        )
        let cloudConfiguration = TranscriptionRuntimeConfiguration(
            mode: nil,
            model: testTranscriptionModel(name: "deepgram-test", displayName: "Deepgram Test"),
            language: "de",
            isRealtimeEnabled: false
        )

        #expect(whisperConfiguration.requestContext.prompt == WhisperPrompt.resolvedPrompt(for: "de"))
        #expect(whisperConfiguration.requestContext.prompt?.isEmpty == false)
        #expect(cloudConfiguration.requestContext.prompt == nil)
    }

    @Test func openAIEnhancementCatalogIncludesGPT56Models() {
        #expect(AIProvider.openAI.defaultModel == "gpt-5.6-luna")
        #expect(Array(AIProvider.openAI.availableModels.prefix(3)) == [
            "gpt-5.6-luna",
            "gpt-5.6-terra",
            "gpt-5.6-sol"
        ])
        #expect(ReasoningConfig.getReasoningParameter(for: .openAI, modelName: "gpt-5.6-luna") == "none")
        #expect(ReasoningConfig.getReasoningParameter(for: .openAI, modelName: "gpt-5.6-terra") == "none")
        #expect(ReasoningConfig.getReasoningParameter(for: .openAI, modelName: "gpt-5.6-sol") == "none")
    }

    @Test func recorderEscapeTimeoutUsesGenerationGuard() throws {
        let source = try readProjectSource("VoiceInk/Shortcuts/RecorderPanelShortcutManager.swift")

        #expect(source.contains("private var activeEscapePressID: UUID?"))
        #expect(source.contains("let escapePressID = UUID()"))
        #expect(source.contains("guard self?.activeEscapePressID == escapePressID else { return }"))
        #expect(source.contains("self?.escapeTimeoutTask = nil"))
    }

    @Test func lockedOrInactiveSessionsRejectShortcutHandling() {
        let onConsoleKey = kCGSessionOnConsoleKey as String
        let loginDoneKey = kCGSessionLoginDoneKey as String

        #expect(UserSessionInputPolicy.allowsShortcutHandling(sessionProperties: [
            onConsoleKey: true,
            loginDoneKey: true,
            "CGSSessionScreenIsLocked": false
        ]))
        #expect(!UserSessionInputPolicy.allowsShortcutHandling(sessionProperties: [
            onConsoleKey: true,
            loginDoneKey: true,
            "CGSSessionScreenIsLocked": true
        ]))
        #expect(!UserSessionInputPolicy.allowsShortcutHandling(sessionProperties: [
            onConsoleKey: false,
            loginDoneKey: true
        ]))
        #expect(!UserSessionInputPolicy.allowsShortcutHandling(sessionProperties: [
            onConsoleKey: NSNumber(value: true),
            loginDoneKey: NSNumber(value: false)
        ]))
    }

    @Test func elevenLabsCatalogIncludesMedicalBatchModel() throws {
        let model = try #require(
            ElevenLabsProvider().models.first { $0.name == "scribe_v2_medical" }
        )

        #expect(model.displayName == "Scribe V2 Medical")
        #expect(model.isMultilingualModel)
        #expect(!model.supportsStreaming)
        #expect(AIProvider.elevenLabs.availableModels.contains(model.name))
    }

    @Test func customRecordingSoundsUseSourceVolume() {
        #expect(SoundPlaybackEngine.customSoundVolume == 1.0)
    }

    @Test func canceledTranscriptionKeepsEnhancementAttemptMetadata() {
        let transcription = Transcription(text: "draft", duration: 1)
        transcription.recordEnhancementAttempt(
            modelName: "gpt-test",
            promptName: "Polish"
        )

        transcription.markAsCanceledTranscription()

        #expect(transcription.aiEnhancementModelName == "gpt-test")
        #expect(transcription.promptName == "Polish")
        #expect(transcription.transcriptionStatus == TranscriptionStatus.canceled.rawValue)
        #expect(transcription.enhancedText == nil)
    }

    @Test func mediaRestorationUsesRecordingContinuitySession() throws {
        let recorder = try readProjectSource("VoiceInk/Recorder.swift")
        let mediaController = try readProjectSource("VoiceInk/MediaController.swift")
        let playbackController = try readProjectSource("VoiceInk/PlaybackController.swift")

        #expect(recorder.contains("mediaController.beginRecordingSession(continuity.sessionID)"))
        #expect(recorder.contains("unmuteSystemAudio(sessionID: sessionID)"))
        #expect(recorder.contains("resumeMedia(sessionID: sessionID)"))
        #expect(mediaController.contains("private var mutedDeviceIDs: Set<AudioDeviceID>"))
        #expect(mediaController.contains("for deviceID in Array(mutedDeviceIDs)"))
        #expect(playbackController.contains("activeRecordingSessionID == sessionID"))
    }

    @Test func websiteTriggersMatchHostBoundariesPathsAndPorts() throws {
        let target = try #require(
            WebsiteTriggerMatcher.target(
                fromBrowserURL: "https://WWW.Docs.Example.com:8443/guide/getting%20started/page?tab=one"
            )
        )

        #expect(WebsiteTriggerMatcher.matches(trigger: "example.com", target: target))
        #expect(WebsiteTriggerMatcher.matches(trigger: "docs.example.com/guide/getting started", target: target))
        #expect(WebsiteTriggerMatcher.matches(trigger: "https://example.com:8443/guide", target: target))
        #expect(!WebsiteTriggerMatcher.matches(trigger: "example.com:443", target: target))
        #expect(!WebsiteTriggerMatcher.matches(trigger: "docs.example.com/guid", target: target))

        let deceptiveHost = try #require(
            WebsiteTriggerMatcher.target(fromBrowserURL: "https://notexample.com/guide")
        )
        #expect(!WebsiteTriggerMatcher.matches(trigger: "example.com", target: deceptiveHost))
        #expect(WebsiteTriggerMatcher.target(fromBrowserURL: "not a url") == nil)
    }

    @Test func controlPermissionRequiresFullAccessStartingWithMacOS273() {
        let macOS272 = OperatingSystemVersion(majorVersion: 27, minorVersion: 2, patchVersion: 0)
        let macOS273 = OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)

        #expect(
            ControlPermission.evaluateStatus(
                isAccessibilityTrusted: true,
                isTrustedForAllApplications: false,
                operatingSystemVersion: macOS272
            ) == .granted
        )
        #expect(
            ControlPermission.evaluateStatus(
                isAccessibilityTrusted: true,
                isTrustedForAllApplications: false,
                operatingSystemVersion: macOS273
            ) == .chosenAppsOnly
        )
        #expect(
            ControlPermission.evaluateStatus(
                isAccessibilityTrusted: true,
                isTrustedForAllApplications: true,
                operatingSystemVersion: macOS273
            ) == .granted
        )
        #expect(
            ControlPermission.evaluateStatus(
                isAccessibilityTrusted: false,
                isTrustedForAllApplications: true,
                operatingSystemVersion: macOS273
            ) == .notGranted
        )
        #expect(ControlPermission.settingsName(on: macOS273) == "System & App Protection Override")
    }

    @Test func decemberCloudCatalogUsesCurrentProviderModelsAndLanguageRouting() throws {
        let soniox = try #require(SonioxProvider().models.first)
        #expect(soniox.name == "stt-async-v6")
        #expect(soniox.supportsStreaming)

        let elevenLabs = try #require(
            ElevenLabsProvider().models.first { $0.name == ElevenLabsProvider.ScribeModel.v3.rawValue }
        )
        #expect(elevenLabs.displayName == "Scribe V3")
        #expect(elevenLabs.supportsStreaming)
        #expect(ElevenLabsProvider.ScribeModel.v3.streamingName == "scribe_v3_live")

        let assemblyAI = try #require(
            AssemblyAIProvider().models.first { $0.name == AssemblyAIProvider.stt37RealtimeModel }
        )
        #expect(assemblyAI.displayName == "STT-3.7")
        #expect(assemblyAI.supportedLanguages["ja"] == "Japanese")
        #expect(assemblyAI.recordedOnlyLanguages["pl"]?.contains("Universal-2") == true)
        #expect(TranscriptionLanguageSupport.languages(for: assemblyAI, realtimeEnabled: true)["pl"] == nil)
        #expect(TranscriptionLanguageSupport.languages(for: assemblyAI, realtimeEnabled: false)["pl"] != nil)
        #expect(try AssemblyAIProvider.recordedModel(for: assemblyAI.name, language: "fr") == "assemblyai-stt-3-7")
        #expect(try AssemblyAIProvider.recordedModel(for: assemblyAI.name, language: "pl") == "universal-2")
    }

    @Test func decemberCloudModelMigrationPreservesSelections() throws {
        let suiteName = "VoiceInkTests.DecemberCloudMigration.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(true, forKey: "streaming-keys-migrated")
        defaults.set(true, forKey: "mistral-voxtral-3-migrated")
        defaults.set("stt-rt-v5", forKey: "CurrentTranscriptionModel")
        defaults.set(
            try JSONSerialization.data(withJSONObject: [
                ["selectedTranscriptionModelName": "universal-3-5-pro"],
                ["selectedWhisperModel": "universal-2"],
            ]),
            forKey: "modeConfigurationsV2"
        )

        StreamingKeysMigration.run(in: defaults)

        #expect(defaults.string(forKey: "CurrentTranscriptionModel") == "stt-async-v6")
        let migratedData = try #require(defaults.data(forKey: "modeConfigurationsV2"))
        let migrated = try #require(
            try JSONSerialization.jsonObject(with: migratedData) as? [[String: Any]]
        )
        #expect(migrated[0]["selectedTranscriptionModelName"] as? String == AssemblyAIProvider.stt37RealtimeModel)
        #expect(migrated[1]["selectedWhisperModel"] as? String == AssemblyAIProvider.stt37RealtimeModel)
    }

    @MainActor
    @Test func pasteReadWatcherDistinguishesReadsBeforeAndAfterPasteCommand() async {
        let receivedWatcher = PasteReadWatcher(text: "hello")
        let receivedItem = NSPasteboardItem()
        receivedWatcher.commandWillPost()
        receivedWatcher.pasteboard(nil, item: receivedItem, provideDataForType: .string)
        #expect(await receivedWatcher.waitForVerdict(processID: nil) == .received)
        #expect(receivedItem.string(forType: .string) == "hello")

        let earlyWatcher = PasteReadWatcher(text: "hello")
        earlyWatcher.pasteboard(nil, item: NSPasteboardItem(), provideDataForType: .string)
        earlyWatcher.commandWillPost()
        #expect(await earlyWatcher.waitForVerdict(processID: nil) == .unknown)
    }

    @Test func incompleteCompiledModelsAreNotReportedAsReady() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("VoiceInkModelReadiness-\(UUID().uuidString)", isDirectory: true)
        let model = root.appendingPathComponent("encoder.mlmodelc", isDirectory: true)
        try FileManager.default.createDirectory(at: model, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        #expect(!FluidAudioModelManager.modelFileIsReady(at: model))
        try Data([0x01]).write(to: model.appendingPathComponent("coremldata.bin"))
        #expect(!FluidAudioModelManager.modelFileIsReady(at: model))
        try Data([0x02]).write(to: model.appendingPathComponent("model.mil"))
        let weights = model.appendingPathComponent("weights/weight.bin")
        try FileManager.default.createDirectory(at: weights.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: weights)
        #expect(!FluidAudioModelManager.modelFileIsReady(at: model))
        try Data([0x03]).write(to: weights)
        #expect(FluidAudioModelManager.modelFileIsReady(at: model))
        try Data().write(to: model.appendingPathComponent("download.partial"))
        #expect(!FluidAudioModelManager.modelFileIsReady(at: model))
    }

    @Test func largeWavRoundTripPreservesSampleLevelAcrossWriteBlocks() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("VoiceInkAudioProcessor-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let samples = [Float](repeating: 0.25, count: 70_000)
        let processor = AudioProcessor()

        try processor.saveSamplesAsWav(samples: samples, to: url)
        let decoded = try await processor.processAudioToSamples(url)

        #expect(decoded.count == samples.count)
        #expect(abs((decoded.first ?? 0) - 0.25) < 0.001)
        #expect(abs((decoded.last ?? 0) - 0.25) < 0.001)
    }

    @Test func longResamplingKeepsConverterStateAcrossInputChunks() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("VoiceInkAudioResampling-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }

        let inputFormat = try #require(
            AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: 48_000,
                channels: 1,
                interleaved: false
            )
        )
        do {
            let inputFile = try AVAudioFile(
                forWriting: url,
                settings: inputFormat.settings,
                commonFormat: .pcmFormatFloat32,
                interleaved: false
            )
            let buffer = try #require(
                AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: 100_000)
            )
            buffer.frameLength = buffer.frameCapacity
            let channel = try #require(buffer.floatChannelData?[0])
            channel.initialize(repeating: 0.25, count: Int(buffer.frameLength))
            for _ in 0..<6 {
                try inputFile.write(from: buffer)
            }
        }

        let decoded = try await AudioProcessor().processAudioToSamples(url)
        #expect(abs(decoded.count - 200_000) <= 128)
        let stableSamples = decoded.dropFirst(100).prefix(1_000)
        let average = stableSamples.reduce(0, +) / Float(stableSamples.count)
        #expect(abs(average - 0.25) < 0.001)
    }

    @Test func recordingReliabilityAdoptionsRemainWiredToTheirLifecycles() throws {
        let recorder = try readProjectSource("VoiceInk/Recorder.swift")
        let whisper = try readProjectSource("VoiceInk/Transcription/Whisper/LibWhisper.swift")
        let recorderUI = try readProjectSource("VoiceInk/Transcription/Engine/RecorderUIManager.swift")

        #expect(recorder.contains("ScreenSleepPreventer.shared.start()"))
        #expect(recorder.contains("ScreenSleepPreventer.shared.stop()"))
        #expect(whisper.contains("params.n_max_text_ctx = 0"))
        #expect(whisper.contains("params.carry_initial_prompt = true"))
        #expect(recorderUI.contains("screenSelection.resolve()"))
        #expect(recorderUI.contains("screenSelection.reset()"))
    }

    private func testTranscriptionModel(name: String, displayName: String) -> CloudModel {
        CloudModel(
            name: name,
            displayName: displayName,
            description: "Test model",
            provider: .deepgram,
            speed: 1,
            accuracy: 1,
            isMultilingual: true,
            supportedLanguages: ["en": "English", "fr": "French"]
        )
    }

    private func readProjectSource(_ relativePath: String) throws -> String {
        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: projectRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private func restoreUserDefault(_ value: Any?, forKey key: String) {
        if let value {
            UserDefaults.standard.set(value, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

private struct LocalizedEnhancementFailure: LocalizedError {
    var errorDescription: String? {
        "Detailed enhancement failure"
    }
}
