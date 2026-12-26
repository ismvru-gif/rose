import Foundation
import Observation

// La connexion à Pronote, sans déconnexions surprises.
//
// Pronote donne une clé (« jeton ») qui ne sert qu'UNE fois : chaque reconnexion en renvoie une nouvelle.
// Trois règles évitent de la perdre :
//  1. une seule reconnexion à la fois, partagée par tout le monde (deux en même temps = une clé grillée) ;
//  2. la nouvelle clé est enregistrée à la seconde où elle arrive, avant toute autre demande ;
//  3. un problème de réseau ou de serveur n'efface jamais rien.

// MARK: - Coffre de la clé

enum SecretRead: Equatable {
    case value(String)
    /// Rien n'est enregistré.
    case missing
    /// L'iPhone vient de redémarrer et n'a pas encore été déverrouillé : la clé existe peut-être, on ne peut pas la lire.
    case locked
}

protocol SecretStore {
    func read(_ key: String) -> SecretRead
    @discardableResult func write(_ value: String?, for key: String) -> Bool
}

/// Range la clé dès qu'elle arrive. Appelé depuis le fil du moteur Pronote : protégé par un verrou.
final class TokenVault: @unchecked Sendable {
    private let store: SecretStore
    private let lock = NSLock()
    /// Copie gardée si le Trousseau refuse l'écriture, pour réessayer.
    private var unsaved: String?

    init(store: SecretStore) { self.store = store }

    func current() -> SecretRead {
        lock.lock(); defer { lock.unlock() }
        if let unsaved {
            if store.write(unsaved, for: "refresh") { self.unsaved = nil }
            return .value(unsaved)
        }
        return store.read("refresh")
    }

    func save(_ refresh: String) {
        guard refresh.contains("\"token\"") else { return }
        lock.lock(); defer { lock.unlock() }
        unsaved = store.write(refresh, for: "refresh") ? nil : refresh
    }

    func erase() {
        lock.lock(); defer { lock.unlock() }
        unsaved = nil
        store.write(nil, for: "refresh")
    }
}

// MARK: - Que faire d'une erreur ?

enum PronoteFailure: Equatable {
    /// La clé (ou le mot de passe) est refusée.
    case refused
    /// La session a expiré : se reconnecter suffit.
    case session
    /// Pas de réseau, ou Pronote ne répond pas.
    case offline
    /// Trop de demandes : Pronote bloque un moment.
    case limited
    /// Le reste (rubrique fermée, réponse illisible…) : se reconnecter n'y changerait rien.
    case other

    init(_ raw: String) {
        func has(_ words: String...) -> Bool { words.contains { raw.contains($0) } }
        if has("BadCredentials", "ReconnectNeeded") { self = .refused }
        else if has("RateLimited", "SuspendedIP") { self = .limited }
        else if has("Unreachable", "BusyPage") { self = .offline }
        else if has("AccessDenied", "AccountDisabled", "AuthenticateError", "SecurityError", "KeychainLocked", "TypeError", "ReferenceError") { self = .other }
        else if has("SessionExpired", "NotLoggedIn", "expir", "PageUnavailable", "SyntaxError", "ServerSideError", "Invalid", "invalid") { self = .session }
        else { self = .other }
    }
}

// MARK: - Session

@MainActor
@Observable
final class PronoteSession {
    enum Status: Equatable {
        /// Aucun compte relié.
        case none
        case connected
        /// Pronote refuse la clé : il faut rescanner un QR code. Les données déjà là restent visibles.
        case needsReconnect
    }

    struct Hooks {
        var loginToken: (_ refresh: String, _ device: String) async throws -> String
        var loginPassword: (_ url: String, _ username: String, _ password: String, _ device: String) async throws -> String
        /// Demande à iOS de laisser finir la reconnexion si l'app est quittée. Renvoie de quoi rendre ce temps.
        var keepAlive: () -> (() -> Void) = { {} }
        var log: (String) -> Void = { _ in }
        var now: () -> Date = { .now }
    }

    private(set) var status: Status

    @ObservationIgnored let vault: TokenVault
    @ObservationIgnored private let store: SecretStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let hooks: Hooks

    /// Dernière réponse de Pronote sur la session ouverte. `nil` : pas de session.
    @ObservationIgnored private var lastAnswer: Date?
    /// Change à chaque nouvelle session : évite que dix demandes en échec rouvrent dix sessions.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var login: Task<Void, Error>?
    @ObservationIgnored private var blockedUntil: Date?

