import AuthenticationServices

@MainActor
enum BrowserPasskeyAuthorizationSystem {
    // MARK: - Variables

    /// Whether the system has the web browser passkey manager. visionOS has
    /// none, also for the iPad app it runs, which links AuthenticationServices
    /// weakly so that it launches there.
    nonisolated static var isAvailable: Bool {
        #if os(visionOS)
            false
        #else
            NSClassFromString("ASAuthorizationWebBrowserPublicKeyCredentialManager") != nil
        #endif
    }

    // MARK: - Actions

    nonisolated static func deviceConfiguration() -> PasskeyDeviceConfiguration {
        #if !os(visionOS)
            if isAvailable, #available(macOS 26.2, iOS 26.2, *) {
                return ASAuthorizationWebBrowserPublicKeyCredentialManager
                    .isDeviceConfiguredForPasskeys ? .configured : .notConfigured
            }
        #endif
        return .unknown
    }

    nonisolated static func authorizationState() -> PasskeyAuthorizationState {
        #if os(visionOS)
            .notDetermined
        #else
            guard isAvailable else { return .notDetermined }
            return PasskeyAuthorizationState(
                ASAuthorizationWebBrowserPublicKeyCredentialManager()
                    .authorizationStateForPlatformCredentials
            )
        #endif
    }

    static func requestAuthorization() async -> PasskeyAuthorizationState {
        #if os(visionOS)
            .notDetermined
        #else
            guard isAvailable else { return .notDetermined }
            let manager = ASAuthorizationWebBrowserPublicKeyCredentialManager()
            return await withCheckedContinuation { continuation in
                manager.requestAuthorizationForPublicKeyCredentials { state in
                    continuation.resume(
                        returning: PasskeyAuthorizationState(state)
                    )
                }
            }
        #endif
    }
}
