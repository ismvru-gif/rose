import Foundation

// MARK: - Devoirs

struct Homework: Identifiable, Codable, Hashable {
    enum Kind: String, Codable { case homework, test }

    var id: String
    var kind: Kind
    var subject: String
    var text: String
    /// Date limite (devoir) ou début du cours (contrôle)
    var due: Date
    var end: Date?
    var room: String?
    var done: Bool
    var colorHex: String?
    /// Détecté automatiquement (mots-clés / emploi du temps)
    var detectedEval: Bool

    var dayStart: Date { Calendar.current.startOfDay(for: due) }
}

// MARK: - Carnet

struct Note: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String = ""
    var body: String = ""
    var pinned: Bool = false
    var updated: Date = .now
    /// Révisions préparées à partir de la note (absent des anciennes notes).
    var study: StudySet? = nil
    /// Pièces ajoutées pour réviser (PDF, photos, audio, vidéo, YouTube) : seul leur texte est gardé.
    var sources: [StudySource]? = nil

    var displayTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        let first = body.split(separator: "\n").first.map(String.init) ?? ""
        return first.isEmpty ? "Nouvelle note" : first
    }
}

struct MindNode: Identifiable, Codable, Hashable {
    var id = UUID()
    var text: String
    var x: Double
    var y: Double
    var parent: UUID?
    var colorIndex: Int = 0
}

struct MindMap: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var nodes: [MindNode]
    var updated: Date = .now

    static func new(title: String = "Nouvelle carte") -> MindMap {
        MindMap(title: title, nodes: [MindNode(text: title, x: 0, y: 0)])
    }

    var root: MindNode? { nodes.first { $0.parent == nil } }
}
