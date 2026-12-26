import SwiftUI

/// Onglet « Notes » : moyenne générale, moyennes par matière, notes, bulletins (toutes les périodes) et compétences.
struct GradesView: View {
    @Environment(AppModel.self) private var model
    @State private var school = SchoolStore.shared
    @State private var section: Section = .grades
    @State private var gradesPeriod: String?
    @State private var bookPeriod: String?
    @State private var skillsPeriod: String?
    @State private var showLogin = false

    enum Section: String, CaseIterable, Identifiable {
        case grades = "Notes", subjects = "Matières", gradebook = "Bulletins", skills = "Compétences"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !model.isLoggedIn {
                        ConnectCard { showLogin = true }
                    } else {
                        ReconnectBanner()
                        Picker("Rubrique", selection: $section) {
                            ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)

                        switch section {
                        case .grades, .subjects: gradesContent
                        case .gradebook: GradebookSection(period: $bookPeriod)
                        case .skills: SkillsSection(period: $skillsPeriod)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
            }
            .background(RoseBackground())
            .navigationTitle("Notes")
            .settingsButton()
            .toolbar {
                if model.isLoggedIn, let list = periodList {
                    ToolbarItem(placement: .topBarTrailing) {
                        PeriodMenu(list: list, selection: periodBinding)
                    }
                }
            }
            .refreshable { await reload() }
            .task(id: section) { await reload(onlyIfEmpty: true) }
            .sheet(isPresented: $showLogin) { LoginView() }
        }
    }

    // MARK: Période choisie pour la rubrique affichée

    private var periodList: PeriodList? {
        switch section {
        case .grades, .subjects: school.periods?.grades
        case .gradebook: school.periods?.gradebook
        case .skills: school.periods?.evaluations
        }
    }

    private var periodBinding: Binding<String?> {
        switch section {
        case .grades, .subjects: Binding(get: { gradesPeriod ?? school.periods?.grades?.current }, set: { value in gradesPeriod = value; Task { await school.loadGrades(period: value) } })
        case .gradebook: Binding(get: { bookPeriod ?? school.periods?.gradebook?.current }, set: { value in bookPeriod = value; Task { await school.loadGradebook(period: value) } })
        case .skills: Binding(get: { skillsPeriod ?? school.periods?.evaluations?.current }, set: { value in skillsPeriod = value; Task { await school.loadEvaluations(period: value) } })
        }
    }

    private func reload(onlyIfEmpty: Bool = false) async {
        guard model.isLoggedIn else { return }
        switch section {
        case .grades, .subjects:
            if onlyIfEmpty && overview != nil { return }
            await school.loadGrades(period: gradesPeriod)
        case .gradebook:
            await school.loadGradebook(period: bookPeriod)
        case .skills:
            await school.loadEvaluations(period: skillsPeriod)
        }
    }

    private var overview: GradesOverview? {
        if let id = gradesPeriod ?? school.periods?.grades?.current, let value = school.grades[id] { return value }
        return gradesPeriod == nil ? school.currentGrades : nil
    }

    // MARK: Notes et matières

    @ViewBuilder private var gradesContent: some View {
        ErrorLine(key: "grades")
        if let overview {
            AverageHeader(overall: overview.overall, classOverall: overview.classOverall)
            if section == .grades {
                if overview.grades.isEmpty { Placeholder(text: "Aucune note pour cette période.", icon: "pencil.and.list.clipboard") }
                ForEach(overview.grades.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }) { grade in
                    NavigationLink { GradeDetail(grade: grade, subjectColor: color(for: grade, in: overview)) } label: {
                        GradeRow(grade: grade, color: color(for: grade, in: overview))
                    }
                    .buttonStyle(.plain)
                }
            } else {
                ForEach(overview.subjects, id: \.stableID) { subject in
                    NavigationLink {
                        SubjectDetail(subject: subject, grades: overview.grades.filter { $0.subjectID == subject.id || $0.subject == subject.name })
                    } label: { SubjectRow(subject: subject) }
                    .buttonStyle(.plain)
                }
            }
        } else if school.isLoading("grades") {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
        }
    }

    private func color(for grade: Grade, in overview: GradesOverview) -> Color {
        Subjects.color(grade.subject, overview.subjects.first { $0.id == grade.subjectID || $0.name == grade.subject }?.color)
    }
}

// MARK: - Éléments communs

/// Choix de la période (trimestre, semestre…), dans la barre du haut.
struct PeriodMenu: View {
    let list: PeriodList
    @Binding var selection: String?

