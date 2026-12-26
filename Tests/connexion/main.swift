// Essais de la connexion Pronote, sans réseau ni téléphone :
//   swiftc -parse-as-library -swift-version 5 Rose/Core/PronoteSession.swift Tests/connexion/main.swift -o /tmp/connexion && /tmp/connexion
import Foundation

final class MemoryStore: SecretStore {
    var values: [String: String] = [:]
    var locked = false
    var refuseWrites = false
    func read(_ key: String) -> SecretRead { locked ? .locked : values[key].map(SecretRead.value) ?? .missing }
    func write(_ value: String?, for key: String) -> Bool { if locked || refuseWrites { return false }; values[key] = value; return true }
}

/// Un faux Pronote : chaque clé ne sert qu'une fois, exactement comme le vrai.
@MainActor final class FakePronote {
    var valid = "k0", logins = 0, passwords = 0, sessionAlive = false, count = 0
    var failBefore: String?, failAfterIssue: String?
    var vault: TokenVault?
    func json(_ key: String) -> String { "{\"token\":\"\(key)\"}" }
    func login(_ refresh: String) async throws -> String {
        logins += 1
        try? await Task.sleep(for: .milliseconds(20))
        if let failBefore { throw PronoteEngineError(raw: failBefore) }
        guard refresh == json(valid) else { throw PronoteEngineError(raw: "BadCredentialsError: refus") }
        count += 1; valid = "k\(count)"
        vault?.save(json(valid)) // ce que fait le moteur dès que la clé arrive
        try? await Task.sleep(for: .milliseconds(20))
        if let failAfterIssue { throw PronoteEngineError(raw: failAfterIssue) }
        sessionAlive = true
        return json(valid)
    }
    func ask() async throws -> Int {
        try? await Task.sleep(for: .milliseconds(5))
        guard sessionAlive else { throw PronoteEngineError(raw: "SessionExpiredError: The session has expired") }
        return 1
    }
}

@main struct Essais {
    @MainActor static var failures = 0
    @MainActor static func check(_ name: String, _ ok: Bool) { print((ok ? "OK   " : "RATÉ ") + name); if !ok { failures += 1 } }

    @MainActor static func make(saved: Bool = true, password: Bool = false, data: Bool = true) -> (PronoteSession, FakePronote, MemoryStore, Clock) {
        let store = MemoryStore(), pronote = FakePronote(), clock = Clock()
        if saved { store.values["refresh"] = pronote.json("k0") }
        if password { store.values["credentials"] = "[\"u\",\"n\",\"p\"]" }
        let defaults = UserDefaults(suiteName: "essai-\(UUID().uuidString)")!
        let vault = TokenVault(store: store); pronote.vault = vault
        let session = PronoteSession(store: store, vault: vault, defaults: defaults, hasSavedData: data, hooks: .init(
            loginToken: { refresh, _ in try await pronote.login(refresh) },
            loginPassword: { _, _, _, _ in pronote.passwords += 1; pronote.count += 1; pronote.valid = "k\(pronote.count)"; pronote.sessionAlive = true; return pronote.json(pronote.valid) },
            now: { clock.now }))
        return (session, pronote, store, clock)
    }
    final class Clock { var now = Date(timeIntervalSince1970: 1_800_000_000) }

