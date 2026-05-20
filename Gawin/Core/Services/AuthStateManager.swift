import Foundation
import Observation

@Observable @MainActor
final class AuthStateManager {
    var isAuthenticated = false
    var userId: String = ""
    var userEmail: String = ""
    var accessToken: String = ""

    private let authService = SupabaseAuthService()

    // MARK: - Session Restore

    func restoreSession() async {
        if let token  = KeychainService.load(forKey: KeychainService.accessTokenKey),
           let uid    = KeychainService.load(forKey: KeychainService.userIdKey),
           let email  = KeychainService.load(forKey: KeychainService.userEmailKey),
           !token.isEmpty, !uid.isEmpty {
            accessToken     = token
            userId          = uid
            userEmail       = email
            isAuthenticated = true
            return
        }
        // Cached token not found — try refresh
        if let refresh = KeychainService.load(forKey: KeychainService.refreshTokenKey), !refresh.isEmpty {
            await tryRefresh(refreshToken: refresh)
        }
    }

    // MARK: - Auth Actions

    func signIn(email: String, password: String) async throws {
        let priorUserId = KeychainService.load(forKey: KeychainService.userIdKey) ?? ""
        let session = try await authService.signIn(email: email, password: password)
        wipeLocalDataIfDifferentUser(priorUserId: priorUserId, newUserId: session.userId)
        store(session)
    }

    func signUp(email: String, password: String) async throws {
        let priorUserId = KeychainService.load(forKey: KeychainService.userIdKey) ?? ""
        let session = try await authService.signUp(email: email, password: password)
        wipeLocalDataIfDifferentUser(priorUserId: priorUserId, newUserId: session.userId)
        store(session)
    }

    func signOut() async {
        await authService.signOut(accessToken: accessToken)
        LocalDataWipeService.wipeAll(context: SharedModelContainer.shared.mainContext)
        KeychainService.delete(forKey: KeychainService.accessTokenKey)
        KeychainService.delete(forKey: KeychainService.refreshTokenKey)
        KeychainService.delete(forKey: KeychainService.userIdKey)
        KeychainService.delete(forKey: KeychainService.userEmailKey)
        KeychainService.delete(forKey: KeychainService.expiresAtKey)
        isAuthenticated = false
        userId          = ""
        userEmail       = ""
        accessToken     = ""
    }

    private func wipeLocalDataIfDifferentUser(priorUserId: String, newUserId: String) {
        guard !priorUserId.isEmpty, priorUserId != newUserId else { return }
        LocalDataWipeService.wipeAll(context: SharedModelContainer.shared.mainContext)
    }

    // MARK: - Private

    private func tryRefresh(refreshToken: String) async {
        guard let session = try? await authService.refreshToken(refreshToken) else { return }
        store(session)
    }

    private func store(_ session: AuthSession) {
        KeychainService.save(session.accessToken,  forKey: KeychainService.accessTokenKey)
        KeychainService.save(session.refreshToken, forKey: KeychainService.refreshTokenKey)
        KeychainService.save(session.userId,       forKey: KeychainService.userIdKey)
        KeychainService.save(session.email,        forKey: KeychainService.userEmailKey)
        KeychainService.save(Self.expiresAtFormatter.string(from: session.expiresAt),
                             forKey: KeychainService.expiresAtKey)
        accessToken     = session.accessToken
        userId          = session.userId
        userEmail       = session.email
        isAuthenticated = true
    }

    static let expiresAtFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}
