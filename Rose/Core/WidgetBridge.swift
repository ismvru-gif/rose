import Foundation
import WidgetKit

/// Prépare ce que les widgets affichent. Aucune note scolaire n'y passe.
@MainActor
enum WidgetBridge {
    private static var pending: Task<Void, Never>?
    /// Donné par l'app au lancement : le carnet contient les questions à réviser.
    static weak var notebook: NotebookStore?

    /// Quelque chose a changé : on regroupe les changements pour ne pas redessiner dix fois.
    nonisolated static func changed() {
        Task { @MainActor in
            pending?.cancel()
            pending = Task {
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                write()
            }
        }
    }

    static func write() {
        let model = AppModel.shared, school = SchoolStore.shared
        let cal = Calendar.current, today = cal.startOfDay(for: .now)
        var snapshot = WidgetSnapshot()
        snapshot.look = Appearance.shared.look
        snapshot.connected = model.isLoggedIn

        SchoolColors.learn(school.lessons.map { ($0.subject, $0.color) } + model.homework.map { ($0.subject, $0.colorHex) })
        let accent = snapshot.look.accent
        let end = cal.date(byAdding: .day, value: 15, to: today)!
        snapshot.courses = school.lessons.filter { $0.end > today && $0.start < end && $0.end > $0.start && !$0.exempted }.map {
            .init(id: $0.id, start: $0.start, end: $0.end, subject: Subjects.name($0.subject), emoji: Subjects.emoji($0.subject),
                  color: Subjects.hex($0.subject, $0.color) ?? accent, room: $0.rooms.joined(separator: ", "),
                  canceled: $0.canceled, test: $0.test, status: $0.status)
        }
        snapshot.knownUntil = school.knownUntil

        var seen = Set<String>()
        snapshot.evals = model.homework.filter { model.isEval($0) && !$0.done && $0.due >= today }.sorted { ($0.due, $0.kind == .test ? 0 : 1) < ($1.due, $1.kind == .test ? 0 : 1) }
            // Le même contrôle peut venir des devoirs et de l'emploi du temps : on garde celui qui donne l'heure.
            .sorted { cal.isDate($0.due, inSameDayAs: $1.due) ? ($0.kind == .test && $1.kind != .test) : $0.due < $1.due }
            .filter { seen.insert(SubjectText.key($0.subject) + "|\($0.dayStart.timeIntervalSince1970)").inserted }
            .prefix(20).map {
                .init(id: $0.id, date: $0.due, timed: $0.kind == .test, subject: Subjects.name($0.subject), subjectKey: SubjectText.key($0.subject),
                      emoji: Subjects.emoji($0.subject), color: Subjects.hex($0.subject, $0.colorHex) ?? accent, room: $0.room)
            }

        // Mise à jour en arrière-plan : le carnet n'est pas ouvert, on le lit sur l'iPhone. Illisible (iPhone verrouillé) : on garde les questions d'avant.
        if let notes = notebook?.notes ?? JSONStore.load([Note].self, from: "notes") {
            snapshot.cards = cards(notes)
            var book = ReviewBook.load(); let before = book
            if !notes.isEmpty { book.prune(snapshot.cards) }
            if book != before { book.save() }
        } else {
            snapshot.cards = WidgetSnapshot.load().cards
        }
        RoseShared.save(snapshot, WidgetSnapshot.name)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Les quiz et les cartes déjà préparés deviennent des questions à revoir.
    static func cards(_ notes: [Note]) -> [ReviewCard] {
        var result: [ReviewCard] = []
        for note in notes.sorted(by: { $0.updated > $1.updated }) {
            guard let study = note.study else { continue }
            let title = note.displayTitle
            for item in study.quiz ?? [] {
                let good = item.isShortAnswer ? (item.expected ?? item.explanation) : item.choices.indices.contains(item.answer) ? item.choices[item.answer] : ""
                guard !good.isEmpty else { continue }
                result.append(ReviewCard(id: ReviewCard.identifier(note.id, item.question), course: title, courseID: note.id, question: item.question, answer: good,
                                         choices: item.isShortAnswer ? nil : item.choices, good: item.isShortAnswer ? nil : item.answer, why: item.explanation))
            }
            for card in study.cards ?? [] {
                result.append(ReviewCard(id: ReviewCard.identifier(note.id, card.front), course: title, courseID: note.id, question: card.front, answer: card.back))
            }
        }
        var ids = Set<String>()
        return Array(result.filter { ids.insert($0.id).inserted }.prefix(300))
    }
}
