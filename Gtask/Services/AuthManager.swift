//
//  AuthManager.swift
//  Gtask
//

import Foundation
import AuthenticationServices
import Security

@MainActor
class AuthManager: ObservableObject {
    // MARK: - Google OAuth Configuration
    // OAuth 凭据从 Secrets.swift 读取（该文件已被 .gitignore 排除）
    static let clientID = OAuthSecrets.clientID
    static let clientSecret = OAuthSecrets.clientSecret
    // Redirect URI scheme = 反转 Client ID 的域名部分
    // 例: "xxxx.apps.googleusercontent.com" → "com.googleusercontent.apps.xxxx"
    static let redirectURI: String = {
        let reversedID = OAuthSecrets.clientID
            .replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
        return "com.googleusercontent.apps.\(reversedID):/oauth2redirect"
    }()
    static let scope = "https://www.googleapis.com/auth/tasks"
    static let authURL = "https://accounts.google.com/o/oauth2/v2/auth"
    static let tokenURL = "https://oauth2.googleapis.com/token"

    private static let keychainService = "com.syhien.Gtask"
    private static let keychainAccount = "google-oauth-credentials"
    // Keychain Access Group 必须与 Widget 一致，格式: TeamID.自定义名
    static let keychainAccessGroup = "7FG9WH6PBP.syhien.Gtask.shared"

    @Published var isAuthenticated = false
    @Published var isLoading = false
    @Published var errorMessage: String?

    private var credentials: StoredCredentials?
    private var authSession: ASWebAuthenticationSession?
    private var presentationProvider: PresentationContextProvider?

    init() {
        loadCredentials()
    }

    // MARK: - Public API

    var accessToken: String? {
        credentials?.accessToken
    }