    var body: some View {
        Menu {
            Picker("Période", selection: $selection) {
                ForEach(list.periods) { Text($0.name).tag(Optional($0.id)) }
            }
        } label: {
            Label(list.periods.first { $0.id == selection }?.name ?? "Période", systemImage: "calendar")
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(.semibold))
        }
    }
}

struct ErrorLine: View {
    let key: String
    @State private var school = SchoolStore.shared
    var body: some View {
        if let error = school.errors[key] {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .glassCard(tint: .orange, radius: 18, padding: 12)
        }
    }
}

struct Placeholder: View {
    let text: String
    let icon: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.largeTitle).foregroundStyle(Color.rose)
            Text(text).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }
}

/// Couleur d'une note sur 20 : rouge sous 10, orange jusqu'à 12, rose au-dessus, vert à partir de 16.
func gradeColor(_ on20: Double?) -> Color {
    guard let on20 else { return .secondary }
    switch on20 {
    case ..<10: return .red
    case ..<12: return .orange
    case ..<16: return .rose
    default: return .green
    }
}

struct AverageHeader: View {
    let overall: GradeValue?
    let classOverall: GradeValue?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Moyenne générale").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(ScaledGrade(overall?.points, label: overall?.label).value)
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(gradeColor(overall?.points))
                        .contentTransition(.numericText())
                    Text(ScaledGrade(overall?.points, label: overall?.label).suffix).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let classOverall {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Classe").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(ScaledGrade(classOverall.points, label: classOverall.label).value).font(.title3.weight(.bold).monospacedDigit())
                    if Appearance.shared.gradeScale == .twenty, let me = overall?.points, let them = classOverall.points {
                        let gap = me - them
                        Text((gap >= 0 ? "+" : "") + String(format: "%.2f", gap).replacingOccurrences(of: ".", with: ","))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(gap >= 0 ? .green : .red)
                    }
                }
            }
        }
        .glassCard(tint: .rose, radius: 22, padding: 14)
    }
}

struct GradeRow: View {
    let grade: Grade
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 5, height: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(Subjects.title(grade.subject)).font(.headline).lineLimit(1)
                Text([grade.comment.isEmpty ? nil : grade.comment, grade.date.map { $0.fr(.dateTime.day().month(.abbreviated)) }]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(grade.value?.label ?? "–").font(.title3.weight(.heavy).monospacedDigit()).foregroundStyle(gradeColor(grade.on20))
                    if grade.value?.points != nil, let out = grade.outOf?.label { Text("/" + out).font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
                }
                if grade.coefficient != 1 { Text("coef. " + String(format: "%g", grade.coefficient)).font(.caption2).foregroundStyle(.secondary) }
                if grade.isBonus { Text("bonus").font(.caption2.weight(.bold)).foregroundStyle(.green) }
                if grade.isOptional { Text("facultative").font(.caption2.weight(.bold)).foregroundStyle(.secondary) }
            }
        }
        .glassCard(radius: 20, padding: 12)
    }
}

struct GradeDetail: View {
    let grade: Grade
    let subjectColor: Color

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Subjects.title(grade.subject)).font(.title2.weight(.bold))
                    if !grade.comment.isEmpty { Text(grade.comment).foregroundStyle(.secondary) }
                    if let date = grade.date { Text(date.dayLabel).font(.subheadline).foregroundStyle(.secondary) }
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(grade.value?.label ?? "–").font(.system(size: 56, weight: .heavy, design: .rounded)).foregroundStyle(gradeColor(grade.on20))
                    if grade.value?.points != nil { Text("/" + (grade.outOf?.label ?? "20")).font(.title2.weight(.semibold)).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(tint: subjectColor)

                VStack(spacing: 10) {
                    StatLine(label: "Moyenne de la classe", value: grade.average?.label)
                    StatLine(label: "Meilleure note", value: grade.max?.label)
                    StatLine(label: "Moins bonne note", value: grade.min?.label)
                    StatLine(label: "Coefficient", value: String(format: "%g", grade.coefficient))
                }
                .glassCard()

                if grade.subjectFile != nil || grade.correctionFile != nil {
                    VStack(alignment: .leading, spacing: 10) {
                        if let file = grade.subjectFile { FileButton(file: file, title: "Sujet") }
                        if let file = grade.correctionFile { FileButton(file: file, title: "Corrigé") }
                    }
                    .glassCard()
                }
            }
            .padding()
        }
        .background(RoseBackground())
        .navigationTitle("Note")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct StatLine: View {
    let label: String
    let value: String?
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value ?? "–").font(.body.weight(.semibold).monospacedDigit())
        }
    }
}

