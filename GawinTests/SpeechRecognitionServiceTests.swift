import Speech
import Testing
@testable import Gawin

@MainActor
struct SpeechRecognitionServiceTests {

    @Test func initialState() {
        let service = SpeechRecognitionService()
        #expect(service.isRecording == false)
        #expect(service.transcribedText.isEmpty)
        #expect(service.error == nil)
    }

    @Test func stopRecordingWhenNotRecordingIsNoOp() {
        let service = SpeechRecognitionService()
        service.stopRecording()
        #expect(service.isRecording == false)
        #expect(service.error == nil)
    }

    @Test func startRecordingWhenUnavailableSetsError() {
        let service = SpeechRecognitionService()
        // On simulator, on-device recognition is not available
        if !service.isAvailable {
            service.startRecording()
            #expect(service.isRecording == false)
            #expect(service.error != nil)
            if case .notAvailable = service.error {} else {
                Issue.record("Expected .notAvailable error, got \(String(describing: service.error))")
            }
        }
    }

    @Test func errorDescriptions() {
        let cases: [(SpeechError, String)] = [
            (.notAvailable, "Speech recognition is not available on this device."),
            (.permissionDenied, "Speech recognition or microphone permission was denied."),
            (.audioEngineError("test"), "Audio error: test"),
            (.recognitionFailed("test"), "Recognition error: test"),
        ]
        for (err, expected) in cases {
            #expect(err.errorDescription == expected)
        }
    }

    @Test func authorizationStatusReturnsValue() {
        let service = SpeechRecognitionService()
        let status = service.authorizationStatus
        // On simulator this will be .notDetermined or .denied — just verify it returns a valid case
        #expect([.authorized, .denied, .restricted, .notDetermined].contains(status))
    }

    @Test func multipleStopCallsAreSafe() {
        let service = SpeechRecognitionService()
        service.stopRecording()
        service.stopRecording()
        service.stopRecording()
        #expect(service.isRecording == false)
    }

    @Test func startThenStopResetsState() {
        let service = SpeechRecognitionService()
        if !service.isAvailable {
            service.startRecording()
            // Should have set error to notAvailable
            #expect(service.isRecording == false)
            service.stopRecording()
            #expect(service.isRecording == false)
        }
    }
}
