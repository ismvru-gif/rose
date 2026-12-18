// Essaie toutes les rubriques sur le serveur de démonstration de Pronote (en ligne).
//   node test/features-test.mjs
import vm from "node:vm";
import fs from "node:fs";
import crypto from "node:crypto";

const code = fs.readFileSync(new URL("../../Rose/Resources/pronote-engine.js", import.meta.url), "utf8");
const native = {
  log: (s) => console.log("[js]", s),
  setTimeout: (fn, ms) => { setTimeout(fn, ms); return 0; },
  randomBytes: (n) => Array.from(crypto.randomBytes(n)),
  fetch: (reqJSON, cb) => {
    const req = JSON.parse(reqJSON);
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
const call = (fn, ...args) => new Promise((res, rej) => E[fn](...args, (err, out) => (err ? rej(JSON.parse(err).error) : res(JSON.parse(out)))));
const show = (label, value) => console.log("\n== " + label + "\n" + JSON.stringify(value, null, 1).slice(0, 1500));
let failures = 0;
const step = async (label, fn) => { try { const v = await fn(); show(label, v); return v; } catch (e) { failures++; console.log("\n!! " + label + " : " + e); return null; } };

await call("loginCredentials", "https://demo.index-education.net/pronote", "demonstration", "pronotevs", crypto.randomUUID());
const periods = await step("périodes", () => call("fetchPeriods"));
const grades = await step("notes", () => call("fetchGrades", periods?.grades?.current ?? ""));
if (grades) console.log("notes:", grades.grades.length, "matières:", grades.subjects.length, "moyenne:", JSON.stringify(grades.overall));
for (const p of periods?.gradebook?.periods ?? []) await step("bulletin " + p.name, () => call("fetchGradebook", p.id));
await step("compétences", async () => (await call("fetchEvaluations", periods?.evaluations?.current ?? "")).slice(0, 2));
await step("vie scolaire", () => call("fetchSchoolLife", periods?.notebook?.current ?? ""));
const now = new Date();
await step("emploi du temps", async () => (await call("fetchTimetable", now.toISOString(), new Date(+now + 7 * 864e5).toISOString())).slice(0, 3));
await step("actualités", async () => (await call("fetchNews")).slice(0, 2));
await step("cantine", async () => (await call("fetchMenus", now.toISOString())).slice(0, 2));
const discussions = await step("messagerie", async () => (await call("fetchDiscussions")).slice(0, 3));
if (discussions?.length) await step("messages", async () => (await call("fetchMessages", 0)).slice(0, 2));
await step("cahier de textes", async () => (await call("fetchLessons", new Date(+now - 7 * 864e5).toISOString(), now.toISOString())).slice(0, 2));
console.log("\nÉchecs :", failures);
process.exit(failures ? 1 : 0);
