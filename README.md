# WhisperStream

A lightweight Swift package for real-time streaming transcription, built on top of [SwiftWhisper](https://github.com/exPHAT/SwiftWhisper).

## Overview

WhisperStream provides a complete audio preprocessing pipeline that receives audio chunks from your app, detects voice activity, buffers speech segments, and sends them to SwiftWhisper for transcription. It bridges the gap between raw audio input and Whisper's transcription capabilities, making it simple to add real-time subtitles to your macOS or iOS applications.

Your app handles audio capture (microphone or ScreenCaptureKit), and WhisperStream handles everything else: VAD, buffering, segmenting, and transcription.

## Features

- **Voice Activity Detection (VAD)**: Automatically detects when speech starts and ends
- **Audio Buffering**: Intelligently accumulates chunks and segments audio for optimal Whisper processing
- **Streaming Transcription**: Real-time text delivery via callbacks
- **Simple Integration**: Your app captures audio and sends chunks - WhisperStream handles the rest
- **Clean Architecture**: Clear separation between audio processing (WhisperStream) and transcription (SwiftWhisper)
- **Cross-Platform**: Designed for both macOS and iOS

## Installation

### Swift Package Manager

Add WhisperStream to your project via Swift Package Manager:

```swift
dependencies: [
    .package(url: "https://github.com/amraboelela/WhisperStream.git", from: "1.0.0")
]
```

Then add it to your target dependencies:

```swift
targets: [
    .target(
        name: "YourTarget",
        dependencies: ["WhisperStream"]
    )
]
```

## Usage

```swift
import WhisperStream
import AVFoundation

// Initialize WhisperStream with Whisper model
let stream = WhisperStream(modelPath: "path/to/whisper/model")

// Set up transcription callback
await stream.onTranscription { text in
    print("Transcribed: \(text)")
}

// Start WhisperStream processing
await stream.start()

// Your app captures audio and sends chunks to WhisperStream
// Recommended: 0.5 second chunks at 16kHz sample rate
let audioEngine = AVAudioEngine()
let inputNode = audioEngine.inputNode
let inputFormat = inputNode.outputFormat(forBus: 0)

inputNode.installTap(onBus: 0, bufferSize: 8000, format: inputFormat) { buffer, time in
    // Send audio chunk to WhisperStream
    Task {
        await stream.processAudioChunk(buffer)
    }
}

try audioEngine.start()

// When done, stop everything
audioEngine.stop()
inputNode.removeTap(onBus: 0)
await stream.stop()
```

## Requirements

- iOS 15.0+ / macOS 12.0+
- Swift 5.9+
- Xcode 15.0+

## Dependencies

- [SwiftWhisper](https://github.com/exPHAT/SwiftWhisper): OpenAI's Whisper speech recognition model for Swift

## Architecture

WhisperStream follows a clear pipeline architecture:

```
Your App
  ├─ Audio Capture (AVAudioEngine, ScreenCaptureKit)
  └─ Sends 0.5s chunks to WhisperStream
      ↓
WhisperStream
  ├─ Voice Activity Detection (VAD)
  ├─ Audio Buffering (accumulate chunks)
  ├─ Segmenting (detect speech boundaries)
  └─ Sends segments to SwiftWhisper
      ↓
SwiftWhisper (transcription)
      ↓
WhisperStream (callback to your app)
      ↓
Your App (display subtitles)
```

### Layer Responsibilities

**Your App:**
- Captures audio from microphone or ScreenCaptureKit
- Sends fixed-size chunks (0.5 seconds recommended) to WhisperStream via `processAudioChunk()`

**WhisperStream:**
- Detects whether chunks contain speech (VAD)
- Accumulates chunks until a full speech segment is formed
- Detects speech boundaries (start/end of speech)
- Sends complete segments to SwiftWhisper for transcription
- Forwards transcription results back to your app via callbacks

**SwiftWhisper:**
- Receives audio segments
- Returns transcription text

## License

MIT License - See [LICENSE](LICENSE) for details.

## Author

Created by Amr Aboelela

## Contributing

Contributions are welcome! Please feel free to submit issues or pull requests.
