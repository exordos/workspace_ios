//
//  AddFolderRequest.swift
//  Workspace
//
//

import Foundation

struct AddFolderRequest: APIRequest {
    typealias Response = AddFolderResponseData
    typealias ResponseError = EmptyDecodableError

    let uuid: String
    let title: String
    let folderItems: [FolderItemRequestData]

    enum CodingKeys: String, CodingKey {
        case uuid
        case title
        case folderItems = "folder_items"
    }

    var resource: ResourceType {
        return .relative("/api/workspace/v1/messenger/folders/")
    }

    var method: HTTPMethod {
        return .post
    }

    init(title: String, streams: [StreamData]) {
        let uuid = UUID().uuidString.lowercased()
        self.uuid = uuid
        self.title = title
        self.folderItems = streams.map {
            FolderItemRequestData(folderUuid: uuid, streamUuid: $0.uuid, chatType: $0.isPrivate ? "private" : "stream")
        }
    }
}


struct FolderItemRequestData: Encodable {
    let folderUuid: String
    let streamUuid: String
    let chatType: String

    enum CodingKeys: String, CodingKey {
        case folderUuid = "folder_uuid"
        case streamUuid = "stream_uuid"
        case chatType = "chat_type"
    }
}

struct AddFolderResponseData: Decodable {
    let uuid: String
}
