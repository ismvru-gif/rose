import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

extension StudyKind {
    /// Couleur de chaque format, comme les tuiles du Studio de NotebookLM.
    private var rgb: RGB {
        switch self {
        case .sheet: RGB(1.0, 0.74, 0.38)
        case .quiz: RGB(0.36, 0.85, 0.76)
        case .cards: RGB(0.68, 0.58, 1.0)
        case .map: Appearance.shared.look.accentRGB
        case .audio: RGB(0.42, 0.66, 1.0)
        }
    }
    /// Pour les textes et les icônes : lisible en thème clair comme en thème sombre.
    var color: Color { .adaptive(rgb) }
    /// Pour les grandes surfaces, avec du texte noir dessus.
    var fill: Color { rgb.color }
}

/// « Réviser » : sources, puis le Studio (fiche, quiz, cartes, carte mentale, résumé audio), puis tes révisions.
struct StudyView: View {
    /// Ce qui part en ligne, dit simplement (et la règle d'usage demandée par Cloudflare).
    static var aiNotice: String {
        CloudStudy.isOn
            ? "Avec Internet, ton cours est envoyé à une IA en ligne (Cloudflare), qui ne garde rien ; sans Internet, Apple Intelligence le prépare sur ton iPhone. N'y mets pas d'informations personnelles et vérifie avec ton cours."
            : "Préparé par Apple Intelligence sur ton iPhone : vérifie avec ton cours."
    }
    @Environment(NotebookStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let noteID: UUID
    /// Ouvre tout de suite le bon choix (PDF, photos…) quand on vient de l'accueil « Réviser ».
    var start: StudyStart? = nil
    @State private var started = false

    @State private var working: StudyKind?
    @State private var failure: String?
    @State private var open: StudyKind?
    @State private var newMap: UUID?
    @State private var task: Task<Void, Never>?
    @State private var customizing: StudyKind?
    @State private var askingConsent: StudyKind?
    @State private var options: [StudyKind: StudyOptions] = [:]
    // Pièces
    @State private var importing: [UTType]?
    @State private var photos: [PhotosPickerItem] = []
    @State private var pickingPhotos = false
    @State private var video: PhotosPickerItem?
    @State private var pickingVideo = false
    @State private var addingYouTube = false
    @State private var addingText = false
    @State private var reading: String?
    @State private var readTask: Task<Void, Never>?

    private var note: Note? { store.notes.first { $0.id == noteID } }
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let reason = StudyCoach.unavailableReason {
                        message(reason, icon: "apple.intelligence")
                    } else if let note {
                        TextField("Nom du cours", text: Binding(get: { note.title }, set: { v in store.update(noteID) { $0.title = v } }))
                            .font(.title2.weight(.bold)).submitLabel(.done).padding(.top, 6)
                        sourcesSection(note)
                        if let failure {
                            Label(failure, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote).foregroundStyle(.orange)
                                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                                .background(.orange.opacity(0.12), in: .rect(cornerRadius: 14))
                        }
                        studio(note)
                        made(note)
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 30)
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
            .sheet(item: $customizing) { kind in
                if let note {
                    CustomizeSheet(kind: kind, parts: StudyCoach.parts(note), options: options[kind] ?? StudyOptions()) { chosen in
                        options[kind] = chosen
                        if CloudStudy.needsConsent { askingConsent = kind } else { make(kind) }
                    }
                    .presentationDetents([.large])
                }
            }
        }
        .onDisappear { task?.cancel(); readTask?.cancel() }
        .task {
            guard !started, let start else { return }
            started = true
            // La fenêtre finit de s'ouvrir avant d'en montrer une autre.
            try? await Task.sleep(for: .milliseconds(450))
            begin(start)
        }
        .alert("Utiliser l'IA en ligne ?", isPresented: Binding(get: { askingConsent != nil }, set: { if !$0 { askingConsent = nil } }), presenting: askingConsent) { kind in
            Button("Autoriser") { CloudStudy.answer(true); make(kind) }
            Button("Rester sur l'iPhone") { CloudStudy.answer(false); make(kind) }
        } message: { _ in
            Text("Pour des quiz et des fiches plus complets, Rose peut envoyer le texte de ton cours à une IA en ligne (Cloudflare), qui ne garde rien. Sinon, Apple Intelligence prépare tout sur ton iPhone. Tu peux changer d'avis dans les Réglages.")
        }
        .fileImporter(isPresented: Binding(get: { importing != nil }, set: { if !$0 { importing = nil } }),
                      allowedContentTypes: importing ?? [.pdf], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first { addFile(url) }
        }
        .photosPicker(isPresented: $pickingPhotos, selection: $photos, maxSelectionCount: 10, matching: .images)
        .onChange(of: photos) { _, items in if !items.isEmpty { addPhotos(items); photos = [] } }
        .photosPicker(isPresented: $pickingVideo, selection: $video, matching: .videos)
        .onChange(of: video) { _, item in if let item { addVideo(item); video = nil } }
        .sheet(isPresented: $addingYouTube) { YouTubeSourceSheet { add($0) } }
        .sheet(isPresented: $addingText) { TextSourceSheet { add($0) } }
    }

    private func begin(_ start: StudyStart) {
        switch start {
        case .pdf: importing = [.pdf]
        case .photos: pickingPhotos = true
        case .youtube: addingYouTube = true
        case .media: importing = [.audio, .movie]
        case .text: addingText = true
        }
    }

    // MARK: Sources

    private func sourcesSection(_ note: Note) -> some View {
        let enough = StudyCoach.lesson(note).count >= StudyCoach.minimumLength
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionTitle("Sources")
                Spacer()
                if reading == nil {
                    Menu {
                        Button("PDF", systemImage: "doc.richtext") { importing = [.pdf] }
                        Button("Photos", systemImage: "photo.on.rectangle") { pickingPhotos = true }
                        Button("Vidéo de la galerie", systemImage: "film") { pickingVideo = true }
                        Button("Fichier audio ou vidéo", systemImage: "waveform") { importing = [.audio, .movie] }
                        Button("Vidéo YouTube", systemImage: "play.rectangle") { addingYouTube = true }
                        Button("Coller un texte", systemImage: "doc.on.clipboard") { addingText = true }
                    } label: {
                        Label("Ajouter", systemImage: "plus").font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .foregroundStyle(enough ? Color.primary : Color.onRose)
                            .background(enough ? Color.primary.opacity(0.1) : Color.rose, in: .capsule)
                    }
                    .tint(.primary)
                }
            }
            VStack(spacing: 0) {
                let parts = StudyCoach.parts(note)
                if parts.isEmpty && reading == nil {
                    Text("Écris ton cours dans la note, ou ajoute un PDF, des photos, un audio ou une vidéo : Rose les lit sur ton iPhone.")
                        .font(.subheadline).foregroundStyle(.secondary).padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                    if index > 0 { Divider().overlay(Color.primary.opacity(0.06)).padding(.leading, 58) }
                    HStack(spacing: 12) {
                        Image(systemName: part.icon).font(.body).foregroundStyle(Color.rose)
                            .frame(width: 34, height: 34).background(Color.rose.opacity(0.14), in: .rect(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(part.name).font(.subheadline.weight(.medium)).lineLimit(1)
                            Text(part.id == note.id ? "Ta note" : "\(part.text.count.formatted()) caractères")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if part.id != note.id {
                            Button { remove(part.id) } label: { Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary).padding(8) }
                                .buttonStyle(.plain).accessibilityLabel("Retirer \(part.name)")
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                }
                if let reading {
                    HStack(spacing: 10) {
                        ProgressView().tint(.rose)
                        Text(reading).font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                        Button("Annuler") { readTask?.cancel(); readTask = nil; self.reading = nil }.font(.footnote)
                    }
                    .padding(14)
                }
            }
            .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 18))
        }
    }

    // MARK: Studio

    private func studio(_ note: Note) -> some View {
        let enough = StudyCoach.lesson(note).count >= StudyCoach.minimumLength
        return VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Studio")
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(StudyKind.allCases) { kind in tile(kind, enabled: enough) }
            }
            Text(enough ? "Touche un format pour choisir ses réglages (nombre, difficulté, langue…), puis Générer. " + StudyView.aiNotice
                        : "Ajoute un peu plus de cours (quelques phrases au moins) pour créer tes révisions.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func tile(_ kind: StudyKind, enabled: Bool) -> some View {
        Button { customizing = kind } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: kind.icon).font(.title3.weight(.semibold)).foregroundStyle(kind.color)
                    Spacer()
                    if working == kind { ProgressView().tint(kind.color) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.8)
                    Text(working == kind ? "Préparation…" : kind.detail).font(.caption).foregroundStyle(.primary.opacity(0.55))
                }
            }
            .padding(14).frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .background(kind.color.opacity(0.16), in: .rect(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(kind.color.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Choisis les réglages, puis Générer")
        .disabled(!enabled || working != nil)
        .opacity(enabled ? 1 : 0.45)
    }

    // MARK: Tes révisions

    @ViewBuilder private func made(_ note: Note) -> some View {
        let ready = StudyKind.allCases.filter { self.ready($0) }
        if !ready.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("Tes révisions")
                VStack(spacing: 0) {
                    ForEach(Array(ready.enumerated()), id: \.element) { index, kind in
                        if index > 0 { Divider().overlay(Color.primary.opacity(0.06)).padding(.leading, 62) }
                        HStack(spacing: 12) {
                            Button { open = kind } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: kind.icon).foregroundStyle(kind.color)
                                        .frame(width: 38, height: 38).background(kind.color.opacity(0.16), in: .rect(cornerRadius: 10))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(kind.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                        Text(note.study?.labels?[kind.rawValue] ?? kind.detail).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            Menu {
                                Button("Refaire", systemImage: "arrow.clockwise") { make(kind) }
                                Button("Personnaliser et refaire", systemImage: "slider.horizontal.3") { customizing = kind }
                                Button("Supprimer", systemImage: "trash", role: .destructive) { delete(kind) }
                            } label: { Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 36, height: 36) }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 10)
                    }
                }
                .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 18))
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.title3.weight(.bold))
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

    private func delete(_ kind: StudyKind) {
        store.update(noteID) { note in
            note.study = with(note.study) { study in
                switch kind {
                case .sheet: study.sheet = nil
                case .quiz: study.quiz = nil
                case .cards: study.cards = nil
                case .audio: study.dialogue = nil
                case .map: break
                }
                study.labels?[kind.rawValue] = nil
            }
        }
    }

    private func make(_ kind: StudyKind) {
        guard let note, working == nil else { return }
        Haptics.tap()
        let chosen = options[kind] ?? StudyOptions()
        let lesson = StudyCoach.lesson(note, options: chosen, limit: StudyCoach.room(kind, chosen))
        guard lesson.count >= StudyCoach.minimumLength else { failure = "Garde au moins une source avec assez de texte."; return }
        failure = nil; working = kind
        let background = ContinuedWork.shared.begin("Rose prépare : \(kind.title.lowercased())") {
            // On n'annule rien : iOS met Rose en pause, et la préparation reprend toute seule au retour dans l'app.
            failure = "iOS a mis la préparation en pause. Elle reprend quand tu reviens dans Rose."
        }
        task = Task {
            defer { ContinuedWork.shared.end(background) }
            do {
                switch kind {
                case .sheet:
                    let points = try await StudyCoach.sheet(lesson, options: chosen)
                    save(kind, chosen, count: points.count) { $0.sheet = points }
                case .quiz:
                    let items = try await StudyCoach.quiz(lesson, options: chosen)
                    save(kind, chosen, count: items.count) { $0.quiz = items }
                case .cards:
                    let cards = try await StudyCoach.cards(lesson, options: chosen)
                    save(kind, chosen, count: cards.count) { $0.cards = cards }
                case .audio:
                    let lines = try await StudyCoach.dialogue(lesson, options: chosen)
                    save(kind, chosen, count: lines.count) { $0.dialogue = lines }
                case .map:
                    let map = try await StudyCoach.map(lesson, options: chosen)
                    store.maps.insert(map, at: 0)
                    newMap = map.id
                }
                guard !Task.isCancelled else { return }
                working = nil; failure = StudyCoach.shortfall
                StudyCoach.shortfall = nil
                Haptics.success()
                open = kind
            } catch {
                guard !Task.isCancelled else { return }
                working = nil
                failure = error.localizedDescription
                Haptics.warning()
            }
        }
    }

    private func save(_ kind: StudyKind, _ chosen: StudyOptions, count: Int, _ change: @escaping (inout StudySet) -> Void) {
        store.update(noteID) { note in
            note.study = with(note.study) { study in
                change(&study)
                var labels = study.labels ?? [:]
                labels[kind.rawValue] = StudyCoach.label(kind, chosen, count: count)
                study.labels = labels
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

    private func add(_ source: StudySource) {
        store.update(noteID) { note in
            note.sources = (note.sources ?? []) + [source]
            if note.title.isEmpty, !["Photo", "Vidéo"].contains(source.name) { note.title = source.name }
        }
        Haptics.success()
    }

    private func remove(_ id: UUID) {
        store.update(noteID) { note in
            note.sources?.removeAll { $0.id == id }
        }
    }

    /// Lit une pièce en tâche de fond ; une seule à la fois.
    private func read(_ message: String, _ work: @escaping () async throws -> [StudySource]) {
        failure = nil; reading = message
        let background = ContinuedWork.shared.begin(message.replacingOccurrences(of: " (ça peut prendre un moment)", with: "")) {
            readTask?.cancel(); readTask = nil; reading = nil; failure = "iOS a arrêté la lecture en arrière-plan. Réessaie avec Rose ouverte."
        }
        readTask = Task {
            defer { ContinuedWork.shared.end(background) }
            do {
                let sources = try await work()
                guard !Task.isCancelled else { return }
                for source in sources { add(source) }
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                failure = (error as? StudyError)?.message ?? "Rose n'a pas réussi à lire ce fichier."
                Haptics.warning()
            }
            if !Task.isCancelled { reading = nil }
        }
    }

    private func addFile(_ url: URL) {
        let name = url.deletingPathExtension().lastPathComponent
        let isPDF = UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true
        let isVideo = UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true
        read(isPDF ? "Lecture du PDF…" : "Rose écoute le fichier… (ça peut prendre un moment)") {
            // Copie locale : le fichier choisi n'est accessible que le temps de la copie.
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + url.pathExtension)
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            try FileManager.default.copyItem(at: url, to: copy)
            defer { try? FileManager.default.removeItem(at: copy) }
            if isPDF { return [StudySource(kind: .pdf, name: name, text: try await SourceReader.pdf(at: copy))] }
            return [StudySource(kind: isVideo ? .video : .audio, name: name, text: try await SourceReader.speech(at: copy))]
        }
    }

    private func addPhotos(_ items: [PhotosPickerItem]) {
        read(items.count > 1 ? "Lecture des \(items.count) photos…" : "Lecture de la photo…") {
            var texts: [String] = []
            for item in items {
                try Task.checkCancellation()
                guard let data = try await item.loadTransferable(type: Data.self) else { continue }
                if let text = try? await SourceReader.photo(data) { texts.append(text) }
            }
            guard !texts.isEmpty else { throw StudyError("Rose n'a trouvé aucun texte sur ces photos.") }
            let name = texts.count > 1 ? "\(texts.count) photos" : "Photo"
            return [StudySource(kind: .photo, name: name, text: SourceReader.clip(texts.joined(separator: "\n\n")))]
        }
    }

    private func addVideo(_ item: PhotosPickerItem) {
        read("Rose écoute la vidéo… (ça peut prendre un moment)") {
            guard let movie = try await item.loadTransferable(type: PickedMovie.self) else { throw StudyError("Rose n'arrive pas à ouvrir cette vidéo.") }
            defer { try? FileManager.default.removeItem(at: movie.url) }
            return [StudySource(kind: .video, name: "Vidéo", text: try await SourceReader.speech(at: movie.url))]
        }
    }

}

// MARK: - Personnaliser (comme NotebookLM)

private struct CustomizeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let kind: StudyKind
    let parts: [StudyCoach.Part]
    @State var options: StudyOptions
    let onGenerate: (StudyOptions) -> Void

    init(kind: StudyKind, parts: [StudyCoach.Part], options: StudyOptions, onGenerate: @escaping (StudyOptions) -> Void) {
        self.kind = kind; self.parts = parts; self.onGenerate = onGenerate
        _options = State(initialValue: options)
    }

    private var keptSources: Int { parts.filter { !options.excluded.contains($0.id) }.count }

    var body: some View {
        NavigationStack {
            Form {
                Section("Paramètres") {
                    if kind == .cards || kind == .quiz {
                        Picker(selection: $options.amount) {
                            ForEach(StudyOptions.Amount.allCases) { Text(amountLabel($0)).tag($0) }
                        } label: { Label("Nombre", systemImage: kind == .cards ? "rectangle.stack" : "questionmark.square") }
                        Picker(selection: $options.level) {
                            ForEach(StudyOptions.Level.allCases) { Text($0.rawValue).tag($0) }
                        } label: { Label("Difficulté", systemImage: "slider.horizontal.3") }
                    }
                    if kind == .quiz {
                        NavigationLink {
                            TypesChooser(types: $options.types)
                        } label: {
                            LabeledContent {
                                Text(StudyOptions.QuestionType.allCases.filter(options.types.contains).map(\.rawValue).joined(separator: ", "))
                                    .lineLimit(1)
                            } label: { Label("Types de questions", systemImage: "list.bullet") }
                        }
                    }
                    if kind == .sheet || kind == .audio {
                        Picker(selection: $options.length) {
                            ForEach(StudyOptions.Length.allCases) { Text($0.rawValue).tag($0) }
                        } label: { Label(kind == .audio ? "Durée" : "Longueur", systemImage: kind == .audio ? "clock" : "text.alignleft") }
                    }
                    Picker(selection: $options.language) {
                        ForEach(StudyOptions.Language.allCases) { Text($0.rawValue).tag($0) }
                    } label: { Label("Langue", systemImage: "character.bubble") }
                    NavigationLink {
                        SourcesChooser(parts: parts, excluded: $options.excluded)
                    } label: {
                        LabeledContent {
                            Text(keptSources == 1 ? "1 source" : "\(keptSources) sources")
                        } label: { Label("Sources", systemImage: "square.on.square") }
                    }
                }
                Section("Consigne") {
                    TextField(kind.focusPrompt, text: $options.focus, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .tint(.rose)
            .scrollContentBackground(.hidden)
            .background(Color.panel.ignoresSafeArea())
            .navigationTitle(kind.customizeTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer", systemImage: "xmark") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                Button {
                    onGenerate(options); dismiss()
                } label: {
                    Text("Générer").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent).tint(.rose).controlSize(.large)
                .disabled(keptSources == 0 || (kind == .quiz && options.types.isEmpty))
                .padding(.horizontal, 20).padding(.bottom, 8)
            }
        }
    }

    private func amountLabel(_ amount: StudyOptions.Amount) -> String {
        let count = kind == .cards ? StudyCoach.cardCount(amount) : StudyCoach.questionCount(amount)
        return "\(amount.rawValue) (\(count))"
    }
}

private struct TypesChooser: View {
    @Binding var types: Set<StudyOptions.QuestionType>
    var body: some View {
        List(StudyOptions.QuestionType.allCases) { type in
            Button {
                if types.contains(type) { types.remove(type) } else { types.insert(type) }
            } label: {
                HStack {
                    Text(type.rawValue).foregroundStyle(.primary)
                    Spacer()
                    if types.contains(type) { Image(systemName: "checkmark").foregroundStyle(Color.rose) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.panel.ignoresSafeArea())
        .navigationTitle("Types de questions")
    }
}

private struct SourcesChooser: View {
    let parts: [StudyCoach.Part]
    @Binding var excluded: Set<UUID>
    var body: some View {
        List(parts) { part in
            Button {
                if excluded.contains(part.id) { excluded.remove(part.id) } else { excluded.insert(part.id) }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: part.icon).foregroundStyle(Color.rose).frame(width: 24)
                    Text(part.name).foregroundStyle(.primary).lineLimit(1)
                    Spacer()
                    Image(systemName: excluded.contains(part.id) ? "circle" : "checkmark.circle.fill")
                        .foregroundStyle(excluded.contains(part.id) ? Color.secondary : Color.rose)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.panel.ignoresSafeArea())
        .navigationTitle("Sources")
    }
}

// MARK: - Écrans des révisions

/// Fond plein écran et barre transparente pour tous les écrans de révision.
private struct StudyScreen: ViewModifier {
    let title: String
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(RoseBackground())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}

private extension View {
    func studyScreen(_ title: String) -> some View { modifier(StudyScreen(title: title)) }
}

private var caution: some View {
    Label(CloudStudy.isOn ? "Préparé par une IA à partir de tes sources. Vérifie avec ton cours." : "Préparé par Apple Intelligence à partir de tes sources. Vérifie avec ton cours.", systemImage: "info.circle")
        .font(.caption2).foregroundStyle(.tertiary).frame(maxWidth: .infinity)
}

// MARK: Fiche

private struct SheetView: View {
    let points: [SheetPoint]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(points.enumerated()), id: \.element.id) { index, point in
                    HStack(alignment: .top, spacing: 14) {
                        Text("\(index + 1)").font(.subheadline.weight(.bold)).foregroundStyle(.black)
                            .frame(width: 28, height: 28).background(StudyKind.sheet.fill, in: .circle)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(point.title).font(.headline)
                            Text(point.text).font(.body).foregroundStyle(.primary.opacity(0.85)).lineSpacing(3)
                        }
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 18))
                }
                caution.padding(.top, 6)
            }
            .padding(18)
        }
        .studyScreen("Fiche de révision")
    }
}

