//
//  PushTokenRepository.swift
//  Workspace
//
//

import Foundation

class PushTokenRepository
{
    static let shared = PushTokenRepository()

    private var token: String?

    func getToken() -> String? {
        return token
    }

    func setToken(newToken: String) {
        token = newToken
        NotificationCenter.default.post(name: .newApnsToken, object: nil)
    }
}

extension Notification.Name {
    static let newApnsToken = Notification.Name("newApnsToken")
}
