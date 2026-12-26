import SwiftUI

struct HomeworkDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(NotebookStore.self) private var notebook
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var noteAdded = false
    @State private var studying: StudyTarget?

    var body: some View {
        NavigationStack {
            if let item = model.homework.first(where: { $0.id == id }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Circle().fill(Subjects.color(item.subject, item.colorHex)).frame(width: 10, height: 10)
                            Text(Subjects.title(item.subject)).font(.title2.weight(.bold))
                            Spacer()
                            if model.isEval(item) { EvalBadge() }
                        }

                        Label(item.kind == .test && item.end != nil
                              ? "\(item.due.dayLabel), \(item.due.timeLabel) – \(item.end!.timeLabel)"
                              : "Pour \(item.due.dayLabel.lowercased())",
                              systemImage: "calendar")
                            .foregroundStyle(.secondary)

                        if let room = item.room {
                            Label(room, systemImage: "mappin.and.ellipse").foregroundStyle(.secondary)
                        }

                        Text(item.text.isEmpty ? "Pas de description." : item.text)
                            .textSelection(.enabled)
                            .glassCard()

                        if model.isEval(item) {
                            Button { studying = StudyTarget(id: (notebook.course(for: item.subject) ?? notebook.newCourse(item)).id) } label: {
                                Label("Réviser cette éval", systemImage: "sparkles").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .buttonStyle(.glassProminent)
                        }

                        Toggle(isOn: Binding(get: { model.isEval(item) }, set: { model.setEval(item, $0) })) {
                            Label("C'est une éval", systemImage: "target")
                        }
                        .glassCard(radius: 20, padding: 14)

                        HStack(spacing: 12) {
                            if item.kind == .homework {
                                Button {
                                    model.toggleDone(item)
                                } label: {
                                    Label(item.done ? "Pas fait" : "Fait", systemImage: item.done ? "arrow.uturn.backward" : "checkmark")
                                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                                }
                                .buttonStyle(.glassProminent)
                            }
                            Button {
                                var note = notebook.newNote()
                                note.title = "\(item.subject) · \(item.due.dayLabel)"
                                note.body = item.text + "\n\n"
                                notebook.update(note.id) { $0 = note }
                                noteAdded = true
                                Haptics.success()
                            } label: {
                                Label(noteAdded ? "Ajoutée au carnet" : "Note", systemImage: noteAdded ? "checkmark" : "square.and.pencil")
                                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                            }
                            .buttonStyle(.glass)
                            .disabled(noteAdded)
                        }
                    }
                    .padding()
                }
                .background(RoseBackground())
                .sheet(item: $studying, onDismiss: notebook.dropEmptyNotes) { StudyView(noteID: $0.id) }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("OK", systemImage: "xmark") { dismiss() }
                    }
                }
            } else {
                ContentUnavailableView("Introuvable", systemImage: "questionmark")
            }
        }
    }
}
