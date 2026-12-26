import EventKit
import UIKit

/// Écrit les devoirs et les évals dans un calendrier « Rose » de l'app Calendrier.
@MainActor
final class CalendarSync {
    static let shared = CalendarSync()
    private let store = EKEventStore()
    private let calendarKey = "rose.calendarID"
    private let mappingKey = "rose.calendarEvents"

    func requestAccess() async -> Bool {
        (try? await store.requestFullAccessToEvents()) ?? false
    }

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    private func roseCalendar() throws -> EKCalendar {
        if let id = UserDefaults.standard.string(forKey: calendarKey),
           let cal = store.calendar(withIdentifier: id) {
            return cal
        }
        let cal = EKCalendar(for: .event, eventStore: store)
        cal.title = "Rose · Devoirs"
        cal.cgColor = UIColor(red: 1, green: 0.271, blue: 0.616, alpha: 1).cgColor
        cal.source = store.defaultCalendarForNewEvents?.source
            ?? store.sources.first { $0.sourceType == .calDAV }
            ?? store.sources.first { $0.sourceType == .local }
        try store.saveCalendar(cal, commit: true)
        UserDefaults.standard.set(cal.calendarIdentifier, forKey: calendarKey)
        return cal
    }

    func sync(_ items: [Homework], isEval: (Homework) -> Bool) {
        guard hasAccess, let calendar = try? roseCalendar() else { return }
        var mapping = UserDefaults.standard.dictionary(forKey: mappingKey) as? [String: String] ?? [:]
        let today = Calendar.current.startOfDay(for: .now)
        let ids = Set(items.map(\.id))

        for item in items {
            let event = mapping[item.id].flatMap { store.event(withIdentifier: $0) }
                ?? EKEvent(eventStore: store)
            event.calendar = calendar
            let eval = isEval(item)
            let prefix = item.done ? "✅ " : (eval ? "🎯 ÉVAL · " : "📚 ")
            event.title = prefix + Subjects.name(item.subject)
            event.notes = item.text
            event.location = item.room
            if item.kind == .test, let end = item.end {
                event.isAllDay = false
                event.startDate = item.due
                event.endDate = end
            } else {
                event.isAllDay = true
                event.startDate = item.dayStart
                event.endDate = item.dayStart
            }
            do {
                try store.save(event, span: .thisEvent, commit: false)
                mapping[item.id] = event.eventIdentifier
            } catch {
                print("Calendrier:", error)
            }
        }

        // Supprime les événements futurs qui n'existent plus sur Pronote
        for (id, eventID) in mapping where !ids.contains(id) {
            guard let ev = store.event(withIdentifier: eventID) else { mapping[id] = nil; continue }
            if ev.startDate >= today {
                try? store.remove(ev, span: .thisEvent, commit: false)
                mapping[id] = nil
            }
        }
        try? store.commit()
        UserDefaults.standard.set(mapping, forKey: mappingKey)
    }

    func removeAll() {
        if let id = UserDefaults.standard.string(forKey: calendarKey),
           let cal = store.calendar(withIdentifier: id) {
            try? store.removeCalendar(cal, commit: true)
        }
        UserDefaults.standard.removeObject(forKey: calendarKey)
        UserDefaults.standard.removeObject(forKey: mappingKey)
    }
}