// MARK: Quiz

private struct QuizView: View {
    let items: [QuizItem]
    @State private var index = 0
    @State private var picked: Int?
    @State private var typed = ""
    @State private var revealed = false
    @State private var score = 0

    private let color = StudyKind.quiz.color

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if index < items.count {
                    question(items[index])
                } else {
                    finish
                }
            }
            .padding(18)
        }
        .studyScreen("Quiz")
    }

    private func question(_ item: QuizItem) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Question \(index + 1) sur \(items.count)").font(.caption.weight(.semibold)).foregroundStyle(color)
                    Spacer()
                    Text("\(score) bonne\(score > 1 ? "s" : "")").font(.caption).foregroundStyle(.secondary)
                }
                ProgressView(value: Double(index), total: Double(items.count)).tint(color)
            }
            Text(item.question).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            if item.isShortAnswer {
                shortAnswer(item)
            } else {
                ForEach(Array(item.choices.enumerated()), id: \.offset) { choice, text in
                    Button {
                        guard picked == nil else { return }
                        picked = choice
                        if choice == item.answer { score += 1; Haptics.success() } else { Haptics.warning() }
                    } label: {
                        HStack(spacing: 12) {
                            Text(item.choices.count == 2 ? "" : String(UnicodeScalar(65 + choice).map(Character.init) ?? "·"))
                                .font(.subheadline.weight(.bold)).foregroundStyle(color)
                                .frame(width: item.choices.count == 2 ? 0 : 28, height: 28)
                                .background(item.choices.count == 2 ? .clear : color.opacity(0.15), in: .circle)
                            Text(text).multilineTextAlignment(.leading).foregroundStyle(.primary)
                            Spacer()
                            if let picked, choice == item.answer { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                            else if picked == choice { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background(fill(choice, item), in: .rect(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(border(choice, item), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            if picked != nil || revealed {
                if !item.explanation.isEmpty {
                    Label { Text(item.explanation).foregroundStyle(.primary.opacity(0.85)) } icon: { Image(systemName: "lightbulb.fill").foregroundStyle(.yellow) }
                        .font(.subheadline).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 16))
                }
                if picked != nil || !item.isShortAnswer {
                    nextButton
                }
            }
        }
    }

    @ViewBuilder private func shortAnswer(_ item: QuizItem) -> some View {
        TextField("Ta réponse", text: $typed, axis: .vertical)
            .lineLimit(1...4).padding(14)
            .background(Color.primary.opacity(0.08), in: .rect(cornerRadius: 16))
            .disabled(revealed)
        if !revealed {
            Button { revealed = true; Haptics.tap() } label: { Text("Voir la réponse").frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent).tint(color).controlSize(.large)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Réponse attendue").font(.caption.weight(.semibold)).foregroundStyle(color)
                Text(item.expected ?? "").font(.body)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(color.opacity(0.12), in: .rect(cornerRadius: 16))
            if picked == nil {
                HStack(spacing: 12) {
                    Button { picked = 1; Haptics.warning() } label: { Label("À revoir", systemImage: "xmark").frame(maxWidth: .infinity) }
                        .buttonStyle(.glass).controlSize(.large)
                    Button { picked = 0; score += 1; Haptics.success() } label: { Label("J'avais juste", systemImage: "checkmark").frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).tint(color).controlSize(.large)
                }
            }
        }
    }

    private var nextButton: some View {
        Button {
            picked = nil; typed = ""; revealed = false
            withAnimation { index += 1 }
        } label: {
            Text(index + 1 < items.count ? "Question suivante" : "Voir mon score").font(.headline).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent).tint(color).controlSize(.large)
    }

    private var finish: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().stroke(color.opacity(0.18), lineWidth: 14)
                Circle().trim(from: 0, to: items.isEmpty ? 0 : Double(score) / Double(items.count))
                    .stroke(color, style: StrokeStyle(lineWidth: 14, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(score)/\(items.count)").font(.system(size: 40, weight: .bold, design: .rounded))
            }
            .frame(width: 170, height: 170).padding(.top, 30)
            Text(score == items.count ? "Parfait !" : score * 2 >= items.count ? "Bien joué, encore un petit effort." : "Relis ta fiche et réessaie.")
                .font(.headline)
            Button { index = 0; score = 0; picked = nil; typed = ""; revealed = false } label: { Text("Recommencer").frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent).tint(color).controlSize(.large)
            caution
        }
        .frame(maxWidth: .infinity)
    }

    private func fill(_ choice: Int, _ item: QuizItem) -> Color {
        guard let picked else { return Color.primary.opacity(0.06) }
        if choice == item.answer { return .green.opacity(0.18) }
        return choice == picked ? .red.opacity(0.18) : Color.primary.opacity(0.04)
    }

    private func border(_ choice: Int, _ item: QuizItem) -> Color {
        guard let picked else { return Color.primary.opacity(0.08) }
        if choice == item.answer { return .green.opacity(0.6) }
        return choice == picked ? .red.opacity(0.6) : .clear
    }
}

// MARK: Cartes mémoire

private struct CardsView: View {
    let cards: [Flashcard]
    @State private var deck: [Flashcard] = []
    @State private var index = 0
    @State private var flipped = false
    @State private var known = 0
    @State private var again: [Flashcard] = []

    private let color = StudyKind.cards.color

    var body: some View {
        VStack(spacing: 18) {
            if index < deck.count {
                VStack(spacing: 8) {
                    HStack {
                        Text("Carte \(index + 1) sur \(deck.count)").font(.caption.weight(.semibold)).foregroundStyle(color)
                        Spacer()
                        Label("\(known)", systemImage: "checkmark").font(.caption).foregroundStyle(.green)
                        Label("\(again.count)", systemImage: "arrow.counterclockwise").font(.caption).foregroundStyle(.orange)
                    }
                    ProgressView(value: Double(index), total: Double(deck.count)).tint(color)
                }
                ZStack {
                    face(deck[index].front, label: "Question", answer: false).opacity(flipped ? 0 : 1)
                    face(deck[index].back, label: "Réponse", answer: true).opacity(flipped ? 1 : 0)
                        .rotation3DEffect(.degrees(180), axis: (0, 1, 0))
                }
                .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (0, 1, 0))
                .onTapGesture { withAnimation(.spring(duration: 0.45)) { flipped.toggle() }; Haptics.tap() }
                .frame(maxHeight: .infinity)
                Text(flipped ? "Tu la savais ?" : "Touche la carte pour voir la réponse").font(.footnote).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    Button { next(knew: false) } label: { Label("À revoir", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }
                        .buttonStyle(.glass).controlSize(.large)
                    Button { next(knew: true) } label: { Label("Je sais", systemImage: "checkmark").frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).tint(color).controlSize(.large)
                }
            } else if !deck.isEmpty {
                Spacer()
                Image(systemName: "sparkles").font(.system(size: 44)).foregroundStyle(color)
                Text("\(known) carte\(known > 1 ? "s" : "") sue\(known > 1 ? "s" : "") sur \(deck.count)").font(.title2.weight(.bold))
                if !again.isEmpty {
                    Button { restart(again) } label: { Text("Revoir les \(again.count) carte\(again.count > 1 ? "s" : "") à revoir").frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).tint(color).controlSize(.large)
                }
                Button { restart(cards) } label: { Text("Tout recommencer").frame(maxWidth: .infinity) }
                    .buttonStyle(.glass).controlSize(.large)
                Spacer()
                caution
            }
        }
        .padding(18)
        .studyScreen("Cartes mémoire")
        .onAppear { if deck.isEmpty { deck = cards } }
    }

    private func face(_ text: String, label: String, answer: Bool) -> some View {
        VStack(spacing: 16) {
            Text(label.uppercased()).font(.caption2.weight(.heavy)).tracking(1.4).foregroundStyle(answer ? Color.black.opacity(0.6) : color)
            Text(text).font(answer ? .title3.weight(.medium) : .title2.weight(.semibold))
                .multilineTextAlignment(.center).foregroundStyle(answer ? Color.black : Color.primary)
                .minimumScaleFactor(0.6)
        }
        .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 30).fill(answer
                ? AnyShapeStyle(LinearGradient(colors: [StudyKind.cards.fill, RGB(0.55, 0.45, 0.95).color], startPoint: .topLeading, endPoint: .bottomTrailing))
                : AnyShapeStyle(LinearGradient(colors: [color.opacity(0.28), color.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        }
        .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(color.opacity(0.35), lineWidth: 1))
    }

    private func next(knew: Bool) {
        if knew { known += 1; Haptics.success() } else { again.append(deck[index]); Haptics.tap() }
        flipped = false
        withAnimation(.snappy) { index += 1 }
    }

    private func restart(_ cards: [Flashcard]) {
        deck = cards.shuffled(); index = 0; known = 0; again = []; flipped = false
    }
}

// MARK: Résumé audio

private struct AudioView: View {
    let lines: [VoiceLine]
    @State private var voice = StudyVoice()
    private let color = StudyKind.audio.color
    private let names = ["Camille", "Hugo"]

    private var position: Int { voice.current.flatMap { id in lines.firstIndex { $0.id == id } }.map { $0 + 1 } ?? 0 }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(spacing: 14) {
                        Image(systemName: "waveform").font(.system(size: 34, weight: .semibold)).foregroundStyle(color)
                            .symbolEffect(.variableColor.iterative, isActive: voice.playing)
                        Text("\(names[0]) et \(names[1]) révisent ton cours").font(.headline)
                        ProgressView(value: Double(position), total: Double(max(lines.count, 1))).tint(color)
                        Button { voice.playing ? voice.stop() : voice.play(lines) } label: {
                            Image(systemName: voice.playing ? "stop.fill" : "play.fill").font(.title2).foregroundStyle(.black)
                                .frame(width: 64, height: 64).background(StudyKind.audio.fill, in: .circle)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(20).frame(maxWidth: .infinity)
                    .background(color.opacity(0.12), in: .rect(cornerRadius: 24))

                    ForEach(lines) { line in
                        let active = voice.current == line.id
                        VStack(alignment: line.speaker == 0 ? .leading : .trailing, spacing: 4) {
                            Text(names[line.speaker == 0 ? 0 : 1]).font(.caption.weight(.bold))
                                .foregroundStyle(line.speaker == 0 ? color : Color.rose)
                            Text(line.text).font(.body)
                                .foregroundStyle(voice.current == nil || active ? Color.primary : Color.primary.opacity(0.45))
                                .padding(12)
                                .background((line.speaker == 0 ? color : Color.rose).opacity(active ? 0.25 : 0.10), in: .rect(cornerRadius: 16))
                        }
                        .frame(maxWidth: .infinity, alignment: line.speaker == 0 ? .leading : .trailing)
                        .padding(line.speaker == 0 ? .trailing : .leading, 30)
                        .id(line.id)
                    }
                    caution
                }
                .padding(18)
            }
            .onChange(of: voice.current) { _, id in if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } } }
        }
        .studyScreen("Résumé audio")
        .onDisappear { voice.stop() }
    }
}

