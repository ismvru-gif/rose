import WidgetKit
import SwiftUI
import AppIntents

// Widgets de Rose. Ils lisent ce que l'app a préparé et ne se connectent jamais à Pronote.
// Aucune note scolaire n'est affichée ici : c'est voulu.

@main
struct RoseWidgets: WidgetBundle {
    var body: some Widget {
        TimetableWidget()
        ReviewWidget()
        EvalsWidget()
        ChoiceWidget()
    }
}

enum Panel: String { case timetable, review, evals }

struct RoseEntry: TimelineEntry {
    var date: Date
    var panel: Panel
    var snapshot: WidgetSnapshot
    var book: ReviewBook

    var look: SharedLook { snapshot.look }
}

/// Les moments où l'affichage doit changer.
enum Moments {
    static func entries(_ panel: (Date, WidgetSnapshot, ReviewBook) -> Panel, preview: Bool) -> [RoseEntry] {
        var snapshot = WidgetSnapshot.load()
        let now = Date.now
        if preview, snapshot.courses.isEmpty || snapshot.cards.isEmpty || snapshot.evals.isEmpty { snapshot = .sample(like: snapshot, at: now) }
        let book = ReviewBook.load(), cal = Calendar.current
        if preview { return [RoseEntry(date: now, panel: panel(now, snapshot, book), snapshot: snapshot, book: book)] }
        var dates: Set<Date> = [now]
        // Début et fin de chaque cours, et une heure avant (le compte à rebours démarre).
        for course in snapshot.courses where !course.canceled && course.start < now.addingTimeInterval(36 * 3_600) {
            dates.formUnion([course.start.addingTimeInterval(-3_600), course.start, course.end])
        }
        for n in 1...3 { dates.insert(cal.startOfDay(for: cal.date(byAdding: .day, value: n, to: now)!)) }
        // Toutes les quatre heures, une autre question si on n'a pas touché à la première.
        for n in 1...6 { dates.insert(now.addingTimeInterval(Double(n) * 4 * 3_600)) }
        return dates.filter { $0 >= now }.sorted().prefix(60).map { RoseEntry(date: $0, panel: panel($0, snapshot, book), snapshot: snapshot, book: book) }
    }
}

struct FixedProvider: TimelineProvider {
    let panel: Panel
    func placeholder(in context: Context) -> RoseEntry { RoseEntry(date: .now, panel: panel, snapshot: .sample(like: .load(), at: .now), book: ReviewBook()) }
    func getSnapshot(in context: Context, completion: @escaping (RoseEntry) -> Void) {
        completion(Moments.entries({ _, _, _ in panel }, preview: context.isPreview)[0])
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<RoseEntry>) -> Void) {
        completion(Timeline(entries: Moments.entries({ _, _, _ in panel }, preview: false), policy: .atEnd))
    }
}

// MARK: - Les trois widgets

struct TimetableWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "edt", provider: FixedProvider(panel: .timetable)) { PanelView(entry: $0) }
            .configurationDisplayName("Emploi du temps")
            .description("Ton cours en ce moment, la salle, et ce qui vient après.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

struct ReviewWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "reviser", provider: FixedProvider(panel: .review)) { PanelView(entry: $0) }
            .configurationDisplayName("À réviser")
            .description("Une question tirée de tes cours. Tu réponds sans ouvrir l'app.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular])
    }
}

