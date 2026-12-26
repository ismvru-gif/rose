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

// Le jeton Pronote ne sert qu'une fois : Swift enregistre le nouveau dès qu'il arrive.
const hooks = {
  onAuthenticationSent: () => g.__native.tokenSent?.(),
  onTokenIssued: (information) => g.__native.tokenIssued?.(JSON.stringify(information)),
};

// La session en cours n'est remplacée qu'une fois la nouvelle connexion terminée :
// une demande lancée pendant ce temps ne tombe pas sur une session à moitié ouverte.
const open = async (login) => {
  const next = pronote.createSessionHandle(nativeFetcher);
  const information = await login(next);
  session = next;
  return information;
};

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
    const qr = typeof qrText === "string" ? JSON.parse(qrText) : qrText;
    return open((next) => pronote.loginQrCode(next, { deviceUUID, pin, qr }, hooks));
  }),

  // Connexion directe (identifiant / mot de passe Pronote, sans ENT)
  loginCredentials: wrap(async (url, username, password, deviceUUID) => {
    return open((next) => pronote.loginCredentials(next, {
      url, username, password, kind: pronote.AccountKind.STUDENT, deviceUUID,
    }, hooks));
  }),

  // refresh: objet renvoyé par une connexion précédente
  loginToken: wrap(async (refreshText, deviceUUID) => {
    const r = JSON.parse(refreshText);
    const attempt = (plainToken) => open((next) => pronote.loginToken(next, {
      url: r.url, kind: r.kind, username: r.username, token: r.token,
      deviceUUID, navigatorIdentifier: r.navigatorIdentifier, plainToken,
    }, hooks));
    try {
      return await attempt(false);
    } catch (e) {
      if (e?.name !== "BadCredentialsError") throw e;
      return attempt(true); // deux essais au plus : Pronote bloque une adresse qui insiste
    }
  }),

  // Devoirs + contrôles prévus à l'emploi du temps entre deux dates ISO
  fetchAll: wrap(async (fromISO, toISO) => {
    if (!session) throw new Error("NotLoggedIn: pas de session");
    const from = new Date(fromISO), to = new Date(toISO);
    const out = { assignments: [], tests: [], lessons: null, student: session.user?.resources?.[0]?.name ?? null };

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
        withSuperposedCanceledClasses: false, withCanceledClasses: true, withPlannedClasses: true,
      });
      // Le même emploi du temps sert aux contrôles, à l'écran « EDT » et aux widgets : une seule demande.
      out.lessons = (timetable.classes || []).map(lessonJSON).filter((l) => l.start && l.end);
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

// ---------- Notes, bulletins, vie scolaire… (ajouté pour « tout Pronote ») ----------

const iso = (d) => (d instanceof Date && !isNaN(d) ? d.toISOString() : null);
const lessonJSON = (c) => ({
  id: c.id, kind: c.is, start: iso(c.startDate), end: iso(c.endDate),
  subject: c.subject?.name ?? c.title ?? (c.is === "detention" ? "Retenue" : c.is === "activity" ? "Activité" : "Cours"),
  teachers: c.teacherNames || [], rooms: c.classrooms || [], groups: c.groupNames || [],
  canceled: !!c.canceled, status: c.status || null, test: !!c.test, exempted: !!c.exempted,
  color: c.backgroundColor || null, notes: c.notes || null,
});
const need = () => { if (!session) throw new Error("NotLoggedIn: pas de session"); };
const tabOf = (location) => session.user?.resources?.[0]?.tabs?.get(location);
const periodOf = (location, id) => {
  const tab = tabOf(location);
  if (!tab) throw new Error("AccessDenied: rubrique fermée par l'établissement");
  const period = (tab.periods || []).find((p) => p.id === id) || tab.defaultPeriod || tab.periods?.[0];
  if (!period) throw new Error("AccessDenied: aucune période");
  return period;
};
const periodsJSON = (location) => {
  const tab = tabOf(location);
  if (!tab) return null;
  return {
    current: tab.defaultPeriod?.id ?? tab.periods?.[0]?.id ?? null,
    periods: (tab.periods || []).map((p) => ({ id: p.id, name: p.name, start: iso(p.startDate), end: iso(p.endDate) })),
  };
};

