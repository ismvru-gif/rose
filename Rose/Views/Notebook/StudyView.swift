import SwiftUI

/// « Réviser » : à partir d'une note de cours, fiche, quiz, cartes mémoire, carte mentale et résumé audio.
struct StudyView: View {
    @Environment(NotebookStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let noteID: UUID

    @State private var working: StudyKind?
    @State private var failure: String?
    @State private var open: StudyKind?
    @State private var newMap: UUID?
    @State private var task: Task<Void, Never>?

    private var note: Note? { store.notes.first { $0.id == noteID } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let reason = StudyCoach.unavailableReason {
                        message(reason, icon: "apple.intelligence")
                    } else if let note, StudyCoach.lesson(note).count < StudyCoach.minimumLength {
                        message("Écris ou colle d'abord ton cours dans la note (quelques phrases au moins).", icon: "square.and.pencil")
                    } else if note != nil {
                        Text("Rose prépare tes révisions avec Apple Intelligence, directement sur ton iPhone. Vérifie toujours avec ton cours.")
                            .font(.footnote).foregroundStyle(.secondary)
                        ForEach(StudyKind.allCases) { kind in row(kind) }
                        if let failure {
                            Label(failure, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)
                        }
                    }
                }
                .padding()
            }
            .background(RoseBackground())
            .navigationTitle("Réviser")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("OK") { dismiss() } } }
            .navigationDestination(item: $open) { kind in
                switch kind {
                case .sheet: SheetView(points: note?.study?.sheet ?? [])
                case .quiz: QuizView(items: note?.study?.quiz ?? [])
                case .cards: CardsView(cards: note?.study?.cards ?? [])
                case .audio: AudioView(lines: note?.study?.dialogue ?? [])
                case .map: if let newMap { MindMapView(id: newMap) }
                }
            }
        }
        .onDisappear { task?.cancel() }
    }

    private func ready(_ kind: StudyKind) -> Bool {
        guard let study = note?.study else { return false }
        switch kind {
        case .sheet: return study.sheet?.isEmpty == false
        case .quiz: return study.quiz?.isEmpty == false
        case .cards: return study.cards?.isEmpty == false
        case .audio: return study.dialogue?.isEmpty == false
        case .map: return false
        }
    }

    private func row(_ kind: StudyKind) -> some View {
        HStack(spacing: 14) {
            Image(systemName: kind.icon).font(.title3).foregroundStyle(Color.rose).frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.title).font(.headline)
                Text(kind.detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if working == kind {
                ProgressView()
            } else if ready(kind) {
                Button("Ouvrir") { open = kind }.buttonStyle(.glassProminent).tint(.rose)
                Menu {
                    Button("Refaire", systemImage: "arrow.clockwise") { make(kind) }
                } label: { Image(systemName: "ellipsis").padding(6) }
            } else {
                Button("Créer") { make(kind) }.buttonStyle(.glass).disabled(working != nil)
            }
        }
        .glassCard(radius: 22, padding: 14)
    }

    private func make(_ kind: StudyKind) {
        guard let note, working == nil else { return }
        Haptics.tap()
        let lesson = StudyCoach.lesson(note)
        failure = nil; working = kind
        task = Task {
            do {
                switch kind {
                case .sheet:
                    let points = try await StudyCoach.sheet(lesson)
                    store.update(noteID) { $0.study = with($0.study) { $0.sheet = points } }
                case .quiz:
                    let items = try await StudyCoach.quiz(lesson)
                    store.update(noteID) { $0.study = with($0.study) { $0.quiz = items } }
                case .cards:
                    let cards = try await StudyCoach.cards(lesson)
                    store.update(noteID) { $0.study = with($0.study) { $0.cards = cards } }
                case .audio:
                    let lines = try await StudyCoach.dialogue(lesson)
                    store.update(noteID) { $0.study = with($0.study) { $0.dialogue = lines } }
                case .map:
                    let map = try await StudyCoach.map(lesson)
                    store.maps.insert(map, at: 0)
                    newMap = map.id
                }
                guard !Task.isCancelled else { return }
                working = nil
                open = kind
            } catch {
                guard !Task.isCancelled else { return }
                working = nil
                failure = error.localizedDescription
            }
        }
    }

    private func with(_ study: StudySet?, _ change: (inout StudySet) -> Void) -> StudySet {
        var copy = study ?? StudySet(); change(&copy); return copy
    }

    private func message(_ text: String, icon: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 36)).foregroundStyle(Color.rose)
            Text(text).font(.subheadline).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40)
    }
}

// MARK: - Fiche

private struct SheetView: View {
    let points: [SheetPoint]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(points) { point in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(point.title).font(.headline).foregroundStyle(Color.rose)
                        Text(point.text).font(.body)
                    }
                    .glassCard(radius: 20, padding: 14)
                }
                caution
            }.padding()
        }
        .background(RoseBackground())
        .navigationTitle("Fiche de révision")
    }
}

private var caution: some View {
    Text("Préparé par Apple Intelligence à partir de ta note. Vérifie avec ton cours.")
        .font(.caption2).foregroundStyle(.tertiary).frame(maxWidth: .infinity)
}

// MARK: - Quiz

