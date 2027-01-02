import AVFoundation
import Speech

/// Turns speech into text with the iPhone's own recogniser. Audio never leaves the iPhone: when a language needs Apple's
/// servers, Pip says so instead of using them.
struct SpeechService {
    enum Permission { case unknown, allowed, denied }

    enum Problem: Error {
        case languageUnavailable, noSpeech
        /// Siri and Dictation are both turned off, and the recogniser with them.
        case dictationOff
        case failed
    }

    var permission: () -> Permission
    var askPermission: () async -> Permission
    var transcribe: (URL, Locale) async throws -> String

    static var standard: SpeechService {
        #if DEBUG
        // The simulator has no recogniser for its own language, so CI brings the text. Not compiled into the app you install.
        if let text = demoText {
            return SpeechService(permission: { .allowed }, askPermission: { .allowed }) { _, _ in
                try await Task.sleep(for: .seconds(2))
                return text
            }
        }
        #endif
        return SpeechService(permission: { meaning(of: SFSpeechRecognizer.authorizationStatus()) },
                             askPermission: {
                                 await withCheckedContinuation { continuation in
                                     SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: meaning(of: $0)) }
                                 }
                             },
                             transcribe: { try await Recognition(locale: $1).transcribe($0) })
    }

    #if DEBUG
    private static let demoText = ProcessInfo.processInfo.environment["UNIBOX_DEMO_TRANSCRIPT"]
    #endif

    private static func meaning(of status: SFSpeechRecognizerAuthorizationStatus) -> Permission {
        switch status {
        case .authorized: .allowed
        case .notDetermined: .unknown
        default: .denied
        }
    }

    // MARK: - Languages

    static let languageKey = "transcriptionLanguage"

    /// Every language the iPhone can recognise, most of them only through Apple's servers.
    private static var languages: [Locale] {
        #if DEBUG
        if demoText != nil { return ["en_GB", "fr_FR", "nl_BE"].map(Locale.init(identifier:)) }
        #endif
        return SFSpeechRecognizer.supportedLocales().sorted { $0.identifier < $1.identifier }
    }

    /// The language the user chose, or the first of the iPhone's own languages that can be recognised.
    static func language(settings: UserDefaults = .standard) -> Locale? {
        if let chosen = settings.string(forKey: languageKey), !chosen.isEmpty { return Locale(identifier: chosen) }
        return best(of: languages, for: Locale.preferredLanguages)
    }

    /// The languages that work without a connection. Asking takes a while.
    static func offlineLanguages() async -> [Locale] {
        #if DEBUG
        if demoText != nil { return languages }
        #endif
        return languages.filter { SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true }
    }

    /// The same language, as it is spoken in the same region, or else where it is from.
    static func best(of languages: [Locale], for preferred: [String]) -> Locale? {
        for wanted in preferred.map(Locale.init(identifier:)) {
            guard let code = wanted.language.languageCode else { continue }
            let sameLanguage = languages.filter { $0.language.languageCode == code }
            let origin = Locale.Language(identifier: Locale.Language(identifier: code.identifier).maximalIdentifier).region
            if let found = sameLanguage.first(where: { $0.region == wanted.region }) ?? sameLanguage.first(where: { $0.region == origin })
                ?? sameLanguage.first { return found }
        }
        return nil
    }
}

/// Puts together what the recogniser reports. It keeps improving the same words, but since iOS 18 it starts over after a
/// pause, without what came before.
struct TranscriptBuilder {
    private var finished: [String] = []
    private var current = ""

    mutating func add(_ text: String, endsUtterance: Bool) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            let (old, new) = (Self.words(current), Self.words(text))
            // Much shorter, and something else: this is the next sentence.
            if new.count * 2 < old.count, new.first != old.first { finish() }
            current = text
        }
        if endsUtterance { finish() }
    }

    var text: String {
        var copy = self
        copy.finish()
        return copy.finished.joined(separator: " ")
    }

    private mutating func finish() {
        guard !current.isEmpty else { return }
        let new = Self.words(current)
        if new.starts(with: Self.words(finished.joined(separator: " "))) {
            // Older versions repeat everything so far.
            finished = [current]
        } else if let last = finished.last, Self.words(last) == new {
            finished[finished.count - 1] = current
        } else {
            finished.append(current)
        }
        current = ""
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
}

