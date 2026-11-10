//
//  AppSettings.swift
//  iProov Identity Example App
//

import Foundation

class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard
    private static let preferAuthorizationCodeKey = "preferAuthorizationCode"
    private static let addLegacyCredentialsKey = "addLegacyCredentials"

    @Published var preferAuthorizationCode: Bool {
        didSet {
            defaults.set(preferAuthorizationCode, forKey: Self.preferAuthorizationCodeKey)
        }
    }

    @Published var addLegacyCredentials: Bool {
        didSet {
            defaults.set(addLegacyCredentials, forKey: Self.addLegacyCredentialsKey)
        }
    }

    private init() {
        self.preferAuthorizationCode = defaults.bool(forKey: Self.preferAuthorizationCodeKey)
        // On by default, as on Android, which always adds them.
        self.addLegacyCredentials = defaults.object(forKey: Self.addLegacyCredentialsKey) as? Bool ?? true
    }
}
