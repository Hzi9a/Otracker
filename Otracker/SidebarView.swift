import SwiftUI

struct SidebarView: View {
    @ObservedObject var app: AppModel
    @Binding var selectedID: String?
    @Binding var isOpen: Bool
    @Binding var showSettings: Bool

    @State private var query = ""

    private struct Group: Identifiable {
        let name: String
        let sessions: [SessionInfo]
        var id: String { name }
    }

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.6.0"
    }

    private var filtered: [SessionInfo] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return app.sessions }
        return app.sessions.filter {
            $0.displayTitle.localizedCaseInsensitiveContains(trimmed)
                || $0.directoryName.localizedCaseInsensitiveContains(trimmed)
        }
    }

    private var groups: [Group] {
        var buckets: [String: [SessionInfo]] = [:]
        for session in filtered {
            let bucket = bucketName(for: session.updatedAt)
            buckets[bucket, default: []].append(session)
        }
        return ["Today", "Yesterday", "Previous 7 days", "Older"].compactMap { name in
            guard let sessions = buckets[name], !sessions.isEmpty else { return nil }
            return Group(name: name, sessions: sessions)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Hairline()

            Button {
                selectedID = nil
                isOpen = false
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .medium))
                    Text("NEW CHAT")
                        .font(Mono.font(11, weight: .medium))
                        .tracking(1.2)
                    Spacer()
                }
                .foregroundColor(Ink.heading)
                .padding(.horizontal, 12)
                .frame(height: 40)
                .overlay(Rectangle().stroke(Ink.lineStrong, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(PlainButtonStyle())
            .padding(.horizontal, 14)
            .padding(.top, 12)

            searchField
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 12)

            Hairline()

            if groups.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: query.isEmpty ? "No sessions" : "No matches", color: Ink.muted)
                    Text(query.isEmpty ? "Start a chat and it will show up here." : "Try another title or folder.")
                        .font(Sans.font(13))
                        .foregroundColor(Ink.body)
                        .lineSpacing(3)
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        ForEach(groups) { group in
                            Section {
                                ForEach(group.sessions) { session in
                                    sessionRow(session)
                                    Hairline()
                                }
                            } header: {
                                Eyebrow(text: group.name, color: Ink.dim)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Ink.panel)
                            }
                        }
                    }
                }
            }

            Hairline()
            footer
        }
        .background(Ink.panel.ignoresSafeArea())
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Ink.line)
                .frame(width: 1)
                .ignoresSafeArea()
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            DotMark(size: 24)
                .accessibilityHidden(true)

            Text("OTRACKER")
                .font(Mono.font(14, weight: .medium))
                .tracking(2.0)
                .foregroundColor(Ink.heading)

            Spacer()

            IconButton(systemName: "xmark", label: "Close sessions", tint: Ink.muted) {
                isOpen = false
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundColor(Ink.dim)
            TextField("Search sessions", text: $query)
                .font(Mono.font(11))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .foregroundColor(Ink.heading)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(Ink.dim)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 34)
        .background(Ink.bg)
        .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
    }

    private func sessionRow(_ session: SessionInfo) -> some View {
        let working = app.isWorking(session)
        let selected = selectedID == session.id
        let questions = app.pendingForms.filter { $0.sessionID == session.id }.count

        return Button {
            selectedID = session.id
            isOpen = false
        } label: {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(selected || working ? Ink.accent : Color.clear)
                    .frame(width: 2)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(session.displayTitle)
                            .font(Mono.font(12, weight: .medium))
                            .foregroundColor(Ink.heading)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        if let updated = session.updatedAt {
                            Text(shortAgo(updated))
                                .font(Mono.font(8))
                                .foregroundColor(Ink.dim)
                        }
                    }

                    HStack(spacing: 6) {
                        if working {
                            PulseDot()
                            Eyebrow(text: "Working", color: Ink.accent, size: 8)
                            if let started = app.busyStart(session) {
                                ElapsedText(since: started)
                            }
                        } else {
                            Eyebrow(
                                text: session.outcome ?? "Idle",
                                color: session.outcome == "failed" ? Ink.danger : Ink.dim,
                                size: 8
                            )
                        }

                        if questions > 0 {
                            Eyebrow(
                                text: questions == 1 ? "Question" : "\(questions) questions",
                                color: Ink.accent,
                                size: 8
                            )
                        }

                        if !session.directoryName.isEmpty {
                            Text(session.directoryName)
                                .font(Mono.font(9))
                                .foregroundColor(Ink.dim)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.leading, 12)
                .padding(.trailing, 12)
                .padding(.vertical, 10)
            }
            .background(selected ? Ink.raised : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var footer: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if app.state == .connecting {
                    PulseDot()
                } else {
                    StatusDot(color: app.state.color, size: 6)
                }
                Eyebrow(text: app.state.label, color: app.state.color)
                Spacer()
                if case .offline = app.state {
                    Button("RETRY") {
                        Task { await app.reconnect() }
                    }
                    .font(Mono.font(8, weight: .medium))
                    .foregroundColor(Ink.muted)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)

            HStack(spacing: 8) {
                Button {
                    showSettings = true
                    isOpen = false
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 12))
                        Text("SETTINGS")
                            .font(Mono.font(10, weight: .medium))
                            .tracking(1.0)
                    }
                    .foregroundColor(Ink.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())

                Text("v\(version)")
                    .font(Mono.font(8))
                    .foregroundColor(Ink.dim)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private func bucketName(for date: Date?) -> String {
        guard let date = date else { return "Older" }
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        if date > Date().addingTimeInterval(-7 * 24 * 60 * 60) { return "Previous 7 days" }
        return "Older"
    }
}