// MARK: - Ajout d'une vidéo YouTube ou d'un texte

/// Vidéo choisie dans la galerie, copiée dans un fichier temporaire.
private struct PickedMovie: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { received in
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + received.file.pathExtension)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedMovie(url: copy)
        }
    }
}

/// YouTube ne laisse pas une app lire les sous-titres d'une vidéo : l'élève colle la transcription.
private struct YouTubeSourceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: (StudySource) -> Void
    @State private var link = ""
    @State private var title: String?
    @State private var transcript = ""

    private var videoID: String? { SourceReader.youTubeID(link) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Lien de la vidéo") {
                    TextField("https://youtu.be/…", text: $link)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    if let title { Label(title, systemImage: "play.rectangle").font(.footnote) }
                    else if !link.isEmpty && videoID == nil { Text("Ce n'est pas un lien YouTube.").font(.footnote).foregroundStyle(.orange) }
                }
                Section {
                    TextEditor(text: $transcript).frame(minHeight: 180)
                } header: {
                    Text("Transcription")
                } footer: {
                    Text("YouTube ne laisse pas les apps lire ses sous-titres. Sur YouTube, touche la description de la vidéo, puis « Afficher la transcription » : copie le texte et colle-le ici.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(RoseBackground())
            .navigationTitle("Vidéo YouTube")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        onAdd(StudySource(kind: .youtube, name: title ?? "Vidéo YouTube", text: SourceReader.clip(withoutTimes(transcript))))
                        dismiss()
                    }
                    .disabled(transcript.trimmingCharacters(in: .whitespacesAndNewlines).count < 20)
                }
            }
            .task(id: videoID) {
                title = nil
                guard let videoID else { return }
                title = await SourceReader.youTubeTitle(videoID)
            }
        }
    }

    /// Retire les repères de temps (« 0:12 », « 1:02:33 ») que la transcription de YouTube met devant chaque ligne.
    private func withoutTimes(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { $0.range(of: #"^\s*\d{1,2}(:\d{2}){1,2}\s*$"#, options: .regularExpression) == nil }
            .map { $0.replacingOccurrences(of: #"^\s*\d{1,2}(:\d{2}){1,2}\s+"#, with: "", options: .regularExpression) }
            .joined(separator: "\n")
    }
}

private struct TextSourceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: (StudySource) -> Void
    @State private var name = ""
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Nom") { TextField("Par exemple : Chapitre 3", text: $name) }
                Section("Texte") { TextEditor(text: $text).frame(minHeight: 220) }
            }
            .scrollContentBackground(.hidden)
            .background(RoseBackground())
            .navigationTitle("Coller un texte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajouter") {
                        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        onAdd(StudySource(kind: .text, name: title.isEmpty ? "Texte" : title, text: SourceReader.clip(text)))
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).count < 20)
                }
            }
        }
    }
}
