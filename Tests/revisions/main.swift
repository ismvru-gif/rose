// Révisions et contenu des widgets. À lancer sur le Mac (voir Tests/LISEZMOI.md).
import Foundation

var bad = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "  ok  " : "RATÉ  ", name); if !ok { bad += 1 } }

let cal = Calendar.current
let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
let course = UUID()
func card(_ q: String, _ title: String = "SVT · La cellule", choices: [String]? = nil) -> ReviewCard {
    ReviewCard(id: ReviewCard.identifier(course, q), course: title, courseID: course, question: q, answer: "R", choices: choices, good: choices == nil ? nil : 0)
}
func eval(_ days: Int, _ subject: String, timed: Bool = false, hour: Int = 0) -> WidgetSnapshot.Eval {
    let day = cal.date(byAdding: .day, value: days, to: cal.startOfDay(for: noon))!
    return .init(id: subject, date: day.addingTimeInterval(Double(hour) * 3_600), timed: timed, subject: subject, subjectKey: SubjectText.key(subject), color: "#FF0000")
}

print("Répétition espacée")
var book = ReviewBook()
let a = card("A"), b = card("B"), maths = card("C", "Maths · chapitre 3")
check("une question jamais vue est à revoir", book.due([a, b], at: noon).count == 2)
book.answer(a.id, known: true, at: noon)
check("sue une fois : plus aujourd'hui", book.due([a], at: noon.addingTimeInterval(3_600)).isEmpty)
check("sue une fois : revient demain", book.due([a], at: noon.addingTimeInterval(86_400)).count == 1)
book.answer(a.id, known: true, at: noon.addingTimeInterval(86_400))
check("sue deux fois : pas avant trois jours", book.due([a], at: noon.addingTimeInterval(3 * 86_400)).isEmpty)
book.answer(a.id, known: false, at: noon.addingTimeInterval(4 * 86_400))
check("ratée : revient dans dix minutes", book.due([a], at: noon.addingTimeInterval(4 * 86_400 + 11 * 60)).count == 1)
check("objectif du jour compté", book.answered(on: noon) == 1)
check("série de jours", book.streak(on: noon.addingTimeInterval(86_400)) == 2)
check("série interrompue", book.streak(on: noon.addingTimeInterval(3 * 86_400)) == 0)

print("Choix de la question")
var fresh = ReviewBook()
check("l'éval qui arrive passe devant", fresh.next([a, b, maths], evals: [eval(2, "MATHEMATIQUES")], at: noon)?.id == maths.id)
check("jamais deux fois la même de suite", fresh.next([a, b], evals: [], at: noon, excluding: a.id)?.id == b.id)
check("aucune question : rien", fresh.next([], evals: [], at: noon) == nil)
let which = card("Laquelle de ces propositions est vraie ?", choices: ["1", "2"])
check("petit widget : pas de question sans ses choix", fresh.shown([which], evals: [], at: noon, withoutChoices: true) == nil)
fresh.current = .init(id: b.id, revealed: true, since: noon)
check("la question en cours reste affichée", fresh.shown([a, b], evals: [], at: noon.addingTimeInterval(600))?.state.revealed == true)
check("oubliée après quatre heures", fresh.shown([a, b], evals: [], at: noon.addingTimeInterval(5 * 3_600))?.state.revealed == false)
fresh.answer(a.id, known: true, at: noon); fresh.prune([b])
check("cours supprimé : ses questions sont oubliées", fresh.states[a.id] == nil && fresh.current != nil)

print("Matières")
check("« Maths » = MATHEMATIQUES", ReviewBook.matches(SubjectText.key("Maths · chapitre 3"), "mathematiques"))
check("« SVT » ≠ ANGLAIS", !ReviewBook.matches(SubjectText.key("SVT · La cellule"), "anglais lv1"))
check("« HG » = HISTOIRE-GEOGRAPHIE", ReviewBook.matches(SubjectText.key("HG chap 2"), SubjectText.key("HISTOIRE-GEOGRAPHIE")))
check("« Révolution française » ≠ FRANCAIS", !ReviewBook.matches(SubjectText.key("La Révolution"), "francais"))
check("nom plus lisible", SubjectText.pretty("HISTOIRE-GEOGRAPHIE") == "Histoire-Géographie" && SubjectText.pretty("MATHEMATIQUES") == "Mathématiques" && SubjectText.pretty("ANGLAIS LV1") == "Anglais LV1")
check("emoji du sport, pas de la chimie", SubjectText.emoji(for: "ED.PHYSIQUE & SPORT.") == "🏃" && SubjectText.emoji(for: "PHYSIQUE-CHIMIE") == "🧪")

print("Journée affichée")
func lesson(_ id: String, _ from: Double, _ to: Double, canceled: Bool = false) -> WidgetSnapshot.Course {
    .init(id: id, start: noon.addingTimeInterval(from * 60), end: noon.addingTimeInterval(to * 60), subject: id, color: "#00FF00", room: "", canceled: canceled, test: false)
}
var s = WidgetSnapshot()
s.courses = [lesson("1", -10, 45), lesson("2", 60, 115, canceled: true), lesson("3", 120, 175), lesson("demain", 1_440, 1_500)]
check("cours en ce moment", s.day(at: noon)?.current(noon)?.id == "1")
check("le cours annulé est sauté", s.day(at: noon)?.next(noon)?.id == "3")
check("journée finie : on montre demain", s.day(at: noon.addingTimeInterval(180 * 60))?.courses.map(\.id) == ["demain"])
check("plus rien : vide", s.day(at: noon.addingTimeInterval(3 * 86_400)) == nil)
s.evals = [eval(0, "SVT", timed: true, hour: 8), eval(0, "Maths"), eval(3, "Anglais")]
check("éval passée ce matin : disparaît, les autres restent", s.upcomingEvals(at: noon).map(\.subject) == ["Maths", "Anglais"])

print("Couleurs lisibles")
let pale = RGB(hex: "#FFF59D")!, dark = RGB(hex: "#101040")!
check("jaune pâle assombri sur fond clair", (1.05) / (pale.onLight.luminance + 0.05) >= 4.4)
check("bleu nuit éclairci sur fond noir", (dark.onDark.luminance + 0.05) / 0.05 >= 4.1)
print(bad == 0 ? "Tout est bon." : "\(bad) contrôle(s) raté(s).")
exit(bad == 0 ? 0 : 1)
