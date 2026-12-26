import AppIntents
import WidgetKit

// Répondre directement dans le widget, sans ouvrir Rose.

private func change(_ work: (inout ReviewBook) -> Void) {
    var book = ReviewBook.load()
    work(&book)
    book.save()
    WidgetCenter.shared.reloadAllTimelines()
}

private func advance(_ book: inout ReviewBook, after id: String) {
    let snapshot = WidgetSnapshot.load()
    book.current = book.next(snapshot.cards, evals: snapshot.evals, at: .now, excluding: id).map { .init(id: $0.id, since: .now) }
}

struct RevealIntent: AppIntent {
    static let title: LocalizedStringResource = "Voir la réponse"
    static let isDiscoverable = false
    @Parameter(title: "Question") var card: String
    init() {}
    init(_ card: String) { self.card = card }
    func perform() async throws -> some IntentResult {
        change { $0.current = .init(id: card, revealed: true, since: .now) }
        return .result()
    }
}

/// « Je savais » ou « À revoir », puis la question suivante.
struct KnownIntent: AppIntent {
    static let title: LocalizedStringResource = "Je savais ou à revoir"
    static let isDiscoverable = false
    @Parameter(title: "Question") var card: String
    @Parameter(title: "Je savais") var known: Bool
    init() {}
    init(_ card: String, known: Bool) { self.card = card; self.known = known }
    func perform() async throws -> some IntentResult {
        change { $0.answer(card, known: known, at: .now); advance(&$0, after: card) }
        return .result()
    }
}

/// Choisir une réponse du quiz : juste ou faux s'affiche aussitôt.
struct PickIntent: AppIntent {
    static let title: LocalizedStringResource = "Choisir une réponse"
    static let isDiscoverable = false
    @Parameter(title: "Question") var card: String
    @Parameter(title: "Réponse") var index: Int
    init() {}
    init(_ card: String, _ index: Int) { self.card = card; self.index = index }
    func perform() async throws -> some IntentResult {
        guard let shown = WidgetSnapshot.load().cards.first(where: { $0.id == card }) else { return .result() }
        change {
            // Deux touches rapides ne comptent qu'une fois.
            guard $0.current?.id != card || $0.current?.picked == nil else { return }
            $0.answer(card, known: index == shown.good, at: .now)
            $0.current = .init(id: card, revealed: true, picked: index, since: .now)
        }
        return .result()
    }
}

struct NextIntent: AppIntent {
    static let title: LocalizedStringResource = "Question suivante"
    static let isDiscoverable = false
    @Parameter(title: "Question") var card: String
    init() {}
    init(_ card: String) { self.card = card }
    func perform() async throws -> some IntentResult {
        change { advance(&$0, after: card) }
        return .result()
    }
}
