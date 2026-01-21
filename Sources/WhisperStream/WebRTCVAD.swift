import Foundation
import WebRTC

/// Wrapper around WebRTC VAD for voice activity detection
actor WebRTCVAD {

    // MARK: - Types

    enum VADMode: Int32 {
        case quality = 0      // High quality, less aggressive
        case lowBitrate = 1   // Low bitrate, more aggressive
        case aggressive = 2    // Aggressive filtering
        case veryAggressive = 3 // Very aggressive filtering
    }

    enum FrameLength: Int {
        case ms10 = 160   // 10ms at 16kHz
        case ms20 = 320   // 20ms at 16kHz
        case ms30 = 480   // 30ms at 16kHz
    }

    // MARK: - Properties

    private var vadHandle: OpaquePointer?
    private let mode: VADMode
    private let frameLength: FrameLength

    // MARK: - Initialization

    init(mode: VADMode = .aggressive, frameLength: FrameLength = .ms30) throws {
        self.mode = mode
        self.frameLength = frameLength

        // Create VAD instance
        guard let handle = WebRtcVad_Create() else {
            throw VADError.initializationFailed
        }

        vadHandle = handle

        // Set VAD mode
        let result = WebRtcVad_set_mode(handle, mode.rawValue)
        guard result == 0 else {
            WebRtcVad_Free(handle)
            throw VADError.modeSetupFailed
        }
    }

    deinit {
        if let handle = vadHandle {
            WebRtcVad_Free(handle)
        }
    }

    // MARK: - Public Methods

    /// Process audio samples and detect voice activity
    /// WebRTC VAD requires exact frame lengths (10ms, 20ms, or 30ms at 16kHz).
    /// This method splits input samples into frames and returns true if any frame contains voice.
    /// - Parameter samples: Audio samples at 16kHz (Float32)
    /// - Returns: True if voice activity detected in any frame
    func process(samples: [Float]) -> Bool {
        guard let handle = vadHandle else { return false }

        // Convert Float samples to Int16 (WebRTC VAD requirement)
        let int16Samples = samples.map { sample -> Int16 in
            let scaled = sample * 32767.0
            return Int16(max(-32768, min(32767, scaled)))
        }

        // WebRTC VAD requires exactly frameLength samples per call
        let requiredLength = frameLength.rawValue
        guard int16Samples.count >= requiredLength else {
            return false
        }

        // Process in frame-sized chunks (e.g., 30ms = 480 samples at 16kHz)
        // Return true if ANY frame contains voice
        var offset = 0

        while offset + requiredLength <= int16Samples.count {
            let frameData = Array(int16Samples[offset..<(offset + requiredLength)])

            let result = frameData.withUnsafeBytes { (pointer: UnsafeRawBufferPointer) -> Int32 in
                let int16Pointer = pointer.baseAddress?.assumingMemoryBound(to: Int16.self)
                return WebRtcVad_Process(handle, 16000, int16Pointer, Int32(requiredLength))
            }

            if result == 1 {
                // Voice detected in this frame
                return true
            } else if result == -1 {
                // Error occurred - stop processing
                return false
            }

            offset += requiredLength
        }

        // No voice detected in any frame
        return false
    }

    // MARK: - Errors

    enum VADError: Error {
        case initializationFailed
        case modeSetupFailed
    }
}
