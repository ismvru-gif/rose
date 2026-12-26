import SwiftUI
import PhotosUI

/// Réglages › Personnalisation : couleurs, thème, police, fond, logo, matières, onglets.
struct PersonalizeView: View {
    @State private var look = Appearance.shared
    @State private var photo: PhotosPickerItem?
    @State private var custom = Appearance.shared.look.accentRGB.color
    @State private var icon = AppIcon.current

    private let swatches = [GridItem(.adaptive(minimum: 44), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PreviewCard()

                block("Couleur") {
                    LazyVGrid(columns: swatches, spacing: 14) {
                        ForEach(Appearance.accents, id: \.hex) { accent in
                            let on = look.look.accent == accent.hex
                            Button { choose(accent.hex) } label: {
                                Circle().fill(RGB(hex: accent.hex)!.color).frame(width: 44, height: 44)
                                    .overlay { if on { Image(systemName: "checkmark").font(.headline.weight(.heavy)).foregroundStyle(RGB(hex: accent.hex)!.ink) } }
                                    .overlay { Circle().strokeBorder(Color.primary.opacity(on ? 0.9 : 0.12), lineWidth: on ? 2.5 : 1) }
                            }
                            .buttonStyle(.plain).accessibilityLabel(accent.name).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    ColorPicker(selection: $custom, supportsOpacity: false) { Label("Ma couleur à moi", systemImage: "eyedropper.halffull") }
                        .onChange(of: custom) { _, new in let hex = RGB(new).hex; if hex != look.look.accent { look.look.accent = hex } }
                }

                block("Thème") {
                    HStack(spacing: 10) {
                        ForEach(SharedLook.Mode.allCases) { mode in
                            option(on: look.look.mode == mode) { look.look.mode = mode } label: {
                                VStack(spacing: 8) { Image(systemName: mode.icon).font(.title2); Text(mode.title).font(.subheadline.weight(.semibold)) }
                                    .frame(maxWidth: .infinity, minHeight: 64)
                            }
                        }
                    }
                }

                block("Fond d'écran") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(Appearance.Backdrop.allCases) { style in backdrop(style) }
                        }
                        .padding(.vertical, 2)
                    }
                    .contentMargins(.horizontal, 16, for: .scrollContent)
                    .padding(.horizontal, -16)
                    if look.backdrop == .surprise {
                        Button { look.seed = Int.random(in: 1...999_999); Haptics.tap() } label: {
                            Label("Lancer le dé", systemImage: "dice.fill").frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .buttonStyle(.glassProminent)
                    }
                    if look.backdrop == .photo, look.photo != nil {
                        slider("Voile", "circle.righthalf.filled", $look.veil, 0.2...0.85)
                        slider("Flou", "drop", $look.blur, 0...30)
                        HStack {
                            PhotosPicker("Changer de photo", selection: $photo, matching: .images)
                            Spacer()
                            Button("Retirer", role: .destructive) { look.setPhoto(nil) }
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }

                block("Écriture") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        ForEach(SharedLook.Letters.allCases) { letters in
                            option(on: look.look.letters == letters) { look.look.letters = letters } label: {
                                VStack(spacing: 4) {
                                    Text("Aa").font(.title.weight(.bold))
                                    Text(letters.title).font(.caption.weight(.semibold))
                                }
                                .fontDesign(letters.design).fontWidth(letters.width)
                                .frame(maxWidth: .infinity, minHeight: 66)
                            }
                        }
                    }
                }

                block("Logo de l'app") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                        ForEach(AppIcon.allCases) { choice in
                            Button {
                                // Le choix se voit tout de suite ; iOS confirme ensuite.
                                let before = icon
                                icon = choice; Haptics.tap()
                                Task { if await !choice.use() { icon = before } }
                            } label: {
                                VStack(spacing: 6) {
                                    Image("Logo-" + choice.rawValue).resizable().scaledToFit()
                                        .clipShape(.rect(cornerRadius: 15, style: .continuous))
                                        .overlay { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(icon == choice ? Color.rose : Color.primary.opacity(0.12), lineWidth: icon == choice ? 3 : 1) }
                                    Text(choice.title).font(.caption2.weight(.semibold)).foregroundStyle(icon == choice ? Color.rose : .secondary)
                                }
                            }
                            .buttonStyle(.plain).accessibilityLabel("Logo " + choice.title)
                        }
                    }
                }

