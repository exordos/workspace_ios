//
//  MessageUIO.swift
//  Workspace
//
//

import Foundation

class MessageUIO: Identifiable {
    var uuid: String
    var updatedAt: Date
    var createdAt: Date
    var payload: MessagePayload
    var isOwn: Bool
    var authorUuid: String
    var reactions: [String: Int]
    var authorName: String?

    init(with messageData: MessageData) {
        self.uuid = messageData.uuid
        self.updatedAt = messageData.updatedAt
        self.createdAt = messageData.createdAt
        self.isOwn = messageData.isOwn
        self.authorUuid = messageData.authorUuid
        self.reactions = messageData.reactions
        self.payload = messageData.payload
        self.authorName = messageData.author?.displayableName
    }

    init(from referenceMessage: ReferenceMessageData) {
        self.uuid = referenceMessage.uuid
        self.updatedAt = referenceMessage.updatedAt
        self.createdAt = referenceMessage.createdAt
        self.isOwn = referenceMessage.isOwn
        self.authorUuid = referenceMessage.authorUuid
        self.reactions = referenceMessage.reactions
        self.payload = referenceMessage.payload
        self.authorName = referenceMessage.author?.displayableName
    }
}