// Libellé d'une note Pronote : 12,5 ; Abs ; Disp ; N.Not ; Inap ; N.Rdu ; Félicitations.
const KIND_LABEL = { 1: "Abs", 2: "Disp", 3: "N.Not", 4: "Inap", 5: "N.Rdu", 6: "Abs (0)", 7: "N.Rdu (0)", 8: "Félicitations" };
const num = (n) => (Number.isFinite(n) ? Math.round(n * 100) / 100 : null);
const gradeJSON = (v) => {
  if (!v) return null;
  const kind = v.kind ?? 0;
  const points = num(v.points);
  return { points: kind === 0 || kind === 6 || kind === 7 ? points : null, label: kind === 0 ? String(points).replace(".", ",") : KIND_LABEL[kind] || "?" };
};
const file = (a) => (a ? { name: a.name, url: a.url } : null);

g.RoseEngine.fetchPeriods = wrap(async () => {
  need();
  const L = pronote.TabLocation;
  return {
    grades: periodsJSON(L.Grades), gradebook: periodsJSON(L.Gradebook), evaluations: periodsJSON(L.Evaluations),
    notebook: periodsJSON(L.Notebook),
    available: {
      timetable: !!tabOf(L.Timetable), news: !!tabOf(L.News), menus: !!tabOf(L.Menus),
      discussions: !!tabOf(L.Discussions), resources: !!tabOf(L.Resources),
    },
  };
});

g.RoseEngine.fetchGrades = wrap(async (periodId) => {
  need();
  const period = periodOf(pronote.TabLocation.Grades, periodId);
  const o = await pronote.gradesOverview(session, period);
  return {
    period: period.id,
    overall: gradeJSON(o.overallAverage), classOverall: gradeJSON(o.classAverage),
    subjects: (o.subjectsAverages || []).map((s) => ({
      id: s.subject?.id, name: s.subject?.name ?? "Matière", color: s.backgroundColor || null,
      student: gradeJSON(s.student), classAverage: gradeJSON(s.class_average), min: gradeJSON(s.min), max: gradeJSON(s.max),
      outOf: gradeJSON(s.outOf),
    })),
    grades: (o.grades || []).map((x) => ({
      id: x.id, subject: x.subject?.name ?? "Matière", subjectID: x.subject?.id,
      value: gradeJSON(x.value), outOf: gradeJSON(x.outOf), coefficient: x.coefficient ?? 1,
      date: iso(x.date), average: gradeJSON(x.average), min: gradeJSON(x.min), max: gradeJSON(x.max),
      comment: x.comment || "", isBonus: !!x.isBonus, isOptional: !!x.isOptional,
      subjectFile: file(x.subjectFile), correctionFile: file(x.correctionFile),
    })),
  };
});

g.RoseEngine.fetchGradebook = wrap(async (periodId) => {
  need();
  const period = periodOf(pronote.TabLocation.Gradebook, periodId);
  try {
    const b = await pronote.gradebook(session, period);
    return {
      period: period.id, available: true, pdf: b.url || null,
      assessments: (b.overallAssessments || []).filter((a) => a.value).map((a) => ({ name: a.name, value: cleanText(a.value) })),
      subjects: (b.subjects || []).map((s) => ({
        name: s.subject?.name ?? "Matière", group: (typeof s.subjectGroup === "string" ? s.subjectGroup : s.subjectGroup?.L ?? s.subjectGroup?.name) || null, coefficient: Number.isFinite(s.coef) ? s.coef : null,
        student: num(s.averages?.student), classAverage: num(s.averages?.classOverall),
        min: num(s.averages?.min), max: num(s.averages?.max),
        assessments: (s.assessments || []).filter(Boolean).map(cleanText),
        teachers: [...new Set((s.teachers || []).flat().filter(Boolean))],
      })),
    };
  } catch (e) {
    const text = String(e?.message || e);
    if (String(e?.name || e).includes("PageUnavailable") || String(e?.name).includes("ServerSide"))
      return { period: period.id, available: false, message: text.includes("publié") ? text : null, subjects: [], assessments: [], pdf: null };
    throw e;
  }
});

g.RoseEngine.fetchEvaluations = wrap(async (periodId) => {
  need();
  const period = periodOf(pronote.TabLocation.Evaluations, periodId);
  const list = await pronote.evaluations(session, period);
  return list.map((e) => ({
    id: e.id, name: e.name, subject: e.subject?.name ?? "Matière", teacher: e.teacher || "", date: iso(e.date),
    description: cleanText(e.description), coefficient: e.coefficient ?? 1,
    skills: (e.skills || []).map((k) => ({ level: k.level, abbreviation: k.abbreviation || "", item: k.itemName || "", domain: k.domainName || "", pillar: k.pillarName || "" })),
  }));
});

