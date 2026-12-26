// Vérifie que le nouveau jeton est transmis à l'app AVANT toute autre demande, même si la suite échoue.
// Utilise le serveur de démonstration public de Pronote : node test/token-test.mjs
import vm from "node:vm";
import fs from "node:fs";
import crypto from "node:crypto";

const code = fs.readFileSync(new URL("../../Rose/Resources/pronote-engine.js", import.meta.url), "utf8");

const attempt = async (failAfterToken) => {
  const events = [];
  const native = {
    log: () => {}, setTimeout: (fn, ms) => { setTimeout(fn, ms); return 0; },
    randomBytes: (n) => Array.from(crypto.randomBytes(n)),
    tokenSent: () => events.push("envoyé"),
    tokenIssued: (json) => events.push(JSON.parse(json).token ? "reçu" : "vide"),
    fetch: (reqJSON, cb) => {
      const req = JSON.parse(reqJSON);
      if (failAfterToken && events.includes("reçu")) { events.push("coupure"); return setTimeout(() => cb("Unreachable: coupure simulée", null), 1); }
      events.push("demande");
      fetch(req.url, { method: req.method, headers: req.headers, body: req.body ?? undefined, redirect: req.redirect, signal: AbortSignal.timeout(20000) })
        .then(async (r) => { const h = {}; r.headers.forEach((v, k) => (h[k] = v)); cb(null, JSON.stringify({ status: r.status, headers: h, content: await r.text() })); })
        .catch((e) => cb("Unreachable: " + e, null));
    },
  };
  const ctx = vm.createContext({ __native: native });
  vm.runInContext(code, ctx);
  const call = (fn, ...a) => new Promise((res) => ctx.RoseEngine[fn](...a, (err, out) => res({ err: err && JSON.parse(err).error, out: out && JSON.parse(out) })));
  const login = await call("loginCredentials", "https://demo.index-education.net/pronote", "demonstration", "pronotevs", crypto.randomUUID());
  const after = await call("fetchPeriods");
  return { events, login, after };
};

const [normal, cut] = await Promise.all([attempt(false), attempt(true)]);
const check = (name, ok) => { console.log((ok ? "OK  " : "RATÉ ") + name); if (!ok) process.exitCode = 1; };
check("connexion normale", !normal.login.err && normal.login.out.token);
check("le jeton est reçu avant la dernière demande", normal.events.indexOf("reçu") > normal.events.indexOf("envoyé") && normal.events.indexOf("reçu") < normal.events.lastIndexOf("demande"));
check("coupure juste après : la connexion échoue", !!cut.login.err);
check("…mais le nouveau jeton a bien été transmis", cut.events.includes("reçu") && cut.events.indexOf("reçu") < cut.events.indexOf("coupure"));
check("…et la session à moitié ouverte n'est pas utilisée", String(cut.after.err).includes("NotLoggedIn"));
console.log(normal.events.join(" → "), "|", cut.login.err);
