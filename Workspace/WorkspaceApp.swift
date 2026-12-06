//
//  WorkspaceApp.swift
//  Workspace
//
//

import SwiftUI
import SwiftData
import CryptoKit
import JitsiMeetSDK
import FirebaseCore
import UserNotifications

@main
struct WorkspaceApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            ServerConfig.self,
            EncryptedChatKey.self,
            MessageData.self,
            StreamData.self,
            TopicData.self,
            UserData.self,
            DraftData.self,
            FolderData.self,
            FolderItemData.self,
            ReferenceMessageData.self,
            MessageReactionData.self,
            StreamBindingData.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    @StateObject var userProfile: UserProfile

    var viewModel: WorkspaceAppViewModel

    var body: some Scene {
        WindowGroup {
            mainView
                .onAppear {
                    WorkspaceAPIClient.current.userProfile = userProfile
                    viewModel.userProfile = userProfile
                }
        }
        .modelContainer(sharedModelContainer)
    }

    init() {
        let userProfile = UserProfile(context: sharedModelContainer.mainContext)
        self._userProfile = StateObject(wrappedValue: userProfile)
        WorkspaceAPIClient()
        self.viewModel = WorkspaceAppViewModel(with: WorkspaceAPIClient.current, userProfile: userProfile)
    }

    private var mainView: some View {
        Group {
            if userProfile.serverConfigs.isEmpty {
                ChooseServerAssembly().assemble(with: userProfile)
            } else if userProfile.selectedServer?.projectUuid == nil {
                LogInAssembly().assemble(with: userProfile)
            } else {
                MainTabBarAssembly().assemble(with: viewModel.mainTabBarViewModel)
            }
        }
        .background(Color.background)
    }
}

class WorkspaceAppViewModel {

    let apiClient: APIClient
    var userProfile: UserProfile

    lazy var mainTabBarViewModel: MainTabBarViewModel = {
        let model = MainTabBar()
        let profile = userProfile
        return MainTabBarViewModel(apiClient: apiClient, model: model, userProfile: userProfile)
    }()

    init(with apiClient: APIClient, userProfile: UserProfile) {
        self.apiClient = apiClient
        self.userProfile = userProfile
    }
}


class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {

        let defaultOptions = JitsiMeetConferenceOptions.fromBuilder { (builder) in
            builder.serverURL = URL(string: "https://meet.genesis-core.tech")
            builder.setFeatureFlag("welcomepage.enabled", withValue: false)
        }
        JitsiMeet.sharedInstance().defaultConferenceOptions = defaultOptions
        FirebaseApp.configure()

        UNUserNotificationCenter.current().delegate = self

        let authOptions: UNAuthorizationOptions = [.alert, .badge, .sound]
        UNUserNotificationCenter.current().requestAuthorization(
          options: authOptions,
          completionHandler: { _, _ in }
        )

        application.registerForRemoteNotifications()

        let jitsiStarted = JitsiMeet.sharedInstance().application(
            application,
            didFinishLaunchingWithOptions: launchOptions ?? [:]
        )
        return jitsiStarted
    }

    public func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let tokenString = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()

        PushTokenRepository.shared.setToken(newToken: tokenString)
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {

        return UIBackgroundFetchResult.newData
    }
}

