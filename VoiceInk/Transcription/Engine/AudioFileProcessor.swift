import Foundation
import AVFoundation
import os

class AudioProcessor {
    private let logger = Logger(subsystem: "com.metrovoc.voiceink", category: "AudioProcessor")

    struct AudioFormat {
        static let targetSampleRate: Double = 16000.0
        static let targetChannels: UInt32 = 1
        static let targetBitDepth: UInt32 = 16
    }

    enum AudioProcessingError: LocalizedError {
        case invalidAudioFile
        case conversionFailed
        case exportFailed
        case unsupportedFormat
        case sampleExtractionFailed
        
        var errorDescription: String? {
            switch self {
            case .invalidAudioFile:
                return String(localized: "The audio file is invalid or corrupted")
            case .conversionFailed:
                return String(localized: "Failed to convert the audio format")
            case .exportFailed:
                return String(localized: "Failed to export the processed audio")
            case .unsupportedFormat:
                return String(localized: "The audio format is not supported")
            case .sampleExtractionFailed:
                return String(localized: "Failed to extract audio samples")
            }
        }
    }
    
    func processAudioToSamples(_ url: URL) async throws -> [Float] {
        guard let audioFile = try? AVAudioFile(forReading: url) else {
            throw AudioProcessingError.invalidAudioFile
        }
        
        let format = audioFile.processingFormat
        let totalFrames = audioFile.length
        
        let outputFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: AudioFormat.targetSampleRate,
            channels: AudioFormat.targetChannels,
            interleaved: false
        )
        
        guard let outputFormat = outputFormat else {
            throw AudioProcessingError.unsupportedFormat
        }
        
        guard totalFrames > 0 else { return [] }

        let chunkSize: AVAudioFrameCount = 1 << 18
        let inputCapacity = min(chunkSize, AVAudioFrameCount(totalFrames))
        guard let inputBuffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: inputCapacity) else {
            throw AudioProcessingError.conversionFailed
        }

        let ratio = AudioFormat.targetSampleRate / format.sampleRate
        var allSamples: [Float] = []
        let estimatedSamples = (Double(totalFrames) * ratio).rounded(.up) + 1_024
        allSamples.reserveCapacity(Int(min(estimatedSamples, AudioFormat.targetSampleRate * 3_600)))

        if format.sampleRate == AudioFormat.targetSampleRate,
           format.channelCount == AudioFormat.targetChannels {
            while audioFile.framePosition < totalFrames {
                try Task.checkCancellation()
                let remaining = totalFrames - audioFile.framePosition
                try audioFile.read(into: inputBuffer, frameCount: min(inputCapacity, AVAudioFrameCount(remaining)))
                appendMonoSamples(from: inputBuffer, to: &allSamples)
            }
            return allSamples
        }

        guard let converter = AVAudioConverter(from: format, to: outputFormat) else {
            throw AudioProcessingError.conversionFailed
        }
        let outputCapacity = AVAudioFrameCount((Double(inputCapacity) * ratio).rounded(.up)) + 1_024
        guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: outputCapacity) else {
            throw AudioProcessingError.conversionFailed
        }

        while audioFile.framePosition < totalFrames {
            try Task.checkCancellation()
            let remaining = totalFrames - audioFile.framePosition
            try audioFile.read(into: inputBuffer, frameCount: min(inputCapacity, AVAudioFrameCount(remaining)))
            var suppliedInput = false

            while true {
                var conversionError: NSError?
                let status = converter.convert(to: outputBuffer, error: &conversionError) { _, inputStatus in
                    if suppliedInput {
                        inputStatus.pointee = .noDataNow
                        return nil
                    }
                    suppliedInput = true
                    inputStatus.pointee = .haveData
                    return inputBuffer
                }
                guard conversionError == nil, status != .error else {
                    throw AudioProcessingError.conversionFailed
                }
                appendMonoSamples(from: outputBuffer, to: &allSamples)
                if status != .haveData { break }
            }
        }

        var signaledEndOfStream = false
        while true {
            var conversionError: NSError?
            let status = converter.convert(to: outputBuffer, error: &conversionError) { _, inputStatus in
                if signaledEndOfStream {
                    inputStatus.pointee = .noDataNow
                } else {
                    signaledEndOfStream = true
                    inputStatus.pointee = .endOfStream
                }
                return nil
            }
            guard conversionError == nil, status != .error else {
                throw AudioProcessingError.conversionFailed
            }
            appendMonoSamples(from: outputBuffer, to: &allSamples)
            if status != .haveData { break }
        }

        return allSamples
    }

    private func appendMonoSamples(from buffer: AVAudioPCMBuffer, to samples: inout [Float]) {
        guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
        samples.append(contentsOf: UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }

    func saveSamplesAsWav(samples: [Float], to url: URL) throws {
        let outputFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: AudioFormat.targetSampleRate,
            channels: AudioFormat.targetChannels,
            interleaved: true
        )

        guard let outputFormat = outputFormat else {
            throw AudioProcessingError.unsupportedFormat
        }

        let blockFrames = 1 << 16
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: outputFormat,
            frameCapacity: AVAudioFrameCount(min(max(samples.count, 1), blockFrames))
        ), let destination = buffer.int16ChannelData?[0] else {
            throw AudioProcessingError.conversionFailed
        }

        // Create audio file
        let audioFile = try AVAudioFile(
            forWriting: url,
            settings: outputFormat.settings,
            commonFormat: .pcmFormatInt16,
            interleaved: true
        )

        try samples.withUnsafeBufferPointer { source in
            var offset = 0
            while offset < source.count {
                let count = min(Int(buffer.frameCapacity), source.count - offset)
                for index in 0..<count {
                    let sample = max(-1, min(1, source[offset + index]))
                    destination[index] = Int16(sample * Float(Int16.max))
                }
                buffer.frameLength = AVAudioFrameCount(count)
                try audioFile.write(from: buffer)
                offset += count
            }
        }
    }
} 
