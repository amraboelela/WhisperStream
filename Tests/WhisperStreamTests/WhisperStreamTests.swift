import XCTest
import AVFoundation
@testable import WhisperStream

final class WhisperStreamTests: XCTestCase {

    // MARK: - Initialization Tests

    func testWhisperStreamTestModeInitialization() async throws {
        let stream = WhisperStream(testMode: true)
        XCTAssertNotNil(stream)
        let testMode = await stream.testMode
        XCTAssertTrue(testMode)
    }

    // MARK: - Start/Stop Tests

    func testStartStop() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()
        await stream.stop()
    }

    func testMultipleStartsIgnored() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()
        try await stream.start() // Should be ignored
        await stream.stop()
    }

    func testMultipleStopsIgnored() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()
        await stream.stop()
        await stream.stop() // Should be ignored
    }

    // MARK: - VAD Tests

    func testVADDetectsSilence() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()

        // Send silence buffer - WebRTC VAD should not detect speech
        guard let silenceBuffer = AudioTestHelpers.createSilence(duration: 0.5) else {
            XCTFail("Failed to create silence buffer")
            return
        }

        await stream.processAudioChunk(silenceBuffer)

        // Check that we're not speaking
        let isSpeaking = await stream.isCurrentlySpeaking
        XCTAssertFalse(isSpeaking, "WebRTC VAD should not detect speech in silence")

        await stream.stop()
    }

    func testVADDetectsVoice() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()

        // Send voice buffers (need 2+ to confirm speech)
        // WebRTC VAD should reliably detect voice in 150Hz signal at 0.5 amplitude
        for _ in 0..<3 {
            guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
                XCTFail("Failed to create voice buffer")
                return
            }
            await stream.processAudioChunk(voiceBuffer)
        }

        // Check that we're speaking
        let isSpeaking = await stream.isCurrentlySpeaking
        XCTAssertTrue(isSpeaking, "WebRTC VAD should detect speech in voice buffer")

        await stream.stop()
    }

    func testVADRequiresSpeechConfirmation() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()

        // Send only 1 voice buffer (not enough to confirm)
        guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
            XCTFail("Failed to create voice buffer")
            return
        }
        await stream.processAudioChunk(voiceBuffer)

        // Should still be waiting for confirmation
        let isSpeaking = await stream.isCurrentlySpeaking
        XCTAssertFalse(isSpeaking, "Should require multiple frames to confirm speech")

        await stream.stop()
    }

    func testVADIgnoresLowAmplitude() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()

        // Send low amplitude buffer
        // WebRTC VAD should filter out low amplitude signals (0.003 amplitude)
        guard let lowBuffer = AudioTestHelpers.createLowAmplitudeBuffer(duration: 0.5) else {
            XCTFail("Failed to create low amplitude buffer")
            return
        }

        for _ in 0..<3 {
            await stream.processAudioChunk(lowBuffer)
        }

        // Check that we're not speaking
        let isSpeaking = await stream.isCurrentlySpeaking
        XCTAssertFalse(isSpeaking, "WebRTC VAD should not detect speech in low amplitude audio")

        await stream.stop()
    }

    // MARK: - Buffering Tests

    func testBufferAccumulatesDuringSpeech() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()

        // Send voice buffers to start speech
        for _ in 0..<3 {
            guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
                XCTFail("Failed to create voice buffer")
                return
            }
            await stream.processAudioChunk(voiceBuffer)
        }

        // Check buffer has accumulated
        let bufferLength = await stream.bufferLength
        XCTAssertGreaterThan(bufferLength, 0, "Buffer should accumulate during speech")

        await stream.stop()
    }

    func testBufferDoesNotAccumulateDuringSilence() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()

        // Send silence buffers
        guard let silenceBuffer = AudioTestHelpers.createSilence(duration: 0.5) else {
            XCTFail("Failed to create silence buffer")
            return
        }

        for _ in 0..<3 {
            await stream.processAudioChunk(silenceBuffer)
        }

        // Check buffer is empty
        let bufferLength = await stream.bufferLength
        XCTAssertEqual(bufferLength, 0, "Buffer should not accumulate during silence")

        await stream.stop()
    }

    func testBufferClearsAfterSegmentEnd() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()

        // Send voice buffers to start speech
        for _ in 0..<3 {
            guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
                XCTFail("Failed to create voice buffer")
                return
            }
            await stream.processAudioChunk(voiceBuffer)
        }

        // Send silence to end speech (need 1.0 second = 2 chunks at 0.5s each)
        guard let silenceBuffer = AudioTestHelpers.createSilence(duration: 0.5) else {
            XCTFail("Failed to create silence buffer")
            return
        }

        for _ in 0..<3 {
            await stream.processAudioChunk(silenceBuffer)
        }

        // Wait a bit for processing
        try await Task.sleep(for: .milliseconds(100))

        // Check buffer is cleared
        let bufferLength = await stream.bufferLength
        XCTAssertEqual(bufferLength, 0, "Buffer should clear after segment ends")

        await stream.stop()
    }

    // MARK: - Segmenting Tests

    func testSegmentCreatedAfterSilence() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()

        var transcriptionReceived = false
        stream.onTranscription { _ in
            transcriptionReceived = true
        }

        // Send voice buffers to start speech
        for _ in 0..<3 {
            guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
                XCTFail("Failed to create voice buffer")
                return
            }
            await stream.processAudioChunk(voiceBuffer)
        }

        // Send silence to end speech (need 1.0 second = 2 chunks at 0.5s each)
        guard let silenceBuffer = AudioTestHelpers.createSilence(duration: 0.5) else {
            XCTFail("Failed to create silence buffer")
            return
        }

        for _ in 0..<3 {
            await stream.processAudioChunk(silenceBuffer)
        }

        // Wait for processing
        try await Task.sleep(for: .milliseconds(200))

        // Check transcription was called
        XCTAssertTrue(transcriptionReceived, "Transcription should be called after segment ends")

        await stream.stop()
    }

    func testSilenceFrameCountIncreasesDuringSpeechPause() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()

        // Start speech
        for _ in 0..<3 {
            guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
                XCTFail("Failed to create voice buffer")
                return
            }
            await stream.processAudioChunk(voiceBuffer)
        }

        // Send silence
        guard let silenceBuffer = AudioTestHelpers.createSilence(duration: 0.5) else {
            XCTFail("Failed to create silence buffer")
            return
        }

        for _ in 0..<3 {
            await stream.processAudioChunk(silenceBuffer)
        }

        // Check silence duration increases
        let silenceDuration = await stream.currentSilenceDuration
        XCTAssertGreaterThan(silenceDuration, 0, "Silence duration should increase during pause")

        await stream.stop()
    }

    func testSpeechFrameCountResetsDuringSilence() async throws {
        let stream = WhisperStream(testMode: true)
        try await stream.start()

        // Send some voice
        guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
            XCTFail("Failed to create voice buffer")
            return
        }
        await stream.processAudioChunk(voiceBuffer)

        // Send silence
        guard let silenceBuffer = AudioTestHelpers.createSilence(duration: 0.5) else {
            XCTFail("Failed to create silence buffer")
            return
        }
        await stream.processAudioChunk(silenceBuffer)

        // Check speech duration is reset
        let speechDuration = await stream.currentSpeechDuration
        XCTAssertEqual(speechDuration, 0.0, accuracy: 0.01, "Speech duration should reset during silence")

        await stream.stop()
    }

    // MARK: - Callback Tests

    func testCallbackRegistration() async throws {
        let stream = WhisperStream(testMode: true)

        var callbackCalled = false
        stream.onTranscription { _ in
            callbackCalled = true
        }

        try await stream.start()

        // Send voice and then silence to trigger segment
        for _ in 0..<3 {
            guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
                XCTFail("Failed to create voice buffer")
                return
            }
            await stream.processAudioChunk(voiceBuffer)
        }

        guard let silenceBuffer = AudioTestHelpers.createSilence(duration: 0.5) else {
            XCTFail("Failed to create silence buffer")
            return
        }

        for _ in 0..<3 {
            await stream.processAudioChunk(silenceBuffer)
        }

        // Wait for processing
        try await Task.sleep(for: .milliseconds(200))

        XCTAssertTrue(callbackCalled, "Callback should be called")

        await stream.stop()
    }

    func testCallbackReceivesText() async throws {
        let stream = WhisperStream(testMode: true)

        var receivedText: String?
        stream.onTranscription { text in
            receivedText = text
        }

        try await stream.start()

        // Send voice and then silence to trigger segment
        for _ in 0..<3 {
            guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
                XCTFail("Failed to create voice buffer")
                return
            }
            await stream.processAudioChunk(voiceBuffer)
        }

        guard let silenceBuffer = AudioTestHelpers.createSilence(duration: 0.5) else {
            XCTFail("Failed to create silence buffer")
            return
        }

        for _ in 0..<3 {
            await stream.processAudioChunk(silenceBuffer)
        }

        // Wait for processing
        try await Task.sleep(for: .milliseconds(200))

        XCTAssertNotNil(receivedText, "Should receive text")
        XCTAssertEqual(receivedText, "Test transcription", "Should receive test transcription text")

        await stream.stop()
    }

    // MARK: - Integration Tests

    func testCompleteWorkflow() async throws {
        let stream = WhisperStream(testMode: true)

        var transcriptionCount = 0
        stream.onTranscription { _ in
            transcriptionCount += 1
        }

        try await stream.start()

        // Simulate speech pattern: voice -> silence -> voice -> silence
        for cycle in 0..<2 {
            // Send voice
            for _ in 0..<3 {
                guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
                    XCTFail("Failed to create voice buffer")
                    return
                }
                await stream.processAudioChunk(voiceBuffer)
            }

            // Send silence to end segment
            guard let silenceBuffer = AudioTestHelpers.createSilence(duration: 0.5) else {
                XCTFail("Failed to create silence buffer")
                return
            }

            for _ in 0..<11 {
                await stream.processAudioChunk(silenceBuffer)
            }

            // Wait for processing
            try await Task.sleep(for: .milliseconds(200))
        }

        // Should have received 2 transcriptions
        XCTAssertEqual(transcriptionCount, 2, "Should receive transcription for each segment")

        await stream.stop()
    }

    func testStopProcessesRemainingAudio() async throws {
        let stream = WhisperStream(testMode: true)

        var transcriptionReceived = false
        stream.onTranscription { _ in
            transcriptionReceived = true
        }

        try await stream.start()

        // Send voice without ending silence
        for _ in 0..<3 {
            guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
                XCTFail("Failed to create voice buffer")
                return
            }
            await stream.processAudioChunk(voiceBuffer)
        }

        // Stop should process remaining audio
        await stream.stop()

        // Wait for processing
        try await Task.sleep(for: .milliseconds(200))

        XCTAssertTrue(transcriptionReceived, "Stop should process remaining audio in buffer")
    }

    func testProcessAudioChunkIgnoredWhenNotRunning() async throws {
        let stream = WhisperStream(testMode: true)

        guard let voiceBuffer = AudioTestHelpers.createVoiceBuffer(duration: 0.5) else {
            XCTFail("Failed to create voice buffer")
            return
        }

        // Process chunk without starting
        await stream.processAudioChunk(voiceBuffer)

        // Buffer should be empty
        let bufferLength = await stream.bufferLength
        XCTAssertEqual(bufferLength, 0, "Should ignore chunks when not running")
    }
}
