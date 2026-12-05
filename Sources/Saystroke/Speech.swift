import Foundation
import AVFoundation
import Speech

/// Continuous on-device recognition. Emits (transcript, generation) for every partial result;
/// the generation number changes each time the recognition task is recycled.
final class SpeechListener {
    var onText: ((String, Int) -> Void)?
    var onStatus: ((String) -> Void)?

    private let engine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private let lock = NSLock()
    private var restartTimer: Timer?
    private var generation = 0
    private var contextual: [String] = []
    private var restartSeconds: Double = 50
    private(set) var running = false

    func start(localeID: String, contextual: [String], restartSeconds: Double,
               echoCancellation: Bool = false) throws {
        stop()
        self.contextual = contextual
        self.restartSeconds = restartSeconds
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: localeID)) else {
            throw NSError(domain: "Saystroke", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "No hay reconocedor para \(localeID)"])
        }
        recognizer = r
        if !r.supportsOnDeviceRecognition {
            Log.write("WARNING: \(localeID) has no on-device recognition; requiring it anyway (may fail)")
        }
        let input = engine.inputNode
        if input.isVoiceProcessingEnabled != echoCancellation {
            try input.setVoiceProcessingEnabled(echoCancellation)
        }
        if echoCancellation {
            // Don't turn the game's volume down while we listen.
            input.voiceProcessingOtherAudioDuckingConfiguration =
                .init(enableAdvancedDucking: false, duckingLevel: .min)
        }
        Log.write("Echo cancellation: \(echoCancellation)")
        let fmt = input.outputFormat(forBus: 0)
        // Voice processing exposes several channels; the processed voice is channel 0.
        let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: fmt.sampleRate,
                                 channels: 1, interleaved: false)!
        input.installTap(onBus: 0, bufferSize: 1024, format: fmt) { [weak self] buf, _ in
            guard let self else { return }
            self.lock.lock(); let req = self.request; self.lock.unlock()
            guard let req else { return }
            if buf.format.channelCount == 1 { req.append(buf); return }
            guard let src = buf.floatChannelData,
                  let out = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: buf.frameLength),
                  let dst = out.floatChannelData else { return }
            out.frameLength = buf.frameLength
            dst[0].update(from: src[0], count: Int(buf.frameLength))
            req.append(out)
        }
        engine.prepare()
        try engine.start()
        running = true
        Log.write("Microphone open (\(Int(fmt.sampleRate)) Hz, \(fmt.channelCount) ch)")
        startTask()
    }

    func stop() {
        restartTimer?.invalidate(); restartTimer = nil
        if running {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        running = false
        generation += 1
        task?.cancel(); task = nil
        lock.lock(); request?.endAudio(); request = nil; lock.unlock()
    }

    /// Recycle the recognition task (fresh transcript). Audio keeps flowing.
    func restartTask() {
        guard running else { return }
        startTask()
    }

    private func startTask() {
        guard let recognizer else { return }
        restartTimer?.invalidate()
        task?.cancel()
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = true
        req.contextualStrings = contextual
        req.addsPunctuation = false
        lock.lock(); request?.endAudio(); request = req; lock.unlock()

        generation += 1
        let gen = generation
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self, gen == self.generation else { return }
                if let result {
                    self.onText?(result.bestTranscription.formattedString, gen)
                }
                if let error {
                    let ns = error as NSError
                    // 1110 = no speech detected, 216/301 = cancelled: routine, just recycle.
                    if ![1110, 216, 301].contains(ns.code) {
                        Log.write("Recognition error: \(ns.domain) \(ns.code) \(ns.localizedDescription)")
                        self.onStatus?("Error: \(ns.localizedDescription)")
                    }
                }
                if error != nil || result?.isFinal == true {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        if gen == self.generation { self.startTask() }
                    }
                }
            }
        }
        restartTimer = Timer.scheduledTimer(withTimeInterval: restartSeconds, repeats: false) { [weak self] _ in
            self?.startTask()
        }
    }
}

enum Permissions {
    static func requestSpeech(_ done: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async { done(status == .authorized) }
        }
    }

    static func requestMic(_ done: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: done(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { ok in DispatchQueue.main.async { done(ok) } }
        default: done(false)
        }
    }
}
