import XCTest
@testable import Gawin

final class ImageScanServiceTests: XCTestCase {
    private let fakeImageData = Data("fake-jpeg-bytes".utf8)

    override func setUp() {
        super.setUp()
        MockURLProtocol.reset()
    }

    // MARK: - Happy Path

    func testExtractItems_validResponse_returnsItemArray() async throws {
        MockURLProtocol.handler = { _ in
            let body: [String: Any] = [
                "content": [["type": "text", "text": "[\"Eggs — 3 dozen\", \"Chicken breast — 1 kg\"]"]]
            ]
            return (200, body)
        }
        let service = ImageScanService(apiKey: "test-key", session: MockURLProtocol.makeSession())
        let items = try await service.extractItems(from: fakeImageData)
        XCTAssertEqual(items, ["Eggs — 3 dozen", "Chicken breast — 1 kg"])
    }

    func testExtractItems_responseWithCodeFence_stripsAndParses() async throws {
        let text = "```json\n[\"Item A\", \"Item B\"]\n```"
        MockURLProtocol.handler = { _ in
            let body: [String: Any] = [
                "content": [["type": "text", "text": text]]
            ]
            return (200, body)
        }
        let service = ImageScanService(apiKey: "test-key", session: MockURLProtocol.makeSession())
        let items = try await service.extractItems(from: fakeImageData)
        XCTAssertEqual(items, ["Item A", "Item B"])
    }

    // MARK: - Request Shape

    func testExtractItems_setsRequiredHeaders() async throws {
        MockURLProtocol.handler = { _ in
            let body: [String: Any] = ["content": [["type": "text", "text": "[]"]]]
            return (200, body)
        }
        let service = ImageScanService(apiKey: "my-secret-key", session: MockURLProtocol.makeSession())
        _ = try await service.extractItems(from: fakeImageData)

        let req = try XCTUnwrap(MockURLProtocol.capturedRequests.first)
        XCTAssertEqual(req.headers["x-api-key"], "my-secret-key")
        XCTAssertEqual(req.headers["anthropic-version"], "2023-06-01")
        let contentType = req.headers.first(where: { $0.key.lowercased() == "content-type" })?.value
        XCTAssertEqual(contentType, "application/json")
        XCTAssertEqual(req.method, "POST")
        XCTAssertTrue(req.url.absoluteString.contains("api.anthropic.com"))
    }

    // MARK: - Error Paths

    func testExtractItems_missingAPIKey_throwsMissingAPIKeyError() async {
        let service = ImageScanService(apiKey: "", session: MockURLProtocol.makeSession())
        do {
            _ = try await service.extractItems(from: fakeImageData)
            XCTFail("Expected missingAPIKey error")
        } catch ImageScanError.missingAPIKey {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testExtractItems_http401_throwsAPIError() async {
        MockURLProtocol.handler = { _ in
            return (401, ["error": ["message": "invalid api key"]] as [String: Any])
        }
        let service = ImageScanService(apiKey: "bad-key", session: MockURLProtocol.makeSession())
        do {
            _ = try await service.extractItems(from: fakeImageData)
            XCTFail("Expected apiError")
        } catch ImageScanError.apiError(let code, _) {
            XCTAssertEqual(code, 401)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testExtractItems_malformedResponseText_throwsParseError() async {
        MockURLProtocol.handler = { _ in
            let body: [String: Any] = [
                "content": [["type": "text", "text": "not valid json at all"]]
            ]
            return (200, body)
        }
        let service = ImageScanService(apiKey: "test-key", session: MockURLProtocol.makeSession())
        do {
            _ = try await service.extractItems(from: fakeImageData)
            XCTFail("Expected parseError")
        } catch ImageScanError.parseError {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testExtractItems_emptyContentArray_throwsParseError() async {
        MockURLProtocol.handler = { _ in
            return (200, ["content": [] as [Any]])
        }
        let service = ImageScanService(apiKey: "test-key", session: MockURLProtocol.makeSession())
        do {
            _ = try await service.extractItems(from: fakeImageData)
            XCTFail("Expected parseError")
        } catch ImageScanError.parseError {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
