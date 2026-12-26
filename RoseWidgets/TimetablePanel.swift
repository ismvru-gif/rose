import WidgetKit
import SwiftUI

struct TimetablePanel: View {
    let entry: RoseEntry
    let family: WidgetFamily
    @Environment(\.colorScheme) private var scheme

    private var now: Date { entry.date }
    private var snapshot: WidgetSnapshot { entry.snapshot }
    private var day: WidgetSnapshot.Day? { snapshot.day(at: now) }
    /// Le cours à mettre en avant : celui en cours, sinon le prochain.
    private var main: WidgetSnapshot.Course? { day.flatMap { $0.current(now) ?? $0.next(now) } }

    var body: some View {
        Group {
            switch family {
            case .accessoryInline: inline
            case .accessoryCircular: circular
            case .accessoryRectangular: rectangular
            default:
                if let day, let main {
                    if family == .systemSmall { small(day, main) } else if family == .systemMedium { medium(day, main) } else { large(day, main) }
                } else { nothing }
            }
        }
        .widgetURL(RoseLink.timetable)
    }

    private var nothing: some View {
        Group {
            if !snapshot.connected {
                Quiet(emoji: "🌸", title: "Connecte Pronote", detail: "Ouvre Rose pour voir tes cours ici.", family: family)
            } else if let until = snapshot.knownUntil, until > now.addingTimeInterval(86_400) {
                VStack(alignment: .leading, spacing: 12) {
                    Quiet(emoji: "😴", title: "Aucun cours", detail: "Rien jusqu'au \(until.words(.dateTime.day().month(.wide))). Profite !", family: family)
                    if family == .systemLarge { ForEach(snapshot.upcomingEvals(at: now).prefix(3)) { reminder($0) } }
                }
            } else {
                Quiet(emoji: "🔄", title: "À mettre à jour", detail: "Ouvre Rose pour charger ton emploi du temps.", family: family)
            }
        }
    }

    private func color(_ course: WidgetSnapshot.Course) -> RGB { RGB(hex: course.color) ?? entry.look.accentRGB }
    private func running(_ course: WidgetSnapshot.Course) -> Bool { course.start <= now && now < course.end }
    private func isToday(_ day: WidgetSnapshot.Day) -> Bool { Calendar.current.isDate(day.date, inSameDayAs: now) }

