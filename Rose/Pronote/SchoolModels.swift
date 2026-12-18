import Foundation

// Données renvoyées par le moteur Pronote (js/src/engine.js) pour les notes, bulletins, vie scolaire…
// Tout est Codable : la dernière version est gardée sur l'iPhone pour s'afficher même hors ligne.

struct PronotePeriod: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let start: Date?
    let end: Date?
}

struct PeriodList: Codable, Hashable {
    let current: String?
    let periods: [PronotePeriod]
}

struct SchoolPeriods: Codable {
    struct Available: Codable { let timetable, news, menus, discussions, resources: Bool }
    let grades: PeriodList?
    let gradebook: PeriodList?
    let evaluations: PeriodList?
    let notebook: PeriodList?
    let available: Available
}

/// Une note telle que Pronote l'affiche : « 12,5 », « Abs », « Disp »…
struct GradeValue: Codable, Hashable {
    let points: Double?
    let label: String
}

struct PronoteFile: Codable, Hashable {
    let name: String
    let url: String
}

struct SubjectAverage: Codable, Hashable, Identifiable {
    let id: String?
    let name: String
    let color: String?
    let student: GradeValue?
    let classAverage: GradeValue?
    let min: GradeValue?
    let max: GradeValue?
    let outOf: GradeValue?
    var stableID: String { id ?? name }
}

struct Grade: Codable, Hashable, Identifiable {
    let id: String
    let subject: String
    let subjectID: String?
    let value: GradeValue?
    let outOf: GradeValue?
    let coefficient: Double
    let date: Date?
    let average: GradeValue?
    let min: GradeValue?
    let max: GradeValue?
    let comment: String
    let isBonus: Bool
    let isOptional: Bool
    let subjectFile: PronoteFile?
    let correctionFile: PronoteFile?

    /// Note ramenée sur 20 (pour les couleurs et le graphique).
    var on20: Double? {
        guard let points = value?.points, let out = outOf?.points, out > 0 else { return nil }
        return points / out * 20
    }
}

struct GradesOverview: Codable {
    let period: String
    let overall: GradeValue?
    let classOverall: GradeValue?
    let subjects: [SubjectAverage]
    let grades: [Grade]
}

struct Gradebook: Codable {
    struct Subject: Codable, Hashable, Identifiable {
        let name: String
        let group: String?
        let coefficient: Double?
        let student: Double?
        let classAverage: Double?
        let min: Double?
        let max: Double?
        let assessments: [String]
        let teachers: [String]
        var id: String { name + (group ?? "") }
    }
    struct Assessment: Codable, Hashable { let name: String; let value: String }
    let period: String
    let available: Bool
    let message: String?
    let pdf: String?
    let assessments: [Assessment]
    let subjects: [Subject]

    /// Moyenne générale du bulletin, calculée avec les coefficients quand Pronote ne la donne pas.
    var computedAverage: Double? {
        let rated = subjects.compactMap { s in s.student.map { ($0, s.coefficient ?? 1) } }
        let weight = rated.reduce(0) { $0 + $1.1 }
        guard weight > 0 else { return nil }
        return rated.reduce(0) { $0 + $1.0 * $1.1 } / weight
    }
}

struct Evaluation: Codable, Hashable, Identifiable {
    struct Skill: Codable, Hashable { let level: String; let abbreviation: String; let item: String; let domain: String; let pillar: String }
    let id: String
    let name: String
    let subject: String
    let teacher: String
    let date: Date?
    let description: String
    let coefficient: Double
    let skills: [Skill]
}

struct SchoolLife: Codable {
    struct Absence: Codable, Hashable, Identifiable { let id: String; let start: Date?; let end: Date?; let justified: Bool; let hours: Int; let minutes: Int; let days: Int; let reason: String?; let settled: Bool }
    struct Delay: Codable, Hashable, Identifiable { let id: String; let date: Date?; let minutes: Int; let justified: Bool; let reason: String?; let justification: String? }
    struct Punishment: Codable, Hashable, Identifiable { let id: String; let title: String; let date: Date?; let giver: String; let reasons: [String]; let circumstances: String; let workToDo: String; let exclusion: Bool; let minutes: Int }
    struct Observation: Codable, Hashable, Identifiable { let id: String; let date: Date?; let name: String; let subject: String?; let reason: String; let kind: Int? }
    struct Measure: Codable, Hashable, Identifiable { let id: String; let title: String; let date: Date?; let reasons: [String] }
    let absences: [Absence]
    let delays: [Delay]
    let punishments: [Punishment]
    let observations: [Observation]
    let measures: [Measure]
}

struct Lesson: Codable, Hashable, Identifiable {
    let id: String
    let kind: String
    let start: Date
    let end: Date
    let subject: String
    let teachers: [String]
    let rooms: [String]
    let groups: [String]
    let canceled: Bool
    let status: String?
    let test: Bool
    let exempted: Bool
    let color: String?
    let notes: String?
}

struct NewsItem: Codable, Hashable, Identifiable {
    let id: String
    let kind: String
    let title: String
    let author: String
    let date: Date?
    let category: String?
    let read: Bool
    let content: String
    let attachments: [PronoteFile?]
}

struct MenuDay: Codable, Hashable, Identifiable {
    struct Dish: Codable, Hashable { let kind: String; let foods: [String] }
    let date: Date?
    let lunch: [Dish]
    let dinner: [Dish]
    var id: Date { date ?? .distantPast }
}

struct Discussion: Codable, Hashable, Identifiable {
    let index: Int
    let subject: String
    let creator: String
    let recipients: String
    let date: Date?
    let messages: Int
    let unread: Int
    let closed: Bool
    var id: Int { index }
}

struct DiscussionMessage: Codable, Hashable, Identifiable {
    let id: String
    let author: String
    let mine: Bool
    let date: Date?
    let content: String
    let files: [PronoteFile?]
}

struct LessonContent: Codable, Hashable, Identifiable {
    struct Content: Codable, Hashable { let title: String; let description: String; let category: String; let files: [PronoteFile?] }
    let id: String
    let subject: String
    let start: Date
    let end: Date
    let teachers: [String]
    let color: String?
    let contents: [Content]
}
