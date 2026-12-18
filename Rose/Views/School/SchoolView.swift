import SwiftUI

/// Onglet « École » : emploi du temps, vie scolaire, cahier de textes, messagerie, actualités, cantine.
struct SchoolView: View {
    @Environment(AppModel.self) private var model
    @State private var school = SchoolStore.shared
    @State private var showLogin = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if !model.isLoggedIn {
                        ConnectCard { showLogin = true }
                    } else {
                        TodayCard()
                        HubLink(title: "Vie scolaire", subtitle: "Absences, retards, punitions, observations", icon: "person.text.rectangle") { SchoolLifeView() }
                        HubLink(title: "Cahier de textes", subtitle: "Ce qui a été fait en cours", icon: "text.book.closed") { LessonsView() }
                        HubLink(title: "Messagerie", subtitle: "Discussions avec les profs et la vie scolaire", icon: "bubble.left.and.bubble.right") { DiscussionsView() }
                        HubLink(title: "Actualités", subtitle: "Informations et sondages de l'établissement", icon: "megaphone") { NewsView() }
                        HubLink(title: "Cantine", subtitle: "Menus de la semaine", icon: "fork.knife") { MenusView() }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
            }
            .background(RoseBackground())
            .navigationTitle("École")
            .settingsButton()
            .task { if model.isLoggedIn && school.periods == nil { await school.loadPeriods() } }
            .sheet(isPresented: $showLogin) { LoginView() }
        }
    }
}

private struct HubLink<Destination: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink(destination: destination) {
            HubRow(title: title, subtitle: subtitle, icon: icon)
        }
        .buttonStyle(.plain)
    }
}

private struct HubRow: View {
    let title: String
    let subtitle: String
    let icon: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(Color.rose.opacity(0.22), in: .rect(cornerRadius: 13))
                .foregroundStyle(Color.rose)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
        }
        .glassCard(radius: 22, padding: 12)
        .contentShape(.rect)
    }
}

/// Prochain cours du jour, en haut de l'onglet.
private struct TodayCard: View {
    @State private var school = SchoolStore.shared

    var body: some View {
        let now = Date.now
        let next = school.lessons.first { $0.end > now && !$0.canceled && Calendar.current.isDateInToday($0.start) }
        Group {
            if let next {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(next.start <= now ? "En ce moment" : "Prochain cours · \(next.start.timeLabel)")
                            .font(.caption.weight(.bold)).foregroundStyle(Color.rose)
                        Text(next.subject.capitalized(with: Date.frLocale)).font(.title3.weight(.bold))
                        Text(([next.rooms.joined(separator: ", ")] + next.teachers).filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if next.test { EvalBadge() }
                }
                .glassCard(tint: .rose)
            }
        }
        .task {
            let start = Calendar.current.startOfDay(for: .now)
            await school.loadTimetable(from: start, to: start.addingTimeInterval(86_400))
        }
    }
}

// MARK: - Emploi du temps

struct TimetableView: View {
    /// Vrai quand l'emploi du temps est un onglet (grand titre), faux quand il est ouvert depuis « École ».
    var asTab = false
    @Environment(AppModel.self) private var model
    @State private var school = SchoolStore.shared
    @State private var showLogin = false
    @State private var day = Calendar.current.startOfDay(for: .now)

