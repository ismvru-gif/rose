import UserNotifications

/// Rappels locaux : veille des évals, devoirs du lendemain, nouveaux devoirs.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    private let center = UNUserNotificationCenter.current()
    private let reminderPrefix = "rose.rem."

    func setUp() { center.delegate = self }

    @discardableResult
    func requestAccess() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    // Afficher les notifs même quand l'app est ouverte
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func notifyNew(_ items: [Homework], isEval: (Homework) -> Bool) {
        guard !items.isEmpty else { return }
        let content = UNMutableNotificationContent()
        let evals = items.filter(isEval)
        if items.count == 1, let one = items.first {
            content.title = isEval(one) ? "Nouvelle éval 🎯 · \(Subjects.name(one.subject))" : "Nouveau devoir · \(Subjects.name(one.subject))"
            content.body = "\(one.due.dayLabel) — \(one.text.isEmpty ? "Voir le détail" : one.text)"
        } else {
            content.title = evals.isEmpty ? "\(items.count) nouveaux devoirs" : "\(items.count) nouveautés dont \(evals.count) éval\(evals.count > 1 ? "s" : "") 🎯"
            content.body = Array(Set(items.map { Subjects.name($0.subject) })).sorted().joined(separator: ", ")
        }
        content.sound = .default
        center.add(UNNotificationRequest(identifier: "rose.new.\(UUID().uuidString)", content: content, trigger: nil))
    }

    func notifyGrades(_ grades: [Grade]) {
        guard !grades.isEmpty else { return }
        let content = UNMutableNotificationContent()
        if grades.count == 1, let one = grades.first {
            content.title = "Nouvelle note · \(Subjects.name(one.subject))"
            let value = one.value?.label ?? "?"
            let outOf = one.outOf?.label ?? "20"
            content.body = one.value?.points == nil ? value : "\(value)/\(outOf)" + (one.average.map { " — moyenne de la classe \($0.label)" } ?? "")
        } else {
            content.title = "\(grades.count) nouvelles notes 📝"
            content.body = Array(Set(grades.map { Subjects.name($0.subject) })).sorted().joined(separator: ", ")
        }
        content.sound = .default
        center.add(UNNotificationRequest(identifier: "rose.grade.\(UUID().uuidString)", content: content, trigger: nil))
    }

    func scheduleReminders(_ items: [Homework], isEval: (Homework) -> Bool,
                           evalReminders: Bool, homeworkReminders: Bool) async {
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(reminderPrefix) })

        let cal = Calendar.current
        let now = Date.now
        var requests: [UNNotificationRequest] = []

        func add(_ id: String, at date: Date, title: String, body: String) {
            guard date > now else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            requests.append(UNNotificationRequest(identifier: reminderPrefix + id, content: content,
                                                  trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }

        let todo = items.filter { !$0.done }

        if evalReminders {
            // Regroupe par jour pour éviter les doublons (devoir + contrôle de l'emploi du temps)
            let evalsByDay = Dictionary(grouping: todo.filter(isEval), by: \.dayStart)
            for (day, evals) in evalsByDay {
                let subjects = Array(Set(evals.map { Subjects.name($0.subject) })).sorted().joined(separator: ", ")
                let key = String(Int(day.timeIntervalSince1970))
                if let eve = cal.date(byAdding: .day, value: -1, to: day).flatMap({ cal.date(bySettingHour: 18, minute: 0, second: 0, of: $0) }) {
                    add("eval.eve.\(key)", at: eve, title: "Éval demain 🎯", body: "\(subjects) — pense à réviser 💪")
                }
                if let morning = cal.date(bySettingHour: 7, minute: 0, second: 0, of: day) {
                    add("eval.day.\(key)", at: morning, title: "Éval aujourd'hui 🎯", body: subjects)
                }
            }
        }

        if homeworkReminders {
            let hwByDay = Dictionary(grouping: todo.filter { $0.kind == .homework && !isEval($0) }, by: \.dayStart)
            for (day, list) in hwByDay {
                guard let eve = cal.date(byAdding: .day, value: -1, to: day).flatMap({ cal.date(bySettingHour: 19, minute: 0, second: 0, of: $0) }) else { continue }
                let subjects = Array(Set(list.map { Subjects.name($0.subject) })).sorted().joined(separator: ", ")
                add("hw.\(Int(day.timeIntervalSince1970))", at: eve,
                    title: list.count == 1 ? "1 devoir pour demain 📚" : "\(list.count) devoirs pour demain 📚",
                    body: subjects)
            }
        }

        // iOS limite à 64 notifications programmées
        for r in requests.sorted(by: { a, b in
            let da = (a.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantFuture
            let db = (b.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantFuture
            return da < db
        }).prefix(60) {
            try? await center.add(r)
        }
    }
}
