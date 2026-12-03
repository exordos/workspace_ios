//
//  StickersRequest.swift
//  Workspace
//
//

import Foundation

struct StickersRequest: APIRequest {
    typealias Response = [StickerResponseData]
    typealias ResponseError = EmptyDecodableError

    var resource: ResourceType {
        return .relative("/api/workspace/v1/messenger/stickers/")
    }

    var method: HTTPMethod {
        return .get
    }

    let uuid: String?
    let pageLimit: Int?

    init(uuid: String? = nil, pageLimit: Int? = nil) {
        self.uuid = uuid
        self.pageLimit = pageLimit
    }
}

struct StickerResponseData: Decodable, Hashable {
    let id: String
    let title: String
    let altText: String
    let category: String
    var isFavorite: Bool
    let media: StickerResponseMedia

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case altText = "alt_text"
        case category
        case isFavorite = "is_favorite"
        case media
    }
}

struct StickerResponseMedia: Decodable, Hashable {
    let format: String
    var url: String
    var width: Int?
    var height: Int?
}
