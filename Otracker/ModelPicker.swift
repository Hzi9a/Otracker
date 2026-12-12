import SwiftUI

struct ModelPicker: View {
    let models: [ModelInfo]
    let selectedKey: String?
    let allowDefault: Bool
    var onReload: (() -> Void)?
    let onSelect: (ModelChoice?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private struct Group: Identifiable {
        let provider: String
        let models: [ModelInfo]
        var id: String { provider }
    }

    private var filtered: [ModelInfo] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return models }
        return models.filter {
            $0.displayName.localizedCaseInsensitiveContains(trimmed)
                || $0.providerName.localizedCaseInsensitiveContains(trimmed)
                || $0.id.localizedCaseInsensitiveContains(trimmed)
        }
    }

    private var groups: [Group] {
        Dictionary(grouping: filtered, by: { $0.providerName })
            .map { pair in
                Group(
                    provider: pair.key,
                    models: pair.value.sorted {
                        $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
                    }
                )
            }
            .sorted { $0.provider.localizedCaseInsensitiveCompare($1.provider) == .orderedAscending }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Eyebrow(text: "Models", color: Ink.muted)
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
                TextField("Search models", text: $query)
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

            if groups.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: "No models", color: Ink.muted)
                    Text("Start the server in a project with a configured model, or reload.")
                        .font(Sans.font(13))
                        .foregroundColor(Ink.body)
                        .lineSpacing(3)
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        if allowDefault {
                            Button {
                                onSelect(nil)
                                dismiss()
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("SERVER DEFAULT")
                                            .font(Mono.font(12, weight: .medium))
                                            .foregroundColor(Ink.heading)
                                        Text("Use the project's configured model")
                                            .font(Sans.font(11))
                                            .foregroundColor(Ink.muted)
                                    }
                                    Spacer()
                                    if selectedKey == nil {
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

                        ForEach(groups) { group in
                            Section {
                                ForEach(group.models) { model in
                                    modelRow(model)
                                    Hairline()
                                }
                            } header: {
                                HStack {
                                    Eyebrow(text: group.provider, color: Ink.dim)
                                    Spacer()
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(Ink.bg)
                            }
                        }
                    }
                }
            }
        }
        .background(Ink.bg.ignoresSafeArea())
    }

    private func modelRow(_ model: ModelInfo) -> some View {
        let key = "\(model.providerID ?? "")/\(model.id)"
        return Button {
            onSelect(model.choice)
            dismiss()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.displayName)
                        .font(Mono.font(13, weight: .medium))
                        .foregroundColor(Ink.heading)
                        .multilineTextAlignment(.leading)
                    Text(model.id)
                        .font(Mono.font(9))
                        .foregroundColor(Ink.dim)
                        .lineLimit(1)
                    if let status = model.status, status != "active" {
                        Eyebrow(text: status, color: Ink.muted, size: 8)
                    }
                }
                Spacer(minLength: 8)
                if key == selectedKey {
                    StatusDot(color: Ink.accent)
                        .padding(.top, 4)
                } else if model.status == "beta" {
                    Text("BETA")
                        .font(Mono.font(8))
                        .tracking(0.8)
                        .foregroundColor(Ink.dim)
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