    /// « EN COURS », « DANS 24:10 » (vivant), « DEMAIN 8h ».
    @ViewBuilder private func moment(_ course: WidgetSnapshot.Course) -> some View {
        if running(course) {
            Tag(text: "EN COURS", color: color(course))
        } else if course.start.timeIntervalSince(now) <= 3_600 {
            HStack(spacing: 4) {
                Image(systemName: "timer").font(.system(size: 10, weight: .bold))
                Text(timerInterval: now...course.start, countsDown: true).font(.system(size: 12, weight: .heavy)).monospacedDigit()
            }
            .foregroundStyle(color(course).adapted(to: scheme))
        } else {
            Text("\(course.start.dayName(from: now)) · \(course.start.hm)").font(.system(size: 11.5, weight: .heavy)).foregroundStyle(color(course).adapted(to: scheme)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    @ViewBuilder private func progress(_ course: WidgetSnapshot.Course) -> some View {
        if running(course) {
            ProgressView(timerInterval: course.start...course.end, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .progressViewStyle(.linear).tint(color(course).adapted(to: scheme)).labelsHidden()
        }
    }

    // MARK: Petit

    private func small(_ day: WidgetSnapshot.Day, _ course: WidgetSnapshot.Course, then: Bool = true) -> some View {
        let after = day.courses.first { !$0.canceled && $0.start >= course.end }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Badge(emoji: course.emoji, color: color(course))
                Spacer()
                if course.test { Text("🎯").font(.system(size: 16)) }
            }
            Spacer(minLength: 6)
            moment(course)
            Text(course.subject).font(.system(size: 18, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7).padding(.top, 3)
            Text([course.room, running(course) ? "fin \(course.end.hm)" : "\(course.start.hm)–\(course.end.hm)"].filter { !$0.isEmpty }.joined(separator: " · "))
            .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 2)
            if running(course) { progress(course).padding(.top, 7) }
            else if then, let after {
                Text("puis \(after.subject)").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).padding(.top, 5)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Moyen

    private func medium(_ day: WidgetSnapshot.Day, _ course: WidgetSnapshot.Course) -> some View {
        let list = Array(day.remaining(now).filter { $0.id != course.id }.prefix(3))
        return HStack(spacing: 14) {
            small(day, course, then: false).frame(width: 118)
            RoundedRectangle(cornerRadius: 1).fill(.primary.opacity(0.10)).frame(width: 1)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(isToday(day) ? "Ensuite" : day.date.dayName(from: now)).font(.system(size: 12, weight: .heavy)).foregroundStyle(.secondary)
                    Spacer()
                    if let end = day.courses.last(where: { !$0.canceled })?.end { Text("Fin \(end.hm)").font(.system(size: 12, weight: .heavy)).foregroundStyle(entry.look.accentRGB.adapted(to: scheme)).widgetAccentable() }
                }
                if list.isEmpty {
                    Spacer(minLength: 0)
                    Text("C'est le dernier cours 🎉").font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                } else {
                    ForEach(list) { row($0, compact: true) }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: Grand

    private func large(_ day: WidgetSnapshot.Day, _ course: WidgetSnapshot.Course) -> some View {
        // Toute la journée si elle tient, sinon la suite à partir de maintenant.
        let shown = day.courses.count <= 7 ? day.courses : Array(day.remaining(now).prefix(7))
        let hidden = day.remaining(now).filter { item in !shown.contains { $0.id == item.id } }.count
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(day.date.dayName(from: now)).font(.system(size: 23, weight: .bold))
                    Text(day.date.words(.dateTime.weekday(.wide).day().month(.wide))).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    moment(course)
                    if let end = day.courses.last(where: { !$0.canceled })?.end { Text("Fin à \(end.hm)").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary) }
                }
            }
            progress(course)
            VStack(spacing: 5) { ForEach(shown) { row($0, compact: shown.count > 6) } }
            Spacer(minLength: 0)
            if hidden > 0 { Text("+ \(hidden) autre\(hidden > 1 ? "s" : "")").font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
            else if shown.count <= 6, let eval = snapshot.upcomingEvals(at: now).first { reminder(eval) }
        }
    }

    /// Rappel d'éval, en une ligne.
    private func reminder(_ eval: WidgetSnapshot.Eval) -> some View {
        HStack(spacing: 8) {
            Text("🎯")
            Text("Éval · \(eval.subject)").fontWeight(.bold).lineLimit(1)
            Spacer()
            Tag(text: Countdown.text(eval.date, now), color: RGB(hex: eval.color) ?? entry.look.accentRGB)
        }
        .font(.system(size: 13)).padding(.horizontal, 11).padding(.vertical, 8)
        .background(.primary.opacity(0.07), in: .rect(cornerRadius: 13))
    }

    private func row(_ course: WidgetSnapshot.Course, compact: Bool) -> some View {
        let tint = color(course), past = course.end <= now, on = running(course) && !course.canceled
        return HStack(spacing: 9) {
            Text(course.start.hm).font(.system(size: 11.5, weight: .bold)).monospacedDigit().foregroundStyle(.secondary).frame(width: 36, alignment: .trailing).lineLimit(1).minimumScaleFactor(0.8)
            Capsule().fill(tint.color).frame(width: 4).padding(.vertical, 2).widgetAccentable()
            if let emoji = course.emoji, !compact { Text(emoji).font(.system(size: 16)) }
            VStack(alignment: .leading, spacing: 0) {
                Text(course.subject).font(.system(size: 13.5, weight: .bold)).strikethrough(course.canceled).lineLimit(1).minimumScaleFactor(0.8)
                if course.canceled { Text("Annulé").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.red) }
                else if compact, !course.room.isEmpty { Text(course.room).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if course.test { Text("🎯").font(.system(size: 13)) }
            if !compact, !course.room.isEmpty, !course.canceled { Text(course.room).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1) }
        }
        .padding(.vertical, compact ? 1 : 5).padding(.trailing, 8).padding(.leading, family == .systemLarge ? 6 : 0)
        .frame(maxHeight: compact ? 32 : 40)
        .background(on ? tint.color.opacity(0.24) : .clear, in: .rect(cornerRadius: 11))
        .opacity(past || course.canceled ? 0.45 : 1)
    }

    // MARK: Écran verrouillé

    @ViewBuilder private var inline: some View {
        if let main { Text("\(running(main) ? "→ \(main.end.hm)" : main.start.hm) · \(main.subject)\(main.room.isEmpty ? "" : " · \(main.room)")") }
        else { Text("Aucun cours") }
    }

    @ViewBuilder private var circular: some View {
        if let main {
            if running(main) {
                ProgressView(timerInterval: main.start...main.end, countsDown: false, label: { EmptyView() }, currentValueLabel: { Text(main.end.hm).font(.system(size: 13, weight: .bold)).minimumScaleFactor(0.6) })
                    .progressViewStyle(.circular)
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "clock").font(.system(size: 11, weight: .bold))
                        Text(main.start.hm).font(.system(size: 14, weight: .heavy)).minimumScaleFactor(0.6).lineLimit(1)
                    }
                    .padding(4)
                }
            }
        } else { ZStack { AccessoryWidgetBackground(); Image(systemName: "moon.zzz.fill") } }
    }

    @ViewBuilder private var rectangular: some View {
        if let day, let main {
            VStack(alignment: .leading, spacing: 1) {
                Text(running(main) ? "Jusqu'à \(main.end.hm)" : "\(isToday(day) ? "" : main.start.dayName(from: now) + " · ")\(main.start.hm)").font(.caption2.weight(.semibold)).widgetAccentable()
                Text(main.subject).font(.headline).lineLimit(1)
                Text(main.room.isEmpty ? "\(main.start.hm)–\(main.end.hm)" : "Salle \(main.room)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else { Text("Aucun cours").font(.headline).frame(maxWidth: .infinity, alignment: .leading) }
    }
}
