import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct PendingAttachment: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let mime: String
    let data: Data
    let image: UIImage?

    static func == (left: PendingAttachment, right: PendingAttachment) -> Bool {
        left.id == right.id
    }

    var upload: PendingUpload {
        PendingUpload(data: data, mime: mime, name: name)
    }
}

enum AttachmentPrep {
    static let maxBytes = 18 * 1024 * 1024

    static func fromImage(_ image: UIImage, index: Int) -> PendingAttachment? {
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let maxSide: CGFloat = 1600
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let target = CGSize(
            width: floor(image.size.width * scale),
            height: floor(image.size.height * scale)
        )
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let data = resized.jpegData(compressionQuality: 0.82),
              data.count <= maxBytes else { return nil }
        return PendingAttachment(
            name: "photo-\(index).jpg",
            mime: "image/jpeg",
            data: data,
            image: resized
        )
    }

    static func fromFile(url: URL) -> PendingAttachment? {
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing { url.stopAccessingSecurityScopedResource() }
        }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= maxBytes else { return nil }
        guard let data = try? Data(contentsOf: url), data.count <= maxBytes else { return nil }
        let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType
            ?? "application/octet-stream"
        let image = mime.hasPrefix("image/") ? UIImage(data: data) : nil
        return PendingAttachment(
            name: url.lastPathComponent,
            mime: mime,
            data: data,
            image: image
        )
    }
}

struct PhotoPicker: UIViewControllerRepresentable {
    let onPicked: ([UIImage]) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 4
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let parent: PhotoPicker

        init(_ parent: PhotoPicker) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard !results.isEmpty else { return }

            let group = DispatchGroup()
            let lock = NSLock()
            var images: [UIImage] = []

            for result in results {
                group.enter()
                result.itemProvider.loadObject(ofClass: UIImage.self) { object, _ in
                    if let image = object as? UIImage {
                        lock.lock()
                        images.append(image)
                        lock.unlock()
                    }
                    group.leave()
                }
            }

            group.notify(queue: .main) {
                self.parent.onPicked(images)
            }
        }
    }
}

struct AttachmentThumb: View {
    let attachment: PendingAttachment
    let onRemove: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let image = attachment.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    VStack(spacing: 3) {
                        Image(systemName: "doc.fill")
                            .font(.system(size: 16))
                            .foregroundColor(Ink.muted)
                        Text(attachment.name)
                            .font(Mono.font(7))
                            .foregroundColor(Ink.dim)
                            .lineLimit(1)
                            .padding(.horizontal, 3)
                    }
                }
            }
            .frame(width: 52, height: 52)
            .background(Ink.panel)
            .clipped()
            .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundColor(Ink.bg)
                    .frame(width: 15, height: 15)
                    .background(Ink.heading)
            }
            .buttonStyle(PlainButtonStyle())
            .offset(x: 5, y: -5)
        }
        .padding(.top, 5)
        .padding(.trailing, 5)
    }
}

struct Composer: View {
    @Binding var text: String
    @Binding var attachments: [PendingAttachment]

    let modelTitle: String
    let agentTitle: String
    let projectTitle: String?
    let commands: [CommandInfo]
    let isSending: Bool
    let onSend: () -> Void
    let onModel: () -> Void
    let onAgent: () -> Void
    var onProject: (() -> Void)?
    var onReloadCommands: (() -> Void)?

    @State private var showPhotoPicker = false
    @State private var showFilePicker = false
    @State private var showCommandPicker = false
    @State private var attachmentError: String?
    @StateObject private var speech = SpeechRecognizer()
    @FocusState private var focused: Bool