/// Pièce jointe Pronote (sujet, corrigé, bulletin PDF…) ouverte dans Safari.
struct FileButton: View {
    let file: PronoteFile
    var title: String? = nil
    var body: some View {
        if let url = URL(string: file.url) {
            Link(destination: url) {
                Label(title ?? file.name, systemImage: file.name.lowercased().hasSuffix(".pdf") || title != nil ? "doc.richtext" : "paperclip")
                    .font(.callout.weight(.semibold))
            }
        }
    }
}

/// Une moyenne dans l'échelle choisie (Personnalisation › Moyennes). Les notes des profs restent telles quelles.
struct ScaledGrade {
    var value: String
    var suffix = ""

    init(_ on20: Double?, label: String?) {
        guard let on20 else { value = label ?? "–"; return }
        func number(_ v: Double) -> String { String(format: "%.2f", v).replacingOccurrences(of: ".", with: ",") }
        switch Appearance.shared.gradeScale {
        case .twenty: value = label ?? number(on20); suffix = "/20"
        case .ten: value = number(on20 / 2); suffix = "/10"
        case .percent: value = String(Int((on20 * 5).rounded())); suffix = " %"
        case .letters:
            // Repères courants : A à partir de 16, B 14, C 12, D 10, E 8, puis F.
            value = on20 >= 16 ? "A" : on20 >= 14 ? "B" : on20 >= 12 ? "C" : on20 >= 10 ? "D" : on20 >= 8 ? "E" : "F"
        }
    }
}

struct SubjectRow: View {
    let subject: SubjectAverage

    private func scaled(_ grade: GradeValue) -> String {
        let grade = ScaledGrade(grade.points.map { $0 / (subject.outOf?.points ?? 20) * 20 }, label: grade.label)
        return Appearance.shared.gradeScale == .percent ? grade.value + grade.suffix : grade.value
    }

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3).fill(Subjects.color(subject.name, subject.color)).frame(width: 5, height: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(Subjects.title(subject.name)).font(.headline).lineLimit(2)
                HStack(spacing: 10) {
                    if let c = subject.classAverage { Text("Classe \(scaled(c))") }
                    if let mn = subject.min, let mx = subject.max { Text("\(scaled(mn)) – \(scaled(mx))") }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(subject.student.map(scaled) ?? "–")
                .font(.title2.weight(.heavy).monospacedDigit())
                .foregroundStyle(gradeColor(subject.student?.points.map { p in p / (subject.outOf?.points ?? 20) * 20 }))
        }
        .glassCard(radius: 20, padding: 12)
    }
}

