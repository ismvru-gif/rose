import SwiftUI

/// Façon d'ajouter un cours depuis l'accueil : la fenêtre « Réviser » s'ouvre directement au bon endroit.
enum StudyStart: String, CaseIterable, Identifiable {
    case pdf, photos, youtube, media, text
    var id: String { rawValue }
    var title: String {
        switch self {
        case .pdf: "PDF"
        case .photos: "Photos du cours"
        case .youtube: "Vidéo YouTube"
        case .media: "Audio ou vidéo"
        case .text: "Coller un texte"
        }
    }
    var icon: String {
        switch self {
        case .pdf: "doc.richtext"
        case .photos: "camera"
        case .youtube: "play.rectangle"
        case .media: "waveform"
        case .text: "doc.on.clipboard"
        }
    }
}

struct StudyTarget: Identifiable, Hashable {
    let id: UUID
    var start: StudyStart?
}

/// Accueil de l'onglet « Réviser » : ajouter un cours, la révision du jour, les évals qui arrivent, les cours prêts.
struct StudyHome: View {
    @Environment(NotebookStore.self) private var store
    @Environment(AppModel.self) private var model
    @Binding var target: StudyTarget?
    @State private var book = ReviewBook.load()

    private var courses: [Note] { store.sortedNotes.filter { $0.study != nil || $0.sources?.isEmpty == false } }
    private var plain: [Note] { store.sortedNotes.filter { $0.study == nil && ($0.sources ?? []).isEmpty && $0.body.count > 80 } }
    private var cards: [ReviewCard] { WidgetBridge.cards(store.notes) }

    private var evals: [Homework] {
        let today = Calendar.current.startOfDay(for: .now)
        var seen = Set<String>()
        return model.homework.filter { model.isEval($0) && !$0.done && $0.due >= today }.sorted { $0.due < $1.due }
            .filter { seen.insert(SubjectText.key($0.subject)).inserted }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            hero
            if !cards.isEmpty { TodayReviewCard(cards: cards, book: book) }
            if !evals.isEmpty { evalRow }
            if !courses.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Tes cours").font(.title3.weight(.bold))
                    ForEach(courses) { note in
                        Button { target = StudyTarget(id: note.id) } label: { CourseRow(note: note) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(note.pinned ? "Désépingler" : "Épingler", systemImage: "pin") { store.update(note.id) { $0.pinned.toggle() } }
                                Button("Supprimer le cours", systemImage: "trash", role: .destructive) { store.delete(note) }
                            }
                    }
                }
            }
            if !plain.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Depuis tes notes").font(.title3.weight(.bold))
                    ForEach(plain.prefix(4)) { note in
                        Button { target = StudyTarget(id: note.id) } label: {
                            HStack {
                                Label(note.displayTitle, systemImage: "note.text").font(.subheadline.weight(.semibold)).lineLimit(1)
                                Spacer()
                                Text("Réviser").font(.caption.weight(.bold)).foregroundStyle(Color.rose)
                            }
                            .glassCard(radius: 18, padding: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .onAppear { book = ReviewBook.load() }
        .onChange(of: Router.shared.reviewing) { _, on in if !on { book = ReviewBook.load() } }
    }

    // MARK: Le studio, en grand

    private var hero: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Donne ton cours à Rose").font(.title.weight(.bold))
                Text("Elle en fait tout ça, en se servant seulement de ton cours :").font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 6) {
                ForEach(StudyKind.allCases) { kind in
                    VStack(spacing: 7) {
                        Image(systemName: kind.icon).font(.title3.weight(.semibold)).foregroundStyle(kind.color)
                            .frame(width: 52, height: 52).background(kind.color.opacity(0.18), in: .rect(cornerRadius: 16))
                        Text(kind.short).font(.caption2.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .combine)
            Menu {
                ForEach(StudyStart.allCases) { start in
                    Button(start.title, systemImage: start.icon) { add(start) }
                }
            } label: {
                Label("Ajouter un cours", systemImage: "plus").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
        }
        .glassCard(tint: .rose, radius: 30, padding: 20)
    }

    private func add(_ start: StudyStart) {
        Haptics.tap()
        target = StudyTarget(id: store.newNote().id, start: start)
    }

    // MARK: Avant tes évals

    private var evalRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Avant tes évals").font(.title3.weight(.bold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(evals.prefix(8)) { eval in
                        let course = store.course(for: eval.subject)
                        Button { target = open(eval, course) } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(countdown(eval.due)).font(.caption.weight(.heavy)).foregroundStyle(Color.onRose)
                                        .padding(.horizontal, 9).padding(.vertical, 4).background(Color.rose, in: .capsule)
                                    Spacer()
                                    Text(Subjects.emoji(eval.subject) ?? "🎯").font(.title3)
                                }
                                Text(Subjects.name(eval.subject)).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Label(course == nil ? "Ajouter le cours" : "Réviser", systemImage: course == nil ? "plus.circle.fill" : "sparkles")
                                    .font(.caption.weight(.bold)).foregroundStyle(Color.rose)
                            }
                            .frame(width: 150, height: 122, alignment: .topLeading)
                            .glassCard(radius: 22, padding: 14)
                            .fixedSize()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollClipDisabled()
        }
    }

    private func open(_ eval: Homework, _ course: Note?) -> StudyTarget {
        StudyTarget(id: (course ?? store.newCourse(eval)).id)
    }

    private func countdown(_ date: Date) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: date)).day ?? 0
        return days <= 0 ? "Aujourd'hui" : days == 1 ? "Demain" : "J-\(days)"
    }
}

