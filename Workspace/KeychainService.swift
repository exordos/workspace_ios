//
//  KeychainService.swift
//  Workspace
//
//

import Foundation

class KeychainService {
    static func getValueFromKeychain(for key: String) throws -> Data? {
        let item = KeychainItem(service: KeychainItem.defaultService, account: key)
        return try item.readValue()
    }

    static func getStringValueFromKeychain(for key: String) throws -> String? {
        let item = KeychainItem(service: KeychainItem.defaultService, account: key)
        return try item.readStringValue()
    }

    static func setStringValueToKeychain(value: String?, key: String) throws {
        let item = KeychainItem(service: KeychainItem.defaultService, account: key)
        guard let value = value else {
            try item.deleteItem()
            return
        }
        try item.saveStringItem(value)
    }

    static func setValueToKeychain(value: Data?, key: String) throws {
        let item = KeychainItem(service: KeychainItem.defaultService, account: key)
        guard let value = value else {
            try item.deleteItem()
            return
        }
        try item.saveItem(value)
    }
}

extension KeychainService {

    static func apnsPublicKey(with uuid: String) -> Data? {
        return try? KeychainService.getValueFromKeychain(for: KeychainServiceKeychainKey.apnsDecryptionPublicKey.rawValue + uuid)
    }

    static func apnsPrivateKey(with uuid: String) -> Data? {
        return try? KeychainService.getValueFromKeychain(for: KeychainServiceKeychainKey.apnsDecryptionPrivateKey.rawValue + uuid)
    }
}

enum KeychainServiceKeychainKey: String {
    case accessTokenKey
    case refreshTokenKey
    case chatRequestPublicKeyKey
    case chatRequestPrivateKeyKey
    case encryptedChatKey
    case apnsDecryptionPublicKey
    case apnsDecryptionPrivateKey
}
