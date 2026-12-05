//
//  SendApnsTokenRequest.swift
//  Workspace
//
//

import Foundation

struct SendApnsTokenRequest: APIRequest {
    typealias Response = SendApnsTokenResponseData
    typealias ResponseError = EmptyDecodableError

    struct Encryption: Encodable {
        let kind = "HPKE"
        let algorithm = "HPKE-v1-BASE-X25519-HKDF-SHA256-AES-256-GCM"
        let keyUuid: String
        let publicKey: String

        enum CodingKeys: String, CodingKey {
            case kind
            case algorithm
            case keyUuid = "key_uuid"
            case publicKey = "public_key"
        }
    }

    let deviceUuid: String
#if DEBUG
    let transport = "apns_sandbox"
#else
    let transport = "apns"
#endif
    let platform = "ios"
    let registrationToken: String
    let encryption: Encryption

    enum CodingKeys: String, CodingKey {
        case transport = "transport"
        case platform = "platform"
        case registrationToken = "registration_token"
        case encryption
    }


    var resource: ResourceType {
        return .relative("/api/workspace/v1/push_devices/\(deviceUuid)")
    }

    var method: HTTPMethod {
        return .put
    }

    init(deviceUuid: String, token: String, encryption: Encryption) {
        self.registrationToken = token
        self.encryption = encryption
        self.deviceUuid = deviceUuid
    }
}

struct SendApnsTokenResponseData: Decodable {
}
