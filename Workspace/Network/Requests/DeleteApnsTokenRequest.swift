//
//  DeleteApnsTokenRequest.swift
//  Workspace
//
//

import Foundation

struct DeleteApnsTokenRequest: APIRequest {
    typealias Response = DeleteApnsTokenResponseData
    typealias ResponseError = EmptyDecodableError

    let grantType: String
    let refreshToken: String

    enum CodingKeys: String, CodingKey {
        case grantType = "grant_type"
        case refreshToken = "refresh_token"
    }

    var resource: ResourceType {
        return .relative("/api/workspace/v1/push_devices/")
    }

    var method: HTTPMethod {
        return .delete
    }

    var requiresApiKey: Bool {
        return false
    }

    init(with refreshToken: String) {
        self.grantType = "refresh_token"
        self.refreshToken = refreshToken
    }
}
struct DeleteApnsTokenResponseData: Decodable {
}