struct SubjectDetail: View {
    let subject: SubjectAverage
    let grades: [Grade]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SubjectRow(subject: subject)
                if grades.count > 1 { GradeChart(grades: grades) }
                ForEach(grades.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }) { grade in
                    NavigationLink { GradeDetail(grade: grade, subjectColor: Subjects.color(subject.name, subject.color)) } label: {
                        GradeRow(grade: grade, color: Subjects.color(subject.name, subject.color))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .background(RoseBackground())
        .navigationTitle(Subjects.title(subject.name))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Petite courbe des notes (sur 20) dans l'ordre des dates.
struct GradeChart: View {
    let grades: [Grade]
    var body: some View {
        let points = grades.compactMap { g in g.on20.map { (g.date ?? .distantPast, $0) } }.sorted { $0.0 < $1.0 }
        VStack(alignment: .leading, spacing: 8) {
            Text("Évolution").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                let step = points.count > 1 ? w / CGFloat(points.count - 1) : 0
                let y = { (v: Double) in h - CGFloat(v / 20) * h }
                ZStack {
                    Path { p in p.move(to: CGPoint(x: 0, y: y(10))); p.addLine(to: CGPoint(x: w, y: y(10))) }
                        .stroke(Color.primary.opacity(0.15), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    Path { p in
                        for (i, point) in points.enumerated() {
                            let pt = CGPoint(x: CGFloat(i) * step, y: y(point.1))
                            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
                        }
                    }
                    .stroke(Color.rose, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    ForEach(Array(points.enumerated()), id: \.offset) { i, point in
                        Circle().fill(gradeColor(point.1)).frame(width: 9, height: 9)
                            .position(x: CGFloat(i) * step, y: y(point.1))
                    }
                }
            }
            .frame(height: 110)
        }
        .glassCard()
    }
}

// MARK: - Bulletins

struct GradebookSection: View {
    @Binding var period: String?
    @State private var school = SchoolStore.shared

    private var book: Gradebook? {
        guard let id = period ?? school.periods?.gradebook?.current else { return nil }
        return school.gradebooks[id]
    }

    var body: some View {
        ErrorLine(key: "gradebook")
        if let list = school.periods?.gradebook, list.periods.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(list.periods) { p in
                        let selected = (period ?? list.current) == p.id
                        Button(p.name) {
                            period = p.id
                            Task { await school.loadGradebook(period: p.id) }
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(selected ? Color.rose : Color.primary.opacity(0.08), in: .capsule)
                        .foregroundStyle(selected ? Color.onRose : Color.primary)
                    }
                }
            }
        }
        if let book {
            if !book.available {
                Placeholder(text: book.message ?? "Le bulletin de cette période n'est pas encore publié.", icon: "doc.text.magnifyingglass")
            } else {
                if let avg = book.computedAverage {
                    AverageHeader(overall: GradeValue(points: avg, label: String(format: "%.2f", avg).replacingOccurrences(of: ".", with: ",")),
                                  classOverall: nil)
                }
                if let pdf = book.pdf { FileButton(file: PronoteFile(name: "bulletin.pdf", url: pdf), title: "Ouvrir le bulletin officiel (PDF)").glassCard(tint: .rose, radius: 18, padding: 14) }
                ForEach(book.assessments, id: \.self) { a in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(a.name).font(.subheadline.weight(.bold)).foregroundStyle(Color.rose)
                        Text(a.value).font(.callout)
                    }
                    .glassCard(radius: 20, padding: 14)
                }
                ForEach(book.subjects) { s in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Subjects.title(s.name)).font(.headline)
                                if !s.teachers.isEmpty { Text(s.teachers.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(s.student.map { String(format: "%.2f", $0).replacingOccurrences(of: ".", with: ",") } ?? "–")
                                    .font(.title3.weight(.heavy).monospacedDigit()).foregroundStyle(gradeColor(s.student))
                                if let c = s.classAverage { Text("classe " + String(format: "%.2f", c).replacingOccurrences(of: ".", with: ",")).font(.caption2).foregroundStyle(.secondary) }
                            }
                        }
                        ForEach(s.assessments, id: \.self) { text in
                            Text("« \(text) »").font(.callout).italic().foregroundStyle(.primary.opacity(0.85))
                        }
                    }
                    .glassCard(radius: 20, padding: 14)
                }
            }
        } else if school.isLoading("gradebook") {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
        }
    }
}

// MARK: - Compétences

struct SkillsSection: View {
    @Binding var period: String?
    @State private var school = SchoolStore.shared

    private var list: [Evaluation]? {
        guard let id = period ?? school.periods?.evaluations?.current else { return nil }
        return school.evaluations[id]
    }

    var body: some View {
        ErrorLine(key: "evaluations")
        if let list {
            if list.isEmpty { Placeholder(text: "Aucune évaluation de compétences pour cette période.", icon: "star.circle") }
            ForEach(list.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }) { e in
                VStack(alignment: .leading, spacing: 8) {
                    Text(Subjects.title(e.subject)).font(.caption.weight(.bold)).foregroundStyle(Color.rose)
                    Text(e.name).font(.headline)
                    Text([e.teacher, e.date?.fr(.dateTime.day().month(.wide))].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(e.skills, id: \.self) { k in
                        HStack(alignment: .top, spacing: 10) {
                            Text(k.abbreviation.isEmpty ? "•" : k.abbreviation)
                                .font(.caption.weight(.heavy)).frame(width: 30, height: 24)
                                .background(skillColor(k.abbreviation), in: .rect(cornerRadius: 7))
                                .foregroundStyle(.black)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(k.item.isEmpty ? k.domain : k.item).font(.callout)
                                Text(k.level).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .glassCard(radius: 20, padding: 14)
            }
        } else if school.isLoading("evaluations") {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
        }
    }

    private func skillColor(_ abbreviation: String) -> Color {
        switch abbreviation.uppercased() {
        case "A+", "A", "TB": return .green
        case "B", "AB": return .rose
        case "C", "I": return .orange
        case "D": return .red
        default: return Color.primary.opacity(0.6)
        }
    }
}
