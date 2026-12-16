//
//  ReportRequest.swift
//  Workspace
//
//

import Foundation

struct ReportRequest: APIRequest {
    enum Entity: String {
        case stream = "streams"
        case topic = "stream_topics"
        case message = "messages"
    }

    enum Reason: String, Encodable, CaseIterable {
        case spam
        case fraud
        case harassment
        case inappropriateContent = "inappropriate_content"
        case other

        var description: String {
            switch self {
            case .spam:
                return String(localized: "Spam")
            case .fraud:
                return String(localized: "Fraud")
            case .harassment:
                return String(localized: "Harassment")
            case .inappropriateContent:
                return String(localized: "Inappropriate Content")
            case .other:
                return String(localized: "Other")
            }
        }
    }


    typealias Response = ReportResponseData
    typealias ResponseError = EmptyDecodableError

    let entity: Entity
    let entityUuid: String
    let reason: Reason
    let reportUuid: String

    enum CodingKeys: String, CodingKey {
        case reason
        case reportUuid = "report_uuid"
    }

    var resource: ResourceType {
        return .relative("/api/workspace/v1/messenger/\(entity.rawValue)/\(entityUuid)/actions/report/invoke")
    }

    var method: HTTPMethod {
        return .post
    }

    init(for entity: Entity, entityUuid: String, reason: Reason) {
        self.entity = entity
        self.entityUuid = entityUuid
        self.reason = reason
        self.reportUuid = UUID().uuidString.lowercased()
    }
}

struct ReportResponseData: Decodable { }
