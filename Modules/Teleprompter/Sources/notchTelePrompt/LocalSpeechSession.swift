import Foundation
@preconcurrency import Speech
@preconcurrency import AVFoundation
import Observation

/// One microphone owner for both native dictation and script following. Never uses a server.
@MainActor @Observable
public final class LocalSpeechSession {
    public static let shared = LocalSpeechSession()
    public private(set) var owner: String?
    public private(set) var isRecording = false
    public private(set) var isStarting = false
    public private(set) var transcript = ""
    public private(set) var status = "Reconnaissance locale · microphone arrêté"
    public var onWillAcquireMicrophone: (() -> Void)?
    public var localeIdentifier = "fr-FR"
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var recognizer: SFSpeechRecognizer?
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var onText: ((String) -> Void)?
    @ObservationIgnored private var onEnd: (() -> Void)?

    public func start(owner: String, onText: ((String) -> Void)? = nil, onEnd: (() -> Void)? = nil) {
        onWillAcquireMicrophone?()
        stop()
        self.owner = owner
        self.onText = onText
        self.onEnd = onEnd
        transcript = ""
        isStarting = true
        status = "Autorisation du microphone et de la reconnaissance…"
        let token = generation
        Task {
            let speech = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
            }
            guard token == generation else { return }
            guard speech == .authorized else { fail("Autorisez la reconnaissance vocale dans Réglages système → Confidentialité."); return }
            let microphone = await AVCaptureDevice.requestAccess(for: .audio)
            guard token == generation else { return }
            guard microphone else { fail("Autorisez le microphone dans Réglages système → Confidentialité."); return }
            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier)),
                  recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
                fail("Reconnaissance locale indisponible pour cette langue sur ce Mac. Aucun envoi au cloud."); return
            }
            self.recognizer = recognizer
            let audio = AVAudioEngine()
            let input = audio.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { fail("Aucun microphone utilisable."); return }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            request.taskHint = .dictation
            self.request = request
            self.engine = audio
            let sink = SpeechAudioSink(request)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in sink.append(buffer) }
            task = recognizer.recognitionTask(with: request) { [weak weakSession = self] result, error in
                let text = result?.bestTranscription.formattedString
                let finished = result?.isFinal ?? false
                let message = error?.localizedDescription
                Task { @MainActor in
                    guard let self = weakSession, self.generation == token else { return }
                    if let text {
                        self.transcript = text
                        self.onText?(text)
                    }
                    if let message { self.fail("Reconnaissance interrompue : " + message) }
                    else if finished { self.stop(); self.status = "Transcription terminée · relancez pour continuer" }
                }
            }
            do {
                audio.prepare()
                try audio.start()
                isStarting = false
                isRecording = true
                status = "Écoute locale en cours"
            } catch { fail("Impossible de démarrer le microphone : " + error.localizedDescription) }
        }
    }

    public func stop(owner expectedOwner: String? = nil) {
        if let expectedOwner, owner != expectedOwner { return }
        generation = UUID()
        if let engine { engine.stop(); engine.inputNode.removeTap(onBus: 0) }
        request?.endAudio()
        task?.cancel()
        engine = nil; request = nil; task = nil; recognizer = nil
        owner = nil; isStarting = false; isRecording = false
        onText = nil
        let callback = onEnd
        onEnd = nil
        status = "Microphone arrêté"
        callback?()
    }
    private func fail(_ message: String) { stop(); status = message }
}

/// The tap runs on the audio thread; it only appends to Speech's streaming request.
private nonisolated final class SpeechAudioSink: @unchecked Sendable {
    let request: SFSpeechAudioBufferRecognitionRequest
    init(_ request: SFSpeechAudioBufferRecognitionRequest) { self.request = request }
    func append(_ buffer: AVAudioPCMBuffer) { request.append(buffer) }
}