    private var lessons: [Lesson] {
        school.lessons.filter { Calendar.current.isDate($0.start, inSameDayAs: day) }.sorted { $0.start < $1.start }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !model.isLoggedIn {
                    ConnectCard { showLogin = true }
                } else {
                HStack {
                    Button { move(-1) } label: { Image(systemName: "chevron.left") }
                    Spacer()
                    Text(day.dayLabel).font(.headline)
                    Spacer()
                    Button { move(1) } label: { Image(systemName: "chevron.right") }
                }
                .font(.title3.weight(.semibold))
                .glassCard(radius: 20, padding: 12)

                ErrorLine(key: "timetable")
                if lessons.isEmpty {
                    if school.isLoading("timetable") { ProgressView().frame(maxWidth: .infinity).padding(.top, 30) }
                    else { Placeholder(text: "Pas cours ce jour-là 😌", icon: "sun.max") }
                }
                ForEach(lessons) { lesson in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(lesson.start.timeLabel).font(.subheadline.weight(.bold).monospacedDigit())
                            Text(lesson.end.timeLabel).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        .frame(width: 52)
                        RoundedRectangle(cornerRadius: 3).fill(Color(hex: lesson.color)).frame(width: 5)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(lesson.subject.capitalized(with: Date.frLocale)).font(.headline).strikethrough(lesson.canceled)
                                if lesson.test { EvalBadge() }
                            }
                            Text((lesson.rooms + lesson.teachers).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                            if let status = lesson.status, !status.isEmpty {
                                Text(status).font(.caption.weight(.bold)).foregroundStyle(lesson.canceled ? .red : .orange)
                            }
                            if let notes = lesson.notes, !notes.isEmpty { Text(notes).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 0)
                    }
                    .opacity(lesson.canceled ? 0.6 : 1)
                    .glassCard(radius: 20, padding: 12)
                }
                }
            }
            .padding()
        }
        .background(RoseBackground())
        .navigationTitle("Emploi du temps")
        .navigationBarTitleDisplayMode(asTab ? .large : .inline)
        .modifier(OptionalSettingsButton(enabled: asTab))
        .toolbar {
            if !Calendar.current.isDateInToday(day) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Aujourd'hui") { withAnimation(.snappy) { day = Calendar.current.startOfDay(for: .now) } }
                }
            }
        }
        .sheet(isPresented: $showLogin) { LoginView() }
        .task(id: day) { await loadWeek() }
        .refreshable { await loadWeek() }
        .gesture(DragGesture(minimumDistance: 40).onEnded { v in
            if v.translation.width < -60 { move(1) } else if v.translation.width > 60 { move(-1) }
        })
    }

    private func move(_ days: Int) {
        withAnimation(.snappy) { day = Calendar.current.date(byAdding: .day, value: days, to: day)! }
    }

    private func loadWeek() async {
        let cal = Calendar.current
        let monday = cal.dateInterval(of: .weekOfYear, for: day)?.start ?? day
        await school.loadTimetable(from: monday, to: cal.date(byAdding: .day, value: 7, to: monday)!)
    }
}

// MARK: - Vie scolaire

struct SchoolLifeView: View {
    @State private var school = SchoolStore.shared
    @State private var period: String?

    private var life: SchoolLife? {
        guard let id = period ?? school.periods?.notebook?.current else { return school.schoolLife.values.first }
        return school.schoolLife[id]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ErrorLine(key: "life")
                if let life {
                    HStack(spacing: 10) {
                        Counter(value: life.absences.count, label: "absences", color: .rose)
                        Counter(value: life.delays.count, label: "retards", color: .orange)
                        Counter(value: life.punishments.count, label: "punitions", color: .red)
                    }
                    if life.absences.isEmpty && life.delays.isEmpty && life.punishments.isEmpty && life.observations.isEmpty && life.measures.isEmpty {
                        Placeholder(text: "Rien à signaler sur cette période ✨", icon: "checkmark.seal")
                    }
                    if !life.absences.isEmpty { SectionTitle("Absences") }
                    ForEach(life.absences) { a in
                        LifeRow(title: a.reason ?? "Motif non connu",
                                detail: dateRange(a.start, a.end) + " · " + duration(days: a.days, hours: a.hours, minutes: a.minutes),
                                status: a.justified ? "Justifiée" : "Non justifiée", ok: a.justified)
                    }
                    if !life.delays.isEmpty { SectionTitle("Retards") }
                    ForEach(life.delays) { d in
                        LifeRow(title: d.reason ?? "Retard", detail: (d.date?.fr(.dateTime.day().month(.wide).hour().minute()) ?? "") + " · \(d.minutes) min",
                                status: d.justified ? "Justifié" : "Non justifié", ok: d.justified)
                    }
                    if !life.punishments.isEmpty { SectionTitle("Punitions") }
                    ForEach(life.punishments) { p in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(p.title).font(.headline)
                            Text([p.date?.fr(.dateTime.day().month(.wide)), p.giver.isEmpty ? nil : "par \(p.giver)", p.minutes > 0 ? "\(p.minutes) min" : nil]
                                .compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                            if !p.reasons.isEmpty { Text(p.reasons.joined(separator: ", ")).font(.callout) }
                            if !p.circumstances.isEmpty { Text(p.circumstances).font(.callout).foregroundStyle(.secondary) }
                            if !p.workToDo.isEmpty { Text("À faire : " + p.workToDo).font(.callout.weight(.semibold)).foregroundStyle(Color.rose) }
                        }
                        .glassCard(tint: .red, radius: 20, padding: 14)
                    }
                    if !life.observations.isEmpty { SectionTitle("Observations et encouragements") }
                    ForEach(life.observations) { o in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(o.name).font(.headline)
                            Text([o.date?.fr(.dateTime.day().month(.wide)), o.subject?.capitalized(with: Date.frLocale)].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                            if !o.reason.isEmpty { Text(o.reason).font(.callout) }
                        }
                        .glassCard(radius: 20, padding: 14)
                    }
                    if !life.measures.isEmpty { SectionTitle("Mesures conservatoires") }
                    ForEach(life.measures) { m in
                        LifeRow(title: m.title, detail: m.reasons.joined(separator: ", "), status: m.date?.fr(.dateTime.day().month(.abbreviated)) ?? "", ok: false)
                    }
                } else if school.isLoading("life") {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                }
            }
            .padding()
        }
        .background(RoseBackground())
        .navigationTitle("Vie scolaire")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let list = school.periods?.notebook {
                ToolbarItem(placement: .topBarTrailing) {
                    PeriodMenu(list: list, selection: Binding(get: { period ?? list.current }, set: { value in period = value; Task { await school.loadSchoolLife(period: value) } }))
                }
            }
        }
        .task { await school.loadSchoolLife(period: period) }
        .refreshable { await school.loadSchoolLife(period: period) }
    }

    private func dateRange(_ start: Date?, _ end: Date?) -> String {
        guard let start else { return "" }
        guard let end, !Calendar.current.isDate(start, inSameDayAs: end) else { return start.fr(.dateTime.day().month(.wide)) }
        return "du " + start.fr(.dateTime.day().month(.abbreviated)) + " au " + end.fr(.dateTime.day().month(.abbreviated))
    }

    private func duration(days: Int, hours: Int, minutes: Int) -> String {
        if hours == 0 && minutes == 0 { return days > 1 ? "\(days) jours" : "1 jour" }
        return "\(hours) h" + (minutes > 0 ? String(format: "%02d", minutes) : "")
    }
}

