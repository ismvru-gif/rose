import Foundation

// Ce que l'app prépare pour les widgets. Les widgets ne se connectent jamais à Pronote :
// ils lisent ce fichier, donc ils ne peuvent pas te déconnecter. Aucune note scolaire n'y est écrite.

struct WidgetSnapshot: Codable, Hashable {
    struct Course: Codable, Hashable, Identifiable {
        var id: String
        var start: Date
        var end: Date
        var subject: String
        var emoji: String?
        var color: String
        var room: String
        var canceled: Bool
        var test: Bool
        var status: String?
    }

    struct Eval: Codable, Hashable, Identifiable {
        var id: String
        var date: Date
        /// Heure connue (contrôle placé dans l'emploi du temps) ou seulement le jour.
        var timed: Bool
        var subject: String
        var subjectKey: String
        var emoji: String?
        var color: String
        var room: String?
    }

    var courses: [Course] = []
    var evals: [Eval] = []
    var cards: [ReviewCard] = []
    var look = SharedLook()
    var connected = false
    /// Emploi du temps connu jusqu'à cette date : au-delà, on ne dit pas « pas cours », on dit d'ouvrir Rose.
    var knownUntil: Date?
    var updated = Date.now

    /// Une journée de cours, celle à montrer à ce moment-là.
    struct Day: Hashable {
        var date: Date
        var courses: [Course]
        /// Le cours en cours, s'il y en a un.
        func current(_ now: Date) -> Course? { courses.first { !$0.canceled && $0.start <= now && now < $0.end } }
        func next(_ now: Date) -> Course? { courses.first { !$0.canceled && $0.start > now } }
        /// Les cours pas encore finis (les annulés compris : c'est une bonne nouvelle à montrer).
        func remaining(_ now: Date) -> [Course] { courses.filter { $0.end > now } }
    }

    /// Aujourd'hui tant qu'il reste un cours, sinon le prochain jour où il y en a.
    func day(at now: Date) -> Day? {
        guard let first = courses.filter({ !$0.canceled && $0.end > now }).min(by: { $0.start < $1.start }) else { return nil }
        let cal = Calendar.current
        return Day(date: cal.startOfDay(for: first.start), courses: courses.filter { cal.isDate($0.start, inSameDayAs: first.start) }.sorted { ($0.start, $0.end) < ($1.start, $1.end) })
    }

    func upcomingEvals(at now: Date) -> [Eval] {
        let today = Calendar.current.startOfDay(for: now)
        // Un contrôle dont l'heure est passée disparaît ; sans heure, il reste jusqu'au soir.
        return evals.filter { $0.timed ? $0.date.addingTimeInterval(3_600) > now : $0.date >= today }
    }

    static let name = "widgets"
    static func load() -> WidgetSnapshot { RoseShared.load(WidgetSnapshot.self, name) ?? WidgetSnapshot() }
}

/// Une question à revoir, tirée des quiz et des cartes préparés dans « Réviser ».
struct ReviewCard: Codable, Hashable, Identifiable {
    var id: String
    var course: String
    var courseID: UUID
    var question: String
    var answer: String
    /// Quiz : les réponses proposées et la bonne.
    var choices: [String]?
    var good: Int?
    var why: String?

    /// « Laquelle de ces propositions… » ne veut rien dire sans les réponses proposées.
    var needsChoices: Bool {
        guard choices != nil else { return false }
        let text = question.lowercased()
        return ["parmi", "laquelle de ces", "lequel de ces", "lesquel", "suivant", "ci-dessous", "proposition", "affirmation"].contains { text.contains($0) }
    }

    /// Identifiant stable d'un lancement à l'autre (le même cours donne la même carte).
    static func identifier(_ course: UUID, _ question: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in (course.uuidString + "|" + question).utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
        return String(hash, radix: 36)
    }
}

/// Mémoire des révisions : une question sue revient de plus en plus tard, une question ratée revient vite.
struct ReviewBook: Codable, Hashable {
    struct State: Codable, Hashable { var box: Int; var due: Date; var last: Date }

    /// Question affichée en ce moment dans le widget.
    struct Current: Codable, Hashable {
        var id: String
        var revealed = false
        var picked: Int?
        var since: Date
    }

    var states: [String: State] = [:]
    var current: Current?
    /// Réponses par jour (« 2026-12-26 » → 8), pour l'objectif du jour.
    var days: [String: Int] = [:]

    static let name = "revisions"
    static let dailyGoal = 10
    /// Jours avant de revoir une question sue 1, 2, 3… fois de suite.
    static let gaps = [0, 1, 3, 7, 16, 35]

    static func load() -> ReviewBook { RoseShared.load(ReviewBook.self, name) ?? ReviewBook() }
    func save() { RoseShared.save(self, Self.name) }

    static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func answered(on date: Date) -> Int { days[Self.dayKey(date)] ?? 0 }

