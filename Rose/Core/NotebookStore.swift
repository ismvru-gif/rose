import SwiftUI

/// Carnet : notes libres + cartes mentales.
@MainActor
@Observable
final class NotebookStore {
    var notes: [Note] = JSONStore.load([Note].self, from: "notes") ?? [] {
        didSet { scheduleSave() }
    }
    var maps: [MindMap] = JSONStore.load([MindMap].self, from: "maps") ?? [] {
        didSet { scheduleSave() }
    }

    @ObservationIgnored private var saveTask: Task<Void, Never>?

    /// Sauvegarde groupée (évite d'écrire à chaque lettre / chaque mouvement)
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard let self, !Task.isCancelled else { return }
            JSONStore.save(self.notes, to: "notes")
            JSONStore.save(self.maps, to: "maps")
        }
    }

    // MARK: Notes

    var sortedNotes: [Note] {
        notes.sorted { ($0.pinned ? 1 : 0, $0.updated) > ($1.pinned ? 1 : 0, $1.updated) }
    }

    func newNote() -> Note {
        let n = Note()
        notes.append(n)
        return n
    }

    func update(_ id: UUID, _ change: (inout Note) -> Void) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        change(&notes[i])
        notes[i].updated = .now
    }

    func delete(_ note: Note) { notes.removeAll { $0.id == note.id } }

    // MARK: Cartes mentales

    func newMap() -> MindMap {
        let m = MindMap.new()
        maps.insert(m, at: 0)
        return m
    }

    func updateMap(_ id: UUID, _ change: (inout MindMap) -> Void) {
        guard let i = maps.firstIndex(where: { $0.id == id }) else { return }
        change(&maps[i])
        maps[i].updated = .now
    }

    func delete(_ map: MindMap) { maps.removeAll { $0.id == map.id } }
}