struct EvalsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "evals", provider: FixedProvider(panel: .evals)) { PanelView(entry: $0) }
            .configurationDisplayName("Rappels d'évals")
            .description("Les évals qui arrivent, avec le nombre de jours qu'il te reste.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

// MARK: - Le widget « au choix »

enum PanelChoice: String, AppEnum {
    case auto, timetable, review, evals
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Contenu"
    static let caseDisplayRepresentations: [PanelChoice: DisplayRepresentation] = [
        .auto: DisplayRepresentation(title: "Automatique", subtitle: "Les cours la journée, les révisions le soir"),
        .timetable: "Emploi du temps",
        .review: "Questions à réviser",
        .evals: "Rappels d'évals",
    ]

    func panel(_ date: Date, _ snapshot: WidgetSnapshot, _ book: ReviewBook) -> Panel {
        switch self {
        case .timetable: return .timetable
        case .review: return .review
        case .evals: return .evals
        case .auto:
            // Journée de cours, ou cours qui commencent dans moins de deux heures : l'emploi du temps.
            if let day = snapshot.day(at: date) {
                if day.current(date) != nil { return .timetable }
                if let next = day.next(date), next.start.timeIntervalSince(date) < 2 * 3_600 { return .timetable }
            }
            if !book.due(snapshot.cards, at: date).isEmpty { return .review }
            return snapshot.upcomingEvals(at: date).isEmpty ? .timetable : .evals
        }
    }
}

struct ChoiceIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choisir le contenu"
    static let description = IntentDescription("Ce que le widget affiche.")
    @Parameter(title: "Afficher", default: .auto) var content: PanelChoice
}

struct ChoiceProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> RoseEntry { RoseEntry(date: .now, panel: .timetable, snapshot: .sample(like: .load(), at: .now), book: ReviewBook()) }
    func snapshot(for configuration: ChoiceIntent, in context: Context) async -> RoseEntry {
        Moments.entries(configuration.content.panel, preview: context.isPreview)[0]
    }
    func timeline(for configuration: ChoiceIntent, in context: Context) async -> Timeline<RoseEntry> {
        Timeline(entries: Moments.entries(configuration.content.panel, preview: false), policy: .atEnd)
    }
}

struct ChoiceWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "choix", intent: ChoiceIntent.self, provider: ChoiceProvider()) { PanelView(entry: $0) }
            .configurationDisplayName("Rose, au choix")
            .description("Reste appuyé dessus pour choisir : cours, révisions, évals, ou tout seul selon l'heure.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Exemple pour la galerie de widgets

extension WidgetSnapshot {
    static func sample(like real: WidgetSnapshot, at now: Date) -> WidgetSnapshot {
        var s = WidgetSnapshot()
        s.look = real.look; s.connected = true
        let cal = Calendar.current
        func course(_ n: Int, _ from: Double, _ to: Double, _ subject: String, _ emoji: String, _ color: String, _ room: String, test: Bool = false) -> Course {
            Course(id: "ex\(n)", start: now.addingTimeInterval(from * 60), end: now.addingTimeInterval(to * 60), subject: subject, emoji: emoji, color: color, room: room, canceled: false, test: test)
        }
        s.courses = [course(1, -20, 35, "Mathématiques", "📐", "#007FDA", "B204"), course(2, 45, 100, "Histoire-Géo", "🌍", "#DD6B00", "A112"),
                     course(3, 105, 160, "Anglais LV1", "🇬🇧", "#C50066", "C08", test: true), course(4, 220, 275, "SVT", "🌱", "#37BB12", "Labo 2")]
            .filter { cal.isDate($0.start, inSameDayAs: now) }
        s.knownUntil = now.addingTimeInterval(10 * 86_400)
        s.evals = [(2, "Anglais LV1", "🇬🇧", "#C50066"), (5, "Mathématiques", "📐", "#007FDA"), (9, "Histoire-Géo", "🌍", "#DD6B00"), (12, "SVT", "🌱", "#37BB12")].map {
            Eval(id: $0.1, date: cal.date(byAdding: .day, value: $0.0, to: cal.startOfDay(for: now))!, timed: false, subject: $0.1, subjectKey: SubjectText.key($0.1), emoji: $0.2, color: $0.3)
        }
        s.cards = [ReviewCard(id: "ex", course: "SVT · La cellule", courseID: UUID(), question: "Quel organite produit l'énergie de la cellule ?", answer: "La mitochondrie",
                              choices: ["Le noyau", "La mitochondrie", "La membrane", "Le cytoplasme"], good: 1, why: "Elle transforme le glucose en énergie utilisable.")]
        return s
    }
}
