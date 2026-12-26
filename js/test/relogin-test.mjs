// Reconnexion par jeton sur le serveur de démonstration public : plusieurs fois de suite, puis avec un jeton déjà utilisé.
import vm from "node:vm";
import fs from "node:fs";
import crypto from "node:crypto";
const code = fs.readFileSync(new URL("../../Rose/Resources/pronote-engine.js", import.meta.url), "utf8");
const engine = () => {
  const native = { log: () => {}, setTimeout: (fn, ms) => { setTimeout(fn, ms); return 0; }, randomBytes: (n) => Array.from(crypto.randomBytes(n)),
    fetch: (reqJSON, cb) => { const req = JSON.parse(reqJSON);
      fetch(req.url, { method: req.method, headers: req.headers, body: req.body ?? undefined, redirect: req.redirect, signal: AbortSignal.timeout(20000) })
        .then(async (r) => { const h = {}; r.headers.forEach((v, k) => (h[k] = v)); cb(null, JSON.stringify({ status: r.status, headers: h, content: await r.text() })); }).catch((e) => cb("Unreachable: " + e, null)); } };
  const ctx = vm.createContext({ __native: native }); vm.runInContext(code, ctx);
  return (fn, ...a) => new Promise((res) => ctx.RoseEngine[fn](...a, (err, out) => res({ err: err && JSON.parse(err).error, out: out && JSON.parse(out) })));
};
const uuid = crypto.randomUUID();
let r = await engine()("loginCredentials", "https://demo.index-education.net/pronote", "demonstration", "pronotevs", uuid);
console.log("connexion", r.err ?? "OK");
const used = [r.out];
for (let i = 1; i <= 3 && r.out; i++) {
  const call = engine();
  r = await call("loginToken", JSON.stringify(used.at(-1)), uuid);
  console.log("reconnexion", i, r.err ?? "OK", r.out ? "nouveau jeton différent : " + (r.out.token !== used.at(-1).token) : "");
  if (r.out) { used.push(r.out); if (i === 1) { const p = await call("fetchPeriods"); console.log("  données après reconnexion :", p.err ?? "OK"); } }
}
if (used.length > 2) {
  console.log("jeton déjà utilisé :", (await engine()("loginToken", JSON.stringify(used[1]), uuid)).err ?? "accepté");
  const both = await Promise.all([engine()("loginToken", JSON.stringify(used.at(-1)), uuid), engine()("loginToken", JSON.stringify(used.at(-1)), uuid)]);
  console.log("deux en même temps :", both.map((x) => x.err ?? "OK").join(" | "));
}