    @MainActor static func main() async {
        do { // dix écrans qui demandent en même temps
            let (s, p, store, _) = make()
            await withTaskGroup(of: Int.self) { g in for _ in 0..<10 { g.addTask { (try? await s.run { try await p.ask() }) ?? 0 } }; var ok = 0; for await v in g { ok += v }; check("dix demandes ensemble : toutes servies", ok == 10) }
            check("…avec une seule reconnexion", p.logins == 1)
            check("…et la clé enregistrée est la bonne", store.values["refresh"] == p.json(p.valid) && s.status == .connected)
        }
        do { // la session expire pendant que dix demandes sont en cours
            let (s, p, _, _) = make(); _ = try? await s.run { try await p.ask() }; p.sessionAlive = false
            await withTaskGroup(of: Int.self) { g in for _ in 0..<10 { g.addTask { (try? await s.run { try await p.ask() }) ?? 0 } }; var ok = 0; for await v in g { ok += v }; check("session expirée : dix demandes servies", ok == 10) }
            check("…avec une seule reconnexion de plus", p.logins == 2)
        }
        do { // coupure juste après l'arrivée de la nouvelle clé (l'ancien bug)
            let (s, p, store, _) = make(); p.failAfterIssue = "Unreachable: coupure"
            check("coupure après la clé : la demande échoue", (try? await s.run { try await p.ask() }) == nil)
            check("…mais l'élève reste connecté", s.status == .connected && store.values["refresh"] == p.json(p.valid))
            p.failAfterIssue = nil
            check("…et la fois d'après, ça repart", (try? await s.run { try await p.ask() }) == 1)
        }
        do { // pas de réseau, serveur en panne
            let (s, p, store, _) = make()
            for raw in ["Unreachable: offline", "BusyPageError: x", "PageUnavailableError: x", "AccessDeniedError: x"] { p.failBefore = raw; _ = try? await s.run { try await p.ask() } }
            check("réseau ou serveur en panne : jamais déconnecté", s.status == .connected && store.values["refresh"] == p.json("k0"))
            p.failBefore = nil
            check("…et ça repart tout seul", (try? await s.run { try await p.ask() }) == 1)
        }
        do { // trop de demandes
            let (s, p, _, clock) = make(); p.failBefore = "RateLimitedError: x"; _ = try? await s.run { try await p.ask() }; p.failBefore = nil
            _ = try? await s.run { try await p.ask() }; check("Pronote dit stop : on attend", p.logins == 1)
            clock.now += 301; check("…puis on reprend", (try? await s.run { try await p.ask() }) == 1)
        }
        do { // clé vraiment refusée
            let (s, p, store, clock) = make(); p.valid = "autre"
            for _ in 0..<5 { _ = try? await s.run { try await p.ask() } }
            check("clé refusée : invitation à se reconnecter, sans insister", s.status == .needsReconnect && p.logins == 1)
            check("…et rien n'est effacé", store.values["refresh"] != nil)
            clock.now += 7 * 3600; p.valid = "k0"
            check("…si Pronote s'était trompé, ça revient tout seul", (try? await s.run { try await p.ask() }) == 1 && s.status == .connected)
        }
        do { // mot de passe en secours
            let (s, p, _, _) = make(password: true); p.valid = "autre"
            check("clé refusée mais mot de passe connu : reconnexion invisible", (try? await s.run { try await p.ask() }) == 1 && s.status == .connected && p.passwords == 1)
        }
        do { // session récente réutilisée
            let (s, p, _, clock) = make(); for _ in 0..<4 { _ = try? await s.run { try await p.ask() }; clock.now += 60 }
            check("app rouverte souvent : pas de reconnexion inutile", p.logins == 1)
            clock.now += 600; _ = try? await s.run { try await p.ask() }; check("…après une longue pause, une seule", p.logins == 2)
        }
        do { // rubrique fermée
            let (s, p, _, _) = make(); _ = try? await s.run { try await p.ask() }
            _ = try? await s.run { throw PronoteEngineError(raw: "AccessDenied: rubrique fermée") }
            check("rubrique fermée : pas de reconnexion", p.logins == 1)
        }
        do { // iPhone redémarré, pas encore déverrouillé
            let store = MemoryStore(); store.locked = true
            let s = PronoteSession(store: store, defaults: UserDefaults(suiteName: "essai-\(UUID().uuidString)")!, hasSavedData: true, hooks: .init(loginToken: { _, _ in "" }, loginPassword: { _, _, _, _ in "" }))
            check("iPhone redémarré : toujours connecté", s.status == .connected)
            check("…sans inventer un nouvel identifiant", (try? s.device()) == nil)
        }
        do { // Trousseau qui refuse d'écrire
            let store = MemoryStore(); let vault = TokenVault(store: store); store.refuseWrites = true; vault.save("{\"token\":\"x\"}")
            check("clé gardée en mémoire si l'enregistrement rate", vault.current() == .value("{\"token\":\"x\"}"))
            store.refuseWrites = false; _ = vault.current(); check("…puis enregistrée", store.values["refresh"] == "{\"token\":\"x\"}")
        }
        do { let (s, _, _, _) = make(saved: false); check("déconnecté par l'ancienne version : données gardées, bandeau", s.status == .needsReconnect)
             let (n, _, _, _) = make(saved: false, data: false); check("nouvel élève : écran de bienvenue", n.status == .none) }
        print(failures == 0 ? "Tout est bon." : "\(failures) essai(s) raté(s)."); exit(failures == 0 ? 0 : 1)
    }
}