extension StudyKind {
    /// Nom court, sous les icônes.
    var short: String {
        switch self {
        case .sheet: "Fiche"
        case .quiz: "Quiz"
        case .cards: "Cartes"
        case .map: "Carte mentale"
        case .audio: "Audio"
        }
    }
}

extension NotebookStore {
    /// Le cours d'une matière, reconnu par son titre (« Maths – chapitre 3 »).
    func course(for subject: String) -> Note? {
        let keys = [SubjectText.key(subject), SubjectText.key(Subjects.name(subject))]
        return sortedNotes.first { note in
            (note.study != nil || note.sources?.isEmpty == false || note.body.count > 80)
                && keys.contains { ReviewBook.matches(SubjectText.key(note.title), $0) }
        }
    }

    func newCourse(_ eval: Homework) -> Note {
        let note = newNote()
        update(note.id) { $0.title = Subjects.name(eval.subject) + " · éval du " + eval.due.fr(.dateTime.day().month(.wide)) }
        return note
    }
}

/// Un cours : ses pièces et ce qui est déjà prêt.
private struct CourseRow: View {
    let note: Note

    private var ready: [StudyKind] {
        StudyKind.allCases.filter { kind in
            switch kind {
            case .sheet: note.study?.sheet?.isEmpty == false
            case .quiz: note.study?.quiz?.isEmpty == false
            case .cards: note.study?.cards?.isEmpty == false
            case .audio: note.study?.dialogue?.isEmpty == false
            case .map: false
            }
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            Text(SubjectText.emoji(for: note.title) ?? "📚").font(.title2)
                .frame(width: 50, height: 50).background(Color.rose.opacity(0.16), in: .rect(cornerRadius: 15))
            VStack(alignment: .leading, spacing: 5) {
                Text(note.displayTitle).font(.headline).lineLimit(1)
                if ready.isEmpty {
                    Text("Choisis un format pour commencer").font(.caption).foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 8) {
                        ForEach(ready) { kind in
                            Label(kind.short, systemImage: kind.icon).labelStyle(.titleAndIcon).font(.caption2.weight(.semibold)).foregroundStyle(kind.color)
                        }
                    }
                    .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if note.pinned { Image(systemName: "pin.fill").font(.caption).foregroundStyle(Color.rose) }
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
        }
        .glassCard(radius: 22, padding: 12)
        .contentShape(.rect)
    }
}

/// « 12 questions à revoir » : l'objectif du jour, et le bouton pour s'y mettre.
struct TodayReviewCard: View {
    let cards: [ReviewCard]
    let book: ReviewBook

