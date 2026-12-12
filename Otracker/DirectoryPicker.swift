import SwiftUI

struct DirectoryPicker: View {
    @ObservedObject var app: AppModel
    let onSelect: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var path: String
    @State private var errorText: String?

    init(app: AppModel, onSelect: @escaping (String?) -> Void) {
        self.app = app
        self.onSelect = onSelect
        _path = State(initialValue: app.lastDirectory)
    }

    private var recents: [String] {
        var seen = Set<String>()
        return app.sessions
            .compactMap { $0.location?.directory }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .prefix(8)
            .map { $0 }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Eyebrow(text: "Project directory", color: Ink.muted)
                Spacer()
                IconButton(systemName: "xmark", label: "Close", tint: Ink.body) {
                    dismiss()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Hairline()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    InkField(label: "Directory") {
                        TextField("/path/to/project", text: $path)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .keyboardType(.URL)
                    }

                    Text("The agent runs in this directory. Leave it empty to use the server's working directory.")
                        .font(Sans.font(12))
                        .foregroundColor(Ink.muted)
                        .lineSpacing(3)

                    Button {
                        onSelect(nil)
                        dismiss()
                    } label: {
                        Text("USE SERVER DIRECTORY")
                    }
                    .buttonStyle(SmallButtonStyle(tint: Ink.heading))

                    if !recents.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionLabel(text: "Recent")
                            ForEach(recents, id: \.self) { recent in
                                Button {
                                    onSelect(recent)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 8) {
                                        Text((recent as NSString).lastPathComponent)
                                            .font(Mono.font(12, weight: .medium))
                                            .foregroundColor(Ink.heading)
                                        Text(recent)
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
                    }

                    if let errorText = errorText {
                        Text(errorText)
                            .font(Mono.font(10))
                            .foregroundColor(Ink.danger)
                    }

                    Button {
                        apply()
                    } label: {
                        Text("USE THIS DIRECTORY")
                    }
                    .buttonStyle(InkButtonStyle())
                    .padding(.top, 4)
                }
                .padding(18)
            }
        }
        .background(Ink.bg.ignoresSafeArea())
    }

    private func apply() {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && !trimmed.hasPrefix("/") {
            errorText = "Use an absolute path, starting with /."
            return
        }
        onSelect(trimmed.isEmpty ? nil : trimmed)
        dismiss()
    }
}
