import AuthenticationServices

// visionOS has no web browser passkey manager.
#if !os(visionOS)
    extension PasskeyAuthorizationState {
        init(
            _ state: ASAuthorizationWebBrowserPublicKeyCredentialManager.AuthorizationState
        ) {
            self =
                switch state {
                case .authorized:
                    .authorized
                case .denied:
                    .denied
                case .notDetermined:
                    .notDetermined
                @unknown default:
                    .notDetermined
                }
        }
    }
#endif
