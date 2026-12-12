import SwiftUI
import UIKit
import WebKit

final class WebBox: ObservableObject {
    var webView: WKWebView?
}

struct PreviewWebView: UIViewRepresentable {
    let url: URL?
    let reloadToken: Int
    let box: WebBox

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = UIColor(Ink.panel)
        webView.scrollView.backgroundColor = UIColor(Ink.panel)
        webView.scrollView.keyboardDismissMode = .interactive
        box.webView = webView

        context.coordinator.lastURL = url?.absoluteString
        context.coordinator.lastToken = reloadToken
        if let url = url {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        box.webView = webView
        guard let url = url else { return }
        if context.coordinator.lastURL != url.absoluteString || context.coordinator.lastToken != reloadToken {
            context.coordinator.lastURL = url.absoluteString
            context.coordinator.lastToken = reloadToken
            webView.load(URLRequest(url: url))
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        var lastURL: String?
        var lastToken = -1
    }
}

struct Snapshot: Identifiable {
    let id = UUID()
    let image: UIImage
    let source: String
}

struct PreviewView: View {
    let session: SessionInfo
    @ObservedObject var app: AppModel

    @Environment(\.dismiss) private var dismiss

    @State private var address: String
    @State private var reloadToken = 0
    @State private var snapshot: Snapshot?
    @StateObject private var box = WebBox()

    init(session: SessionInfo, app: AppModel) {
        self.session = session
        self.app = app

        let key = "otracker.preview.\(session.directory.isEmpty ? session.id : session.directory)"
        let saved = UserDefaults.standard.string(forKey: key)
        let host = app.client?.baseURL.host ?? "127.0.0.1"
        _address = State(initialValue: saved ?? "http://\(host):3000")
    }

    private var currentURL: URL? {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") {
            text = "http://" + text
        }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", url.host?.isEmpty == false else {
            return nil
        }
        return url
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Hairline()

            HStack(spacing: 8) {
                TextField("http://your-pc:3000", text: $address)
                    .font(Mono.font(11))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .keyboardType(.URL)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(Ink.panel)
                    .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))

                Button("GO") {
                    load()
                }
                .buttonStyle(SmallButtonStyle(tint: Ink.heading))
                .disabled(currentURL == nil)

                IconButton(systemName: "arrow.clockwise", label: "Reload", tint: Ink.body) {
                    reloadToken += 1
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Hairline()

            PreviewWebView(url: currentURL, reloadToken: reloadToken, box: box)
                .background(Ink.panel)

            Hairline()

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Eyebrow(text: "Live page", color: Ink.dim, size: 8)
                    Text("Run the dev server on your computer, then point this at its LAN or Tailscale address.")
                        .font(Sans.font(10))
                        .foregroundColor(Ink.muted)
                        .lineLimit(2)
                }

                Spacer(minLength: 4)

                Button {
                    takePicture()
                } label: {
                    Text("SNAPSHOT")
                }
                .buttonStyle(SmallButtonStyle(tint: Ink.bg, border: Ink.heading))
                .background(Ink.heading)
                .disabled(box.webView == nil)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Ink.bg.ignoresSafeArea())
        .sheet(item: $snapshot) { snapshot in
            SnapshotView(snapshot: snapshot)
                .preferredColorScheme(.dark)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Eyebrow(text: "UI preview", color: Ink.muted)
            Spacer()
            Text(session.directoryName.isEmpty ? "project" : session.directoryName)
                .font(Mono.font(9))
                .foregroundColor(Ink.dim)
            IconButton(systemName: "xmark", label: "Close preview", tint: Ink.body) {
                dismiss()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func load() {
        guard let url = currentURL else { return }
        let key = "otracker.preview.\(session.directory.isEmpty ? session.id : session.directory)"
        UserDefaults.standard.set(url.absoluteString, forKey: key)
        address = url.absoluteString
        reloadToken += 1
    }

    private func takePicture() {
        guard let webView = box.webView else { return }
        let configuration = WKSnapshotConfiguration()
        webView.takeSnapshot(with: configuration) { image, _ in
            guard let image = image else { return }
            DispatchQueue.main.async {
                snapshot = Snapshot(
                    image: image,
                    source: currentURL?.host ?? session.directoryName
                )
            }
        }
    }
}

struct SnapshotView: View {
    let snapshot: Snapshot

    @Environment(\.dismiss) private var dismiss
    @State private var showShare = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Eyebrow(text: "Snapshot", color: Ink.muted)
                Spacer()
                Button {
                    showShare = true
                } label: {
                    Text("SHARE")
                }
                .buttonStyle(SmallButtonStyle(tint: Ink.heading))
                IconButton(systemName: "xmark", label: "Close snapshot", tint: Ink.body) {
                    dismiss()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            Hairline()

            ScrollView([.horizontal, .vertical]) {
                Image(uiImage: snapshot.image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: UIScreen.main.bounds.width)
                    .padding(12)
            }

            Hairline()

            HStack {
                Eyebrow(text: snapshot.source, color: Ink.dim, size: 8)
                Spacer()
                Text("Use SHARE to save or send the picture.")
                    .font(Mono.font(8))
                    .foregroundColor(Ink.dim)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .background(Ink.bg.ignoresSafeArea())
        .sheet(isPresented: $showShare) {
            ShareSheet(items: [snapshot.image])
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