    func signIn() {
        guard Self.clientID != "YOUR_GOOGLE_CLIENT_ID" else {
            errorMessage = "请先在 AuthManager.swift 中配置你的 Google OAuth Client ID 和 Secret"
            return
        }

        isLoading = true
        errorMessage = nil

        var components = URLComponents(string: Self.authURL)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: Self.clientID),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: Self.scope),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
        ]

        guard let authURL = components.url else {
            errorMessage = "无法构建认证 URL"
            isLoading = false
            return
        }

        let scheme = Self.redirectURI.components(separatedBy: ":").first

        let session = ASWebAuthenticationSession(
            url: authURL,
            callbackURLScheme: scheme
        ) { [weak self] callbackURL, error in
            Task { @MainActor in
                guard let self = self else { return }
                self.authSession = nil

                if let error = error {
                    if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                        self.isLoading = false
                        return
                    }
                    self.errorMessage = "认证失败: \(error.localizedDescription)"
                    self.isLoading = false
                    return
                }

                guard let callbackURL = callbackURL,
                      let code = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?
                          .queryItems?.first(where: { $0.name == "code" })?.value else {
                    self.errorMessage = "未收到授权码"
                    self.isLoading = false
                    return
                }

                await self.exchangeCodeForToken(code)
            }
        }

        // Keep strong reference to the session so it's not deallocated
        self.authSession = session

        // Find the key window for presentation
        if let window = NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first {
            let provider = PresentationContextProvider(window: window)
            self.presentationProvider = provider
            session.presentationContextProvider = provider
        }

        session.prefersEphemeralWebBrowserSession = false

        if !session.start() {
            errorMessage = "无法启动认证会话"
            isLoading = false
            self.authSession = nil
        }
    }

    func signOut() {
        credentials = nil
        isAuthenticated = false
        deleteFromKeychain()
    }

    func ensureValidToken() async -> String? {
        guard let creds = credentials else { return nil }

        if creds.expiresAt > Date().addingTimeInterval(60) {
            return creds.accessToken
        }

        // Token expired, refresh it
        guard let refreshToken = creds.refreshToken else {
            signOut()
            return nil
        }

        do {
            let newCreds = try await refreshAccessToken(refreshToken)
            self.credentials = newCreds
            saveCredentials()
            return newCreds.accessToken
        } catch {
            errorMessage = "Token 刷新失败: \(error.localizedDescription)"
            signOut()
            return nil
        }
    }

    // MARK: - Token Exchange

    private func exchangeCodeForToken(_ code: String) async {
        do {
            var request = URLRequest(url: URL(string: Self.tokenURL)!)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

            let body = [
                "code": code,
                "client_id": Self.clientID,
                "client_secret": Self.clientSecret,
                "redirect_uri": Self.redirectURI,
                "grant_type": "authorization_code"
            ]
            request.httpBody = body.map { "\($0.key)=\($0.value)" }
                .joined(separator: "&")
                .data(using: .utf8)

            let (data, _) = try await URLSession.shared.data(for: request)
            let tokenResponse = try JSONDecoder().decode(OAuthTokenResponse.self, from: data)

            self.credentials = StoredCredentials(
                accessToken: tokenResponse.access_token,
                refreshToken: tokenResponse.refresh_token,
                expiresAt: Date().addingTimeInterval(TimeInterval(tokenResponse.expires_in))
            )

            saveCredentials()
            isAuthenticated = true
            isLoading = false
        } catch {
            errorMessage = "Token 交换失败: \(error.localizedDescription)"
            isLoading = false
        }
    }

    private func refreshAccessToken(_ refreshToken: String) async throws -> StoredCredentials {
        var request = URLRequest(url: URL(string: Self.tokenURL)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = [
            "client_id": Self.clientID,
            "client_secret": Self.clientSecret,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ]
        request.httpBody = body.map { "\($0.key)=\($0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, _) = try await URLSession.shared.data(for: request)
        let tokenResponse = try JSONDecoder().decode(OAuthTokenResponse.self, from: data)

        return StoredCredentials(
            accessToken: tokenResponse.access_token,
            refreshToken: tokenResponse.refresh_token ?? refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(tokenResponse.expires_in))
        )
    }

    // MARK: - Keychain Storage

    private let sharedGroupID = "7FG9WH6PBP.com.syhien.Gtask"

    private func sharedContainerURL() -> URL? {
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: sharedGroupID)
    }

    private func saveCredentials() {
        guard let creds = credentials else { return }
        guard let data = try? JSONEncoder().encode(creds) else { return }

        // 1. Save to Keychain
        deleteFromKeychain()

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
            kSecAttrAccessGroup as String: Self.keychainAccessGroup,
            kSecValueData as String: data,
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            print("[Keychain] Save failed: \(status)")
        }

        // 2. Save to Shared Container (Fallback for Widget)
        if let sharedURL = sharedContainerURL() {
            let fileURL = sharedURL.appendingPathComponent("shared_creds.json")
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private func loadCredentials() {
        // 1. Try Keychain First
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
            kSecAttrAccessGroup as String: Self.keychainAccessGroup,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecSuccess, let data = result as? Data,
           let creds = try? JSONDecoder().decode(StoredCredentials.self, from: data) {
            self.credentials = creds
            self.isAuthenticated = true
            return
        }

        // 2. Try Shared Container (Fallback)
        if let sharedURL = sharedContainerURL() {
            let fileURL = sharedURL.appendingPathComponent("shared_creds.json")
            if let data = try? Data(contentsOf: fileURL),
               let creds = try? JSONDecoder().decode(StoredCredentials.self, from: data) {
                self.credentials = creds
                self.isAuthenticated = true
                
                // Restore to Keychain for future
                saveCredentials()
            }
        }
    }

    private func deleteFromKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
            kSecAttrAccessGroup as String: Self.keychainAccessGroup,
        ]
        SecItemDelete(query as CFDictionary)
        
        // Also delete from shared container
        if let sharedURL = sharedContainerURL() {
            let fileURL = sharedURL.appendingPathComponent("shared_creds.json")
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

}

// MARK: - Presentation Context Provider

class PresentationContextProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    let window: NSWindow

    init(window: NSWindow) {
        self.window = window
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        window
    }
}
