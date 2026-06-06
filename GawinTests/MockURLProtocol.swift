import Foundation

/// Intercepts URLSession requests in tests so SupabaseSyncService's HTTP calls
/// can be inspected (URL, headers, body) and answered without a real backend.
final class MockURLProtocol: URLProtocol {
    struct CapturedRequest {
        let url: URL
        let method: String
        let headers: [String: String]
        let bodyJSON: [String: Any]?
    }

    static var capturedRequests: [CapturedRequest] = []
    static var handler: ((CapturedRequest) -> (statusCode: Int, json: Any))?

    static func reset() {
        capturedRequests = []
        handler = nil
    }

    static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let req = request
        let bodyData = req.httpBody ?? Self.readBody(from: req.httpBodyStream)
        let bodyJSON = bodyData.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let captured = CapturedRequest(
            url: req.url ?? URL(string: "about:blank")!,
            method: req.httpMethod ?? "GET",
            headers: req.allHTTPHeaderFields ?? [:],
            bodyJSON: bodyJSON
        )
        Self.capturedRequests.append(captured)

        let (statusCode, json) = Self.handler?(captured) ?? (200, [[String: Any]]())
        let data = (try? JSONSerialization.data(withJSONObject: json)) ?? Data()
        let response = HTTPURLResponse(
            url: captured.url, statusCode: statusCode,
            httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func readBody(from stream: InputStream?) -> Data? {
        guard let stream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 4096
        var buffer = [UInt8](repeating: 0, count: bufferSize)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: bufferSize)
            guard read > 0 else { break }
            data.append(buffer, count: read)
        }
        return data
    }
}