private struct Counter: View {
    let value: Int
    let label: String
    let color: Color
    var body: some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.title.weight(.heavy).monospacedDigit()).foregroundStyle(value == 0 ? .secondary : color)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .glassCard(radius: 20, padding: 12)
    }
}

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.title3.weight(.bold)).padding(.top, 8) }
}

private struct LifeRow: View {
    let title: String
    let detail: String
    let status: String
    let ok: Bool
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title.capitalized(with: Date.frLocale)).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !status.isEmpty {
                Text(status).font(.caption.weight(.bold))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background((ok ? Color.green : Color.orange).opacity(0.25), in: .capsule)
                    .foregroundStyle(ok ? .green : .orange)
            }
        }
        .glassCard(radius: 20, padding: 12)
    }
}

// MARK: - Cahier de textes

struct LessonsView: View {
    @State private var school = SchoolStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ErrorLine(key: "lessons")
                let filled = school.lessonContents.filter { !$0.contents.isEmpty }
                if filled.isEmpty {
                    if school.isLoading("lessons") { ProgressView().frame(maxWidth: .infinity).padding(.top, 30) }
                    else { Placeholder(text: "Rien dans le cahier de textes ces deux dernières semaines.", icon: "text.book.closed") }
                }
                ForEach(filled) { lesson in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            RoundedRectangle(cornerRadius: 3).fill(Color(hex: lesson.color)).frame(width: 5, height: 30)
                            VStack(alignment: .leading) {
                                Text(lesson.subject.capitalized(with: Date.frLocale)).font(.headline)
                                Text(lesson.start.dayLabel + " · " + lesson.start.timeLabel).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        ForEach(lesson.contents, id: \.self) { c in
                            VStack(alignment: .leading, spacing: 4) {
                                if !c.title.isEmpty { Text(c.title).font(.callout.weight(.semibold)) }
                                if !c.description.isEmpty { Text(c.description).font(.callout).foregroundStyle(.white.opacity(0.85)) }
                                ForEach(c.files.compactMap { $0 }, id: \.self) { FileButton(file: $0) }
                            }
                        }
                    }
                    .glassCard(radius: 20, padding: 14)
                }
            }
            .padding()
        }
        .background(RoseBackground())
        .navigationTitle("Cahier de textes")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        let now = Date.now
        await school.loadLessonContents(from: Calendar.current.date(byAdding: .day, value: -14, to: now)!, to: now.addingTimeInterval(86_400))
    }
}

// MARK: - Messagerie

