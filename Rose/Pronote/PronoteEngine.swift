import Foundation
import JavaScriptCore
import Security

/// Fait tourner la bibliothèque open source Pawnote (JavaScript) dans JavaScriptCore,
/// directement sur l'iPhone. Les requêtes réseau passent par URLSession.
final class PronoteEngine {
    static let shared = PronoteEngine()

    typealias EngineError = PronoteEngineError

    /// Appelé sur le fil du moteur, dès que Pronote donne la nouvelle clé (avant toute autre demande).
    var onTokenIssued: ((String) -> Void)?

    private let queue = DispatchQueue(label: "com.rose.js")
    private var context: JSContext!
    private let http = HTTPBridge()

    private init() {
        queue.sync { self.setUp() }
    }

    private func setUp() {
        let ctx: JSContext = JSContext()
        ctx.exceptionHandler = { _, exc in
            print("[JS exception]", exc?.toString() ?? "?")
        }

        let native = JSValue(newObjectIn: ctx)!
        let queue = self.queue
        let http = self.http

        let log: @convention(block) (String) -> Void = { print("[JS]", $0) }

        let setTimeout: @convention(block) (JSValue, Double) -> Int = { fn, ms in
            queue.asyncAfter(deadline: .now() + .milliseconds(Int(max(0, ms)))) {
                fn.call(withArguments: [])
            }
            return 0
        }

        let randomBytes: @convention(block) (Int) -> [Int] = { count in
            var bytes = [UInt8](repeating: 0, count: max(0, count))
            _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
            return bytes.map(Int.init)
        }

        let fetch: @convention(block) (String, JSValue) -> Void = { requestJSON, callback in
            http.perform(requestJSON) { error, responseJSON in
                queue.async {
                    let args: [Any] = [error.map { $0 as Any } ?? NSNull(),
                                       responseJSON.map { $0 as Any } ?? NSNull()]
                    callback.call(withArguments: args)
                }
            }
        }

        let tokenIssued: @convention(block) (String) -> Void = { [weak self] json in self?.onTokenIssued?(json) }

        native.setObject(unsafeBitCast(tokenIssued, to: AnyObject.self), forKeyedSubscript: "tokenIssued" as NSString)
        native.setObject(unsafeBitCast(log, to: AnyObject.self), forKeyedSubscript: "log" as NSString)
        native.setObject(unsafeBitCast(setTimeout, to: AnyObject.self), forKeyedSubscript: "setTimeout" as NSString)
        native.setObject(unsafeBitCast(randomBytes, to: AnyObject.self), forKeyedSubscript: "randomBytes" as NSString)
        native.setObject(unsafeBitCast(fetch, to: AnyObject.self), forKeyedSubscript: "fetch" as NSString)
        ctx.setObject(native, forKeyedSubscript: "__native" as NSString)

        guard let url = Bundle.main.url(forResource: "pronote-engine", withExtension: "js"),
              let code = try? String(contentsOf: url, encoding: .utf8) else {
            fatalError("pronote-engine.js manquant dans l'app")
        }
        ctx.evaluateScript(code, withSourceURL: url)
        context = ctx
    }

