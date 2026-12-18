// Moteur Pronote embarqué dans l'app (JavaScriptCore).
// Swift fournit : __native.fetch, __native.setTimeout, __native.randomBytes, __native.log
import "./prelude.js";
import "core-js/actual/url";
import "core-js/actual/url-search-params";
import * as pronote from "pawnote";
import { decode } from "html-entities";

const g = globalThis;

// ---------- Fetcher pawnote -> URLSession ----------
const nativeFetcher = (req) =>
  new Promise((resolve, reject) => {
    let headers = req.headers || {};
    if (typeof headers.forEach === "function" && typeof headers.get === "function") {
      const obj = {};
      headers.forEach((v, k) => (obj[k] = v));
      headers = obj;
    }
    g.__native.fetch(
      JSON.stringify({
        url: typeof req.url === "string" ? req.url : req.url.href,
        method: req.method || "GET",
        headers,
        body: req.content ?? null,
        redirect: req.redirect || "follow",
      }),
      (err, raw) => {
        if (err) return reject(new Error(err));
        const res = JSON.parse(raw);
        const lower = {};
        for (const k of Object.keys(res.headers)) lower[k.toLowerCase()] = res.headers[k];
        resolve({ status: res.status, content: res.content, headers: lower });
      }
    );
  });

let session = null;

const cleanText = (html) =>
  decode(
    String(html || "")
      .replace(/<br\s*\/?>/gi, "\n")
      .replace(/<\/(p|div|li)>/gi, "\n")
      .replace(/<[^>]+>/g, "")
  )
    .replace(/\u00a0/g, " ")
    .replace(/\n{3,}/g, "\n\n")
    .trim();

const errorPayload = (e) => JSON.stringify({ error: (e && (e.name + ": " + e.message)) || String(e) });

const wrap = (fn) => (...args) => {
  const done = args.pop();
  Promise.resolve()
    .then(() => fn(...args))
    .then((r) => done(null, JSON.stringify(r)))
    .catch((e) => done(errorPayload(e), null));
};

g.RoseEngine = {
  // qr: texte brut du QR code (JSON), pin: 4 chiffres choisis sur Pronote
  loginQr: wrap(async (qrText, pin, deviceUUID) => {
    session = pronote.createSessionHandle(nativeFetcher);
    const qr = typeof qrText === "string" ? JSON.parse(qrText) : qrText;
    return pronote.loginQrCode(session, { deviceUUID, pin, qr });
  }),

  // Connexion directe (identifiant / mot de passe Pronote, sans ENT)
  loginCredentials: wrap(async (url, username, password, deviceUUID) => {
    session = pronote.createSessionHandle(nativeFetcher);
    return pronote.loginCredentials(session, {
      url, username, password, kind: pronote.AccountKind.STUDENT, deviceUUID,
    });
  }),

  // refresh: objet renvoyé par une connexion précédente
  loginToken: wrap(async (refreshText, deviceUUID) => {
    const r = JSON.parse(refreshText);
    session = pronote.createSessionHandle(nativeFetcher);
    return pronote.loginToken(session, {
      url: r.url, kind: r.kind, username: r.username, token: r.token,
      deviceUUID, navigatorIdentifier: r.navigatorIdentifier,
    });
  }),

  // Devoirs + contrôles prévus à l'emploi du temps entre deux dates ISO
  fetchAll: wrap(async (fromISO, toISO) => {
    if (!session) throw new Error("NotLoggedIn: pas de session");
    const from = new Date(fromISO), to = new Date(toISO);
    const out = { assignments: [], tests: [], student: session.user?.resources?.[0]?.name ?? null };

    const assignments = await pronote.assignmentsFromIntervals(session, from, to);
    for (const a of assignments) {
      out.assignments.push({
        id: a.id,
        subject: a.subject?.name ?? "Matière",
        description: cleanText(a.description),
        deadline: a.deadline.toISOString(),
        done: !!a.done,
        color: a.backgroundColor || null,
        themes: (a.themes || []).map((t) => t.name),
      });
    }

    try {
      const timetable = await pronote.timetableFromIntervals(session, from, to);
      pronote.parseTimetable(session, timetable, {
        withSuperposedCanceledClasses: false, withCanceledClasses: false, withPlannedClasses: true,
      });
      for (const c of timetable.classes || []) {
        if (c.is === "lesson" && c.test && !c.canceled) {
          out.tests.push({
            id: c.id,
            subject: c.subject?.name ?? c.title ?? "Contrôle",
            start: c.startDate.toISOString(),
            end: c.endDate.toISOString(),
            room: (c.classrooms || [])[0] ?? null,
          });
        }
      }
    } catch (e) {
      g.__native.log("timetable: " + e);
    }
    return out;
  }),

  setDone: wrap(async (id, done) => {
    if (!session) throw new Error("NotLoggedIn: pas de session");
    await pronote.assignmentStatus(session, id, !!done);
    return { ok: true };
  }),
};
