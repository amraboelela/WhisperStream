import Foundation
import AVFoundation

/// Utilities for creating test audio data
enum AudioTestHelpers {

    /// Creates an AVAudioPCMBuffer with specified duration and sample rate
    /// - Parameters:
    ///   - duration: Duration in seconds
    ///   - sampleRate: Sample rate (default: 16000)
    ///   - amplitude: Amplitude of the signal (0.0 to 1.0)
    ///   - frequency: Frequency of the sine wave in Hz (0 for silence)
    /// - Returns: Audio buffer with generated audio
    static func createAudioBuffer(
        duration: TimeInterval,
        sampleRate: Double = 16000.0,
        amplitude: Float = 0.5,
        frequency: Float = 440.0
    ) -> AVAudioPCMBuffer? {
        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 1,
            interleaved: false
        )

        guard let format = format else { return nil }

        let frameCount = AVAudioFrameCount(duration * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            return nil
        }

        buffer.frameLength = frameCount

        guard let channelData = buffer.floatChannelData else { return nil }
        let samples = channelData[0]

        // Generate sine wave or silence
        if frequency > 0 {
            for i in 0..<Int(frameCount) {
                let phase = Float(i) * frequency * 2.0 * .pi / Float(sampleRate)
                samples[i] = amplitude * sin(phase)
            }
        } else {
            // Silence
            for i in 0..<Int(frameCount) {
                samples[i] = 0.0
            }
        }

        return buffer
    }

    /// Creates a silent audio buffer
    static func createSilence(duration: TimeInterval, sampleRate: Double = 16000.0) -> AVAudioPCMBuffer? {
        return createAudioBuffer(duration: duration, sampleRate: sampleRate, amplitude: 0.0, frequency: 0.0)
    }

    /// Creates an audio buffer with voice-like characteristics
    /// WebRTC VAD detects speech better with frequencies in human speech range (85-300Hz)
    static func createVoiceBuffer(duration: TimeInterval, sampleRate: Double = 16000.0) -> AVAudioPCMBuffer? {
        // Use amplitude 0.5 and 150Hz (middle of speech range) for better WebRTC VAD detection
        return createAudioBuffer(duration: duration, sampleRate: sampleRate, amplitude: 0.5, frequency: 150.0)
    }

    /// Creates an audio buffer with low amplitude (below most VAD thresholds)
    static func createLowAmplitudeBuffer(duration: TimeInterval, sampleRate: Double = 16000.0) -> AVAudioPCMBuffer? {
        return createAudioBuffer(duration: duration, sampleRate: sampleRate, amplitude: 0.003, frequency: 100.0)
    }

    /// Creates random noise buffer
    static func createNoiseBuffer(
        duration: TimeInterval,
        sampleRate: Double = 16000.0,
        amplitude: Float = 0.02
    ) -> AVAudioPCMBuffer? {
        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 1,
            interleaved: false
        )

        guard let format = format else { return nil }

        let frameCount = AVAudioFrameCount(duration * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            return nil
        }

        buffer.frameLength = frameCount

        guard let channelData = buffer.floatChannelData else { return nil }
        let samples = channelData[0]

        // Generate random noise
        for i in 0..<Int(frameCount) {
            samples[i] = Float.random(in: -amplitude...amplitude)
        }

        return buffer
    }
}
