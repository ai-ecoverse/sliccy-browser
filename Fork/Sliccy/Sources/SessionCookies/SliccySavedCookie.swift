#if SLICCY
    import Foundation

    /// A session cookie as the app keeps it, with every attribute WebKit gives
    /// one. It never shows its value when it is printed.
    struct SliccySavedCookie: Codable, Sendable {
        // MARK: - Types

        /// What makes two cookies the same one, the later replacing the
        /// earlier.
        struct Identity: Codable, Hashable, Sendable {
            let name: String
            /// With a leading dot for a cookie its subdomains get too.
            let domain: String
            let path: String
            /// The top-level site the cookie is partitioned under.
            let partition: String?

            init(_ cookie: HTTPCookie) {
                name = cookie.name
                domain = cookie.domain.lowercased()
                path = cookie.path
                partition = cookie.properties?[SliccySavedCookie.partitionKey] as? String
            }
        }

        /// What a cookie says besides its identity.
        struct Content: Codable, Equatable, Sendable {
            let value: String
            let isSecure: Bool
            let isHTTPOnly: Bool
            let sameSite: String?
            let version: Int
        }

        // MARK: - Static Variables

        /// WebKit has no public constants for these three.
        private static let partitionKey = HTTPCookiePropertyKey("StoragePartition")
        private static let httpOnlyKey = HTTPCookiePropertyKey("HttpOnly")
        private static let createdKey = HTTPCookiePropertyKey("Created")

        /// The properties a saved cookie carries. A cookie with any other isn't
        /// kept, since it would come back without it.
        private static let carried: Set<HTTPCookiePropertyKey> = [
            .name, .value, .domain, .path, .secure, .sameSitePolicy, .version, .discard, partitionKey, httpOnlyKey,
            createdKey,
        ]

        // MARK: - Variables

        let identity: Identity
        let content: Content
        /// When the site set the cookie, which clearing the last hour's data
        /// goes by.
        let created: Double?

        /// The cookie to give WebKit; nil when it wouldn't be the one saved.
        var cookie: HTTPCookie? {
            var properties: [HTTPCookiePropertyKey: Any] = [
                .name: identity.name, .value: content.value, .domain: identity.domain, .path: identity.path,
                .version: String(content.version), .discard: "TRUE",
            ]
            if content.isSecure { properties[.secure] = "TRUE" }
            if content.isHTTPOnly { properties[Self.httpOnlyKey] = "TRUE" }
            if let sameSite = content.sameSite { properties[.sameSitePolicy] = sameSite }
            if let partition = identity.partition { properties[Self.partitionKey] = partition }
            if let created { properties[Self.createdKey] = created }
            guard let cookie = HTTPCookie(properties: properties), let rebuilt = SliccySavedCookie(cookie),
                rebuilt.identity == identity, rebuilt.content == content
            else { return nil }
            return cookie
        }

        // MARK: - Actions - Comparing

        /// Whether `cookie` is this one, set at the same time, and not one a
        /// site set again since with the same value.
        func isSame(as cookie: HTTPCookie) -> Bool {
            guard let other = SliccySavedCookie(cookie) else { return false }
            return other.identity == identity && other.content == content && other.created == created
        }

        // MARK: - Initializers

        /// Nil for a cookie that expires on a date, which WebKit keeps itself,
        /// and for one with a property that couldn't be brought back.
        init?(_ cookie: HTTPCookie) {
            guard cookie.isSessionOnly, let properties = cookie.properties,
                Self.carried.isSuperset(of: properties.keys)
            else { return nil }
            identity = Identity(cookie)
            content = Content(
                value: cookie.value, isSecure: cookie.isSecure, isHTTPOnly: cookie.isHTTPOnly,
                sameSite: cookie.sameSitePolicy?.rawValue, version: cookie.version)
            created = (properties[Self.createdKey] as? NSNumber)?.doubleValue
        }
    }

    extension SliccySavedCookie: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
        var description: String { "session cookie" }
        var debugDescription: String { description }
        var customMirror: Mirror { Mirror(self, children: []) }
    }

    extension SliccySavedCookie.Content: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
        var description: String { "session cookie" }
        var debugDescription: String { description }
        var customMirror: Mirror { Mirror(self, children: []) }
    }
#endif
