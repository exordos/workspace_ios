//
//  NotificationService.swift
//  DecryptNotificationService
//
//

import UserNotifications
import CryptoKit

class NotificationService: UNNotificationServiceExtension {

    var contentHandler: ((UNNotificationContent) -> Void)?
    var bestAttemptContent: UNMutableNotificationContent?

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        contentHandler(PushNotificationPreview.content(request.content))
    }
    
    override func serviceExtensionTimeWillExpire() {
        // Called just before the extension will be terminated by the system.
        // Use this as an opportunity to deliver your "best attempt" at modified content, otherwise the original push payload will be used.
        if let contentHandler = contentHandler, let bestAttemptContent =  bestAttemptContent {
            contentHandler(bestAttemptContent)
        }
    }

}

enum PushNotificationPreview {
    static func content(_ original: UNNotificationContent) -> UNNotificationContent {
        guard let envelope = original.userInfo["workspace"] as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: envelope), let payload = try? JSONDecoder().decode(PushPayload.self, from: data), let enc = Data(pushBase64: payload.content.enc), let ciphertext = Data(pushBase64: payload.content.ciphertext)
                else { return original }

        let privateKey = KeychainService.apnsPrivateKey(with: payload.content.keyUuid)

        guard let privateKey else { return original }

        let fields: [Any] = [
            payload.uuid,
            payload.kind,
            payload.organizationUuid,
            payload.projectUuid,
            payload.streamUuid,
            payload.topicUuid,
            payload.messageUuid.map { $0 as Any } ?? NSNull(),
            payload.userUuid,
            payload.deviceUuid,
            payload.content.keyUuid,
        ]
        do {
            let aad = try JSONSerialization.data(withJSONObject: fields)
            let privateKey = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: privateKey)
            var recipient = try HPKE.Recipient(
                privateKey: privateKey,
                ciphersuite: .init(kem: .Curve25519_HKDF_SHA256, kdf: .HKDF_SHA256, aead: .AES_GCM_256),
                info: Data("workspace-mobile-push".utf8),
                encapsulatedKey: enc
            )
            let plaintext = try recipient.open(ciphertext, authenticating: aad)
            let snapshot = try JSONDecoder().decode(Snapshot.self, from: plaintext)
            let text = snapshot.text.trimmingCharacters(in: .whitespacesAndNewlines)

            if !text.isEmpty, let updated = original.mutableCopy() as? UNMutableNotificationContent {
                let textPrefix = snapshot.senderName.isEmpty ? "" : "\(snapshot.senderName): "
                let title = "\(snapshot.streamName) · \(snapshot.topicName)"
                updated.title = title
                if snapshot.activeUnreadCount > 0 {
                    updated.subtitle = String(localized: .unreadMessages(snapshot.activeUnreadCount))
                }
                updated.body = textPrefix + text
                updated.threadIdentifier = payload.streamUuid + payload.topicUuid
                return updated
            } else { return original }
        } catch {
            return original
        }
    }
}


struct PushPayload: Decodable {

    struct Content: Decodable {
        let kind: String
        let algorithm: String
        let keyUuid: String
        let enc: String
        let ciphertext: String

        enum CodingKeys: String, CodingKey {
            case kind
            case algorithm
            case enc
            case ciphertext
            case keyUuid = "key_uuid"
        }
    }

    let uuid: String
    let kind: String
    let organizationUuid: String
    let projectUuid: String
    let streamUuid: String
    let topicUuid: String
    let messageUuid: String?
    let userUuid: String
    let deviceUuid: String
    let content: Content

    enum CodingKeys: String, CodingKey {
        case uuid
        case kind
        case content
        case organizationUuid = "organization_uuid"
        case projectUuid = "project_uuid"
        case streamUuid = "stream_uuid"
        case topicUuid = "topic_uuid"
        case messageUuid = "message_uuid"
        case userUuid = "user_uuid"
        case deviceUuid = "device_uuid"
    }
}

struct Snapshot: Decodable {
    let kind: String
    let unreadCount: Int
    let activeUnreadCount: Int
    let passiveUnreadCount: Int
    let epochVersion: Int64
    let epochGeneration: UUID
    let text: String
    let streamName: String
    let topicName: String
    let senderName: String

    enum CodingKeys: String, CodingKey {
        case kind
        case text
        case streamName = "stream_name"
        case topicName = "topic_name"
        case senderName = "sender_name"
        case unreadCount = "unread_count"
        case activeUnreadCount = "active_unread_count"
        case passiveUnreadCount = "passive_unread_count"
        case epochVersion = "epoch_version"
        case epochGeneration = "epoch_generation"
    }
}


extension Data {

    var pushBase64: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    init?(pushBase64 value: String) {
        let standard = value.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padding = String(repeating: "=", count: (4 - standard.utf8.count % 4) % 4)
        guard let decoded = Data(base64Encoded: standard + padding), decoded.pushBase64 == value else { return nil }
        self = decoded
    }
}