g.RoseEngine.fetchSchoolLife = wrap(async (periodId) => {
  need();
  const period = periodOf(pronote.TabLocation.Notebook, periodId);
  const n = await pronote.notebook(session, period);
  return {
    absences: n.absences.map((a) => ({ id: a.id, start: iso(a.startDate), end: iso(a.endDate), justified: !!a.justified,
      hours: a.hoursMissed || 0, minutes: a.minutesMissed || 0, days: a.daysMissed || 0, reason: a.reason || null, settled: !!a.administrativelyFixed })),
    delays: n.delays.map((d) => ({ id: d.id, date: iso(d.date), minutes: d.minutes || 0, justified: !!d.justified,
      reason: d.reason || null, justification: d.justification || null })),
    punishments: n.punishments.map((p) => ({ id: p.id, title: p.title, date: iso(p.dateGiven), giver: p.giver || "",
      reasons: p.reasons || [], circumstances: cleanText(p.circumstances), workToDo: cleanText(p.workToDo),
      exclusion: !!p.exclusion, minutes: p.durationMinutes || 0 })),
    observations: n.observations.map((o) => ({ id: o.id, date: iso(o.date), name: o.name || "Observation",
      subject: o.subject?.name || null, reason: cleanText(o.reason), kind: o.kind ?? null })),
    measures: (n.precautionaryMeasures || []).map((m) => ({ id: m.id, title: m.title || "Mesure conservatoire", date: iso(m.decisionDate || m.startDate),
      reasons: m.reasons || [] })),
  };
});

g.RoseEngine.fetchTimetable = wrap(async (fromISO, toISO) => {
  need();
  const timetable = await pronote.timetableFromIntervals(session, new Date(fromISO), new Date(toISO));
  pronote.parseTimetable(session, timetable, { withSuperposedCanceledClasses: false, withCanceledClasses: true, withPlannedClasses: true });
  return (timetable.classes || []).map(lessonJSON);
});

g.RoseEngine.fetchNews = wrap(async () => {
  need();
  const n = await pronote.news(session);
  return (n.items || []).map((i) => ({
    id: i.id, kind: i.is, title: i.title || "", author: i.author || "", date: iso(i.startDate || i.creationDate),
    category: i.category?.name || null, read: !!i.read,
    content: i.is === "information" ? cleanText(i.content) : (i.questions || []).map((q) => (q.title ? q.title + "\n" : "") + cleanText(q.content)).join("\n\n"),
    attachments: (i.is === "information" ? i.attachments || [] : (i.questions || []).flatMap((q) => q.attachments || [])).map(file),
  }));
});

g.RoseEngine.fetchMenus = wrap(async (dateISO) => {
  need();
  const w = await pronote.menus(session, new Date(dateISO));
  const dishes = (meal) => meal ? ["entry", "main", "side", "fromage", "dessert", "drink"].filter((k) => meal[k]?.length)
    .map((k) => ({ kind: k, foods: meal[k].map((f) => f.name) })) : [];
  return (w.days || []).map((d) => ({ date: iso(d.date), lunch: dishes(d.lunch), dinner: dishes(d.dinner) }));
});

let discussionCache = [];
g.RoseEngine.fetchDiscussions = wrap(async () => {
  need();
  const d = await pronote.discussions(session);
  discussionCache = d.items || [];
  return discussionCache.map((x, index) => ({
    index, subject: x.subject || "(sans objet)", creator: x.creator || "", recipients: x.recipientName || "",
    date: iso(x.date), messages: x.numberOfMessages || 0, unread: x.numberOfMessagesUnread || 0, closed: !!x.closed,
  }));
});

g.RoseEngine.fetchMessages = wrap(async (index) => {
  need();
  const discussion = discussionCache[index];
  if (!discussion) throw new Error("Discussion introuvable, rafraîchis la liste.");
  const m = await pronote.discussionMessages(session, discussion, true);
  return (m.sents || []).map((x) => ({
    id: x.id, author: x.author?.name ?? "Moi", mine: !x.author, date: iso(x.creationDate),
    content: cleanText(x.content), files: (x.files || []).map(file),
  })).reverse();
});

g.RoseEngine.fetchLessons = wrap(async (fromISO, toISO) => {
  need();
  const list = await pronote.resourcesFromIntervals(session, new Date(fromISO), new Date(toISO));
  return list.map((r) => ({
    id: r.id, subject: r.subject?.name ?? "Matière", start: iso(r.startDate), end: iso(r.endDate),
    teachers: r.teachers || [], color: r.backgroundColor || null,
    contents: (r.contents || []).map((c) => ({ title: c.title || "", description: cleanText(c.description), category: c.categoryText || "", files: (c.files || []).map(file) })),
  }));
});
