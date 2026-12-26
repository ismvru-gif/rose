import WidgetKit
import SwiftUI

/// Choisit le contenu, le thème, la police et le fond.
struct PanelView: View {
    let entry: RoseEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var system

    private var scheme: ColorScheme { switch entry.look.mode { case .dark: .dark; case .light: .light; case .auto: system } }
    private var accessory: Bool { [.accessoryInline, .accessoryCircular, .accessoryRectangular].contains(family) }

    /// La lueur du fond prend la couleur du cours ou de l'éval.
    private var glow: RGB {
        switch entry.panel {
        case .timetable:
            let day = entry.snapshot.day(at: entry.date)
            return RGB(hex: (day?.current(entry.date) ?? day?.next(entry.date))?.color) ?? entry.look.accentRGB
        case .evals: return RGB(hex: entry.snapshot.upcomingEvals(at: entry.date).first?.color) ?? entry.look.accentRGB
        case .review: return entry.look.accentRGB
        }
    }

    var body: some View {
        Group {
            switch entry.panel {
            case .timetable: TimetablePanel(entry: entry, family: family)
            case .review: ReviewPanel(entry: entry, family: family)
            case .evals: EvalsPanel(entry: entry, family: family)
            }
        }
        .fontDesign(entry.look.letters.design)
        .fontWidth(entry.look.letters.width)
        .containerBackground(for: .widget) {
            if !accessory { Backdrop(glow: glow, accent: entry.look.accentRGB).environment(\.colorScheme, scheme) }
        }
        .environment(\.colorScheme, accessory ? system : scheme)
    }
}

private struct Backdrop: View {
    let glow: RGB, accent: RGB
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        let page = dark ? RGB(0.045, 0.035, 0.055) : RGB(1, 1, 1)
        ZStack {
            LinearGradient(colors: [page.mixed(with: glow, dark ? 0.34 : 0.22).color, page.mixed(with: glow, dark ? 0.08 : 0.06).color], startPoint: .topTrailing, endPoint: .bottomLeading)
            RadialGradient(colors: [glow.color.opacity(dark ? 0.30 : 0.18), .clear], center: .topTrailing, startRadius: 0, endRadius: 190)
            RadialGradient(colors: [accent.color.opacity(dark ? 0.16 : 0.10), .clear], center: .bottomLeading, startRadius: 0, endRadius: 200)
        }
    }
}

// MARK: - Petits morceaux communs

extension Date {
    private static let fr = Locale(identifier: "fr_FR")
    /// « 8h05 », « 14h »
    var hm: String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: self), m = c.minute ?? 0
        return "\(c.hour ?? 0)h" + (m == 0 ? "" : String(format: "%02d", m))
    }
    func words(_ style: Date.FormatStyle) -> String { formatted(style.locale(Self.fr)) }

    /// « Aujourd'hui », « Demain », « Lundi »…
    func dayName(from now: Date) -> String {
        let days = daysLeft(from: now)
        if days == 0 { return "Aujourd'hui" }
        if days == 1 { return "Demain" }
        let name = words(.dateTime.weekday(.wide))
        return days < 7 ? name.prefix(1).uppercased() + name.dropFirst() : words(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
    func daysLeft(from now: Date) -> Int {
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: self)).day ?? 0
    }
}

/// Étiquette de couleur : « EN COURS », « J-3 ».
struct Tag: View {
    let text: String
    let color: RGB
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let fill = scheme == .dark ? color.onDark : color.onLight
        Text(text).font(.system(size: 10.5, weight: .heavy)).lineLimit(1)
            .padding(.horizontal, 8).padding(.vertical, 3.5)
            .foregroundStyle(fill.ink)
            .background(fill.color, in: .capsule)
    }
}

/// Emoji dans une pastille de la couleur de la matière.
struct Badge: View {
    let emoji: String?
    let color: RGB
    var size: CGFloat = 38
    var body: some View {
        Text(emoji ?? "📚").font(.system(size: size * 0.52)).frame(width: size, height: size)
            .background(color.color.opacity(0.30), in: .rect(cornerRadius: size * 0.32, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).strokeBorder(color.color.opacity(0.45), lineWidth: 1) }
    }
}

/// Rien à montrer : une phrase utile, jamais un écran vide.
struct Quiet: View {
    let emoji: String, title: String, detail: String
    let family: WidgetFamily
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(emoji).font(.system(size: family == .systemSmall ? 30 : 38))
            Spacer(minLength: 0)
            Text(title).font(family == .systemSmall ? .headline : .title3.weight(.bold)).minimumScaleFactor(0.8)
            Text(detail).font(.caption).foregroundStyle(.secondary).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