                block("Contenu") {
                    link("Matières", "Nom, couleur et emoji de chacune", "paintpalette") { SubjectsView() }
                    link("Onglets", "Ordre, onglets cachés, noms", "square.grid.3x1.below.line.grid.1x2") { TabOrderView() }
                    HStack {
                        line("Moyennes", "chart.bar")
                        Spacer()
                        Picker("Moyennes", selection: $look.gradeScale) { ForEach(Appearance.GradeScale.allCases) { Text($0.title).tag($0) } }
                    }
                    Toggle(isOn: $look.weekView) { line("Emploi du temps à la semaine", "calendar") }
                    Toggle(isOn: $look.vibrates) { line("Petites vibrations", "iphone.radiowaves.left.and.right") }
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 40)
        }
        .background(RoseBackground())
        .navigationTitle("Personnalisation").navigationBarTitleDisplayMode(.inline)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { look.setPhoto(image) }
                photo = nil
            }
        }
    }

    // MARK: Morceaux

    private func choose(_ hex: String) {
        withAnimation(.snappy) { look.look.accent = hex }
        custom = RGB(hex: hex)!.color
        Haptics.tap()
    }

    private func block(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title3.weight(.bold))
            VStack(alignment: .leading, spacing: 16) { content() }.glassCard(radius: 26, padding: 16)
        }
    }

    private func option(on: Bool, _ action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button { withAnimation(.snappy) { action() }; Haptics.tap() } label: {
            label()
                .foregroundStyle(on ? Color.rose : Color.primary)
                .padding(8)
                .background(on ? Color.rose.opacity(0.16) : Color.primary.opacity(0.06), in: .rect(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(on ? Color.rose : .clear, lineWidth: 2) }
                .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private func backdrop(_ style: Appearance.Backdrop) -> some View {
        let on = look.backdrop == style
        let tile = VStack(spacing: 6) {
            ZStack {
                BackdropView(style: style)
                if style == .photo, look.photo == nil { Image(systemName: "photo.badge.plus").font(.title2).foregroundStyle(Color.rose) }
            }
            .frame(width: 78, height: 118).clipShape(.rect(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(on ? Color.rose : Color.primary.opacity(0.14), lineWidth: on ? 3 : 1) }
            Text(style.title).font(.caption.weight(.semibold)).foregroundStyle(on ? Color.rose : .secondary)
        }
        if style == .photo, look.photo == nil {
            PhotosPicker(selection: $photo, matching: .images) { tile }.buttonStyle(.plain)
        } else {
            Button { withAnimation(.easeInOut) { look.backdrop = style }; Haptics.tap() } label: { tile }.buttonStyle(.plain)
        }
    }

    private func slider(_ title: String, _ icon: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack(spacing: 14) {
            Label(title, systemImage: icon).frame(width: 92, alignment: .leading)
            Slider(value: value, in: range).accessibilityLabel(title)
        }
        .font(.subheadline)
    }

    /// Icônes de même largeur : les textes s'alignent.
    private func line(_ title: String, _ icon: String) -> some View {
        Label { Text(title) } icon: { Image(systemName: icon).frame(width: 28) }
    }

    private func link(_ title: String, _ detail: String, _ icon: String, @ViewBuilder _ destination: @escaping () -> some View) -> some View {
        NavigationLink(destination: destination) {
            HStack {
                Label { VStack(alignment: .leading, spacing: 1) { Text(title); Text(detail).font(.caption).foregroundStyle(.secondary) } } icon: { Image(systemName: icon).frame(width: 28) }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Aperçu en direct, avec un devoir et une éval d'exemple.
private struct PreviewCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("APERÇU").font(.caption2.weight(.heavy)).tracking(1.4).foregroundStyle(Color.rose)
                Spacer()
                EvalBadge()
            }
            Text(Subjects.title("MATHEMATIQUES")).font(.title.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(Color.rose)
                Text("Exercices 12 à 15 page 48").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .glassCard(tint: .rose, radius: 28, padding: 18)
        .padding(.top, 8)
    }
}

// MARK: - Logos

enum AppIcon: String, CaseIterable, Identifiable {
    case rose, violet, bleu, menthe, or, rouge, nuit, blanc
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rose: "Rose"
        case .violet: "Violette"
        case .bleu: "Bleuet"
        case .menthe: "Menthe"
        case .or: "Or"
        case .rouge: "Cerise"
        case .nuit: "Argent"
        case .blanc: "Blanche"
        }
    }
    private var fileName: String? { self == .rose ? nil : "AppIcon-" + rawValue }

    @MainActor static var current: AppIcon { allCases.first { $0.fileName == UIApplication.shared.alternateIconName } ?? .rose }

    @MainActor func use() async -> Bool {
        guard UIApplication.shared.supportsAlternateIcons else { return false }
        do { try await UIApplication.shared.setAlternateIconName(fileName); return true } catch { return false }
    }
}

// MARK: - Matières

struct SubjectsView: View {
    @State private var look = Appearance.shared
    @State private var school = SchoolStore.shared
    @Environment(AppModel.self) private var model
    @State private var editing: SubjectID?

    private struct SubjectID: Identifiable { let id: String; let color: String? }

    /// Toutes les matières vues dans les devoirs, l'emploi du temps et les notes.
    private var all: [(name: String, color: String?)] {
        var found: [String: (String, String?)] = [:]
        let pairs = school.lessons.filter { $0.kind == "lesson" }.map { ($0.subject, $0.color) }
            + model.homework.map { ($0.subject, $0.colorHex) }
            + (school.currentGrades?.subjects.map { ($0.name, $0.color) } ?? [])
        for (name, color) in pairs where !name.isEmpty {
            let key = SubjectText.key(name)
            if found[key] == nil || (found[key]?.1 == nil && color != nil) { found[key] = (name, color) }
        }
        return found.values.sorted { Subjects.name($0.0).localizedCompare(Subjects.name($1.0)) == .orderedAscending }.map { ($0.0, $0.1) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: $look.showsEmojis) { Label("Emoji devant chaque matière", systemImage: "face.smiling") }
                    .glassCard(radius: 20, padding: 14)
                if all.isEmpty {
                    Placeholder(text: "Tes matières apparaîtront ici après la première synchro avec Pronote.", icon: "paintpalette")
                }
                ForEach(all, id: \.name) { subject in
                    Button { editing = SubjectID(id: subject.name, color: subject.color) } label: {
                        HStack(spacing: 14) {
                            Text(Subjects.emoji(subject.name) ?? "").font(.title2).frame(width: 44, height: 44)
                                .background(Subjects.color(subject.name, subject.color).opacity(0.28), in: .circle)
                            Text(Subjects.name(subject.name)).font(.headline).multilineTextAlignment(.leading)
                            Spacer()
                            Circle().fill(Subjects.color(subject.name, subject.color)).frame(width: 16, height: 16)
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                        }
                        .glassCard(radius: 20, padding: 12)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                if !look.subjects.isEmpty {
                    Button("Tout remettre comme au départ", systemImage: "arrow.counterclockwise") { look.resetSubjects() }
                        .font(.subheadline).frame(maxWidth: .infinity).padding(.top, 8)
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 40)
        }
        .background(RoseBackground())
        .navigationTitle("Matières").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { SubjectEditor(raw: $0.id, pronote: $0.color).presentationDetents([.large]) }
    }
}

struct SubjectEditor: View {
    let raw: String
    let pronote: String?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var emoji = ""
    @State private var color: String?

    private static let emojis = ["📐", "➗", "🧮", "🧪", "⚗️", "🔬", "🧲", "🔭", "🌱", "🧬", "🦠", "🌍", "🗺️", "🏰", "⚖️", "📖", "✍️", "🎭", "🤔", "🇬🇧", "🇺🇸", "🇪🇸", "🇩🇪", "🇮🇹",
                                 "🏛️", "📈", "💼", "💻", "🤖", "⚙️", "🔧", "🎨", "🎵", "🎸", "🎬", "🏃", "⚽️", "🏀", "🏊", "💬", "🤝", "🧭", "💡", "🔥", "⭐️", "🌸", "😴", "💀"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(spacing: 14) {
                        Text(emoji.isEmpty ? "📚" : emoji).font(.system(size: 54)).frame(width: 104, height: 104)
                            .background((RGB(hex: color ?? pronote)?.color ?? .rose).opacity(0.35), in: .circle)
                            .overlay { Circle().strokeBorder(RGB(hex: color ?? pronote)?.color ?? .rose, lineWidth: 3) }
                        TextField(SubjectText.pretty(raw), text: $name).font(.title2.weight(.bold)).multilineTextAlignment(.center).submitLabel(.done)
                            .padding(.vertical, 10).padding(.horizontal, 40)
                            .background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 16))
                            .overlay(alignment: .trailing) { Image(systemName: "pencil").foregroundStyle(.secondary).padding(.trailing, 14).allowsHitTesting(false) }
                        Text("Sur Pronote : \(raw)").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Couleur").font(.headline)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 7), spacing: 12) {
                            swatch(nil)
                            ForEach(SubjectText.palette, id: \.self) { swatch($0) }
                        }
                    }
                    .glassCard(radius: 24)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Emoji").font(.headline)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 10) {
                            ForEach(Self.emojis, id: \.self) { choice in
                                Button { emoji = choice; Haptics.tap() } label: {
                                    Text(choice).font(.title2).frame(maxWidth: .infinity).padding(.vertical, 5)
                                        .background(emoji == choice ? Color.rose.opacity(0.3) : .clear, in: .rect(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        HStack {
                            Text("Un autre emoji").font(.subheadline)
                            Spacer()
                            TextField("🙂", text: $emoji).font(.title3).multilineTextAlignment(.center).frame(width: 64).padding(.vertical, 6)
                                .background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 12))
                        }
                            .onChange(of: emoji) { _, new in if new.count > 1, let last = new.last { emoji = String(last) } }
                    }
                    .glassCard(radius: 24)
                }
                .padding(18)
            }
            .background(RoseBackground())
            .navigationTitle("Personnaliser").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enregistrer") { save() } }
            }
        }
        .onAppear {
            let style = Subjects.style(raw)
            name = style?.name ?? ""
            emoji = style?.emoji ?? SubjectText.emoji(for: raw) ?? ""
            color = style?.color
        }
    }

    private func swatch(_ hex: String?) -> some View {
        Button { color = hex; Haptics.tap() } label: {
            Circle().fill(RGB(hex: hex ?? pronote)?.color ?? .rose).frame(width: 34, height: 34)
                .overlay { if hex == nil { Text("P").font(.caption.weight(.heavy)).foregroundStyle(RGB(hex: pronote)?.ink ?? .black) } }
                .overlay { Circle().strokeBorder(Color.primary, lineWidth: color == hex ? 3 : 0) }
        }
        .buttonStyle(.plain).accessibilityLabel(hex == nil ? "Couleur de Pronote" : "Couleur \(hex!)")
    }

    private func save() {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines), symbol = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        Appearance.shared.setSubject(raw, SubjectStyle(name: typed.isEmpty || typed == SubjectText.pretty(raw) ? nil : typed,
                                                       emoji: symbol.isEmpty || symbol == SubjectText.emoji(for: raw) ? nil : symbol, color: color))
        Haptics.success()
        dismiss()
    }
}
