import SwiftUI
import UIKit
import UserNotifications

@main
struct OtrackerApp: App {
    @StateObject private var app = AppModel.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        UITableView.appearance().backgroundColor = .clear
        UITextView.appearance().backgroundColor = .clear
        UINavigationBar.appearance().tintColor = .white
        UIScrollView.appearance().keyboardDismissMode = .interactive
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView(app: app)
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase) { phase in
                    app.scenePhaseChanged(phase)
                }
        }
    }
}

struct RootView: View {
    @ObservedObject var app: AppModel

    var body: some View {
        ZStack {
            Ink.bg.ignoresSafeArea()
            if app.isConfigured {
                SessionsView(app: app)
            } else {
                SetupView(app: app)
            }
        }
        .tint(Ink.accent)
    }
}
