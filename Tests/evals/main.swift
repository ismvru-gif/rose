// Mots qui signalent une éval. Lancer : swiftc Rose/Core/EvalDetector.swift Tests/evals/main.swift -o /tmp/evals && /tmp/evals
let yes = ["Rattrapage", "rattrapage du DS de maths", "RATTRAPAGES mardi", "Rattrapage chapitre 3", "Contrôle sur les fractions", "DS n°2", "Interro de vocabulaire",
           "éval d'anglais", "QCM", "Réviser le chapitre 4", "Brevet blanc", "Oral d'espagnol"]
let no = ["Cours de rattrapage jeudi", "Exercices 3 et 4 page 52", "Lire le chapitre 2", "Finir la carte", "Rattraper le cours de lundi", "Apporter les ADSL"]
var bad = 0
for t in yes where !EvalDetector.isEval(t) { print("NON DÉTECTÉ :", t); bad += 1 }
for t in no where EvalDetector.isEval(t) { print("DÉTECTÉ À TORT :", t); bad += 1 }
print(bad == 0 ? "Tout est bon (\(yes.count + no.count) phrases)." : "\(bad) erreur(s).")