private struct QuizView: View {
    let items: [QuizItem]
    @State private var index = 0
    @State private var picked: Int?
    @State private var score = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if index < items.count {
                let item = items[index]
                ProgressView(value: Double(index), total: Double(items.count)).tint(.rose)
                Text("Question \(index + 1) sur \(items.count)").font(.caption).foregroundStyle(.secondary)
                Text(item.question).font(.title3.weight(.semibold))
                ForEach(Array(item.choices.enumerated()), id: \.offset) { choice, text in
                    Button {
                        guard picked == nil else { return }
                        picked = choice
                        if choice == item.answer { score += 1; Haptics.success() } else { Haptics.warning() }
                    } label: {
                        HStack {
                            Text(text).multilineTextAlignment(.leading)
                            Spacer()
                            if let picked, choice == item.answer { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                            else if picked == choice { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(tint(choice, item).map { Glass.regular.tint($0.opacity(0.3)) } ?? Glass.regular, in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
                if picked != nil {
                    if !item.explanation.isEmpty { Text(item.explanation).font(.footnote).foregroundStyle(.secondary) }
                    Button(index + 1 < items.count ? "Question suivante" : "Voir mon score") { picked = nil; index += 1 }
                        .buttonStyle(.glassProminent).tint(.rose).frame(maxWidth: .infinity)
                }
                Spacer()
            } else {
                Spacer()
                VStack(spacing: 12) {
                    Text("\(score) / \(items.count)").font(.system(size: 56, weight: .bold, design: .rounded)).foregroundStyle(Color.rose)
                    Text(score == items.count ? "Parfait !" : score * 2 >= items.count ? "Bien joué, encore un petit effort." : "Relis ta fiche et réessaie.")
                        .foregroundStyle(.secondary)
                    Button("Recommencer") { index = 0; score = 0; picked = nil }.buttonStyle(.glassProminent).tint(.rose)
                }.frame(maxWidth: .infinity)
                Spacer()
                caution
            }
        }
        .padding()
        .background(RoseBackground())
        .navigationTitle("Quiz")
    }

    private func tint(_ choice: Int, _ item: QuizItem) -> Color? {
        guard let picked else { return nil }
        if choice == item.answer { return .green }
        return choice == picked ? .red : nil
    }
}

// MARK: - Cartes mémoire

private struct CardsView: View {
    let cards: [Flashcard]
    @State private var index = 0
    @State private var flipped = false
    @State private var known = 0

    var body: some View {
        VStack(spacing: 20) {
            if index < cards.count {
                Text("Carte \(index + 1) sur \(cards.count)").font(.caption).foregroundStyle(.secondary)
                ZStack {
                    face(cards[index].front, label: "Recto").opacity(flipped ? 0 : 1)
                    face(cards[index].back, label: "Verso").opacity(flipped ? 1 : 0)
                        .rotation3DEffect(.degrees(180), axis: (0, 1, 0))
                }
                .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (0, 1, 0))
                .onTapGesture { withAnimation(.spring(duration: 0.45)) { flipped.toggle() }; Haptics.tap() }
                Text("Touche la carte pour la retourner").font(.caption2).foregroundStyle(.tertiary)
                HStack(spacing: 12) {
                    Button("À revoir") { next(knew: false) }.buttonStyle(.glass).frame(maxWidth: .infinity)
                    Button("Je sais") { next(knew: true) }.buttonStyle(.glassProminent).tint(.rose).frame(maxWidth: .infinity)
                }
            } else {
                Spacer()
                Text("\(known) / \(cards.count)").font(.system(size: 56, weight: .bold, design: .rounded)).foregroundStyle(Color.rose)
                Text("cartes sues").foregroundStyle(.secondary)
                Button("Recommencer") { index = 0; known = 0; flipped = false }.buttonStyle(.glassProminent).tint(.rose)
                Spacer()
                caution
            }
        }
        .padding()
        .background(RoseBackground())
        .navigationTitle("Cartes mémoire")
    }

    private func face(_ text: String, label: String) -> some View {
        VStack(spacing: 10) {
            Text(label.uppercased()).font(.caption2.weight(.heavy)).tracking(1).foregroundStyle(Color.rose)
            Text(text).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
        }
        .padding(24).frame(maxWidth: .infinity, minHeight: 260)
        .glassEffect(.regular.tint(Color.rose.opacity(0.12)), in: .rect(cornerRadius: 28))
    }

    private func next(knew: Bool) {
        if knew { known += 1 }
        flipped = false; index += 1
    }
}

// MARK: - Résumé audio

private struct AudioView: View {
    let lines: [VoiceLine]
    @State private var voice = StudyVoice()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Button { voice.playing ? voice.stop() : voice.play(lines) } label: {
                    Label(voice.playing ? "Arrêter" : "Écouter", systemImage: voice.playing ? "stop.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent).tint(.rose).controlSize(.large)
                ForEach(lines) { line in
                    HStack(alignment: .top, spacing: 10) {
                        Text(line.speaker == 0 ? "Voix 1" : "Voix 2").font(.caption.weight(.bold))
                            .foregroundStyle(line.speaker == 0 ? Color.rose : .secondary).frame(width: 52, alignment: .leading)
                        Text(line.text).foregroundStyle(voice.current == nil || voice.current == line.id ? .primary : .secondary)
                    }
                }
                caution
            }.padding()
        }
        .background(RoseBackground())
        .navigationTitle("Résumé audio")
        .onDisappear { voice.stop() }
    }
}