    /// Pronote ferme une session restée sans demande : au-delà, on se reconnecte avant de demander quoi que ce soit.
    static let idleLimit: TimeInterval = 5 * 60
    /// Clé refusée : un essai automatique toutes les six heures, pas plus (l'élève peut réessayer à la main).
    static let retryAfterRefusal: TimeInterval = 6 * 3600
    static let pauseWhenLimited: TimeInterval = 5 * 60

    private static let refusedKey = "rose.connexion.refusee"
    private static let deviceKey = "rose.connexion.appareil"

    /// - Parameter hasSavedData: des devoirs sont déjà enregistrés. Sans clé, c'est un élève déconnecté par
    ///   l'ancienne version : on lui montre ses données avec une invitation à se reconnecter.
    init(store: SecretStore, vault: TokenVault? = nil, defaults: UserDefaults = .standard, hasSavedData: Bool, hooks: Hooks) {
        self.store = store
        self.vault = vault ?? TokenVault(store: store)
        self.defaults = defaults
        self.hooks = hooks
        switch self.vault.current() {
        case .value: status = defaults.object(forKey: Self.refusedKey) == nil ? .connected : .needsReconnect
        case .locked: status = .connected
        case .missing: status = hasSavedData ? .needsReconnect : .none
        }
    }

    // MARK: Se connecter à la main

    func start(_ refresh: String, credentials: [String]?) {
        vault.save(refresh)
        store.write(credentials.flatMap { try? String(decoding: JSONEncoder().encode($0), as: UTF8.self) }, for: "credentials")
        opened("connexion réussie")
    }

    func forget() {
        vault.erase()
        store.write(nil, for: "credentials")
        defaults.removeObject(forKey: Self.refusedKey)
        lastAnswer = nil
        generation += 1
        status = .none
        hooks.log("compte retiré")
    }

    /// Identifiant de cet iPhone pour Pronote. Il ne doit jamais changer : la clé y est attachée.
    func device() throws -> String {
        switch store.read("device") {
        case .value(let id):
            if defaults.string(forKey: Self.deviceKey) != id { defaults.set(id, forKey: Self.deviceKey) }
            return id
        case .locked:
            if let id = defaults.string(forKey: Self.deviceKey) { return id }
            throw PronoteEngineError(raw: "KeychainLocked")
        case .missing:
            let id = defaults.string(forKey: Self.deviceKey) ?? UUID().uuidString
            store.write(id, for: "device")
            defaults.set(id, forKey: Self.deviceKey)
            return id
        }
    }

    // MARK: Demander quelque chose à Pronote

    /// Lance une demande avec une session valide. Si la session a expiré, la rouvre et réessaie une seule fois.
    func run<T>(manual: Bool = false, _ work: () async throws -> T) async throws -> T {
        try await ensure(manual: manual)
        let used = generation
        do {
            let value = try await work()
            if used == generation { lastAnswer = hooks.now() }
            return value
        } catch {
            switch PronoteFailure(Self.raw(error)) {
            case .session:
                if used == generation { lastAnswer = nil }
                hooks.log("session expirée")
                try await ensure()
                let value = try await work()
                lastAnswer = hooks.now()
                return value
            case .offline:
                // Une demande perdue en route décale la numérotation de Pronote : la session n'est plus sûre.
                if used == generation { lastAnswer = nil }
                throw error
            case .limited:
                blockedUntil = hooks.now().addingTimeInterval(Self.pauseWhenLimited)
                throw error
            default:
                throw error
            }
        }
    }

    /// Ouvre une session si besoin. Tous ceux qui attendent partagent la même reconnexion.
    func ensure(manual: Bool = false) async throws {
        if let login { return try await login.value }
        if let lastAnswer, hooks.now().timeIntervalSince(lastAnswer) < Self.idleLimit { return }
        if let blockedUntil, hooks.now() < blockedUntil { throw PronoteEngineError(raw: "RateLimited") }
        if status == .needsReconnect, !manual,
           let refused = defaults.object(forKey: Self.refusedKey) as? Date,
           hooks.now().timeIntervalSince(refused) < Self.retryAfterRefusal {
            throw PronoteEngineError(raw: "ReconnectNeeded")
        }
        // Une tâche à part : fermer l'écran qui a lancé la demande n'interrompt pas la reconnexion.
        let task = Task { try await self.reconnect() }
        login = task
        defer { login = nil }
        try await task.value
    }

