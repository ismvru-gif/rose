import SwiftUI

/// Pronote refuse la clé : on le dit une fois, calmement, et tout ce qui est déjà là reste visible.
struct ReconnectBanner: View {
    @Environment(AppModel.self) private var model
    @State private var showLogin = false

    var body: some View {
        if model.needsReconnect {
            VStack(alignment: .leading, spacing: 12) {
                Label("Pronote veut que tu te reconnectes", systemImage: "key.horizontal.fill").font(.headline)
                Text("Tes devoirs et ton emploi du temps restent là. Pour les mettre à jour, scanne un nouveau QR code.")
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Button { showLogin = true } label: { Text("Scanner").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent)
                    Button { Task { await model.sync() } } label: {
                        Group { if model.syncing { ProgressView() } else { Text("Réessayer") } }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
            }
            .glassCard(tint: .orange, radius: 24, padding: 16)
            .sheet(isPresented: $showLogin) { LoginView() }
        }
    }
}
