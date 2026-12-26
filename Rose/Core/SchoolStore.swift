import SwiftUI

/// Notes, bulletins, compétences, vie scolaire, emploi du temps, actualités, cantine, messagerie et cahier de textes.
/// Chaque rubrique garde sa dernière version sur l'iPhone (affichée tout de suite, même hors ligne),
/// puis se met à jour depuis Pronote.
@MainActor
@Observable
final class SchoolStore {
    static let shared = SchoolStore()

    private(set) var periods: SchoolPeriods? = JSONStore.load(SchoolPeriods.self, from: "school-periods")
    private(set) var grades: [String: GradesOverview] = JSONStore.load([String: GradesOverview].self, from: "school-grades") ?? [:]
    private(set) var gradebooks: [String: Gradebook] = JSONStore.load([String: Gradebook].self, from: "school-gradebooks") ?? [:]
    private(set) var evaluations: [String: [Evaluation]] = JSONStore.load([String: [Evaluation]].self, from: "school-evaluations") ?? [:]
    private(set) var schoolLife: [String: SchoolLife] = JSONStore.load([String: SchoolLife].self, from: "school-life") ?? [:]
    private(set) var lessons: [Lesson] = JSONStore.load([Lesson].self, from: "school-timetable") ?? []
    private(set) var news: [NewsItem] = JSONStore.load([NewsItem].self, from: "school-news") ?? []
    private(set) var menus: [MenuDay] = JSONStore.load([MenuDay].self, from: "school-menus") ?? []
    private(set) var discussions: [Discussion] = JSONStore.load([Discussion].self, from: "school-discussions") ?? []
    private(set) var lessonContents: [LessonContent] = JSONStore.load([LessonContent].self, from: "school-lessons") ?? []

    /// Rubriques en cours de chargement, et dernière erreur par rubrique.
    private(set) var loading: Set<String> = []
    private(set) var errors: [String: String] = [:]

    private let engine = PronoteEngine.shared
    private var model: AppModel { AppModel.shared }

    // MARK: Chargement générique

    private func run<T>(_ key: String, _ work: () async throws -> T) async -> T? {
        guard model.isLoggedIn, !AppModel.previewMode else { return nil }
        loading.insert(key)
        defer { loading.remove(key) }
        do {
            let value = try await model.withSession(work)
            errors[key] = nil
            return value
        } catch {
            // Le bandeau « Reconnecte-toi » le dit déjà une fois : pas de message en plus dans chaque rubrique.
            errors[key] = model.needsReconnect ? nil : error.localizedDescription
            return nil
        }
    }

    func isLoading(_ key: String) -> Bool { loading.contains(key) }

    @discardableResult
    func loadPeriods() async -> SchoolPeriods? {
        if let value = await run("periods", { try await engine.fetch(SchoolPeriods.self, "fetchPeriods") }) {
            periods = value
            JSONStore.save(value, to: "school-periods")
        }
        return periods
    }

    private func period(_ list: PeriodList?, _ chosen: String?) -> String { chosen ?? list?.current ?? "" }

    func loadGrades(period chosen: String? = nil) async {
        if periods == nil { await loadPeriods() }
        let id = period(periods?.grades, chosen)
        if let value = await run("grades", { try await engine.fetch(GradesOverview.self, "fetchGrades", [id]) }) {
            grades[id.isEmpty ? value.period : id] = value
            JSONStore.save(grades, to: "school-grades")
        }
    }

    func loadGradebook(period chosen: String? = nil) async {
        if periods == nil { await loadPeriods() }
        let id = period(periods?.gradebook, chosen)
        if let value = await run("gradebook", { try await engine.fetch(Gradebook.self, "fetchGradebook", [id]) }) {
            gradebooks[id.isEmpty ? value.period : id] = value
            JSONStore.save(gradebooks, to: "school-gradebooks")
        }
    }

    func loadEvaluations(period chosen: String? = nil) async {
        if periods == nil { await loadPeriods() }
        let id = period(periods?.evaluations, chosen)
        if let value = await run("evaluations", { try await engine.fetch([Evaluation].self, "fetchEvaluations", [id]) }) {
            evaluations[id] = value
            JSONStore.save(evaluations, to: "school-evaluations")
        }
    }

    func loadSchoolLife(period chosen: String? = nil) async {
        if periods == nil { await loadPeriods() }
        let id = period(periods?.notebook, chosen)
        if let value = await run("life", { try await engine.fetch(SchoolLife.self, "fetchSchoolLife", [id]) }) {
            schoolLife[id] = value
            JSONStore.save(schoolLife, to: "school-life")
        }
    }

