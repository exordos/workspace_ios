//
//  EventHandlerStorage.swift
//  Workspace
//
//

import Foundation

@Observable
class EventHandlerStorage {

    let userProfile: UserProfile
    private let apiClient: APIClient

    private var eventHandlers: [EventHandler]

    var currentEventHandler: EventHandler

    init?(serverConfigs: [ServerConfig], userProfile: UserProfile, apiClient: APIClient) {
        self.userProfile = userProfile
        self.apiClient = apiClient
        var eventHandlers: [EventHandler] = []

        for serverConfig in serverConfigs {
            let eventHandler = EventHandler(apiClient: apiClient, userProfile: userProfile, serverConfig: serverConfig)
            eventHandlers.append(eventHandler)
            eventHandler.loadServerSettings()
        }
        let currentEventHandler = eventHandlers.first { $0.serverConfig.uuid == userProfile.selectedServerUuid }
        self.eventHandlers = eventHandlers
        guard let currentEventHandler else { return nil }
        self.currentEventHandler = currentEventHandler
    }


    func selectServer(_ serverConfig: ServerConfig) {
        userProfile.selectServer(with: serverConfig.uuid)
        let selectedEventHandler: EventHandler
        if let eventHandler = eventHandlers.first(where: { $0.serverConfig.uuid == serverConfig.uuid }) {
            selectedEventHandler = eventHandler
        } else {
            selectedEventHandler = EventHandler(apiClient: apiClient, userProfile: userProfile, serverConfig: serverConfig)
        }
        currentEventHandler = selectedEventHandler
    }
}
