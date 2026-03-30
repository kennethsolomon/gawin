import AVFoundation
import Speech
import SwiftUI

enum SpeechError: Error, LocalizedError {
    case notAvailable
    case permissionDenied
    case audioEngineError(String)
    case recognitionFailed(String)

    var errorDescription: String? {
        switch self {
        case .notAvailable: "Speech recognition is not available on this device."
        case .permissionDenied: "Speech recognition or microphone permission was denied."
        case .audioEngineError(let msg): "Audio error: \(msg)"
        case .recognitionFailed(let msg): "Recognition error: \(msg)"
        }
    }
}

@Observable
@MainActor
final class SpeechRecognitionService {
    var isRecording = false
    var transcribedText = ""
    var error: SpeechError?

    var isAvailable: Bool {
        guard let recognizer = speechRecognizer else { return false }
        return recognizer.isAvailable && recognizer.supportsOnDeviceRecognition
    }

    var authorizationStatus: SFSpeechRecognizerAuthorizationStatus {
        SFSpeechRecognizer.authorizationStatus()
    }

    private let speechRecognizer = SFSpeechRecognizer(locale: .current)
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var audioEngine = AVAudioEngine()
    private var silenceTimer: Timer?
    private let silenceTimeout: TimeInterval = 2.0
    private let maxTranscriptionLength = 500

    func requestPermissions() async -> Bool {
        let speechStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }

        guard speechStatus == .authorized else {
            error = .permissionDenied
            return false
        }

        let micStatus: Bool
        if #available(iOS 17, *) {
            micStatus = await AVAudioApplication.requestRecordPermission()
        } else {
            micStatus = await withCheckedContinuation { continuation in
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        }

        guard micStatus else {
            error = .permissionDenied
            return false
        }

        return true
    }

    func startRecording() {
        guard let speechRecognizer, speechRecognizer.isAvailable,
              speechRecognizer.supportsOnDeviceRecognition else {
            error = .notAvailable
            return
        }

        stopRecording()

        error = nil
        transcribedText = ""

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        self.recognitionRequest = request

        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            self.error = .audioEngineError(error.localizedDescription)
            return
        }

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
            request.append(buffer)
        }

        do {
            audioEngine.prepare()
            try audioEngine.start()
        } catch {
            self.error = .audioEngineError(error.localizedDescription)
            cleanup()
            return
        }

        isRecording = true
        resetSilenceTimer()

        recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }

                if let result {
                    let text = result.bestTranscription.formattedString
                    self.transcribedText = String(text.prefix(self.maxTranscriptionLength))
                    self.resetSilenceTimer()
                }

                if let error {
                    if (error as NSError).domain == "kAFAssistantErrorDomain" && (error as NSError).code == 216 {
                        // Recognition request was canceled — not a real error
                    } else if self.isRecording {
                        self.error = .recognitionFailed(error.localizedDescription)
                        self.stopRecording()
                    }
                }

                if let result, result.isFinal {
                    let text = result.bestTranscription.formattedString
                    self.transcribedText = String(text.prefix(self.maxTranscriptionLength))
                    self.stopRecording()
                }
            }
        }
    }

    func stopRecording() {
        silenceTimer?.invalidate()
        silenceTimer = nil

        guard isRecording else { return }

        audioEngine.stop()
        recognitionRequest?.endAudio()
        cleanup()
        isRecording = false
    }

    private func cleanup() {
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil

        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            self.error = .audioEngineError("Failed to deactivate audio session")
        }
    }

    private func resetSilenceTimer() {
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: silenceTimeout, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.stopRecording()
            }
        }
    }
}
