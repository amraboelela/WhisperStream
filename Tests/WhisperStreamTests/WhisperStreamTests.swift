import XCTest
@testable import WhisperStream

final class WhisperStreamTests: XCTestCase {

    func testWhisperStreamInitialization() async throws {
        let stream = WhisperStream()
        XCTAssertNotNil(stream)
    }

    func testStartStop() async throws {
        let stream = WhisperStream()
        try await stream.start()
        await stream.stop()
    }
}
