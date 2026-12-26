import SwiftUI

@main
struct RoseApp: App {
    @State private var model = AppModel.shared
    @State private var notebook = NotebookStore()
    @Environment(\.scenePhase) private var phase

    init() {
        Notifier.shared.setUp()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(notebook)
                .tint(.rose)
                .fontDesign(Appearance.shared.look.letters.design)
                .fontWidth(Appearance.shared.look.letters.width)
                .onOpenURL { Router.shared.open($0) }
        }
        .onChange(of: phase) { _, newPhase in
            switch newPhase {
            case .active:
                Appearance.shared.apply()
                WidgetBridge.notebook = notebook
                model.reloadIfEmpty()
                notebook.reloadIfEmpty()
                SchoolStore.shared.reloadIfEmpty()
                WidgetBridge.changed()
                Task { await model.sync(.opened) }
            case .background: AppModel.scheduleBackgroundRefresh()
            default: break
            }
        }
        .backgroundTask(.appRefresh(AppModel.refreshTaskID)) {
            AppModel.scheduleBackgroundRefresh()
            await AppModel.shared.sync(.background)
        }
    }
}

struct RootView: View {
    @AppStorage(RoseTab.storageKey) private var order = RoseTab.defaultOrder
    @AppStorage(DailyQuote.settingKey) private var showQuote = true
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = Router.shared
    private var look: Appearance { Appearance.shared }
    @State private var quote: String?
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        TabView(selection: $router.tab) {
            ForEach(RoseTab.list(from: order).filter { !look.hiddenTabs.contains($0.rawValue) }) { tab in
                Tab(value: tab) { tab.screen } label: {
                    if look.showsTabNames { Label(tab.title, systemImage: tab.icon) }
                    else { Image(systemName: tab.icon).accessibilityLabel(tab.title) }
                }
            }
        }
        .tabBarMinimizeBehavior(look.shrinksTabBar ? .onScrollDown : .never)
        .sheet(item: $router.covering) { tab in tab.screen }
        .sheet(isPresented: $router.reviewing) { QuickReviewView() }
        .overlay(alignment: .top) {
            if let quote {
                QuoteBanner(text: quote)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { dismissQuote() }
                    .gesture(DragGesture(minimumDistance: 10).onEnded { if $0.translation.height < 0 { dismissQuote() } })
            }
        }
        // À chaque ouverture (lancement ou retour dans l'app) : la phrase du jour, quelques secondes.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { presentQuote() }
        }
    }

    private func presentQuote() {
        guard showQuote, quote == nil else { return }
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { quote = DailyQuote.today }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            dismissQuote()
        }
    }

    private func dismissQuote() {
        withAnimation(.easeInOut(duration: 0.3)) { quote = nil }
    }
}

private struct QuoteBanner: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("🌸").font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("PHRASE DU JOUR")
                    .font(.caption2.weight(.heavy))
                    .tracking(1)
                    .foregroundStyle(Color.rose)
                Text(text)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .glassEffect(.regular.tint(Color.rose.opacity(0.25)), in: .rect(cornerRadius: 22))
        .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
    }
}

/// Une phrase motivante par jour : la même toute la journée, une autre le lendemain.
enum DailyQuote {
    static let settingKey = "rose.dailyQuote"

    static var today: String { phrase(for: .now) }

    static func phrase(for date: Date) -> String {
        let day = Int(Calendar.current.startOfDay(for: date).timeIntervalSince1970 / 86_400 + 0.5)
        // Pas premier avec le nombre de phrases : on fait le tour de toutes avant de revoir la même,
        // sans les enchaîner dans l'ordre de la liste.
        return phrases[(day * 17) % phrases.count]
    }

