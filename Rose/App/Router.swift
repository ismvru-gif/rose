import SwiftUI
import Observation

/// Où aller quand on touche un widget ou un raccourci de l'app.
@MainActor
@Observable
final class Router {
    static let shared = Router()

    var tab: RoseTab = RoseTab.visible.first ?? .homework
    /// Onglet masqué dans les réglages : il s'ouvre par-dessus.
    var covering: RoseTab?
    var homeworkID: String?
    var reviewing = false

    func open(_ target: RoseTab) {
        if RoseTab.visible.contains(target) { tab = target } else { covering = target }
    }

    func open(_ url: URL) {
        guard url.scheme == "rose" else { return }
        if url.host() == "reviser" { reviewing = true; return }
        Task {
            await closeSheets()
            switch url.host() {
            case "edt": open(.timetable)
            case "evals": open(.homework)
            case "eval":
                open(.homework)
                homeworkID = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value
            default: break
            }
        }
    }

    /// Une page ouverte par-dessus cacherait l'onglet demandé : on la referme d'abord.
    private func closeSheets() async {
        covering = nil
        reviewing = false
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        guard let root = windows.first?.rootViewController, root.presentedViewController != nil else { return }
        await withCheckedContinuation { done in root.dismiss(animated: true) { done.resume() } }
    }
}
