import SwiftUI
import BackgroundTasks

/// État principal : devoirs Pronote + réglages.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()
    nonisolated static let refreshTaskID = "com.rose.refresh"

    // Devoirs
    private(set) var homework: [Homework] = JSONStore.load([Homework].self, from: "homework") ?? []
    private(set) var syncing = false
    var lastError: String?
    private(set) var lastSync: Date? = UserDefaults.standard.object(forKey: "rose.lastSync") as? Date
    private(set) var studentName: String? = UserDefaults.standard.string(forKey: "rose.student")

    /// Corrections manuelles « éval / pas éval »
    private(set) var evalOverrides: [String: Bool] = JSONStore.load([String: Bool].self, from: "overrides") ?? [:]

    // Réglages
    var calendarEnabled: Bool = UserDefaults.standard.bool(forKey: "rose.calendar") {
        didSet { UserDefaults.standard.set(calendarEnabled, forKey: "rose.calendar") }
    }
    var evalReminders: Bool = UserDefaults.standard.object(forKey: "rose.evalRem") as? Bool ?? true {
        didSet { UserDefaults.standard.set(evalReminders, forKey: "rose.evalRem") }
    }
    var homeworkReminders: Bool = UserDefaults.standard.object(forKey: "rose.hwRem") as? Bool ?? true {
        didSet { UserDefaults.standard.set(homeworkReminders, forKey: "rose.hwRem") }
    }
    var newItemAlerts: Bool = UserDefaults.standard.object(forKey: "rose.newAlerts") as? Bool ?? true {
        didSet { UserDefaults.standard.set(newItemAlerts, forKey: "rose.newAlerts") }
    }
    var newGradeAlerts: Bool = UserDefaults.standard.object(forKey: "rose.gradeAlerts") as? Bool ?? true {
        didSet { UserDefaults.standard.set(newGradeAlerts, forKey: "rose.gradeAlerts") }
    }

    /// La connexion à Pronote (une seule reconnexion à la fois, clé jamais perdue).
    let session: PronoteSession

    /// Un compte est relié : les données s'affichent, même si Pronote demande de se reconnecter.
    var isLoggedIn: Bool { session.status != .none || AppModel.previewMode }
    var needsReconnect: Bool { session.status == .needsReconnect && !AppModel.previewMode }

    /// Versions de test seulement : « -roseApercu » affiche les données déjà enregistrées, sans se connecter à Pronote.
    static var previewMode: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-roseApercu")
        #else
        false
        #endif
    }

    private init() {
        let keychain = Keychain()
        let vault = TokenVault(store: keychain)
        let engine = PronoteEngine.shared
        let saved = JSONStore.load([Homework].self, from: "homework") ?? []
        engine.onTokenIssued = { vault.save($0) }
        session = PronoteSession(store: keychain, vault: vault, hasSavedData: !saved.isEmpty, hooks: .init(
            loginToken: { try await engine.loginToken(refresh: $0, deviceUUID: $1) },
            loginPassword: { try await engine.loginCredentials(url: $0, username: $1, password: $2, deviceUUID: $3) },
            keepAlive: {
                // Rose quittée pendant la reconnexion : iOS nous laisse la terminer.
                final class Box { var id = UIBackgroundTaskIdentifier.invalid }
                let box = Box()
                let end = { if box.id != .invalid { UIApplication.shared.endBackgroundTask(box.id); box.id = .invalid } }
                box.id = UIApplication.shared.beginBackgroundTask(withName: "Connexion Pronote") { end() }
                return end
            },
            log: ConnectionLog.add))
    }

    /// iOS prépare parfois l'app avant le premier déverrouillage : les fichiers étaient illisibles, on les relit.
    func reloadIfEmpty() {
        if homework.isEmpty, let saved = JSONStore.load([Homework].self, from: "homework"), !saved.isEmpty {
            homework = saved
            evalOverrides = JSONStore.load([String: Bool].self, from: "overrides") ?? evalOverrides
        }
    }

    // MARK: - Éval ?

    func isEval(_ h: Homework) -> Bool {
        evalOverrides[h.id] ?? (h.kind == .test || h.detectedEval)
    }

    func setEval(_ h: Homework, _ value: Bool) {
        evalOverrides[h.id] = value
        JSONStore.save(evalOverrides, to: "overrides")
        Task { await afterChange() }
    }

    // MARK: - Connexion

    func loginQR(qr: String, pin: String) async throws {
        try finishLogin(try await PronoteEngine.shared.loginQR(qr: qr, pin: pin, deviceUUID: session.device()), credentials: nil)
    }

    func loginCredentials(url: String, username: String, password: String) async throws {
        let refresh = try await PronoteEngine.shared.loginCredentials(url: url, username: username, password: password, deviceUUID: session.device())
        // Secours : si la clé est refusée plus tard, Rose se reconnecte toute seule avec le mot de passe (gardé dans le Trousseau).
        try finishLogin(refresh, credentials: [url, username, password])
    }

    private func finishLogin(_ refresh: String, credentials: [String]?) throws {
        guard refresh.contains("token") else { throw PronoteEngine.EngineError(raw: "Réponse de connexion inattendue") }
        session.start(refresh, credentials: credentials)
        Task {
            await Notifier.shared.requestAccess()
            await sync()
        }
    }

    func logout() {
        session.forget()
        lastError = nil
        homework = []
        JSONStore.save(homework, to: "homework")
        SchoolStore.shared.clear()
        WidgetBridge.changed()
        CalendarSync.shared.removeAll()
        Task { await Notifier.shared.scheduleReminders([], isEval: { _ in false }, evalReminders: false, homeworkReminders: false) }
    }

    /// Lance une demande à Pronote avec une session valide ; si elle a expiré, la rouvre et réessaie une fois.
    func withSession<T>(_ work: () async throws -> T) async throws -> T {
        try await session.run(work)
    }

    // MARK: - Synchronisation

    enum SyncReason {
        /// L'élève l'a demandé (bouton, tirer vers le bas).
        case asked
        /// L'app vient de s'ouvrir : inutile de redemander si c'est à jour depuis moins d'une minute.
        case opened
        case background
    }

    func sync(_ reason: SyncReason = .asked) async {
        guard isLoggedIn, !syncing, !AppModel.previewMode else { return }
        if reason == .opened, lastError == nil, let lastSync, Date.now.timeIntervalSince(lastSync) < 60 { return }
        syncing = true
        defer { syncing = false }
        lastError = nil

        let cal = Calendar.current
        let from = cal.date(byAdding: .day, value: -3, to: cal.startOfDay(for: .now))!
        let to = cal.date(byAdding: .day, value: 35, to: from)!

        do {
            let payload = try await session.run(manual: reason == .asked) { try await PronoteEngine.shared.fetchAll(from: from, to: to) }
            apply(payload)
            if let lessons = payload.lessons { SchoolStore.shared.merge(lessons, from: from, to: to) }
            // Nouvelles notes : une notification par synchro (la première synchro ne notifie rien).
            let fresh = await SchoolStore.shared.newGrades()
            if newGradeAlerts { Notifier.shared.notifyGrades(fresh) }
            // iOS referme vite l'app en arrière-plan : les widgets sont mis à jour tout de suite.
            if reason == .background { WidgetBridge.write() }
        } catch {
            // Clé refusée : le bandeau « Reconnecte-toi » suffit, pas de message d'erreur en plus.
            if reason != .background, !needsReconnect { lastError = error.localizedDescription }
        }
    }

    private func apply(_ payload: EnginePayload) {
        let tests = payload.tests.map { t in
            Homework(id: "test-" + t.id, kind: .test, subject: t.subject,
                     text: "Contrôle prévu à l'emploi du temps", due: t.start, end: t.end,
                     room: t.room, done: false, colorHex: nil, detectedEval: true)
        }
        let cal = Calendar.current
        let testDays = Set(tests.map { "\($0.subject.lowercased())|\(cal.startOfDay(for: $0.due).timeIntervalSince1970)" })

        let assignments = payload.assignments.map { a in
            let day = cal.startOfDay(for: a.deadline)
            let sameDayTest = testDays.contains("\(a.subject.lowercased())|\(day.timeIntervalSince1970)")
            return Homework(id: a.id, kind: .homework, subject: a.subject, text: a.description,
                            due: a.deadline, end: nil, room: nil, done: a.done, colorHex: a.color,
                            detectedEval: sameDayTest || EvalDetector.isEval(a.description))
        }

        let fresh = (assignments + tests).sorted { $0.due < $1.due }
        let known = Set(homework.map(\.id))
        let isFirstSync = lastSync == nil
        let newItems = fresh.filter { !known.contains($0.id) && $0.due >= cal.startOfDay(for: .now) }

        homework = fresh
        JSONStore.save(homework, to: "homework")
        lastSync = .now
        UserDefaults.standard.set(lastSync, forKey: "rose.lastSync")
        if let name = payload.student {
            studentName = name
            UserDefaults.standard.set(name, forKey: "rose.student")
        }

        if newItemAlerts && !isFirstSync {
            let evalIDs = self.evalIDs
            Notifier.shared.notifyNew(newItems, isEval: { evalIDs.contains($0.id) })
        }
        Task { await afterChange() }
    }

    /// Met à jour calendrier + rappels après n'importe quel changement.
    private var evalIDs: Set<String> { Set(homework.filter(isEval).map(\.id)) }

    private func afterChange() async {
        WidgetBridge.changed()
        let evalIDs = self.evalIDs
        if calendarEnabled { CalendarSync.shared.sync(homework, isEval: { evalIDs.contains($0.id) }) }
        await Notifier.shared.scheduleReminders(homework, isEval: { evalIDs.contains($0.id) },
                                                evalReminders: evalReminders,
                                                homeworkReminders: homeworkReminders)
    }

    func settingsChanged() { Task { await afterChange() } }

    func enableCalendar(_ on: Bool) async {
        if on {
            calendarEnabled = await CalendarSync.shared.requestAccess()
            if !calendarEnabled { lastError = "Autorise l'accès complet au Calendrier dans Réglages > Rose." }
        } else {
            calendarEnabled = false
            CalendarSync.shared.removeAll()
        }
        await afterChange()
    }

    // MARK: - Fait / pas fait

    func toggleDone(_ h: Homework) {
        guard let i = homework.firstIndex(where: { $0.id == h.id }) else { return }
        homework[i].done.toggle()
        let value = homework[i].done
        JSONStore.save(homework, to: "homework")
        Haptics.tap()
        Task {
            await afterChange()
            guard h.kind == .homework else { return }
            try? await session.run { try await PronoteEngine.shared.setDone(id: h.id, done: value) }
        }
    }

    // MARK: - Arrière-plan

    nonisolated static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}