    /// Jours de suite avec au moins une question (aujourd'hui compte s'il est commencé).
    func streak(on date: Date) -> Int {
        let cal = Calendar.current
        var day = answered(on: date) > 0 ? date : cal.date(byAdding: .day, value: -1, to: date)!
        var count = 0
        while answered(on: day) > 0 { count += 1; day = cal.date(byAdding: .day, value: -1, to: day)! }
        return count
    }

    /// Questions à revoir maintenant : jamais vues ou arrivées à leur date.
    func due(_ cards: [ReviewCard], at now: Date) -> [ReviewCard] {
        cards.filter { (states[$0.id]?.due ?? .distantPast) <= now }
    }

    /// La prochaine question. Les cours des prochaines évals passent devant, puis les questions ratées, puis les nouvelles.
    func next(_ cards: [ReviewCard], evals: [WidgetSnapshot.Eval], at now: Date, excluding: String? = nil) -> ReviewCard? {
        let cal = Calendar.current
        let soon = evals.filter { $0.date >= cal.startOfDay(for: now) && $0.date < now.addingTimeInterval(14 * 86_400) }
        func urgency(_ card: ReviewCard) -> Double {
            let title = " " + SubjectText.key(card.course) + " "
            let days = soon.filter { Self.matches(title, $0.subjectKey) }.map { max(0, $0.date.timeIntervalSince(now) / 86_400) }.min()
            return days.map { 20 - $0 } ?? 0
        }
        let pool = cards.filter { $0.id != excluding }
        let ready = due(pool, at: now)
        func score(_ card: ReviewCard) -> Double {
            let state = states[card.id]
            let failed = state.map { $0.box == 0 ? 5.0 : 2.0 } ?? 3
            // Un petit hasard, fixe pendant quatre heures : on ne révise pas toujours dans l'ordre du cours.
            let turn = cal.component(.day, from: now) * 6 + cal.component(.hour, from: now) / 4
            let shuffle = Double(card.id.unicodeScalars.reduce(turn) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }) / 0xFFFF
            return urgency(card) + failed + shuffle * 2
        }
        if let best = ready.max(by: { score($0) < score($1) }) { return best }
        // Tout est à jour : la question qui reviendra le plus tôt.
        return pool.min { (states[$0.id]?.due ?? .distantPast) < (states[$1.id]?.due ?? .distantPast) }
    }

    /// « Maths – chapitre 3 » correspond à la matière « mathematiques » : un mot commence comme l'autre.
    static func matches(_ courseKey: String, _ subjectKey: String) -> Bool {
        // « maths » → « math », début de « mathematique » ; « hg » et « pc » s'écrivent partout.
        func words(_ key: String) -> [String] {
            key.split(separator: " ").map { word in
                switch word {
                case "hg": "histoire"
                case "pc": "physique"
                default: word.count > 3 && word.hasSuffix("s") ? String(word.dropLast()) : String(word)
                }
            }.filter { $0.count >= 3 }
        }
        let subject = words(subjectKey)
        for word in words(courseKey) {
            if subject.contains(where: { $0.hasPrefix(word) || word.hasPrefix($0) }) { return true }
        }
        return false
    }

    /// La question à montrer : celle en cours, sinon la suivante.
    func shown(_ cards: [ReviewCard], evals: [WidgetSnapshot.Eval], at now: Date, withoutChoices: Bool = false) -> (card: ReviewCard, state: Current)? {
        let pool = withoutChoices ? cards.filter { !$0.needsChoices } : cards
        if let current, now.timeIntervalSince(current.since) < 4 * 3_600, let card = pool.first(where: { $0.id == current.id }) { return (card, current) }
        guard let card = next(pool, evals: evals, at: now) else { return nil }
        return (card, Current(id: card.id, since: now))
    }

    mutating func answer(_ id: String, known: Bool, at now: Date) {
        let box = known ? min((states[id]?.box ?? 0) + 1, Self.gaps.count - 1) : 0
        let due = known ? Calendar.current.startOfDay(for: now.addingTimeInterval(Double(Self.gaps[box]) * 86_400))
                        : now.addingTimeInterval(10 * 60)
        states[id] = State(box: box, due: due, last: now)
        days[Self.dayKey(now), default: 0] += 1
        if days.count > 60 { days = days.filter { $0.key >= Self.dayKey(now.addingTimeInterval(-60 * 86_400)) } }
    }

    /// Oublie les questions des cours supprimés.
    mutating func prune(_ cards: [ReviewCard]) {
        let ids = Set(cards.map(\.id))
        states = states.filter { ids.contains($0.key) }
        if let current, !ids.contains(current.id) { self.current = nil }
    }
}

/// Adresses ouvertes par les widgets.
enum RoseLink {
    static let timetable = URL(string: "rose://edt")!
    static let review = URL(string: "rose://reviser")!
    static let evals = URL(string: "rose://evals")!
    static func eval(_ id: String) -> URL {
        URL(string: "rose://eval?id=" + (id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""))!
    }
}
