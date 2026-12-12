import SwiftUI

struct SetupView: View {
    @ObservedObject var app: AppModel

    @State private var url: String = ""
    @State private var secret: String = ""
    @State private var connecting = false
    @State private var errorText: String?
    @FocusState private var focusedField: Field?

    private enum Field {
        case address
        case secret
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DotMark(size: 108)
                    .padding(.top, 14)

                Eyebrow(text: "Remote for opencode", color: Ink.muted)
                    .padding(.top, 26)

                Text("OTRACKER")
                    .font(Mono.font(32, weight: .regular))
                    .tracking(4)
                    .foregroundColor(Ink.heading)
                    .padding(.top, 6)

                Text("Send prompts to the agent on your computer, follow long runs, and read every change from your phone.")
                    .font(Sans.font(15))
                    .foregroundColor(Ink.body)
                    .lineSpacing(4)
                    .padding(.top, 12)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 14) {
                    InkField(label: "Server address") {
                        TextField("192.168.1.20:4096", text: $url)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .submitLabel(.next)
                            .focused($focusedField, equals: .address)
                            .onSubmit { focusedField = .secret }
                    }

                    InkField(label: "Password or pairing code") {
                        SecureField("Required", text: $secret)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .submitLabel(.go)
                            .focused($focusedField, equals: .secret)
                            .onSubmit(connect)
                    }
                }
                .padding(.top, 28)

                Button(action: connect) {
                    HStack(spacing: 10) {
                        if connecting {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: Ink.bg))
                        }
                        Text(connecting ? "CONNECTING" : "CONNECT")
                    }
                }
                .buttonStyle(InkButtonStyle())
                .disabled(connecting || url.trimmingCharacters(in: .whitespaces).isEmpty || secret.isEmpty)
                .opacity(connecting || url.trimmingCharacters(in: .whitespaces).isEmpty || secret.isEmpty ? 0.55 : 1)
                .padding(.top, 18)

                if let errorText = errorText {
                    HStack(alignment: .top, spacing: 10) {
                        Rectangle()
                            .fill(Ink.danger)
                            .frame(width: 2)
                        Text(errorText)
                            .font(Mono.font(11))
                            .foregroundColor(Ink.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 12)
                }

                Hairline()
                    .padding(.top, 30)

                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: "On your computer", color: Ink.dim)
                    Text("opencode serve --hostname 0.0.0.0")
                        .font(Mono.font(12))
                        .foregroundColor(Ink.strong)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Ink.panel)
                        .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))

                    Text("The password comes from opencode serve, or the one you set in OPENCODE_SERVER_PASSWORD. A pairing code also works. Allow Local Network access when iOS asks. Use a Tailscale address to reach the same port from anywhere.")
                        .font(Sans.font(12))
                        .foregroundColor(Ink.muted)
                        .lineSpacing(3)

                    Text("Credentials stay in the iOS keychain on this device.")
                        .font(Mono.font(9))
                        .tracking(0.6)
                        .foregroundColor(Ink.dim)
                }
                .padding(.top, 16)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
        .background(Ink.bg.ignoresSafeArea())
        .onAppear {
            if url.isEmpty {
                url = app.serverURL
            }
        }
    }

    private func connect() {
        guard !connecting else { return }
        focusedField = nil
        errorText = nil
        connecting = true

        Task { @MainActor in
            do {
                try await app.connect(urlString: url, password: secret)
            } catch {
                if let api = error as? APIError {
                    errorText = api.localizedDescription
                } else {
                    errorText = error.localizedDescription
                }
            }
            connecting = false
        }
    }
}
