import SwiftUI

struct HomeworkView: View {
    @Environment(AppModel.self) private var model
    @State private var filter: Filter = .all
    @State private var showLogin = false
    @State private var selectedID: String?

    enum Filter: String, CaseIterable, Identifiable {
        case all = "Tout", evals = "Évals", todo = "À faire"
        var id: String { rawValue }
    }

    private struct DayGroup: Identifiable {
        let day: Date
        let items: [Homework]
        var id: Date { day }
    }

    private var upcoming: [Homework] {
        let today = Calendar.current.startOfDay(for: .now)
        return model.homework.filter { $0.due >= today }
    }

    private var groups: [DayGroup] {
        let list = upcoming.filter {
            switch filter {
            case .all: true
            case .evals: model.isEval($0)
            case .todo: !$0.done && $0.kind == .homework
            }
        }
        return Dictionary(grouping: list, by: \.dayStart)
            .map { DayGroup(day: $0.key, items: $0.value.sorted { $0.due < $1.due }) }
            .sorted { $0.day < $1.day }
    }

    private var nextEval: Homework? {
        upcoming.first { model.isEval($0) && !$0.done }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !model.isLoggedIn {
                        ConnectCard { showLogin = true }
                    } else {
                        if let error = model.lastError {
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote)
                                .glassCard(tint: .orange, radius: 18, padding: 12)
                        }

                        NextEvalCard(item: nextEval)

                        Picker("Filtre", selection: $filter) {
                            ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .padding(.vertical, 4)

                        if groups.isEmpty {
                            EmptyState(filter: filter)
                        }

                        ForEach(groups) { group in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(group.day.dayLabel)
                                    .font(.title3.weight(.bold))
                                    .padding(.top, 8)
                                ForEach(group.items) { item in
                                    HomeworkRow(item: item)
                                        .contentShape(.rect)
                                        .onTapGesture { selectedID = item.id }
                                }
                            }
                        }

                        if let last = model.lastSync {
                            Text("Mis à jour \(last.formatted(.relative(presentation: .named).locale(Date.frLocale)))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 12)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
            }
            .background(RoseBackground())
            .navigationTitle("Devoirs")
            .toolbar {
                if model.isLoggedIn {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            Task { await model.sync() }
                        } label: {
                            if model.syncing { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                        }
                    }
                }
            }
            .refreshable { await model.sync() }
            .sheet(isPresented: $showLogin) { LoginView() }
            .sheet(item: Binding(get: { selectedID.map(IDBox.init) }, set: { selectedID = $0?.id })) { box in
                HomeworkDetail(id: box.id)
                    .presentationDetents([.medium, .large])
            }
        }
    }
}

private struct IDBox: Identifiable { let id: String }

// MARK: - Cartes

struct HomeworkRow: View {
    @Environment(AppModel.self) private var model
    let item: Homework

    var body: some View {
        let eval = model.isEval(item)
        HStack(alignment: .top, spacing: 12) {
            if item.kind == .homework {
                Button { model.toggleDone(item) } label: {
                    Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(item.done ? Color.rose : .secondary)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
            } else {
                Image(systemName: "target")
                    .font(.title2)
                    .foregroundStyle(Color.rose)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Circle().fill(Color(hex: item.colorHex)).frame(width: 8, height: 8)
                    Text(item.subject)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if eval { EvalBadge() }
                }
                if item.kind == .test, let end = item.end {
                    Text("\(item.due.timeLabel) – \(end.timeLabel)" + (item.room.map { " · \($0)" } ?? ""))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else if !item.text.isEmpty {
                    Text(item.text)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .strikethrough(item.done)
                }
            }
        }
        .opacity(item.done ? 0.55 : 1)
        .glassCard(tint: eval && !item.done ? .rose : nil)
        .animation(.snappy, value: item.done)
    }
}

struct NextEvalCard: View {
    let item: Homework?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PROCHAINE ÉVAL")
                .font(.caption.weight(.heavy))
                .tracking(1.2)
                .foregroundStyle(Color.rose)
            if let item {
                Text(item.subject)
                    .font(.largeTitle.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(countdown(to: item.due) + " · " + item.due.dayLabel.lowercased())
                    .font(.headline)
                    .foregroundStyle(.secondary)
            } else {
                Text("Rien en vue 🌸")
                    .font(.title.weight(.bold))
                Text("Aucune éval prévue pour l'instant.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .glassCard(tint: .rose, radius: 30, padding: 20)
    }

    private func countdown(to date: Date) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: date)).day ?? 0
        switch days {
        case ..<1: return "Aujourd'hui"
        case 1: return "Demain"
        default: return "Dans \(days) jours"
        }
    }
}

struct ConnectCard: View {
    var action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "qrcode.viewfinder")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(Color.rose)
            Text("Connecte ton Pronote")
                .font(.title.weight(.bold))
            Text("Scanne le QR code de Pronote une seule fois, et Rose récupère tes devoirs et tes évals, les met dans ton calendrier et te prévient.")
                .foregroundStyle(.secondary)
            Button(action: action) {
                Text("Connecter").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
        }
        .glassCard(radius: 30, padding: 22)
        .padding(.top, 8)
    }
}

struct EmptyState: View {
    let filter: HomeworkView.Filter

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: filter == .evals ? "sparkles" : "checkmark.seal")
                .font(.system(size: 38))
                .foregroundStyle(Color.rose)
            Text(filter == .evals ? "Aucune éval à venir" : "Rien à faire, profite ✨")
                .font(.headline)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}
