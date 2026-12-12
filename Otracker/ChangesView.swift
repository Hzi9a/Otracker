import SwiftUI

struct ChangesView: View {
    let session: SessionInfo
    let client: APIClient?

    @Environment(\.dismiss) private var dismiss
    @State private var files: [FileDiff] = []
    @State private var loading = true
    @State private var errorText: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Eyebrow(text: "Changes", color: Ink.muted)
                Spacer()
                if !loading && errorText == nil {
                    Eyebrow(text: "\(files.count) files", color: Ink.dim)
                }
                IconButton(systemName: "xmark", label: "Close", tint: Ink.body) {
                    dismiss()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Hairline()

            if loading {
                VStack(spacing: 10) {
                    LoadingBar()
                        .frame(width: 110)
                    Eyebrow(text: "Reading diff", color: Ink.dim)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorText = errorText {
                VStack(alignment: .leading, spacing: 10) {
                    Eyebrow(text: "Could not load", color: Ink.danger)
                    Text(errorText)
                        .font(Mono.font(11))
                        .foregroundColor(Ink.danger)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("TRY AGAIN") {
                        loading = true
                        Task { await load() }
                    }
                    .buttonStyle(SmallButtonStyle(tint: Ink.heading))
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else if files.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: "Clean", color: Ink.muted)
                    Text("No changed files in this session.")
                        .font(Sans.font(14))
                        .foregroundColor(Ink.body)
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(files) { file in
                            FileDiffBlock(diff: file)
                            Hairline()
                        }
                    }
                }
            }
        }
        .background(Ink.bg.ignoresSafeArea())
        .task {
            await load()
        }
    }

    @MainActor
    private func load() async {
        guard let client = client else {
            loading = false
            errorText = "The server connection is not available."
            return
        }

        do {
            files = try await client.diff(sessionID: session.id)
            errorText = nil
        } catch {
            errorText = (error as? APIError)?.localizedDescription ?? error.localizedDescription
        }
        loading = false
    }
}

struct FileDiffBlock: View {
    let diff: FileDiff

    private var lines: [String] {
        (diff.patch ?? "").components(separatedBy: "\n")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(diff.file)
                    .font(Mono.font(11, weight: .medium))
                    .foregroundColor(Ink.heading)
                    .lineLimit(1)

                HStack(spacing: 10) {
                    Text((diff.status ?? "modified").uppercased())
                        .font(Mono.font(8))
                        .tracking(0.8)
                        .foregroundColor(Ink.dim)
                    Text("+\(diff.additions ?? 0)")
                        .font(Mono.font(9))
                        .foregroundColor(Ink.accent)
                    Text("-\(diff.deletions ?? 0)")
                        .font(Mono.font(9))
                        .foregroundColor(Ink.danger)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)

            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(lines.prefix(500).enumerated()), id: \.offset) { item in
                        Text(item.element.isEmpty ? " " : item.element)
                            .font(Mono.font(9))
                            .foregroundColor(color(for: item.element))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    if lines.count > 500 {
                        Text("… \(lines.count - 500) more lines")
                            .font(Mono.font(9))
                            .foregroundColor(Ink.dim)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Ink.panel)
        }
    }

    private func color(for line: String) -> Color {
        if line.hasPrefix("+++") || line.hasPrefix("---") {
            return Ink.muted
        }
        if line.hasPrefix("+") {
            return Ink.accent
        }
        if line.hasPrefix("-") {
            return Ink.danger
        }
        if line.hasPrefix("@@") {
            return Ink.strong
        }
        return Ink.muted
    }
}
