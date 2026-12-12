import AVFoundation
import Combine
import Foundation
import Speech

@MainActor
final class SpeechRecognizer: ObservableObject {
    @Published var isRecording = false
    @Published var transcript = ""
    @Published var error: String?

    /// Set once when dictation finishes, so the composer can append the text
    /// without rewriting what the user already typed.
    @Published var completedTranscript: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale.current)
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var hasTap = false

    func start() {
        guard !isRecording else { return }
        error = nil
        transcript = ""
        completedTranscript = nil

        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard status == .authorized else {
                    self.error = "Speech recognition permission was denied."
                    return
                }
                self.requestMicrophone()
            }
        }
    }

    private func requestMicrophone() {
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard granted else {
                    self.error = "Microphone permission was denied."
                    return
                }
                self.begin()
            }
        }
    }

    private func begin() {
        guard let recognizer = recognizer, recognizer.isAvailable else {
            error = "Speech recognition is not available right now."
            return
        }

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.record, mode: .measurement, options: [])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
            self.request = request

            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                throw NSError(
                    domain: "OtrackerSpeech",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "No microphone input was found."]
                )
            }

            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            hasTap = true

            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true

            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if let result = result {
                        self.transcript = result.bestTranscription.formattedString
                        if result.isFinal {
                            self.finish()
                        }
                    }
                    if let error = error, self.isRecording {
                        self.error = error.localizedDescription
                        self.stop()
                    }
                }
            }
        } catch {
            self.error = error.localizedDescription
            stop()
        }
    }

    /// Finish dictation and hand the current transcript to the composer.
    func finish() {
        guard isRecording else { return }
        let value = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        stop()
        if !value.isEmpty {
            completedTranscript = value
        }
    }

    /// Stop without appending anything.
    func stop() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if hasTap {
            audioEngine.inputNode.removeTap(onBus: 0)
            hasTap = false
        }
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