    static let phrases = [
        "Un petit pas aujourd'hui, c'est déjà mieux qu'hier.",
        "Pas besoin que ce soit parfait, juste de commencer.",
        "Dix minutes de révision valent mieux que zéro.",
        "Chaque note est une étape, pas une étiquette.",
        "Tu as déjà réussi des choses que tu croyais impossibles.",
        "Range ton téléphone 25 minutes, puis récompense-toi.",
        "Les efforts d'aujourd'hui, c'est le calme du jour du contrôle.",
        "Une mauvaise note ne dit rien de ce que tu vaux.",
        "Commence par le plus dur, le reste paraîtra facile.",
        "Respire. Une chose à la fois.",
        "Tu progresses même quand tu ne le vois pas.",
        "Fais-le pour la version de toi de la semaine prochaine.",
        "Poser une question en cours, c'est du courage, pas de la honte.",
        "Le plus dur, c'est d'ouvrir le cahier. Après, ça roule.",
        "Bois de l'eau, dors bien, tes neurones te diront merci.",
        "Aujourd'hui, essaie de comprendre plutôt que d'apprendre par cœur.",
        "Tu en sais plus que tu ne le penses.",
        "Les grandes réussites sont faites de petites habitudes.",
        "Pas de comparaison : ton seul rival, c'est toi d'hier.",
        "Un exercice de plus, et ta soirée sera plus légère.",
        "Se tromper, c'est apprendre en vrai.",
        "Ton futur toi te regarde. Fais-lui plaisir.",
        "Une liste, un objectif, et on y va.",
        "Même lentement, tu avances.",
        "Le stress, c'est de l'énergie : sers-t'en.",
        "Termine une chose avant d'en commencer une autre.",
        "Tu as le droit de faire une pause. Pas d'abandonner.",
        "Relis ton cours ce soir, merci-toi demain matin.",
        "Les petites victoires comptent aussi. Célèbre-les.",
        "Ce n'est pas une montagne, c'est plein de petites marches.",
        "Regarde le chemin parcouru : il est déjà beau.",
        "Aujourd'hui est une bonne journée pour bien faire.",
        "Concentre-toi sur ce que tu peux contrôler.",
        "La motivation vient en faisant, pas en attendant.",
        "Un DS n'est qu'un DS. Tu en as déjà réussi plein.",
        "Organise ta journée, sinon elle s'organise sans toi.",
        "Laisse-toi le temps, tu apprends.",
        "Le travail régulier bat le talent qui ne travaille pas.",
        "Prends soin de toi : un esprit reposé retient mieux.",
        "Fais de ton mieux, pas de ton maximum épuisé.",
        "Ce que tu révises aujourd'hui, tu ne le stresseras pas demain.",
        "Tu n'es pas en retard, tu es sur ton chemin.",
        "Commence petit, mais commence aujourd'hui.",
        "Chaque jour est une page blanche. Écris-la bien.",
        "Les doutes passent, les efforts restent.",
        "Un sourire en arrivant en cours, ça change la journée.",
        "Tu es capable de beaucoup plus que tu ne crois.",
        "Un pas après l'autre, jusqu'aux vacances.",
        "Explique la leçon à voix haute : si tu sais l'expliquer, tu la sais.",
        "Ton effort compte, même quand la note ne suit pas encore.",
        "La constance, c'est ton super-pouvoir.",
        "Aujourd'hui, une chose bien faite suffit.",
        "Garde la tête haute, tu fais de ton mieux.",
    ]
}

/// Les onglets de Rose, dans l'ordre choisi dans Réglages › Onglets.
enum RoseTab: String, CaseIterable, Identifiable, Hashable {
    case homework, grades, timetable, school, notebook

    static let storageKey = "rose.tabOrder"
    static var defaultOrder: String { allCases.map(\.rawValue).joined(separator: ",") }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .homework: "Devoirs"
        case .grades: "Notes"
        case .timetable: "EDT"
        case .school: "École"
        case .notebook: "Réviser"
        }
    }

    var icon: String {
        switch self {
        case .homework: "checklist"
        case .grades: "chart.bar.doc.horizontal"
        case .timetable: "calendar.day.timeline.left"
        case .school: "graduationcap"
        case .notebook: "sparkles.rectangle.stack"
        }
    }

    @MainActor @ViewBuilder var screen: some View {
        switch self {
        case .homework: HomeworkView()
        case .grades: GradesView()
        case .timetable: NavigationStack { TimetableView(asTab: true) }
        case .school: SchoolView()
        case .notebook: NotebookView()
        }
    }

    /// Ordre enregistré ; un onglet inconnu est ignoré et un onglet manquant revient à la fin.
    static func list(from stored: String) -> [RoseTab] {
        var tabs: [RoseTab] = []
        for name in stored.split(separator: ",") {
            if let tab = RoseTab(rawValue: String(name)), !tabs.contains(tab) { tabs.append(tab) }
        }
        // Un onglet ajouté dans une nouvelle version se place à sa position de départ.
        for (index, tab) in allCases.enumerated() where !tabs.contains(tab) {
            tabs.insert(tab, at: min(index, tabs.count))
        }
        return tabs
    }

    static var saved: [RoseTab] { list(from: UserDefaults.standard.string(forKey: storageKey) ?? defaultOrder) }
    /// Les onglets affichés en bas, dans l'ordre.
    static var visible: [RoseTab] { saved.filter { !Appearance.shared.hiddenTabs.contains($0.rawValue) } }
}
