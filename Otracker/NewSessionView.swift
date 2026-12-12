import SwiftUI

struct NewSessionView: View {
    @ObservedObject var app: AppModel
    var onCreated: (SessionInfo) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var directory = ""
    @State private var busy = false
    @State private var errorText: String?
    @State private var recents: [String] = []
    @State private var locationLoaded = false
    @FocusState private var focusedField: Field?

    private enum Field {
        case title
        case directory
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Eyebrow(text: "New session", color: Ink.muted)
                Spacer()
                IconButton(systemName: "xmark", label: "Close", tint: Ink.body) {
                    dismiss()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Hairline()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    InkField(label: "Title (optional)") {
                        TextField("Let the server name it", text: $title)
                            .textInputAutocapitalization(.sentences)
                            .focused($focusedField, equals: .title)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .directory }
                    }

                    InkField(label: "Directory") {
                        TextField("/path/to/project", text: $directory)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .keyboardType(.URL)
                            .focused($focusedField, equals: .directory)
                            .submitLabel(.done)
                    }

                    HStack(spacing: 10) {
                        Button("SERVER DEFAULT") {
                            if let client = app.client {
                                busy = true
                                Task { @MainActor in
                                    if let location = try? await client.location() {
                                        directory = location.directory
                                    }
                                    busy = false
                                }
                            }
                        }
                        .buttonStyle(SmallButtonStyle(tint: Ink.muted))
                        .disabled(busy)

                        Spacer()

                        if !locationLoaded {
                            Eyebrow(text: "Reading location", color: Ink.dim, size: 8)
                        }
                    }

                    if !recents.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Eyebrow(text: "Recent", color: Ink.dim)
                            ForEach(recents, id: \.self) { path in
                                Button {
                                    directory = path
                                } label: {
                                    HStack(spacing: 8) {
                                        Text((path as NSString).lastPathComponent)
                                            .font(Mono.font(11))
                                            .foregroundColor(Ink.strong)
                                        Text(path)
                                            .font(Mono.font(9))
                                            .foregroundColor(Ink.dim)
                                            .lineLimit(1)
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                        }
                        .padding(.top, 4)
                    }

                    Text("Leave the directory empty to use the server's working directory. An existing session can be continued from its own screen.")
                        .font(Sans.font(12))
                        .foregroundColor(Ink.muted)
                        .lineSpacing(3)

                    if let errorText = errorText {
                        HStack(alignment: .top, spacing: 8) {
                            Rectangle()
                                .fill(Ink.danger)
                                .frame(width: 2)
                            Text(errorText)
                                .font(Mono.font(10))
                                .foregroundColor(Ink.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Button {
                        create()
                    } label: {
                        HStack(spacing: 10) {
                            if busy {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: Ink.bg))
                            }
                            Text(busy ? "STARTING" : "START SESSION")
                        }
                    }
                    .buttonStyle(InkButtonStyle())
                    .disabled(busy)
                    .opacity(busy ? 0.6 : 1)
                    .padding(.top, 4)
                }
                .padding(18)
            }
        }
        .background(Ink.bg.ignoresSafeArea())
        .task {
            await prepare()
        }
    }

    private func prepare() async {
        var seen = Set<String>()
        recents = app.sessions
            .compactMap { $0.location?.directory }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .prefix(6)
            .map { $0 }

        if let client = app.client, let location = try? await client.location() {
            if directory.isEmpty {
                directory = location.directory
            }
        }
        locationLoaded = true
    }

    private func create() {
        guard !busy else { return }
        let trimmedDirectory = directory.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedDirectory.isEmpty && !trimmedDirectory.hasPrefix("/") {
            errorText = "Use an absolute path, starting with /."
            return
        }

        errorText = nil
        busy = true
        focusedField = nil

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { @MainActor in
            do {
                guard let client = app.client else {
                    throw APIError.message("Not connected to a server.")
                }
                let session = try await client.createSession(
                    title: trimmedTitle.isEmpty ? nil : trimmedTitle,
                    directory: trimmedDirectory.isEmpty ? nil : trimmedDirectory
                )
                onCreated(session)
                dismiss()
            } catch {
                errorText = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            }
            busy = false
        }
    }
}
