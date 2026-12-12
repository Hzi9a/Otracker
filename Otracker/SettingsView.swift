import SwiftUI

struct SettingsView: View {
    @ObservedObject var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var confirmDisconnect = false
    @State private var reconnecting = false

    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.1.0"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Eyebrow(text: "Settings", color: Ink.muted)
                Spacer()
                IconButton(systemName: "xmark", label: "Close", tint: Ink.body) {
                    dismiss()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Hairline()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionLabel(text: "Connection")
                    infoRow("Server", app.serverURL.isEmpty ? "Not set" : app.serverURL)
                    infoRow("Version", app.serverInfo?.version ?? "—")
                    infoRow("State", app.state.label)
                    infoRow("Protocol", "/api/v2")

                    if let error = app.lastError {
                        HStack(alignment: .top, spacing: 8) {
                            Rectangle()
                                .fill(Ink.danger)
                                .frame(width: 2)
                            Text(error)
                                .font(Mono.font(10))
                                .foregroundColor(Ink.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 10)
                    }

                    HStack(spacing: 10) {
                        Button {
                            reconnect()
                        } label: {
                            Text(reconnecting ? "LINKING" : "RECONNECT")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SmallButtonStyle(tint: Ink.heading))
                        .disabled(reconnecting)

                        Button {
                            confirmDisconnect = true
                        } label: {
                            Text("DISCONNECT")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SmallButtonStyle(tint: Ink.danger))
                    }
                    .padding(.top, 14)

                    SectionLabel(text: "Alerts")
                    Toggle(isOn: Binding(
                        get: { app.notificationsEnabled },
                        set: { app.setNotifications($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("LOCAL NOTIFICATIONS")
                                .font(Mono.font(11, weight: .medium))
                                .tracking(1.0)
                                .foregroundColor(Ink.heading)
                            Text("Finished runs and permission requests.")
                                .font(Sans.font(11))
                                .foregroundColor(Ink.muted)
                        }
                    }
                    .toggleStyle(SwitchToggleStyle(tint: Ink.accent))
                    .padding(.vertical, 12)

                    Text("iOS gives a suspended app only brief background time, so alerts are best effort. While Otracker is open it always receives the live event stream. For guaranteed lock-screen alerts, run the optional ntfy bridge from the repository on your computer.")
                        .font(Sans.font(12))
                        .foregroundColor(Ink.muted)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)

                    SectionLabel(text: "About")
                    infoRow("App", "Otracker \(appVersion)")
                    infoRow("Server", "OpenCode v2 HTTP API")
                    infoRow("Storage", "iOS keychain")

                    Text("Otracker is an independent client for a server you run yourself. It is not affiliated with Anomaly. OpenCode is a trademark of Anomaly. There is no analytics, no account, and no third-party service in this app.")
                        .font(Sans.font(12))
                        .foregroundColor(Ink.muted)
                        .lineSpacing(3)
                        .padding(.top, 16)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Built for jailbroken iOS.")
                        .font(Mono.font(9))
                        .tracking(0.8)
                        .foregroundColor(Ink.dim)
                        .padding(.top, 14)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 40)
            }
        }
        .background(Ink.bg.ignoresSafeArea())
        .confirmationDialog(
            "Disconnect from this server?",
            isPresented: $confirmDisconnect,
            titleVisibility: .visible
        ) {
            Button("Disconnect", role: .destructive) {
                app.disconnect()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The saved password is removed from the keychain.")
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Eyebrow(text: label, color: Ink.dim)
                    .frame(width: 74, alignment: .leading)
                Text(value)
                    .font(Mono.font(11))
                    .foregroundColor(Ink.body)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.vertical, 11)

            Hairline()
        }
    }

    private func reconnect() {
        reconnecting = true
        Task { @MainActor in
            await app.reconnect()
            reconnecting = false
        }
    }
}
