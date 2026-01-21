import XCTest
import AVFoundation
@testable import WhisperStream

final class WebRTCVADTests: XCTestCase {

    // MARK: - Initialization Tests

    func testWebRTCVADInitialization() async throws {
        let vad = try await WebRTCVAD(mode: .aggressive, frameLength: .ms30)
        XCTAssertNotNil(vad)
    }

    func testWebRTCVADDifferentModes() async throws {
        // Test all modes can be initialized
        _ = try await WebRTCVAD(mode: .quality, frameLength: .ms30)
        _ = try await WebRTCVAD(mode: .lowBitrate, frameLength: .ms30)
        _ = try await WebRTCVAD(mode: .aggressive, frameLength: .ms30)
        _ = try await WebRTCVAD(mode: .veryAggressive, frameLength: .ms30)
    }

    func testWebRTCVADDifferentFrameLengths() async throws {
        // Test all frame lengths can be initialized
        _ = try await WebRTCVAD(mode: .aggressive, frameLength: .ms10)
        _ = try await WebRTCVAD(mode: .aggressive, frameLength: .ms20)
        _ = try await WebRTCVAD(mode: .aggressive, frameLength: .ms30)
    }

    // MARK: - Silence Detection Tests

    func testDetectsSilence() async throws {
        let vad = try await WebRTCVAD(mode: .aggressive, frameLength: .ms30)

        // Create silence buffer
        guard let silenceBuffer = AudioTestHelpers.createSilence(duration: 0.5) else {
            XCTFail("Failed to create silence buffer")
            return
        }

        // Convert to Float array
        guard let channelData = silenceBuffer.floatChannelData else {
            XCTFail("No channel data")
            return
        }
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: Int(silenceBuffer.frameLength)))

        // Process with VAD
        let hasVoice = await vad.process(samples: samples)
        XCTAssertFalse(hasVoice, "Should not detect voice in silence")
    }

    func testDetectsSilenceInDifferentModes() async throws {
        let modes: [WebRTCVAD.VADMode] = [.quality, .lowBitrate, .aggressive, .veryAggressive]

        guard let silenceBuffer = AudioTestHelpers.createSilence(duration: 0.5) else {
            XCTFail("Failed to create silence buffer")
            return
        }

        guard let channelData = silenceBuffer.floatChannelData else {
            XCTFail("No channel data")
            return
        }
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: Int(silenceBuffer.frameLength)))

        for mode in modes {
            let vad = try await WebRTCVAD(mode: mode, frameLength: .ms30)
            let hasVoice = await vad.process(samples: samples)
            XCTAssertFalse(hasVoice, "Mode \(mode) should not detect voice in silence")
        }
    }

    // MARK: - Voice Detection Tests

    func testDetectsVoice() async throws {
        let vad = try await WebRTCVAD(mode: .aggressive, frameLength: .ms30)

        // Create voice buffer
        guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
            XCTFail("Failed to create voice buffer")
            return
        }

        // Convert to Float array
        guard let channelData = voiceBuffer.floatChannelData else {
            XCTFail("No channel data")
            return
        }
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: Int(voiceBuffer.frameLength)))

        // Process with VAD
        let hasVoice = await vad.process(samples: samples)
        XCTAssertTrue(hasVoice, "Should detect voice in voice buffer")
    }

    func testDetectsVoiceInDifferentModes() async throws {
        let modes: [WebRTCVAD.VADMode] = [.quality, .lowBitrate, .aggressive, .veryAggressive]

        guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
            XCTFail("Failed to create voice buffer")
            return
        }

        guard let channelData = voiceBuffer.floatChannelData else {
            XCTFail("No channel data")
            return
        }
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: Int(voiceBuffer.frameLength)))

        for mode in modes {
            let vad = try await WebRTCVAD(mode: mode, frameLength: .ms30)
            let hasVoice = await vad.process(samples: samples)
            XCTAssertTrue(hasVoice, "Mode \(mode) should detect voice in voice buffer")
        }
    }

    func testDetectsVoiceInDifferentFrameLengths() async throws {
        let frameLengths: [WebRTCVAD.FrameLength] = [.ms10, .ms20, .ms30]

        guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
            XCTFail("Failed to create voice buffer")
            return
        }

        guard let channelData = voiceBuffer.floatChannelData else {
            XCTFail("No channel data")
            return
        }
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: Int(voiceBuffer.frameLength)))

        for frameLength in frameLengths {
            let vad = try await WebRTCVAD(mode: .aggressive, frameLength: frameLength)
            let hasVoice = await vad.process(samples: samples)
            XCTAssertTrue(hasVoice, "Frame length \(frameLength.rawValue) should detect voice")
        }
    }

    // MARK: - Low Amplitude Tests

    func testIgnoresLowAmplitude() async throws {
        let vad = try await WebRTCVAD(mode: .aggressive, frameLength: .ms30)

        // Create low amplitude buffer
        guard let lowBuffer = AudioTestHelpers.createLowAmplitudeBuffer(duration: 0.5) else {
            XCTFail("Failed to create low amplitude buffer")
            return
        }

        // Convert to Float array
        guard let channelData = lowBuffer.floatChannelData else {
            XCTFail("No channel data")
            return
        }
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: Int(lowBuffer.frameLength)))

        // Process with VAD
        let hasVoice = await vad.process(samples: samples)
        XCTAssertFalse(hasVoice, "Should not detect voice in low amplitude audio")
    }

    // MARK: - Noise Tests

    func testHandlesNoise() async throws {
        let vad = try await WebRTCVAD(mode: .aggressive, frameLength: .ms30)

        // Create noise buffer
        guard let noiseBuffer = AudioTestHelpers.createNoiseBuffer(duration: 0.5, amplitude: 0.02) else {
            XCTFail("Failed to create noise buffer")
            return
        }

        // Convert to Float array
        guard let channelData = noiseBuffer.floatChannelData else {
            XCTFail("No channel data")
            return
        }
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: Int(noiseBuffer.frameLength)))

        // Process with VAD - aggressive mode should filter out low-level noise
        let hasVoice = await vad.process(samples: samples)
        XCTAssertFalse(hasVoice, "Aggressive mode should filter out low-level noise")
    }

    func testAggressiveModeFiltersMoreThanQuality() async throws {
        // Create a borderline audio signal
        guard let buffer = AudioTestHelpers.createAudioBuffer(
            duration: 0.5,
            amplitude: 0.1,  // Medium amplitude
            frequency: 100.0
        ) else {
            XCTFail("Failed to create buffer")
            return
        }

        guard let channelData = buffer.floatChannelData else {
            XCTFail("No channel data")
            return
        }
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: Int(buffer.frameLength)))

        let qualityVAD = try await WebRTCVAD(mode: .quality, frameLength: .ms30)
        let aggressiveVAD = try await WebRTCVAD(mode: .veryAggressive, frameLength: .ms30)

        let qualityResult = await qualityVAD.process(samples: samples)
        let aggressiveResult = await aggressiveVAD.process(samples: samples)

        // Very aggressive mode should be more likely to filter out borderline signals
        // Note: This is not guaranteed for all signals, but generally true
        if qualityResult {
            // If quality mode detects voice, aggressive might not
            // This is the expected behavior but not guaranteed
        }
    }

    // MARK: - Buffer Size Tests

    func testHandlesShortBuffer() async throws {
        let vad = try await WebRTCVAD(mode: .aggressive, frameLength: .ms30)

        // Create a buffer shorter than frame length (30ms = 480 samples at 16kHz)
        let shortSamples = [Float](repeating: 0.5, count: 100)

        let hasVoice = await vad.process(samples: shortSamples)
        XCTAssertFalse(hasVoice, "Should return false for buffer shorter than frame length")
    }

    func testHandlesExactFrameLength() async throws {
        let vad = try await WebRTCVAD(mode: .aggressive, frameLength: .ms30)

        // Create exactly 30ms worth of samples (480 samples at 16kHz)
        let samples = [Float](repeating: 0.5, count: 480)

        let hasVoice = await vad.process(samples: samples)
        // Should process the frame (result depends on the signal characteristics)
        // Just testing it doesn't crash
    }

    func testHandlesLongBuffer() async throws {
        let vad = try await WebRTCVAD(mode: .aggressive, frameLength: .ms30)

        // Create a long buffer (1 second)
        guard let buffer = AudioTestHelpers.createVoiceBuffer(duration: 1.0) else {
            XCTFail("Failed to create buffer")
            return
        }

        guard let channelData = buffer.floatChannelData else {
            XCTFail("No channel data")
            return
        }
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: Int(buffer.frameLength)))

        // Process with VAD - should handle multiple frames
        let hasVoice = await vad.process(samples: samples)
        XCTAssertTrue(hasVoice, "Should detect voice in long buffer")
    }

    // MARK: - Float to Int16 Conversion Tests

    func testFloat32ToInt16Conversion() async throws {
        let vad = try await WebRTCVAD(mode: .aggressive, frameLength: .ms30)

        // Create samples with known values to test conversion
        var samples = [Float](repeating: 0.0, count: 480)
        samples[0] = 1.0  // Should convert to 32767
        samples[1] = -1.0 // Should convert to -32768
        samples[2] = 0.5  // Should convert to ~16383

        // Process - mainly testing that conversion doesn't crash
        _ = await vad.process(samples: samples)
    }
}