    var body: some View {
        let now = Date.now, due = book.due(cards, at: now).count, done = book.answered(on: now), streak = book.streak(on: now)
        Button { Router.shared.reviewing = true } label: {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(Color.rose.opacity(0.2), lineWidth: 6)
                    Circle().trim(from: 0, to: min(1, Double(done) / Double(ReviewBook.dailyGoal)))
                        .stroke(Color.rose, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text("\(done)").font(.headline.monospacedDigit())
                }
                .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 3) {
                    Text(due == 0 ? "Tout est à jour ✨" : "\(due) question\(due > 1 ? "s" : "") à revoir").font(.headline)
                    Text(streak > 1 ? "🔥 \(streak) jours de suite" : done >= ReviewBook.dailyGoal ? "Objectif du jour atteint" : "Objectif : \(ReviewBook.dailyGoal) par jour")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "play.fill").font(.subheadline).foregroundStyle(Color.onRose)
                    .frame(width: 40, height: 40).background(Color.rose, in: .circle)
            }
            .glassCard(radius: 24, padding: 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Dans l'onglet Devoirs, sous la prochaine éval : la révision à portée de doigt.
struct ReviewShortcut: View {
    @Environment(NotebookStore.self) private var store
    let evals: [Homework]
    @State private var target: StudyTarget?

    var body: some View {
        let cards = WidgetBridge.cards(store.notes)
        VStack(spacing: 12) {
            if !cards.isEmpty {
                TodayReviewCard(cards: cards, book: ReviewBook.load())
            } else if let eval = evals.first {
                Button { target = StudyTarget(id: (store.course(for: eval.subject) ?? store.newCourse(eval)).id) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "sparkles").font(.title3.weight(.semibold)).foregroundStyle(Color.rose)
                            .frame(width: 44, height: 44).background(Color.rose.opacity(0.18), in: .rect(cornerRadius: 13))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Réviser : \(Subjects.name(eval.subject))").font(.headline).lineLimit(1)
                            Text("Fiche, quiz et cartes à partir de ton cours").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                    }
                    .glassCard(radius: 22, padding: 12)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(item: $target, onDismiss: store.dropEmptyNotes) { StudyView(noteID: $0.id, start: $0.start) }
    }
}

// MARK: - Révision rapide

/// Les mêmes questions que le widget : une à la fois, « Je savais » ou « À revoir ».
struct QuickReviewView: View {
    @Environment(NotebookStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var book = ReviewBook.load()
    @State private var card: ReviewCard?
    @State private var revealed = false
    @State private var picked: Int?
    @State private var done = 0
    @State private var finished = false

    private var cards: [ReviewCard] { WidgetBridge.cards(store.notes) }

    var body: some View {
        NavigationStack {
            Group {
                if cards.isEmpty {
                    ContentUnavailableView("Aucune question pour l'instant", systemImage: "sparkles.rectangle.stack",
                                           description: Text("Ajoute un cours dans « Réviser », puis crée un quiz ou des cartes mémoire."))
                } else if finished {
                    VStack(spacing: 14) {
                        Text("🌸").font(.system(size: 64))
                        Text("Tout est revu !").font(.title.weight(.bold))
                        Text("Rose te reposera ces questions au bon moment pour que tu t'en souviennes.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button { finished = false; next() } label: { Text("Continuer quand même").padding(.horizontal, 12) }.buttonStyle(.glass)
                    }
                    .padding(30)
                } else if let card { question(card) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoseBackground())
            .navigationTitle("Révision du jour").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("OK") { dismiss() } } }
        }
        .onAppear { if card == nil { resume() } }
    }

    private func question(_ card: ReviewCard) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text(card.course).font(.caption.weight(.semibold)).foregroundStyle(Color.rose).lineLimit(1)
                    Spacer()
                    Text("\(book.answered(on: .now)) sur \(ReviewBook.dailyGoal)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                ProgressView(value: min(1, Double(book.answered(on: .now)) / Double(ReviewBook.dailyGoal))).tint(.rose)
                Text(card.question).font(.title2.weight(.semibold)).fixedSize(horizontal: false, vertical: true).padding(.vertical, 8)

                if let choices = card.choices, let good = card.good {
                    ForEach(Array(choices.enumerated()), id: \.offset) { index, choice in
                        Button { pick(index, good, card) } label: {
                            HStack {
                                Text(choice).multilineTextAlignment(.leading)
                                Spacer()
                                if picked != nil, index == good { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                                else if picked == index { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
                            }
                            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                            .background((picked == nil ? Color.primary : index == good ? .green : picked == index ? .red : .primary).opacity(picked != nil && (index == good || picked == index) ? 0.2 : 0.07), in: .rect(cornerRadius: 18))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain).disabled(picked != nil)
                    }
                    if picked != nil {
                        if let why = card.why, !why.isEmpty {
                            Label(why, systemImage: "lightbulb.fill").font(.subheadline).foregroundStyle(.secondary).padding(.top, 4)
                        }
                        Button { next() } label: { Text("Question suivante").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).controlSize(.large)
                    }
                } else if revealed {
                    Text(card.answer).font(.title3).glassCard(tint: .rose, radius: 24, padding: 20)
                    HStack(spacing: 12) {
                        Button { answer(card, false) } label: { Label("À revoir", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }.buttonStyle(.glass)
                        Button { answer(card, true) } label: { Label("Je savais", systemImage: "checkmark").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent)
                    }
                    .controlSize(.large)
                } else {
                    Button { withAnimation(.snappy) { revealed = true }; Haptics.tap() } label: { Text("Voir la réponse").frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).controlSize(.large)
                }
            }
            .padding(20)
        }
    }

    /// Reprend la question affichée dans le widget, s'il y en a une.
    private func resume() {
        if let current = book.current, current.picked == nil, let shown = cards.first(where: { $0.id == current.id }) {
            card = shown; revealed = current.revealed && shown.choices == nil
        } else { next() }
    }

    private func pick(_ index: Int, _ good: Int, _ card: ReviewCard) {
        withAnimation(.snappy) { picked = index }
        index == good ? Haptics.success() : Haptics.warning()
        record(card, index == good)
    }

    private func answer(_ card: ReviewCard, _ known: Bool) {
        known ? Haptics.success() : Haptics.tap()
        record(card, known)
        next()
    }

    private func record(_ card: ReviewCard, _ known: Bool) {
        book = ReviewBook.load() // le widget a pu répondre entre-temps
        book.answer(card.id, known: known, at: .now)
        book.current = nil
        book.save(); done += 1
        WidgetBridge.changed()
    }

    private func next() {
        let last = card?.id
        if done > 0, book.due(cards.filter { $0.id != last }, at: .now).isEmpty, !finished { finished = true; card = nil; done = 0; return }
        withAnimation(.snappy) {
            card = book.next(cards, evals: WidgetSnapshot.load().evals, at: .now, excluding: last) ?? cards.first
            revealed = false; picked = nil
        }
    }
}