    private var canSend: Bool {
        !isSending && !speech.isRecording
            && (!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !attachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(attachments) { attachment in
                            AttachmentThumb(attachment: attachment) {
                                attachments.removeAll { $0.id == attachment.id }
                            }
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }

            if speech.isRecording {
                HStack(alignment: .top, spacing: 7) {
                    PulseDot()
                    VStack(alignment: .leading, spacing: 2) {
                        Eyebrow(text: "Listening", color: Ink.accent)
                        Text(speech.transcript.isEmpty ? "Speak now" : speech.transcript)
                            .font(Mono.font(9))
                            .foregroundColor(Ink.muted)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    Button {
                        speech.stop()
                    } label: {
                        Text("CANCEL")
                            .font(Mono.font(8, weight: .medium))
                            .foregroundColor(Ink.dim)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.horizontal, 4)
            }

            if let errorText = attachmentError ?? speech.error {
                Text(errorText)
                    .font(Mono.font(9))
                    .foregroundColor(Ink.danger)
                    .padding(.horizontal, 4)
            }

            HStack(alignment: .bottom, spacing: 8) {
                Menu {
                    Button {
                        showPhotoPicker = true
                    } label: {
                        Label("Photo library", systemImage: "photo")
                    }
                    Button {
                        showFilePicker = true
                    } label: {
                        Label("File", systemImage: "doc")
                    }
                } label: {
                    DotPaperclip(size: 21)
                        .frame(width: 38, height: 38)
                        .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
                }
                .menuStyle(BorderlessButtonMenuStyle())
                .disabled(attachments.count >= 4)
                .accessibilityLabel("Attach a photo or file")

                Button {
                    showCommandPicker = true
                } label: {
                    Image(systemName: "terminal")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Ink.body)
                        .frame(width: 38, height: 38)
                        .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
                }
                .buttonStyle(PlainButtonStyle())
                .accessibilityLabel("Commands")
                .disabled(isSending)

                ZStack(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("WRITE A PROMPT")
                            .font(Mono.font(10))
                            .tracking(1.2)
                            .foregroundColor(Ink.dim)
                            .padding(.top, 13)
                            .padding(.leading, 13)
                            .allowsHitTesting(false)
                    }

                    TextEditor(text: $text)
                        .font(Sans.font(15))
                        .foregroundColor(Ink.heading)
                        .padding(8)
                        .frame(height: 86)
                        .background(Ink.panel)
                        .overlay(
                            Rectangle()
                                .stroke(focused ? Ink.lineStrong : Ink.line, lineWidth: 1)
                        )
                        .focused($focused)
                }

                Button {
                    toggleSpeech()
                } label: {
                    Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(speech.isRecording ? Ink.accent : Ink.body)
                        .frame(width: 38, height: 38)
                        .overlay(
                            Rectangle()
                                .stroke(speech.isRecording ? Ink.accent : Ink.line, lineWidth: 1)
                        )
                }
                .buttonStyle(PlainButtonStyle())
                .accessibilityLabel(speech.isRecording ? "Finish dictation" : "Dictate")
                .disabled(isSending)

                Button {
                    send()
                } label: {
                    Group {
                        if isSending {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: Ink.bg))
                        } else {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 17, weight: .medium))
                        }
                    }
                    .foregroundColor(Ink.bg)
                    .frame(width: 44, height: 44)
                    .background(canSend ? Ink.heading : Ink.lineStrong)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(!canSend)
            }

            HStack(spacing: 8) {
                chip(label: "AGENT", value: agentTitle, action: onAgent)
                chip(label: "MODEL", value: modelTitle, action: onModel)

                if let projectTitle = projectTitle, let onProject = onProject {
                    chip(label: "PROJECT", value: projectTitle, action: onProject)
                }

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Ink.bg)
        .sheet(isPresented: $showPhotoPicker) {
            PhotoPicker { images in
                showPhotoPicker = false
                addImages(images)
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showCommandPicker) {
            CommandPicker(
                commands: commands,
                onReload: onReloadCommands,
                onSelect: { command in
                    insert(command)
                }
            )
            .preferredColorScheme(.dark)
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            handleFiles(result)
        }
        .onChange(of: speech.completedTranscript) { value in
            guard let value = value else { return }
            appendSpeech(value)
            speech.completedTranscript = nil
        }
        .onDisappear {
            speech.stop()
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("SEND") {
                    send()
                }
                .font(Mono.font(11))
                .foregroundColor(canSend ? Ink.accent : Ink.dim)
                .disabled(!canSend)
            }
        }
    }

    private func chip(label: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(label)
                    .font(Mono.font(7, weight: .medium))
                    .tracking(0.8)
                    .foregroundColor(Ink.dim)
                Text(value.uppercased())
                    .font(Mono.font(9, weight: .medium))
                    .tracking(0.4)
                    .foregroundColor(Ink.body)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 7, weight: .medium))
                    .foregroundColor(Ink.dim)
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .frame(maxWidth: 172, alignment: .leading)
            .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func insert(_ command: CommandInfo) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let args: String
        if trimmed.hasPrefix("/") {
            let body = trimmed.dropFirst()
            let existing = body.prefix { !$0.isWhitespace }
            args = String(body.dropFirst(existing.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            args = trimmed
        }
        text = args.isEmpty ? "/\(command.name) " : "/\(command.name) \(args)"
    }

    private func send() {
        guard canSend else { return }
        speech.stop()
        focused = false
        attachmentError = nil
        onSend()
    }

    private func toggleSpeech() {
        if speech.isRecording {
            speech.finish()
        } else {
            speech.start()
        }
    }

    private func appendSpeech(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if text.isEmpty {
            text = trimmed
        } else if text.hasSuffix(" ") || text.hasSuffix("\n") {
            text += trimmed
        } else {
            text += " " + trimmed
        }
    }

    private func addImages(_ images: [UIImage]) {
        for (offset, image) in images.enumerated() {
            guard attachments.count < 4 else {
                attachmentError = "Up to 4 attachments."
                return
            }
            if let attachment = AttachmentPrep.fromImage(image, index: attachments.count + offset + 1) {
                attachments.append(attachment)
            } else {
                attachmentError = "That image is too large."
            }
        }
    }

    private func handleFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            for url in urls {
                guard attachments.count < 4 else {
                    attachmentError = "Up to 4 attachments."
                    return
                }
                if let attachment = AttachmentPrep.fromFile(url: url) {
                    attachments.append(attachment)
                } else {
                    attachmentError = "That file is too large."
                }
            }
        case .failure(let error):
            attachmentError = error.localizedDescription
        }
    }
}
