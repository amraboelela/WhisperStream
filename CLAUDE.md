# CLAUDE.md
Project-specific instructions for WhisperStream development.

## Project Overview
WhisperStream is a Swift package that provides real-time streaming transcription capabilities on top of SwiftWhisper. It handles audio preprocessing, voice activity detection, buffering, and segmenting to deliver clean speech chunks for transcription.

## Architecture Guidelines

### System Workflow

```
App Audio Capture (mic or ScreenCaptureKit)
      ↓ (0.5s chunks via processAudioChunk)
WhisperStream
  ├─ VAD (Voice Activity Detection)
  ├─ Buffering (accumulate chunks)
  ├─ Segmenting (detect speech boundaries)
  └─ Sends segments to SwiftWhisper
      ↓
SwiftWhisper (transcription)
      ↓
WhisperStream (text callback)
      ↓
App displays subtitles
```

### Layer Responsibilities

**App Layer:**
- Captures audio continuously from microphone or ScreenCaptureKit
- Sends fixed-size chunks (0.5 seconds recommended) to WhisperStream

**WhisperStream Layer:**
- VAD: Detects whether chunks contain speech
- Buffering: Accumulates audio chunks until a full speech segment is formed
- Segmenting: Splits audio into meaningful speech segments (start/end of speech)
- Sends complete segments to SwiftWhisper for transcription
- Forwards transcription results back to app via callbacks

**SwiftWhisper Layer:**
- Receives audio segments
- Returns transcription text

### Core Components
- **Audio Processing**: Receives fixed-size chunks from app (NOT responsible for capture)
- **Voice Activity Detection (VAD)**: WebRTC-based VAD for production-grade speech detection (aggressive mode, 30ms frames)
- **Audio Buffering**: Accumulate chunks and manage segment buffering for optimal Whisper processing
- **Segmenting Logic**: Determine speech boundaries and create complete segments
- **Streaming Interface**: Provide callbacks/delegates for real-time transcription results
- **SwiftWhisper Integration**: Clean separation - WhisperStream preprocesses, SwiftWhisper transcribes

### VAD Implementation
- Uses Google WebRTC VAD (via stasel/WebRTC package)
- Configured for aggressive filtering (best for real-time scenarios)
- 30ms frame length for balance between latency and accuracy
- Falls back to simple energy-based detection if WebRTC VAD unavailable

### Audio Chunk Parameters
- **Chunk Size**: 0.5 seconds (small enough for near-real-time, big enough for meaningful speech)
- **Sample Rate**: 16kHz (Whisper standard)
- **Format**: PCM Float32 or Int16

### Code Style
- Use Swift concurrency (async/await, actors) for audio processing
- Prefer protocol-oriented design for audio source abstraction
- Keep audio processing separate from transcription logic
- Use clear, descriptive naming for audio/VAD-related components

### Platform Support
- Primary target: macOS and iOS
- Consider platform-specific audio APIs (AVFoundation, ScreenCaptureKit)
- Keep reusable components platform-agnostic where possible

## Development Workflow
- Follow Swift Package Manager conventions
- Write clean, testable code with clear separation of concerns
- Document public APIs thoroughly
- Keep dependencies minimal (SwiftWhisper is primary dependency)

## Testing
- Unit tests for VAD logic and buffering
- Integration tests with mock audio sources
- Performance tests for real-time processing requirements

## Notes
- This package is a preprocessing layer - it does NOT reimplement Whisper
- Focus on audio quality and timing for optimal transcription results
- Real-time performance is critical - optimize audio processing pipeline