    /// Appelle une fonction de RoseEngine (JS) et attend son résultat JSON.
    private func call(_ name: String, _ args: [Any]) async throws -> Data {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
            queue.async {
                var resumed = false
                let done: @convention(block) (JSValue, JSValue) -> Void = { err, out in
                    guard !resumed else { return }
                    resumed = true
                    if !err.isNull && !err.isUndefined {
                        let raw = err.toString() ?? "Erreur inconnue"
                        let message = (try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])?["error"] as? String
                        cont.resume(throwing: EngineError(raw: message ?? raw))
                    } else {
                        cont.resume(returning: Data((out.toString() ?? "null").utf8))
                    }
                }
                guard let fn = self.context.objectForKeyedSubscript("RoseEngine")?.objectForKeyedSubscript(name),
                      !fn.isUndefined else {
                    resumed = true
                    cont.resume(throwing: EngineError(raw: "Moteur Pronote non chargé"))
                    return
                }
                fn.call(withArguments: args + [unsafeBitCast(done, to: AnyObject.self)])
            }
        }
    }

    // MARK: - API

    func loginQR(qr: String, pin: String, deviceUUID: String) async throws -> String {
        String(decoding: try await call("loginQr", [qr, pin, deviceUUID]), as: UTF8.self)
    }

    func loginCredentials(url: String, username: String, password: String, deviceUUID: String) async throws -> String {
        String(decoding: try await call("loginCredentials", [url, username, password, deviceUUID]), as: UTF8.self)
    }

    func loginToken(refresh: String, deviceUUID: String) async throws -> String {
        String(decoding: try await call("loginToken", [refresh, deviceUUID]), as: UTF8.self)
    }

    func fetchAll(from: Date, to: Date) async throws -> EnginePayload {
        let f = ISO8601DateFormatter()
        let data = try await call("fetchAll", [f.string(from: from), f.string(from: to)])
        return try EnginePayload.decoder.decode(EnginePayload.self, from: data)
    }

    func setDone(id: String, done: Bool) async throws {
        _ = try await call("setDone", [id, done])
    }

    /// Notes, bulletins, vie scolaire… : chaque fonction du moteur renvoie du JSON décodé ici.
    func fetch<T: Decodable>(_ type: T.Type, _ name: String, _ args: [Any] = []) async throws -> T {
        try EnginePayload.decoder.decode(T.self, from: try await call(name, args))
    }
}

// MARK: - Données renvoyées par le moteur

struct EnginePayload: Decodable {
    struct Assignment: Decodable {
        let id: String
        let subject: String
        let description: String
        let deadline: Date
        let done: Bool
        let color: String?
    }
    struct Test: Decodable {
        let id: String
        let subject: String
        let start: Date
        let end: Date
        let room: String?
    }
    let assignments: [Assignment]
    let tests: [Test]
    let lessons: [Lesson]?
    let student: String?

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let date = withFrac.date(from: s) ?? plain.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "Date invalide: \(s)"))
        }
        return d
    }()
}

// MARK: - Pont HTTP (URLSession sans gestion automatique des cookies)

final class HTTPBridge: NSObject, URLSessionTaskDelegate {
    private struct Req: Decodable {
        let url: String
        let method: String
        let headers: [String: String]
        let body: String?
        let redirect: String
    }

    private lazy var followSession = URLSession(configuration: Self.config)
    private lazy var manualSession = URLSession(configuration: Self.config, delegate: self, delegateQueue: nil)

    private static var config: URLSessionConfiguration {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        c.urlCache = nil
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 60
        return c
    }

    // Redirection "manual" : on rend la réponse 3xx telle quelle.
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func perform(_ json: String, completion: @escaping (_ error: String?, _ response: String?) -> Void) {
        guard let req = try? JSONDecoder().decode(Req.self, from: Data(json.utf8)),
              let url = URL(string: req.url) else {
            completion("Requête invalide", nil); return
        }
        var r = URLRequest(url: url)
        r.httpMethod = req.method
        r.httpShouldHandleCookies = false
        for (k, v) in req.headers { r.setValue(v, forHTTPHeaderField: k) }
        if let body = req.body { r.httpBody = Data(body.utf8) }

        let session = req.redirect == "manual" ? manualSession : followSession
        session.dataTask(with: r) { data, response, error in
            if let error {
                // « Unreachable » : la connexion sait que c'est le réseau, et n'efface rien.
                let offline = [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff].contains((error as? URLError)?.code)
                completion("Unreachable: " + (offline ? "offline" : error.localizedDescription), nil); return
            }
            guard let http = response as? HTTPURLResponse else { completion("Réponse invalide", nil); return }
            var headers: [String: String] = [:]
            for (k, v) in http.allHeaderFields {
                headers[String(describing: k).lowercased()] = String(describing: v)
            }
            let content = data.flatMap { String(data: $0, encoding: .utf8) ?? String(data: $0, encoding: .isoLatin1) } ?? ""
            let payload: [String: Any] = ["status": http.statusCode, "headers": headers, "content": content]
            guard let out = try? JSONSerialization.data(withJSONObject: payload) else {
                completion("Encodage impossible", nil); return
            }
            completion(nil, String(decoding: out, as: UTF8.self))
        }.resume()
    }
}