    func loadTimetable(from: Date, to: Date) async {
        let f = ISO8601DateFormatter()
        if let value = await run("timetable", { try await engine.fetch([Lesson].self, "fetchTimetable", [f.string(from: from), f.string(from: to)]) }) {
            merge(value, from: from, to: to)
        }
    }

    /// Remplace les cours de la période et garde les autres semaines déjà chargées (deux mois au plus).
    func merge(_ value: [Lesson], from: Date, to: Date) {
        let oldest = Date.now.addingTimeInterval(-60 * 24 * 3600)
        lessons = (lessons.filter { ($0.start < from || $0.start >= to) && $0.start > oldest } + value).sorted { $0.start < $1.start }
        JSONStore.save(lessons, to: "school-timetable")
        if from <= .now, to > knownUntil ?? .distantPast { knownUntil = to }
        SchoolColors.learn(value.map { ($0.subject, $0.color) })
        WidgetBridge.changed()
    }

    /// Emploi du temps connu jusqu'à cette date (les widgets ne disent « pas cours » que s'ils le savent).
    private(set) var knownUntil: Date? = UserDefaults.standard.object(forKey: "rose.edt.connu") as? Date {
        didSet { UserDefaults.standard.set(knownUntil, forKey: "rose.edt.connu") }
    }

    func reloadIfEmpty() {
        if lessons.isEmpty { lessons = JSONStore.load([Lesson].self, from: "school-timetable") ?? [] }
        if grades.isEmpty { grades = JSONStore.load([String: GradesOverview].self, from: "school-grades") ?? [:] }
        if periods == nil { periods = JSONStore.load(SchoolPeriods.self, from: "school-periods") }
    }

    func loadNews() async {
        if let value = await run("news", { try await engine.fetch([NewsItem].self, "fetchNews") }) {
            news = value
            JSONStore.save(value, to: "school-news")
        }
    }

    func loadMenus(around date: Date = .now) async {
        let f = ISO8601DateFormatter()
        if let value = await run("menus", { try await engine.fetch([MenuDay].self, "fetchMenus", [f.string(from: date)]) }) {
            menus = value
            JSONStore.save(value, to: "school-menus")
        }
    }

    func loadDiscussions() async {
        if let value = await run("discussions", { try await engine.fetch([Discussion].self, "fetchDiscussions") }) {
            discussions = value
            JSONStore.save(value, to: "school-discussions")
        }
    }

    /// Messages d'une discussion (marquée comme lue sur Pronote). Pas gardés sur l'iPhone.
    func messages(of discussion: Discussion) async -> [DiscussionMessage]? {
        await run("messages", { try await engine.fetch([DiscussionMessage].self, "fetchMessages", [discussion.index]) })
    }

    func loadLessonContents(from: Date, to: Date) async {
        let f = ISO8601DateFormatter()
        if let value = await run("lessons", { try await engine.fetch([LessonContent].self, "fetchLessons", [f.string(from: from), f.string(from: to)]) }) {
            lessonContents = value.sorted { $0.start > $1.start }
            JSONStore.save(lessonContents, to: "school-lessons")
        }
    }

    // MARK: Nouvelles notes (appelé par la synchro, aussi en arrière-plan)

    /// Charge les notes de la période en cours et renvoie celles qu'on ne connaissait pas encore.
    func newGrades() async -> [Grade] {
        let known = Set(grades.values.flatMap { $0.grades.map(\.id) })
        let hadAny = !grades.isEmpty
        await loadGrades()
        guard hadAny, let current = currentGrades else { return [] }
        return current.grades.filter { !known.contains($0.id) }
    }

    var currentGrades: GradesOverview? {
        if let id = periods?.grades?.current, let value = grades[id] { return value }
        return grades.values.first
    }

    func clear() {
        periods = nil; grades = [:]; gradebooks = [:]; evaluations = [:]; schoolLife = [:]
        lessons = []; news = []; menus = []; discussions = []; lessonContents = []; errors = [:]; knownUntil = nil
        for name in ["school-periods", "school-grades", "school-gradebooks", "school-evaluations", "school-life",
                     "school-timetable", "school-news", "school-menus", "school-discussions", "school-lessons"] {
            JSONStore.remove(name)
        }
    }
}
