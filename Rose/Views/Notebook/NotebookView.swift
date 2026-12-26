import SwiftUI

struct NotebookView: View {
    @Environment(NotebookStore.self) private var store
    @State private var section: Section = .study
    @State private var studying: StudyTarget?
    @State private var path = NavigationPath()

    enum Section: String, CaseIterable, Identifiable {
        case study = "Studio", notes = "Notes", maps = "Cartes mentales"
        var id: String { rawValue }
    }

    enum Route: Hashable {
        case note(UUID)
        case map(UUID)
    }

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Section", selection: $section) {
                        ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if section == .study {
                        StudyHome(target: $studying)
                    } else if section == .notes {
                        if store.notes.isEmpty {
                            empty("Aucune note", "square.and.pencil", "Note tout ce que tu veux ne pas oublier.")
                        }
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(store.sortedNotes) { note in
                                NavigationLink(value: Route.note(note.id)) { NoteCard(note: note) }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button(note.pinned ? "Désépingler" : "Épingler", systemImage: "pin") {
                                            store.update(note.id) { $0.pinned.toggle() }
                                        }
                                        Button("Supprimer", systemImage: "trash", role: .destructive) { store.delete(note) }
                                    }
                            }
                        }
                    } else {
                        if store.maps.isEmpty {
                            empty("Aucune carte mentale", "point.3.connected.trianglepath.dotted", "Organise tes idées et tes révisions en bulles.")
                        }
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(store.maps) { map in
                                NavigationLink(value: Route.map(map.id)) { MapCard(map: map) }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button("Supprimer", systemImage: "trash", role: .destructive) { store.delete(map) }
                                    }
                            }
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
            }
            .background(RoseBackground())
            .navigationTitle("Réviser")
            .sheet(item: $studying, onDismiss: store.dropEmptyNotes) { StudyView(noteID: $0.id, start: $0.start) }
            .settingsButton()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if section != .study {
                        Button("Nouveau", systemImage: "plus") {
                            Haptics.tap()
                            if section == .notes {
                                path.append(Route.note(store.newNote().id))
                            } else {
                                path.append(Route.map(store.newMap().id))
                            }
                        }
                    }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .note(let id): NoteEditor(id: id)
                case .map(let id): MindMapView(id: id)
                }
            }
        }
    }

    private func empty(_ title: String, _ icon: String, _ text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 38)).foregroundStyle(Color.rose)
            Text(title).font(.headline)
            Text(text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text("Appuie sur + pour commencer").font(.caption).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

private struct NoteCard: View {
    let note: Note
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(note.displayTitle)
                    .font(.headline)
                    .lineLimit(2)
                Spacer(minLength: 0)
                if note.pinned {
                    Image(systemName: "pin.fill").font(.caption).foregroundStyle(Color.rose)
                }
            }
            Text(note.body)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(5)
            Spacer(minLength: 0)
            Text(note.updated.fr(.dateTime.day().month(.abbreviated)))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: 130, alignment: .topLeading)
        .glassCard(tint: note.pinned ? .rose : nil, radius: 22, padding: 14)
    }
}

private struct MapCard: View {
    let map: MindMap
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MiniMap(map: map)
                .frame(height: 80)
                .frame(maxWidth: .infinity)
            Text(map.title).font(.headline).lineLimit(1)
            Text("\(map.nodes.count) bulle\(map.nodes.count > 1 ? "s" : "")")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .glassCard(radius: 22, padding: 14)
    }
}

/// Aperçu miniature d'une carte mentale.
private struct MiniMap: View {
    let map: MindMap
    var body: some View {
        Canvas { ctx, size in
            guard !map.nodes.isEmpty else { return }
            let xs = map.nodes.map(\.x), ys = map.nodes.map(\.y)
            let minX = xs.min()!, maxX = xs.max()!, minY = ys.min()!, maxY = ys.max()!
            let w = max(maxX - minX, 1), h = max(maxY - minY, 1)
            let s = min((size.width - 16) / w, (size.height - 16) / h, 0.25)
            func pt(_ n: MindNode) -> CGPoint {
                CGPoint(x: size.width / 2 + (n.x - (minX + maxX) / 2) * s,
                        y: size.height / 2 + (n.y - (minY + maxY) / 2) * s)
            }
            let byID = Dictionary(uniqueKeysWithValues: map.nodes.map { ($0.id, $0) })
            for n in map.nodes {
                if let p = n.parent.flatMap({ byID[$0] }) {
                    var path = Path()
                    path.move(to: pt(p)); path.addLine(to: pt(n))
                    ctx.stroke(path, with: .color(Color.rose.opacity(0.5)), lineWidth: 1.5)
                }
            }
            for n in map.nodes {
                let r: CGFloat = n.parent == nil ? 7 : 4
                let c = pt(n)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                         with: .color(n.parent == nil ? Color.rose : MindPalette.color(n.colorIndex)))
            }
        }
    }
}

struct NoteEditor: View {
    @Environment(NotebookStore.self) private var store
    let id: UUID
    @FocusState private var bodyFocused: Bool
    @State private var studying = false

    private var note: Note? { store.notes.first { $0.id == id } }

    var body: some View {
        if let note {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Titre", text: Binding(get: { note.title },
                                                 set: { v in store.update(id) { $0.title = v } }),
                          axis: .vertical)
                    .font(.largeTitle.weight(.bold))
                    .submitLabel(.next)
                    .onSubmit { bodyFocused = true }

                Text(note.updated.fr(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                TextEditor(text: Binding(get: { note.body },
                                         set: { v in store.update(id) { $0.body = v } }))
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .focused($bodyFocused)
            }
            .padding(.horizontal)
            .background(RoseBackground())
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $studying) { StudyView(noteID: id) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { bodyFocused = false; studying = true } label: {
                        Label("Réviser", systemImage: "sparkles").labelStyle(.titleAndIcon).font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.glassProminent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(note.pinned ? "Désépingler" : "Épingler",
                           systemImage: note.pinned ? "pin.slash" : "pin") {
                        store.update(id) { $0.pinned.toggle() }
                    }
                }
                ToolbarItem(placement: .keyboard) {
                    Button("OK") { bodyFocused = false }
                }
            }
            .onAppear {
                if note.title.isEmpty && note.body.isEmpty { bodyFocused = true }
            }
            .onDisappear {
                // On ne garde pas les notes vides
                if let n = store.notes.first(where: { $0.id == id }),
                   n.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   n.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   n.study == nil, (n.sources ?? []).isEmpty {
                    store.delete(n)
                }
            }
        } else {
            ContentUnavailableView("Note supprimée", systemImage: "trash")
        }
    }
}
