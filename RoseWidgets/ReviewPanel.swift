import WidgetKit
import SwiftUI
import AppIntents

/// Une question de cours. On répond dans le widget ; les questions ratées reviennent vite, les autres plus tard.
struct ReviewPanel: View {
    let entry: RoseEntry
    let family: WidgetFamily
    @Environment(\.colorScheme) private var scheme

    private var cards: [ReviewCard] { entry.snapshot.cards }
    private var accent: RGB { entry.look.accentRGB }
    private var tint: Color { accent.adapted(to: scheme) }
    private var done: Int { entry.book.answered(on: entry.date) }
    private var small: Bool { family == .systemSmall }
    private var large: Bool { family == .systemLarge }

    var body: some View {
        Group {
            if family == .accessoryCircular { circular }
            else if let shown = entry.book.shown(cards, evals: entry.snapshot.evals, at: entry.date, withoutChoices: small) { question(shown.card, shown.state) }
            else { Quiet(emoji: "✨", title: "Rien à réviser", detail: "Ajoute un cours dans Rose, onglet Réviser : tes questions arrivent ici.", family: family) }
        }
        .widgetURL(RoseLink.review)
    }

    private func question(_ card: ReviewCard, _ state: ReviewBook.Current) -> some View {
        VStack(alignment: .leading, spacing: large ? 12 : 7) {
            header(card)
            if small { smallBody(card, state) }
            else if let choices = card.choices, let good = card.good { quiz(card, choices, good, state.picked) }
            else { flashcard(card, revealed: state.revealed) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func header(_ card: ReviewCard) -> some View {
        let streak = entry.book.streak(on: entry.date)
        return HStack(spacing: 6) {
            ZStack {
                Circle().stroke(tint.opacity(0.22), lineWidth: 3)
                Circle().trim(from: 0, to: min(1, Double(done) / Double(ReviewBook.dailyGoal))).stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(done)").font(.system(size: 9.5, weight: .heavy)).monospacedDigit()
            }
            .frame(width: 22, height: 22).widgetAccentable()
            Text(card.course).font(.system(size: 11.5, weight: .bold)).foregroundStyle(tint).lineLimit(1)
            Spacer(minLength: 0)
            if streak > 1, !small { Text("🔥 \(streak)").font(.system(size: 11.5, weight: .heavy)) }
        }
    }

    // MARK: Petit

    @ViewBuilder private func smallBody(_ card: ReviewCard, _ state: ReviewBook.Current) -> some View {
        if state.revealed {
            Text(card.answer).font(.system(size: 14, weight: .bold)).minimumScaleFactor(0.65).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Button(intent: KnownIntent(card.id, known: false)) { Image(systemName: "arrow.counterclockwise").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: nil, scheme: scheme))
                Button(intent: KnownIntent(card.id, known: true)) { Image(systemName: "checkmark").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: accent, scheme: scheme))
            }
        } else {
            Text(card.question).font(.system(size: 14, weight: .bold)).minimumScaleFactor(0.65).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            Button(intent: RevealIntent(card.id)) { Text("Réponse").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: accent, scheme: scheme))
        }
    }

    // MARK: Carte mémoire

    @ViewBuilder private func flashcard(_ card: ReviewCard, revealed: Bool) -> some View {
        Text(card.question).font(.system(size: large ? 21 : revealed ? 13 : 17, weight: .bold)).foregroundStyle(revealed && !large ? .secondary : .primary)
            .lineLimit(revealed && !large ? 1 : large ? 5 : 3).minimumScaleFactor(0.7)
        if revealed {
            Text(card.answer).font(.system(size: large ? 18 : 15, weight: .semibold)).minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: large ? .center : .leading)
                .multilineTextAlignment(large ? .center : .leading)
                .padding(large ? 14 : 0)
                .background { if large { RoundedRectangle(cornerRadius: 18).fill(accent.color.opacity(0.18)) } }
            HStack(spacing: 9) {
                Button(intent: KnownIntent(card.id, known: false)) { Label("À revoir", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: nil, scheme: scheme))
                Button(intent: KnownIntent(card.id, known: true)) { Label("Je savais", systemImage: "checkmark").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: accent, scheme: scheme))
            }
        } else {
            if large {
                // Le dos de la carte : la toucher la retourne aussi.
                Button(intent: RevealIntent(card.id)) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 18).fill(accent.color.opacity(0.14))
                        RoundedRectangle(cornerRadius: 18).strokeBorder(tint.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                        VStack(spacing: 6) {
                            Text("?").font(.system(size: 62, weight: .heavy)).foregroundStyle(tint).widgetAccentable()
                            Text("Réfléchis, puis retourne la carte").font(.system(size: 12.5, weight: .medium)).foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            } else {
                Spacer(minLength: 0)
            }
            Button(intent: RevealIntent(card.id)) { Text("Voir la réponse").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: accent, scheme: scheme))
        }
    }

    // MARK: Quiz

    @ViewBuilder private func quiz(_ card: ReviewCard, _ choices: [String], _ good: Int, _ picked: Int?) -> some View {
        if large || picked == nil {
            Text(card.question).font(.system(size: large ? 19 : 14, weight: .bold)).lineLimit(large ? 4 : 2).minimumScaleFactor(0.75)
        }
        if large {
            VStack(spacing: 7) { ForEach(Array(choices.prefix(4).enumerated()), id: \.offset) { choice(card, $1, $0, good, picked) } }
            Spacer(minLength: 0)
            if let picked {
                if let why = card.why, !why.isEmpty { Text(why).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.secondary).lineLimit(3).minimumScaleFactor(0.85) }
                Button(intent: NextIntent(card.id)) { Text(picked == good ? "Bien joué · suivante" : "Question suivante").frame(maxWidth: .infinity) }.buttonStyle(Pill(fill: accent, scheme: scheme))
            }
        } else if let picked {
            VStack(alignment: .leading, spacing: 2) {
                Label(picked == good ? "Bien joué !" : "Raté, c'était :", systemImage: picked == good ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 12.5, weight: .heavy)).foregroundStyle(picked == good ? .green : .red)
                Text(choices.indices.contains(good) ? choices[good] : card.answer).font(.system(size: 17, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 12) {
                Text(card.why ?? "").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary).lineLimit(3).minimumScaleFactor(0.85).frame(maxWidth: .infinity, alignment: .leading)
                Button(intent: NextIntent(card.id)) { Label("Suivante", systemImage: "arrow.right").padding(.horizontal, 4) }.buttonStyle(Pill(fill: accent, scheme: scheme)).fixedSize()
            }
        } else {
            let four = Array(choices.prefix(4).enumerated())
            Grid(horizontalSpacing: 7, verticalSpacing: 7) {
                ForEach(0..<((four.count + 1) / 2), id: \.self) { r in
                    GridRow { ForEach(four.dropFirst(r * 2).prefix(2), id: \.offset) { choice(card, $1, $0, good, nil) } }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder private func choice(_ card: ReviewCard, _ text: String, _ index: Int, _ good: Int, _ picked: Int?) -> some View {
        let state: Color? = picked == nil ? nil : index == good ? .green : index == picked ? .red : nil
        // Une fois répondu, ce n'est plus un bouton : iOS griserait aussi la bonne réponse.
        if picked != nil { choiceLabel(text, state).opacity(state == nil ? 0.45 : 1) }
        else { Button(intent: PickIntent(card.id, index)) { choiceLabel(text, nil) }.buttonStyle(.plain) }
    }

    private func choiceLabel(_ text: String, _ state: Color?) -> some View {
            HStack(spacing: 6) {
                Text(text).font(.system(size: large ? 14.5 : 12, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let state { Image(systemName: state == .green ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(state) }
            }
            .padding(.horizontal, large ? 13 : 9).padding(.vertical, large ? 9 : 4)
            .frame(maxWidth: .infinity, maxHeight: large ? 58 : .infinity, alignment: .leading)
            .background((state ?? .primary).opacity(state == nil ? 0.09 : 0.26), in: .rect(cornerRadius: large ? 14 : 11))
            .contentShape(.rect)
    }

    private var circular: some View {
        Gauge(value: min(1, Double(done) / Double(ReviewBook.dailyGoal))) { Image(systemName: "sparkles") } currentValueLabel: { Text("\(done)").font(.system(size: 17, weight: .heavy)) }
            .gaugeStyle(.accessoryCircularCapacity)
    }
}

/// Bouton en capsule : plein (couleur de l'élève) ou discret.
struct Pill: ButtonStyle {
    let fill: RGB?
    let scheme: ColorScheme
    func makeBody(configuration: Configuration) -> some View {
        let solid = fill.map { scheme == .dark ? $0.onDark : $0.onLight }
        configuration.label
            .font(.system(size: 13, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
            .frame(height: 17).padding(.vertical, 7).padding(.horizontal, 8)
            .foregroundStyle(solid?.ink ?? .primary)
            .background(solid?.color ?? .primary.opacity(0.12), in: .capsule)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
