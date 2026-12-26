import SwiftUI

/// Tuto pas à pas pour se connecter avec le QR code de Pronote, avec ou sans ordinateur.
struct QRTutorialView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Le QR code sert une seule fois : après, Rose reste connectée toute seule.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    section("Avec un ordinateur", icon: "laptopcomputer", steps: [
                        ("globe", "Ouvre Pronote sur l'ordi en passant par ton ENT (le site de ton collège ou lycée), comme d'habitude."),
                        ("qrcode", "En haut de la page Pronote, clique sur l'icône QR code : « Se connecter avec l'application mobile »."),
                        ("number", "Pronote te demande de choisir un code à 4 chiffres. Retiens-le : Rose va te le demander."),
                        ("qrcode.viewfinder", "Dans Rose, touche « Scanner » et vise le QR code affiché sur l'écran de l'ordi."),
                        ("checkmark.circle", "Tape ton code à 4 chiffres, puis « Se connecter ». C'est fini !"),
                    ])

                    section("Sans ordinateur, seulement l'iPhone", icon: "iphone", steps: [
                        ("safari", "Ouvre ton ENT dans Safari, puis Pronote. Si la page est trop petite, touche le bouton à gauche de l'adresse puis « Demander le site pour ordinateur »."),
                        ("qrcode", "Touche l'icône QR code en haut de Pronote et choisis ton code à 4 chiffres."),
                        ("camera.viewfinder", "Fais une capture d'écran du QR code : bouton du côté + volume haut en même temps."),
                        ("photo", "Reviens dans Rose, touche « Capture » et choisis cette capture d'écran."),
                        ("checkmark.circle", "Tape ton code à 4 chiffres, puis « Se connecter ». Pense ensuite à supprimer la capture : ce QR code est personnel."),
                    ])

                    VStack(alignment: .leading, spacing: 12) {
                        Label("Ça ne marche pas ?", systemImage: "questionmark.circle.fill")
                            .font(.headline)
                            .foregroundStyle(Color.rose)
                        problem("« QR code expiré » ou erreur de connexion",
                                "Le QR code ne marche que quelques minutes et une seule fois. Ferme-le dans Pronote et refais-en un nouveau.")
                        problem("« Ce n'est pas un QR code de connexion Pronote »",
                                "Tu as scanné un autre QR code. Vérifie que c'est bien celui de « Se connecter avec l'application mobile ».")
                        problem("Code à 4 chiffres refusé",
                                "Tape exactement celui que tu as choisi dans Pronote. Si tu l'as oublié, refais un QR code.")
                        problem("Pas d'icône QR code dans Pronote",
                                "Ton établissement l'a peut-être désactivée. Si tu te connectes sans ENT, utilise l'onglet « Identifiants ».")
                    }
                    .glassCard()

                    Label("Ta connexion reste dans le trousseau de ton iPhone. Rose ne voit jamais le mot de passe de ton ENT.", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .background(RoseBackground())
            .navigationTitle("Se connecter avec le QR code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }

    private func section(_ title: String, icon: String, steps: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(Color.rose)
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle().fill(Color.rose.opacity(0.18))
                        Image(systemName: step.0)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.rose)
                    }
                    .frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Étape \(index + 1)")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.secondary)
                        Text(step.1).font(.subheadline)
                    }
                }
            }
        }
        .glassCard()
    }

    private func problem(_ title: String, _ answer: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(answer).font(.footnote).foregroundStyle(.secondary)
        }
    }
}
