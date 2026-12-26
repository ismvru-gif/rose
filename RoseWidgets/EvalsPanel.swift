import WidgetKit
import SwiftUI

enum Countdown {
    static func text(_ date: Date, _ now: Date) -> String {
        let days = date.daysLeft(from: now)
        return days <= 0 ? "Aujourd'hui" : days == 1 ? "Demain" : "J-\(days)"
    }
}

struct EvalsPanel: View {
    let entry: RoseEntry
    let family: WidgetFamily
    @Environment(\.colorScheme) private var scheme

    private var now: Date { entry.date }
    private var evals: [WidgetSnapshot.Eval] { entry.snapshot.upcomingEvals(at: now) }

    var body: some View {
        Group {
            switch family {
            case .accessoryInline:
                if let first = evals.first { Text("🎯 \(first.subject) · \(Countdown.text(first.date, now))") } else { Text("Aucune éval") }
            case .accessoryCircular: circular
            case .accessoryRectangular: rectangular
            default:
                if let first = evals.first {
                    if family == .systemSmall { hero(first, others: evals.count - 1) } else if family == .systemMedium { medium(first) } else { large }
                } else if entry.snapshot.connected {
                    Quiet(emoji: "🌸", title: "Aucune éval prévue", detail: "Rose te préviendra dès qu'un prof en ajoute une.", family: family)
                } else {
                    Quiet(emoji: "🎯", title: "Connecte Pronote", detail: "Ouvre Rose pour voir tes évals ici.", family: family)
                }
            }
        }
        .widgetURL(evals.first.map { family == .systemLarge ? RoseLink.evals : RoseLink.eval($0.id) } ?? RoseLink.evals)
    }

    private func color(_ eval: WidgetSnapshot.Eval) -> RGB { RGB(hex: eval.color) ?? entry.look.accentRGB }

    private func when(_ eval: WidgetSnapshot.Eval) -> String {
        eval.date.words(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) + (eval.timed ? " · \(eval.date.hm)" : "")
    }

    // MARK: Petit : un grand compte à rebours

    private func hero(_ eval: WidgetSnapshot.Eval, others: Int) -> some View {
        let days = eval.date.daysLeft(from: now), tint = color(eval).adapted(to: scheme)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Badge(emoji: eval.emoji, color: color(eval), size: 34)
                Spacer()
                if others > 0 { Text("+\(others)").font(.system(size: 12, weight: .heavy)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 2)
            if days >= 2 {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(days)").font(.system(size: 46, weight: .heavy)).foregroundStyle(tint).widgetAccentable().contentTransition(.numericText())
                    Text("jours").font(.system(size: 15, weight: .bold)).foregroundStyle(.secondary)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            } else {
                Text(days <= 0 ? "Aujourd'hui" : "Demain").font(.system(size: 25, weight: .heavy)).foregroundStyle(tint).widgetAccentable().lineLimit(1).minimumScaleFactor(0.6).padding(.vertical, 6)
            }
            Text(eval.subject).font(.system(size: 15, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(when(eval)).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Moyen

    private func medium(_ first: WidgetSnapshot.Eval) -> some View {
        HStack(spacing: 14) {
            hero(first, others: 0).frame(width: 112)
            RoundedRectangle(cornerRadius: 1).fill(.primary.opacity(0.10)).frame(width: 1)
            VStack(alignment: .leading, spacing: 8) {
                Text(evals.count > 1 ? "Ensuite" : "Et après").font(.system(size: 12, weight: .heavy)).foregroundStyle(.secondary)
                if evals.count == 1 {
                    Spacer(minLength: 0)
                    Text("Rien d'autre de prévu ✨").font(.subheadline.weight(.semibold))
                } else {
                    ForEach(evals.dropFirst().prefix(3)) { line($0, big: false) }
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: Grand : deux semaines et la liste

    private var large: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline) {
                Text("Tes évals").font(.system(size: 23, weight: .bold))
                Spacer()
                Text("\(evals.count) à venir").font(.system(size: 12, weight: .heavy)).foregroundStyle(entry.look.accentRGB.adapted(to: scheme)).widgetAccentable()
            }
            strip
            // Cinq si l'iPhone est assez grand, sinon quatre.
            ViewThatFits(in: .vertical) { list(5); list(4); list(3) }
            Spacer(minLength: 0)
        }
    }

    private func list(_ count: Int) -> some View {
        VStack(spacing: 7) { ForEach(evals.prefix(count)) { eval in Link(destination: RoseLink.eval(eval.id)) { line(eval, big: true) } } }
    }

    /// Les quatorze prochains jours, avec un point de couleur par éval.
    private var strip: some View {
        let cal = Calendar.current
        let monday = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
        return VStack(spacing: 4) {
            ForEach(0..<2, id: \.self) { week in
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { d in
                        let day = cal.date(byAdding: .day, value: week * 7 + d, to: monday)!
                        let found = evals.filter { cal.isDate($0.date, inSameDayAs: day) }
                        let today = cal.isDate(day, inSameDayAs: now), past = day < cal.startOfDay(for: now)
                        VStack(spacing: 2) {
                            Text(day.words(.dateTime.day())).font(.system(size: 12, weight: found.isEmpty && !today ? .medium : .heavy))
                            HStack(spacing: 2) { ForEach(found.prefix(3)) { Circle().fill(color($0).adapted(to: scheme)).frame(width: 5, height: 5) } }.frame(height: 5)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 4)
                        .background(found.first.map { color($0).color.opacity(0.28) } ?? .primary.opacity(0.05), in: .rect(cornerRadius: 9))
                        .overlay { if today { RoundedRectangle(cornerRadius: 9).strokeBorder(entry.look.accentRGB.adapted(to: scheme), lineWidth: 1.5) } }
                        .opacity(past ? 0.35 : 1)
                    }
                }
            }
        }
    }

    private func line(_ eval: WidgetSnapshot.Eval, big: Bool) -> some View {
        HStack(spacing: 9) {
            if big { Badge(emoji: eval.emoji, color: color(eval), size: 34) } else { Capsule().fill(color(eval).color).frame(width: 4, height: 26).widgetAccentable() }
            VStack(alignment: .leading, spacing: 1) {
                Text(eval.subject).font(.system(size: big ? 14.5 : 13, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(when(eval)).font(.system(size: big ? 11.5 : 10.5, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Tag(text: Countdown.text(eval.date, now), color: color(eval))
        }
    }

    // MARK: Écran verrouillé

    @ViewBuilder private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let first = evals.first {
                VStack(spacing: -1) {
                    let days = first.date.daysLeft(from: now)
                    Text(days <= 0 ? "J" : "J-\(days)").font(.system(size: 17, weight: .heavy)).minimumScaleFactor(0.6).lineLimit(1)
                    Text(first.subject.prefix(5)).font(.system(size: 9, weight: .semibold)).lineLimit(1)
                }
                .padding(4)
            } else { Image(systemName: "checkmark").font(.title3.weight(.bold)) }
        }
    }

    @ViewBuilder private var rectangular: some View {
        if let first = evals.first {
            VStack(alignment: .leading, spacing: 1) {
                Text("Éval · \(Countdown.text(first.date, now))").font(.caption2.weight(.semibold)).widgetAccentable()
                Text(first.subject).font(.headline).lineLimit(1)
                Text(evals.count > 1 ? "puis \(evals[1].subject)" : when(first)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else { Text("Aucune éval prévue").font(.headline).frame(maxWidth: .infinity, alignment: .leading) }
    }
}
