// Exécute le bundle dans un contexte "nu" (ECMAScript seul, comme JavaScriptCore)
// avec exactement les fonctions natives que l'app Swift fournit.
import vm from "node:vm";
import fs from "node:fs";
import crypto from "node:crypto";

const code = fs.readFileSync(new URL("../../Rose/Resources/pronote-engine.js", import.meta.url), "utf8");
const live = process.argv.includes("--live");
const requests = [];

const native = {
  log: (s) => console.log("[js]", s),
  setTimeout: (fn, ms) => { setTimeout(fn, ms); return 0; },
  randomBytes: (n) => Array.from(crypto.randomBytes(n)),
  fetch: (reqJSON, cb) => {
    const req = JSON.parse(reqJSON);
    requests.push(req);
    if (!live) return setTimeout(() => cb("offline test", null), 1);
    fetch(req.url, { method: req.method, headers: req.headers, body: req.body ?? undefined, redirect: req.redirect })
      .then(async (r) => {
        const headers = {};
        r.headers.forEach((v, k) => (headers[k] = v));
        const sc = r.headers.getSetCookie?.();
        if (sc?.length) headers["set-cookie"] = sc.join(", ");
        cb(null, JSON.stringify({ status: r.status, headers, content: await r.text() }));
      })
      .catch((e) => cb(String(e), null));
  },
};

const ctx = vm.createContext({ __native: native });
vm.runInContext(code, ctx);
const E = ctx.RoseEngine;
if (!E) throw new Error("RoseEngine non exposé");
console.log("OK chargé, fonctions:", Object.keys(E).join(", "));

const call = (fn, ...args) => new Promise((res, rej) => E[fn](...args, (err, out) => (err ? rej(JSON.parse(err).error) : res(JSON.parse(out)))));

const uuid = crypto.randomUUID();
try {
  const r = await call("loginCredentials", "https://demo.index-education.net/pronote", "demonstration", "pronotevs", uuid);
  console.log("login OK", r.username, r.kind, "token?", !!r.token);
  const now = new Date();
  const data = await call("fetchAll", new Date(now - 7 * 864e5).toISOString(), new Date(+now + 21 * 864e5).toISOString());
  console.log("devoirs:", data.assignments.length, "contrôles:", data.tests.length);
  console.log(JSON.stringify(data.assignments.slice(0, 2), null, 1));
  console.log(JSON.stringify(data.tests.slice(0, 2), null, 1));
  try {
    const r2 = await call("loginToken", JSON.stringify(r), uuid);
    console.log("reconnexion par jeton OK", !!r2.token);
  } catch (e) {
    console.log("⚠️ reconnexion par jeton refusée (normal sur le serveur de démo) :", e);
  }
} catch (e) {
  console.log("Erreur:", e);
  console.log("Requêtes tentées:", requests.map((r) => r.method + " " + r.url));
  if (live) process.exit(1);
}