struct DiscussionsView: View {
    @State private var school = SchoolStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ErrorLine(key: "discussions")
                if school.discussions.isEmpty {
                    if school.isLoading("discussions") { ProgressView().frame(maxWidth: .infinity).padding(.top, 30) }
                    else { Placeholder(text: "Aucune discussion (ou messagerie désactivée par l'établissement).", icon: "bubble.left.and.bubble.right") }
                }
                ForEach(school.discussions) { d in
                    NavigationLink { DiscussionView(discussion: d) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(d.subject).font(.headline).lineLimit(1)
                                Text([d.creator, d.recipients].filter { !$0.isEmpty }.joined(separator: " → ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                if let date = d.date { Text(date.dayLabel).font(.caption2).foregroundStyle(.tertiary) }
                            }
                            Spacer()
                            if d.unread > 0 {
                                Text("\(d.unread)").font(.caption.weight(.heavy)).padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(Color.rose, in: .capsule).foregroundStyle(.black)
                            }
                        }
                        .glassCard(radius: 20, padding: 12)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .background(RoseBackground())
        .navigationTitle("Messagerie")
        .navigationBarTitleDisplayMode(.inline)
        .task { await school.loadDiscussions() }
        .refreshable { await school.loadDiscussions() }
    }
}

struct DiscussionView: View {
    let discussion: Discussion
    @State private var messages: [DiscussionMessage]?
    @State private var school = SchoolStore.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ErrorLine(key: "messages")
                if messages == nil { ProgressView().padding(.top, 30) }
                ForEach(messages ?? []) { m in
                    VStack(alignment: m.mine ? .trailing : .leading, spacing: 4) {
                        Text(m.author + (m.date.map { " · " + $0.fr(.dateTime.day().month(.abbreviated).hour().minute()) } ?? ""))
                            .font(.caption).foregroundStyle(.secondary)
                        Text(m.content).font(.callout)
                            .padding(12)
                            .background(m.mine ? Color.rose.opacity(0.35) : Color.white.opacity(0.08), in: .rect(cornerRadius: 18))
                        ForEach(m.files.compactMap { $0 }, id: \.self) { FileButton(file: $0) }
                    }
                    .frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
                }
            }
            .padding()
        }
        .background(RoseBackground())
        .navigationTitle(discussion.subject)
        .navigationBarTitleDisplayMode(.inline)
        .task { messages = await school.messages(of: discussion) ?? [] }
    }
}

// MARK: - Actualités

struct NewsView: View {
    @State private var school = SchoolStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ErrorLine(key: "news")
                if school.news.isEmpty {
                    if school.isLoading("news") { ProgressView().frame(maxWidth: .infinity).padding(.top, 30) }
                    else { Placeholder(text: "Aucune actualité pour le moment.", icon: "megaphone") }
                }
                ForEach(school.news) { n in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            if let category = n.category { Text(category).font(.caption.weight(.bold)).foregroundStyle(Color.rose) }
                            if n.kind == "survey" { Text("Sondage").font(.caption.weight(.bold)).foregroundStyle(.orange) }
                            Spacer()
                            if !n.read { Circle().fill(Color.rose).frame(width: 8, height: 8) }
                        }
                        Text(n.title).font(.headline)
                        Text([n.author, n.date?.fr(.dateTime.day().month(.wide))].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                        if !n.content.isEmpty { Text(n.content).font(.callout) }
                        ForEach(n.attachments.compactMap { $0 }, id: \.self) { FileButton(file: $0) }
                    }
                    .glassCard(radius: 20, padding: 14)
                }
            }
            .padding()
        }
        .background(RoseBackground())
        .navigationTitle("Actualités")
        .navigationBarTitleDisplayMode(.inline)
        .task { await school.loadNews() }
        .refreshable { await school.loadNews() }
    }
}

// MARK: - Cantine

struct MenusView: View {
    @State private var school = SchoolStore.shared

    private let names = ["entry": "Entrée", "main": "Plat", "side": "Accompagnement", "fromage": "Fromage", "dessert": "Dessert", "drink": "Boisson"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ErrorLine(key: "menus")
                let days = school.menus.filter { !$0.lunch.isEmpty || !$0.dinner.isEmpty }
                if days.isEmpty {
                    if school.isLoading("menus") { ProgressView().frame(maxWidth: .infinity).padding(.top, 30) }
                    else { Placeholder(text: "Pas de menu publié cette semaine.", icon: "fork.knife") }
                }
                ForEach(days) { day in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(day.date?.dayLabel ?? "").font(.headline).foregroundStyle(Color.rose)
                        meal("Midi", day.lunch)
                        meal("Soir", day.dinner)
                    }
                    .glassCard(radius: 20, padding: 14)
                }
            }
            .padding()
        }
        .background(RoseBackground())
        .navigationTitle("Cantine")
        .navigationBarTitleDisplayMode(.inline)
        .task { await school.loadMenus() }
        .refreshable { await school.loadMenus() }
    }

    @ViewBuilder private func meal(_ title: String, _ dishes: [MenuDay.Dish]) -> some View {
        if !dishes.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                ForEach(dishes, id: \.self) { dish in
                    HStack(alignment: .top) {
                        Text(names[dish.kind] ?? dish.kind).font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                        Text(dish.foods.joined(separator: ", ")).font(.callout)
                    }
                }
            }
        }
    }
}

/// Le bouton ⚙️ seulement quand l'écran est un onglet.
private struct OptionalSettingsButton: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.settingsButton() } else { content }
    }
}
