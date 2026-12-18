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
                .preferredColorScheme(.dark)
                .tint(.rose)
        }
        .onChange(of: phase) { _, newPhase in
            switch newPhase {
            case .active: Task { await model.sync() }
            case .background: AppModel.scheduleBackgroundRefresh()
            default: break
            }
        }
        .backgroundTask(.appRefresh(AppModel.refreshTaskID)) {
            AppModel.scheduleBackgroundRefresh()
            await AppModel.shared.sync(background: true)
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Devoirs", systemImage: "checklist") { HomeworkView() }
            Tab("Carnet", systemImage: "book.closed") { NotebookView() }
            Tab("Réglages", systemImage: "gearshape") { SettingsView() }
        }
    }
}