    private func reconnect() async throws {
        let refresh: String
        switch vault.current() {
        case .value(let saved): refresh = saved
        case .locked: throw PronoteEngineError(raw: "KeychainLocked")
        case .missing:
            status = status == .none ? .none : .needsReconnect
            throw PronoteEngineError(raw: "ReconnectNeeded")
        }
        let device = try device()
        let release = hooks.keepAlive()
        defer { release() }

        do {
            vault.save(try await hooks.loginToken(refresh, device))
            opened("reconnexion réussie")
        } catch {
            let raw = Self.raw(error)
            switch PronoteFailure(raw) {
            case .refused:
                if try await reconnectWithPassword(device: device) { return }
                hooks.log("clé refusée par Pronote")
                defaults.set(hooks.now(), forKey: Self.refusedKey)
                lastAnswer = nil
                status = .needsReconnect
                throw PronoteEngineError(raw: "ReconnectNeeded")
            case .limited:
                blockedUntil = hooks.now().addingTimeInterval(Self.pauseWhenLimited)
            default: break
            }
            hooks.log("reconnexion ratée : " + String(raw.prefix(80)))
            throw error
        }
    }

    /// Connecté avec identifiant et mot de passe : de quoi repartir si la clé est refusée.
    private func reconnectWithPassword(device: String) async throws -> Bool {
        guard case .value(let saved) = store.read("credentials"),
              let parts = try? JSONDecoder().decode([String].self, from: Data(saved.utf8)), parts.count == 3 else { return false }
        do {
            vault.save(try await hooks.loginPassword(parts[0], parts[1], parts[2], device))
            opened("reconnexion avec le mot de passe")
            return true
        } catch {
            if PronoteFailure(Self.raw(error)) == .refused { return false }
            throw error
        }
    }

    private func opened(_ message: String) {
        generation += 1
        lastAnswer = hooks.now()
        blockedUntil = nil
        defaults.removeObject(forKey: Self.refusedKey)
        status = .connected
        hooks.log(message)
    }

    private static func raw(_ error: Error) -> String { (error as? PronoteEngineError)?.raw ?? String(describing: error) }
}

/// Erreur venue du moteur Pronote, avec un message clair pour l'élève.
struct PronoteEngineError: LocalizedError {
    let raw: String
    var errorDescription: String? {
        if raw.contains("ReconnectNeeded") { return "Pronote demande de te reconnecter avec un nouveau QR code." }
        if raw.contains("KeychainLocked") { return "Déverrouille ton iPhone, puis réessaie." }
        if raw.contains("BadCredentials") { return "Identifiants ou code incorrects." }
        if raw.contains("SessionExpired") || raw.contains("NotLoggedIn") { return "La session Pronote a expiré, tire vers le bas pour réessayer." }
        if raw.contains("Unreachable: offline") { return "Pas de connexion Internet." }
        if raw.contains("Unreachable") || raw.contains("BusyPage") || raw.contains("PageUnavailable") { return "Pronote est injoignable pour le moment." }
        if raw.contains("RateLimited") || raw.contains("SuspendedIP") { return "Pronote demande une petite pause : réessaie dans quelques minutes." }
        if raw.contains("AccessDenied") { return "Cette rubrique est fermée par ton établissement." }
        if raw.contains("AccountDisabled") { return "Ton compte Pronote est désactivé." }
        if raw.contains("SecurityError") { return "Pronote veut que tu règles la sécurité de ton compte : ouvre Pronote sur un ordinateur, puis reconnecte-toi." }
        return raw
    }
}

/// Petit journal de la connexion (sans clé ni nom), affiché dans Réglages : utile si un souci revient.
enum ConnectionLog {
    private static let key = "rose.connexion.journal"
    private static let lock = NSLock()

    static func add(_ message: String) {
        lock.lock(); defer { lock.unlock() }
        var lines = UserDefaults.standard.stringArray(forKey: key) ?? []
        lines.append("\(Date.now.formatted(.dateTime.day().month(.twoDigits).hour().minute().second().locale(Locale(identifier: "fr_FR")))) · \(message)")
        UserDefaults.standard.set(Array(lines.suffix(60)), forKey: key)
    }

    static var lines: [String] { (UserDefaults.standard.stringArray(forKey: key) ?? []).reversed() }
}
