import SwiftUI

struct CommandPicker: View {
    let commands: [CommandInfo]
    var onReload: (() -> Void)?
    let onSelect: (CommandInfo) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [CommandInfo] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return commands }
        return commands.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || ($0.description ?? "").localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Eyebrow(text: "Commands", color: Ink.muted)
                Spacer()
                if let onReload = onReload {
                    Button("RELOAD") {
                        onReload()
                    }
                    .font(Mono.font(9, weight: .medium))
                    .foregroundColor(Ink.muted)
                }
                IconButton(systemName: "xmark", label: "Close", tint: Ink.body) {
                    dismiss()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Hairline()

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(Ink.dim)
                TextField("Search commands", text: $query)
                    .font(Mono.font(12))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Ink.dim)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 40)
            .background(Ink.panel)
            .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            if filtered.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: commands.isEmpty ? "No commands" : "No matches", color: Ink.muted)
                    Text(commands.isEmpty ? "Define commands in OpenCode to run them here." : "Try another name.")
                        .font(Sans.font(13))
                        .foregroundColor(Ink.body)
                        .lineSpacing(3)
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(filtered) { command in
                            Button {
                                onSelect(command)
                                dismiss()
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("/\(command.name)")
                                            .font(Mono.font(13, weight: .medium))
                                            .foregroundColor(Ink.heading)
                                            .multilineTextAlignment(.leading)
                                        if let description = command.description, !description.isEmpty {
                                            Text(description)
                                                .font(Sans.font(11))
                                                .foregroundColor(Ink.muted)
                                                .lineSpacing(2)
                                                .multilineTextAlignment(.leading)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                    Spacer(minLength: 8)
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 10))
                                        .foregroundColor(Ink.dim)
                                        .padding(.top, 3)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 11)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PlainButtonStyle())
                            Hairline()
                        }
                    }
                }
            }
        }
        .background(Ink.bg.ignoresSafeArea())
    }
}
