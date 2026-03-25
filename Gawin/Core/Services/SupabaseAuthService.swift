import Foundation

struct AuthSession {
    let accessToken: String
    let refreshToken: String
    let userId: String
    let email: String
    let expiresAt: Date
}

enum AuthError: LocalizedError {
    case invalidURL
    case invalidResponse
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:            return "Invalid Supabase URL"
        case .invalidResponse:       return "Unexpected server response"
        case .serverError(let msg):  return msg
        }
    }
}

final class SupabaseAuthService {
    private let baseURL: String
    private let anonKey: String
    private let session = URLSession.shared

    init() {
        let url = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String ?? ""
        self.baseURL = "\(url)/auth/v1"
        self.anonKey = Bundle.main.object(forInfoDictionaryKey: "SUPABASE_KEY") as? String ?? ""
    }

    func signIn(email: String, password: String) async throws -> AuthSession {
        try await authenticate(path: "token?grant_type=password", body: ["email": email, "password": password])
    }

    func signUp(email: String, password: String) async throws -> AuthSession {
        try await authenticate(path: "signup", body: ["email": email, "password": password])
    }

    func refreshToken(_ token: String) async throws -> AuthSession {
        try await authenticate(path: "token?grant_type=refresh_token", body: ["refresh_token": token])
    }

    func signOut(accessToken: String) async {
        guard let url = URL(string: "\(baseURL)/logout") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(anonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        _ = try? await session.data(for: req)
    }

    // MARK: - Private

    private func authenticate(path: String, body: [String: String]) async throws -> AuthSession {
        guard let url = URL(string: "\(baseURL)/\(path)") else { throw AuthError.invalidURL }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(anonKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: req)

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"] as? String
            throw AuthError.serverError(msg ?? "Authentication failed (\(http.statusCode))")
        }

        guard
            let json         = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let accessToken  = json["access_token"]  as? String,
            let refreshToken = json["refresh_token"] as? String,
            let expiresIn    = json["expires_in"]    as? Double,
            let user         = json["user"]          as? [String: Any],
            let userId       = user["id"]            as? String
        else { throw AuthError.invalidResponse }

        return AuthSession(
            accessToken:  accessToken,
            refreshToken: refreshToken,
            userId:       userId,
            email:        user["email"] as? String ?? "",
            expiresAt:    Date(timeIntervalSinceNow: expiresIn)
        )
    }
}
