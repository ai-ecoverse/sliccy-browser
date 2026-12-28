#if SLICCY
    import XCTest

    @testable import Crest

    /// What finds Sliccy Browser for Mac's data, which breaks without a sign
    /// when it changes.
    final class SliccyMacIdentityTests: XCTestCase {
        // MARK: - Actions - Tests

        /// iCloud Keychain carries passwords between the Mac app and the
        /// iPhone and iPad app, which find them by this exact service.
        func testPasswordsKeepTheServiceTheMobileAppFindsThemBy() throws {
            let space = try XCTUnwrap(UUID(uuidString: "0E5B3B5C-3C43-4E0A-9C0B-6D1B4C1F7A10"))
            XCTAssertEqual(
                CredentialKeychainNamespace.service(for: space),
                "com.pauldavis.crest.space.0e5b3b5c-3c43-4e0a-9c0b-6d1b4c1f7a10.credential")
        }

        /// The iPad app on the same Mac reaches the Mac app's keychain items.
        /// Under one name, erasing a Space in either app would delete the key
        /// the other one's vault is sealed with.
        func testTheMacAppKeepsVaultKeysOfItsOwn() {
            XCTAssertNotEqual(BrowserVaultKey.service, "com.pauldavis.crest.vault-key")
            XCTAssertNotEqual(BrowserVaultStore.service, "com.pauldavis.crest.vault-store")
        }

        /// The iPad app on a Mac keeps its data in the folder Crest, in the
        /// container the Mac app shares with it.
        func testTheMacAppStaysOutOfTheFolderTheMobileAppAndCrestUse() {
            XCTAssertNotEqual(ProductIdentity.storageDirectoryName, "Crest")
        }

        /// The iPad app may have left its data in the same container, whose
        /// settings, files and website data the Mac app must neither read nor
        /// delete.
        func testTheMacAppSharesNoNamesWithTheMobileAppInTheirContainer() throws {
            let profile = try XCTUnwrap(UUID(uuidString: "0E5B3B5C-3C43-4E0A-9C0B-6D1B4C1F7A10"))
            XCTAssertNotEqual(ProductContainer.setting("devTools.allowedOrigins"), "devTools.allowedOrigins")
            XCTAssertNotEqual(
                ProductContainer.files.standardizedFileURL, URL.applicationSupportDirectory.standardizedFileURL)
            let store = ProductContainer.websiteDataStore(forProfile: profile)
            XCTAssertNotEqual(store, profile)
            XCTAssertEqual(store, ProductContainer.websiteDataStore(forProfile: profile))
        }
    }
#endif
