import Foundation
import AVFoundation
import BackgroundTasks
import PDFKit
import Speech
import UIKit
import Vision

/// Une pièce ajoutée à une note pour réviser : PDF, photo, audio, vidéo, vidéo YouTube ou texte collé.
/// Seul le texte lu est gardé, sur l'iPhone.
struct StudySource: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case pdf, photo, audio, video, youtube, text }
    var id = UUID()
    var kind: Kind
    var name: String
    var text: String

    var icon: String {
        switch kind {
        case .pdf: return "doc.richtext"
        case .photo: return "photo"
        case .audio: return "waveform"
        case .video: return "film"
        case .youtube: return "play.rectangle"
        case .text: return "text.alignleft"
        }
    }
}

/// Lit le texte des pièces, sur l'iPhone : PDFKit, Vision (photos et PDF scannés), Speech (audio et vidéo).
enum SourceReader {
    /// Au-delà, le reste n'est pas gardé (le modèle n'en lit de toute façon qu'une partie).
    static let maximumLength = 60_000

    static func clip(_ text: String) -> String {
        let cleaned = text.replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(cleaned.prefix(maximumLength))
    }

    // MARK: PDF

    static func pdf(at url: URL) async throws -> String {
        guard let document = PDFDocument(url: url) else { throw StudyError("Rose n'arrive pas à ouvrir ce PDF.") }
        var text = ""
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            text += (document.page(at: index)?.string ?? "") + "\n"
        }
        // PDF scanné (des images, sans texte) : lecture des pages, 30 au plus.
        if text.trimmingCharacters(in: .whitespacesAndNewlines).count < 40 * max(1, min(document.pageCount, 3)) {
            text = ""
            for index in 0..<min(document.pageCount, 30) {
                try Task.checkCancellation()
                guard let page = document.page(at: index) else { continue }
                let bounds = page.bounds(for: .mediaBox)
                let scale = 2000 / max(bounds.width, bounds.height, 1)
                let image = page.thumbnail(of: CGSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox)
                text += try await recognize(image) + "\n"
            }
        }
        let result = clip(text)
        guard !result.isEmpty else { throw StudyError("Rose n'a trouvé aucun texte dans ce PDF.") }
        return result
    }

    // MARK: Photos

    static func photo(_ data: Data) async throws -> String {
        guard let image = UIImage(data: data) else { throw StudyError("Rose n'arrive pas à ouvrir cette photo.") }
        let text = clip(try await recognize(image))
        guard !text.isEmpty else { throw StudyError("Rose n'a trouvé aucun texte sur cette photo.") }
        return text
    }

    static func recognize(_ image: UIImage) async throws -> String {
        guard let cgImage = image.cgImage else { return "" }
        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error { continuation.resume(throwing: error); return }
                let lines = (request.results as? [VNRecognizedTextObservation] ?? []).compactMap { $0.topCandidates(1).first?.string }
                continuation.resume(returning: lines.joined(separator: "\n"))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["fr-FR", "en-US"]
            request.usesLanguageCorrection = true
            let orientation = CGImagePropertyOrientation(image.imageOrientation)
            do {
                try VNImageRequestHandler(cgImage: cgImage, orientation: orientation).perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    // MARK: Audio et vidéo

    /// Écrit ce qui est dit dans un fichier audio ou vidéo, sur l'iPhone (modèle de dictée d'Apple, en français).
    static func speech(at url: URL) async throws -> String {
        let audio = try await audioFile(from: url)
        defer { if audio != url { try? FileManager.default.removeItem(at: audio) } }

        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "fr-FR")) else {
            throw StudyError("La transcription en français n'est pas disponible sur cet iPhone.")
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let file = try AVAudioFile(forReading: audio)
        let collector = Task {
            var parts: [String] = []
            for try await result in transcriber.results { parts.append(String(result.text.characters)) }
            return parts.joined(separator: " ")
        }
        do {
            try await analyzer.start(inputAudioFile: file, finishAfterFile: true)
        } catch {
            collector.cancel()
            throw error
        }
        let text = clip(try await collector.value)
        guard !text.isEmpty else { throw StudyError("Rose n'a entendu aucune parole dans ce fichier.") }
        return text
    }

    /// Les vidéos (et certains formats audio) sont d'abord converties en piste audio M4A.
    private static func audioFile(from url: URL) async throws -> URL {
        if ["m4a", "wav", "caf", "aif", "aiff", "mp3"].contains(url.pathExtension.lowercased()), (try? AVAudioFile(forReading: url)) != nil {
            return url
        }
        let asset = AVURLAsset(url: url)
        guard try await !asset.loadTracks(withMediaType: .audio).isEmpty else { throw StudyError("Ce fichier n'a pas de son.") }
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw StudyError("Rose n'arrive pas à lire le son de ce fichier.")
        }
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        try await export.export(to: output, as: .m4a)
        return output
    }

    // MARK: YouTube

    /// Identifiant d'une vidéo YouTube dans un lien (youtu.be, watch?v=, shorts, embed, live).
    static func youTubeID(_ link: String) -> String? {
        guard let url = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)), let host = url.host()?.lowercased() else { return nil }
        let id: String?
        if host.hasSuffix("youtu.be") {
            id = url.pathComponents.dropFirst().first
        } else if host.hasSuffix("youtube.com") {
            if let v = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value {
                id = v
            } else {
                let parts = url.pathComponents
                id = parts.firstIndex(where: { ["shorts", "embed", "live"].contains($0) }).flatMap { $0 + 1 < parts.count ? parts[$0 + 1] : nil }
            }
        } else {
            id = nil
        }
        guard let id, id.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil else { return nil }
        return id
    }

    /// Titre de la vidéo, par le service public oEmbed de YouTube.
    static func youTubeTitle(_ id: String) async -> String? {
        var components = URLComponents(string: "https://www.youtube.com/oembed")!
        components.queryItems = [URLQueryItem(name: "url", value: "https://www.youtube.com/watch?v=\(id)"), URLQueryItem(name: "format", value: "json")]
        guard let url = components.url,
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["title"] as? String
    }
}

private extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

// MARK: - Travail qui continue quand on quitte l'app

/// Révisions et lecture des pièces continuent quand on quitte Rose (iOS 26, « continued processing ») :
/// iOS affiche la progression. Le modèle et la transcription tournent dans le système d'Apple, pas dans Rose.
@MainActor
final class ContinuedWork {
    static let shared = ContinuedWork()
    /// Doit correspondre à `BGTaskSchedulerPermittedIdentifiers` (« com.ismvrugif.rose.work.* »).
    private static var prefix: String { (Bundle.main.bundleIdentifier ?? "com.ismvrugif.rose") + ".work." }

    private var task: BGContinuedProcessingTask?
    private var requested: String?
    private var ticker: Task<Void, Never>?
    private var onExpire: (() -> Void)?

    /// Renvoie l'identifiant à rendre à `end` : un travail plus ancien qui se termine ne ferme pas le suivant.
    @discardableResult
    func begin(_ title: String, onExpire: @escaping () -> Void) -> String {
        end()
        self.onExpire = onExpire
        let identifier = Self.prefix + UUID().uuidString
        guard BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main, launchHandler: { [weak self] task in
            guard let task = task as? BGContinuedProcessingTask else { task.setTaskCompleted(success: false); return }
            MainActor.assumeIsolated { self?.started(task, identifier: identifier) }
        }) else { return identifier }
        let request = BGContinuedProcessingTaskRequest(identifier: identifier, title: title, subtitle: "Rose")
        request.strategy = .fail
        // Le modèle d'Apple calcule sur la puce graphique : sans elle, iOS arrête le travail dès qu'on quitte l'app.
        if BGTaskScheduler.supportedResources.contains(.gpu) { request.requiredResources = .gpu }
        if (try? BGTaskScheduler.shared.submit(request)) != nil { requested = identifier }
        return identifier
    }

    func end(_ identifier: String, success: Bool = true) {
        guard identifier == requested else { return }
        end(success: success)
    }

    private func end(success: Bool = true) {
        ticker?.cancel(); ticker = nil
        if let task {
            task.progress.completedUnitCount = task.progress.totalUnitCount
            task.setTaskCompleted(success: success)
        } else if let requested {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: requested)
        }
        task = nil; requested = nil; onExpire = nil
    }

    private func started(_ task: BGContinuedProcessingTask, identifier: String) {
        guard requested == identifier else { task.setTaskCompleted(success: false); return }
        self.task = task
        task.progress.totalUnitCount = 10_000
        task.expirationHandler = { [weak self] in
            Task { @MainActor in
                let expire = self?.onExpire
                self?.end(success: false)
                expire?()
            }
        }
        // iOS arrête une tâche dont la progression n'avance pas : la barre avance de plus en plus lentement.
        ticker = Task { @MainActor [weak task] in
            while !Task.isCancelled, let task {
                try? await Task.sleep(for: .seconds(2))
                let left = task.progress.totalUnitCount - task.progress.completedUnitCount
                if left > 1 { task.progress.completedUnitCount += max(1, left / 40) }
            }
        }
    }
}