/// One run of the recogniser over one file.
private final class Recognition: @unchecked Sendable {
    private let locale: Locale
    private let lock = NSLock()
    private var builder = TranscriptBuilder()
    private var continuation: CheckedContinuation<String, Error>?
    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private var isOver = false
    /// Ends the wait for a recogniser that stopped answering.
    private var silence: Task<Void, Never>?

    init(locale: Locale) { self.locale = locale }

    func transcribe(_ file: URL) async throws -> String {
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition else {
            throw SpeechService.Problem.languageUnavailable
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        recognizer.queue = queue
        self.recognizer = recognizer
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let isCancelled = lock.withLock {
                    if !isOver { self.continuation = continuation }
                    return isOver
                }
                if isCancelled { return continuation.resume(throwing: CancellationError()) }
                waitForAnswer()
                let task = recognizer.recognitionTask(with: request) { [self] result, error in receive(result, error) }
                let isAlreadyOver = lock.withLock {
                    self.task = task
                    return isOver
                }
                if isAlreadyOver { return task.cancel() }
                do { try Self.feed(file, to: request) } catch { finish(.failure(SpeechService.Problem.failed)) }
            }
        } onCancel: {
            finish(.failure(CancellationError()))
        }
    }

    private static func feed(_ file: URL, to request: SFSpeechAudioBufferRecognitionRequest) throws {
        let audio = try AVAudioFile(forReading: file)
        while audio.framePosition < audio.length {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 16384) else { throw SpeechService.Problem.failed }
            try audio.read(into: buffer)
            if buffer.frameLength == 0 { break }
            request.append(buffer)
        }
        request.endAudio()
    }

    private func receive(_ result: SFSpeechRecognitionResult?, _ error: Error?) {
        if let result {
            lock.withLock { builder.add(result.bestTranscription.formattedString, endsUtterance: result.speechRecognitionMetadata != nil || result.isFinal) }
            waitForAnswer()
        }
        if let error {
            finish(.failure(Self.problem(error as NSError)))
        } else if result?.isFinal == true {
            finish(.success(()))
        }
    }

    /// The recogniser documents no codes. These are the ones it gives.
    private static func problem(_ error: NSError) -> SpeechService.Problem {
        switch (error.domain, error.code) {
        case ("kLSRErrorDomain", 201): .dictationOff
        case ("kLSRErrorDomain", 300), ("kLSRErrorDomain", 102): .languageUnavailable
        case ("kAFAssistantErrorDomain", 1110), ("kAFAssistantErrorDomain", 203): .noSpeech
        default: .failed
        }
    }

    private func waitForAnswer() {
        let next = Task { [weak self] in
            try? await Task.sleep(for: .seconds(30))
            if !Task.isCancelled { self?.finish(.failure(SpeechService.Problem.failed)) }
        }
        lock.withLock {
            silence?.cancel()
            silence = next
        }
    }

    /// Ends once, with the words found so far if it got to the end. The recogniser also reports silence there as an error.
    private func finish(_ outcome: Result<Void, Error>) {
        let (continuation, task, text) = lock.withLock {
            isOver = true
            silence?.cancel()
            defer { self.continuation = nil }
            return (self.continuation, self.task, builder.text)
        }
        guard let continuation else { return }
        task?.cancel()
        switch outcome {
        case .success: continuation.resume(returning: text)
        case .failure(SpeechService.Problem.noSpeech) where !text.isEmpty: continuation.resume(returning: text)
        case .failure(let error): continuation.resume(throwing: error)
        }
    }
}
