import Foundation

enum ImageScanError: LocalizedError {
    case missingAPIKey
    case apiError(Int, String)
    case parseError
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Anthropic API key is not configured. Add ANTHROPIC_API_KEY to Secrets.xcconfig."
        case .apiError(let code, _):
            return "Could not reach the AI service (error \(code)). Check your API key and try again."
        case .parseError:
            return "Could not read the list from this image. Try a clearer photo."
        case .networkError:
            return "Network error — check your connection and try again."
        }
    }
}

final class ImageScanService {
    private static let model = "claude-haiku-4-5-20251001"

    private let apiKey: String
    private let session: URLSession

    init(apiKey: String = Bundle.main.object(forInfoDictionaryKey: "ANTHROPIC_API_KEY") as? String ?? "",
         session: URLSession = .shared) {
        self.apiKey = apiKey
        self.session = session
    }

    func extractItems(from imageData: Data, mimeType: String = "image/jpeg") async throws -> [String] {
        guard !apiKey.isEmpty else { throw ImageScanError.missingAPIKey }

        let base64 = imageData.base64EncodedString()
        let body: [String: Any] = [
            "model": Self.model,
            "max_tokens": 1024,
            "messages": [[
                "role": "user",
                "content": [
                    [
                        "type": "image",
                        "source": [
                            "type": "base64",
                            "media_type": mimeType,
                            "data": base64
                        ]
                    ],
                    [
                        "type": "text",
                        "text": "Extract every item from this list image. Return ONLY a valid JSON array of strings, one string per item, preserving the original text. Example: [\"Eggs - 3 dozen\", \"Chicken breast\"]"
                    ]
                ]
            ]]
        ]

        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw ImageScanError.networkError(error)
        }

        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
                .flatMap { $0["error"] as? [String: Any] }
                .flatMap { $0["message"] as? String } ?? "Unknown error"
            throw ImageScanError.apiError(http.statusCode, message)
        }

        return try parseItems(from: data)
    }

    private func parseItems(from data: Data) throws -> [String] {
        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let content = json["content"] as? [[String: Any]],
            let first = content.first,
            let text = first["text"] as? String
        else { throw ImageScanError.parseError }

        return try decodeArray(from: text)
    }

    private func decodeArray(from text: String) throws -> [String] {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            cleaned = cleaned
                .components(separatedBy: "\n")
                .dropFirst()
                .dropLast()
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard
            let jsonData = cleaned.data(using: .utf8),
            let array = try? JSONDecoder().decode([String].self, from: jsonData)
        else { throw ImageScanError.parseError }
        return array
    }
}
