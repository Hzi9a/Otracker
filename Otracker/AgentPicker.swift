import SwiftUI

struct AgentPicker: View {
    let agents: [AgentInfo]
    let selectedID: String?
    let allowDefault: Bool
    var onReload: (() -> Void)?
    let onSelect: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [AgentInfo] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return agents }
        return agents.filter {
            $0.displayName.localizedCaseInsensitiveContains(trimmed)
                || $0.id.localizedCaseInsensitiveContains(trimmed)
                || ($0.description ?? "").localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Eyebrow(text: "Agents", color: Ink.muted)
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
                TextField("Search agents", text: $query)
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

            if filtered.isEmpty && !allowDefault {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: agents.isEmpty ? "No agents" : "No matches", color: Ink.muted)
                    Text(agents.isEmpty ? "Reload once the server is reachable." : "Try another name.")
                        .font(Sans.font(13))
                        .foregroundColor(Ink.body)
                        .lineSpacing(3)
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if allowDefault {
                            Button {
                                onSelect(nil)
                                dismiss()
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("DEFAULT AGENT")
                                            .font(Mono.font(12, weight: .medium))
                                            .foregroundColor(Ink.heading)
                                        Text("Use the project's configured agent")
                                            .font(Sans.font(11))
                                            .foregroundColor(Ink.muted)
                                    }
                                    Spacer()
                                    if selectedID == nil {
                                        StatusDot(color: Ink.accent)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PlainButtonStyle())
                            Hairline()
                        }

                        ForEach(filtered) { agent in
                            agentRow(agent)
                            Hairline()
                        }
                    }
                }
            }
        }
        .background(Ink.bg.ignoresSafeArea())
    }

    private func agentRow(_ agent: AgentInfo) -> some View {
        Button {
            onSelect(agent.id)
            dismiss()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(agent.displayName)
                        .font(Mono.font(13, weight: .medium))
                        .foregroundColor(Ink.heading)
                        .multilineTextAlignment(.leading)
                    if agent.displayName != agent.id {
                        Text(agent.id)
                            .font(Mono.font(9))
                            .foregroundColor(Ink.dim)
                            .lineLimit(1)
                    }
                    if let description = agent.description, !description.isEmpty {
                        Text(description)
                            .font(Sans.font(11))
                            .foregroundColor(Ink.muted)
                            .lineSpacing(2)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if agent.id == selectedID {
                    StatusDot(color: Ink.accent)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
    }
}
