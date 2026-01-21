import Foundation
import SwiftWhisper
import AVFoundation
import WebRTC

/// WhisperStream provides real-time streaming transcription capabilities
/// by handling audio preprocessing, voice activity detection, and buffering
/// before sending audio segments to SwiftWhisper for transcription.
///
/// ## Input Requirements
/// - **Audio Format**: Mono PCM Float32
/// - **Sample Rate**: 16kHz (REQUIRED - do not send other sample rates)
/// - **Chunk Size**: ~0.5 seconds recommended for optimal latency/accuracy balance
///
/// ## Usage
/// ```swift
/// let stream = try WhisperStream(modelPath: "model.bin")
/// stream.onTranscription { text in
///     print("Transcribed: \(text)")
/// }
/// try await stream.start()
/// // Send 16kHz mono audio chunks via processAudioChunk()
/// await stream.stop()
/// ```
public actor WhisperStream {

    // MARK: - Properties

    private let whisper: Whisper?
    private var isRunning = false
    private var transcriptionCallback: (@Sendable (String) -> Void)?
    internal var testMode = false

    // WebRTC VAD
    private var vad: WebRTCVAD?

    // Audio buffer for accumulating chunks
    private var audioBuffer: [Float] = []

    // VAD state
    private var isSpeaking = false
    private var silenceDuration: Double = 0.0      // seconds
    private var speechDuration: Double = 0.0       // seconds
    private var currentSegmentDuration: Double = 0.0  // seconds

    // Expose state for testing
    internal var bufferLength: Int { audioBuffer.count }
    internal var isCurrentlySpeaking: Bool { isSpeaking }
    internal var currentSilenceDuration: Double { silenceDuration }
    internal var currentSpeechDuration: Double { speechDuration }

    // VAD parameters (time-based, not chunk-based)
    private let silenceThreshold: Double = 1.0      // seconds of silence to end segment
    private let speechConfirmation: Double = 0.5    // seconds of speech to confirm start
    private let maxSegmentDuration: Double = 30.0   // seconds - force flush long segments

    // Sample rate (Whisper standard)
    private let sampleRate: Double = 16000.0

    // MARK: - Initialization

    /// Initialize WhisperStream with a Whisper model
    /// - Parameter modelPath: Path to the Whisper model file
    public init(modelPath: String) throws {
        self.whisper = try Whisper(fromFileURL: URL(fileURLWithPath: modelPath))
        self.vad = try? WebRTCVAD(mode: .aggressive, frameLength: .ms30)
    }

    /// Internal initializer for testing without a real model
    internal init(testMode: Bool) {
        self.whisper = nil
        self.testMode = testMode
        self.vad = try? WebRTCVAD(mode: .aggressive, frameLength: .ms30)
    }

    // MARK: - Public Methods

    /// Starts the audio streaming and transcription process
    public func start() async throws {
        guard !isRunning else { return }
        isRunning = true
        audioBuffer.removeAll()
        isSpeaking = false
        silenceDuration = 0.0
        speechDuration = 0.0
        currentSegmentDuration = 0.0
    }

    /// Stops the audio streaming and transcription process
    public func stop() async {
        guard isRunning else { return }
        isRunning = false

        // Process any remaining audio in buffer
        if !audioBuffer.isEmpty && isSpeaking {
            await processSegment()
        }

        audioBuffer.removeAll()
    }

    /// Sets up a callback to receive transcription results
    /// - Parameter callback: Closure called with transcribed text (on main thread)
    public func onTranscription(_ callback: @escaping @Sendable (String) -> Void) {
        self.transcriptionCallback = callback
    }

    /// Process an audio chunk from the app
    ///
    /// **IMPORTANT**: Audio must be mono Float32 PCM at 16kHz.
    /// Do not send audio at other sample rates - resample in your app before calling this method.
    ///
    /// This method is lightweight and non-blocking, making it safe to call from real-time audio callbacks.
    ///
    /// - Parameter buffer: Audio buffer at 16kHz mono (from AVAudioEngine or other source)
    public func processAudioChunk(_ buffer: AVAudioPCMBuffer) async {
        guard isRunning else { return }

        // Verify sample rate
        guard abs(buffer.format.sampleRate - sampleRate) < 1.0 else {
            print("WhisperStream warning: Audio must be at 16kHz, got \(buffer.format.sampleRate)Hz. Ignoring chunk.")
            return
        }

        // Convert buffer to Float array
        guard let channelData = buffer.floatChannelData else { return }
        let frameLength = Int(buffer.frameLength)
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: frameLength))

        // Calculate chunk duration
        let chunkDuration = Double(frameLength) / sampleRate

        // Run VAD on this chunk
        let hasVoice = await detectVoiceActivity(in: samples)

        if hasVoice {
            speechDuration += chunkDuration
            silenceDuration = 0.0

            // Confirm speech started
            if !isSpeaking && speechDuration >= speechConfirmation {
                isSpeaking = true
            }

            // Add to buffer if speaking
            if isSpeaking {
                audioBuffer.append(contentsOf: samples)
                currentSegmentDuration += chunkDuration

                // Force flush if segment is too long
                if currentSegmentDuration >= maxSegmentDuration {
                    await processSegment()
                    audioBuffer.removeAll()
                    currentSegmentDuration = 0.0
                    // Keep isSpeaking = true to continue next segment
                }
            }
        } else {
            speechDuration = 0.0

            if isSpeaking {
                // Add to buffer during speech (might be brief pause)
                audioBuffer.append(contentsOf: samples)
                silenceDuration += chunkDuration
                currentSegmentDuration += chunkDuration

                // End of speech detected
                if silenceDuration >= silenceThreshold {
                    await processSegment()
                    audioBuffer.removeAll()
                    isSpeaking = false
                    silenceDuration = 0.0
                    currentSegmentDuration = 0.0
                }
            }
        }
    }

    // MARK: - Private Methods

    /// Detect voice activity in audio samples using WebRTC VAD
    /// - Parameter samples: Audio samples to analyze (must be 16kHz)
    /// - Returns: True if voice activity detected
    private func detectVoiceActivity(in samples: [Float]) async -> Bool {
        guard let vad = vad else {
            // Fallback to simple energy-based detection if VAD is not available
            let sumSquares = samples.reduce(0.0) { $0 + ($1 * $1) }
            let rms = sqrt(sumSquares / Float(samples.count))
            return rms > 0.01
        }

        return await vad.process(samples: samples)
    }

    /// Normalize audio segment to target RMS level
    /// This improves Whisper accuracy and reduces hallucinations
    /// - Parameters:
    ///   - samples: Audio samples to normalize (modified in place)
    ///   - targetRMS: Target RMS level (default: 0.03)
    private func normalizeRMS(_ samples: inout [Float], targetRMS: Float = 0.03) {
        // Calculate current RMS
        let sumSquares = samples.reduce(0.0) { $0 + ($1 * $1) }
        let rms = sqrt(sumSquares / Float(samples.count))

        // Guard against silence or near-silence
        guard rms > 1e-6 else { return }

        // Apply gain to reach target RMS
        let gain = targetRMS / rms
        for i in samples.indices {
            samples[i] *= gain
        }
    }

    /// Process accumulated audio segment with Whisper
    private func processSegment() async {
        guard !audioBuffer.isEmpty else { return }

        // In test mode, just call callback with mock text
        if testMode {
            if let callback = transcriptionCallback {
                Task { @MainActor in
                    callback("Test transcription")
                }
            }
            return
        }

        // Transcribe the segment
        guard let whisper = whisper else { return }

        do {
            // Normalize audio to improve Whisper accuracy
            var normalizedSegment = audioBuffer
            normalizeRMS(&normalizedSegment)

            // Transcribe the normalized segment
            let segments = try await whisper.transcribe(audioFrames: normalizedSegment)

            // Combine all segment texts
            let fullText = segments.map { $0.text }.joined(separator: " ").trimmingCharacters(in: .whitespaces)

            if !fullText.isEmpty {
                // Call the callback on main thread
                if let callback = transcriptionCallback {
                    Task { @MainActor in
                        callback(fullText)
                    }
                }
            }
        } catch {
            print("WhisperStream transcription error: \(error)")
        }
    }
}
