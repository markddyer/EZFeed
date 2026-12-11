import Foundation
import Security

/// N13 route 2 (owner's choice C, 10 December 2026): the hunt's key. The owner makes it in the Anthropic Console, for
/// the EZFeed workspace only, and pastes it in Me > Weekly hunt. It is used for the hunt and nothing else.
protocol HuntKeyStore: Sendable {
    func read() -> String?
    func save(_ key: String) -> Bool
    func delete()
}

/// This phone's Keychain only: never iCloud, never a backup moved to another phone, and only while unlocked.
struct KeychainHuntKey: HuntKeyStore {
    /// One per app, so EZFeed and EZFeedDev do not share it.
    private let service = (Bundle.main.bundleIdentifier ?? "com.tracker.ezfeed") + ".hunt"

    private var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "anthropic",
         kSecAttrSynchronizable: false]
    }

    func read() -> String? {
        var query = item
        query[kSecReturnData] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func save(_ key: String) -> Bool {
        delete()
        var new = item
        new[kSecValueData] = Data(key.utf8)
        new[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }

    func delete() {
        SecItemDelete(item as CFDictionary)
    }
}

/// Sample mode and tests: never the Keychain.
final class MemoryHuntKey: HuntKeyStore, @unchecked Sendable {
    private let lock = NSLock()
    private var key: String?

    init(_ key: String? = nil) { self.key = key }

    func read() -> String? { lock.withLock { key } }
    func save(_ key: String) -> Bool { lock.withLock { self.key = key }; return true }
    func delete() { lock.withLock { key = nil } }
}
