import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var showLogin = false
    @State private var confirmLogout = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section("Pronote") {
                    if model.isLoggedIn {
                        LabeledContent("Compte", value: model.studentName ?? "Connecté")
                        if let last = model.lastSync {
                            LabeledContent("Dernière synchro", value: last.fr(.dateTime.day().month().hour().minute()))
                        }
                        Button {
                            Task { await model.sync() }
                        } label: {
                            HStack {
                                Label("Synchroniser maintenant", systemImage: "arrow.clockwise")
                                Spacer()
                                if model.syncing { ProgressView() }
                            }
                        }
                        Button("Se déconnecter", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            confirmLogout = true
                        }
                    } else {
                        Button("Connecter Pronote", systemImage: "qrcode.viewfinder") { showLogin = true }
                    }
                    if let error = model.lastError {
                        Text(error).font(.footnote).foregroundStyle(.orange)
                    }
                }

                Section {
                    Toggle(isOn: Binding(get: { model.calendarEnabled },
                                         set: { v in Task { await model.enableCalendar(v) } })) {
                        Label("Ajouter au Calendrier", systemImage: "calendar.badge.plus")
                    }
                } header: {
                    Text("Calendrier")
                } footer: {
                    Text("Crée un calendrier « Rose · Devoirs » dans l'app Calendrier : 🎯 pour les évals, 📚 pour les devoirs.")
                }

                Section {
                    Toggle(isOn: $model.evalReminders) {
                        Label("Rappels d'éval", systemImage: "target")
                    }
                    Toggle(isOn: $model.homeworkReminders) {
                        Label("Devoirs du lendemain", systemImage: "books.vertical")
                    }
                    Toggle(isOn: $model.newItemAlerts) {
                        Label("Nouveaux devoirs", systemImage: "bell.badge")
                    }
                    Button("Autoriser les notifications", systemImage: "bell") {
                        Task { await Notifier.shared.requestAccess(); model.settingsChanged() }
                    }
                } header: {
                    Text("Notifications")
                } footer: {
                    Text("Éval : la veille à 18 h et le matin à 7 h. Devoirs : la veille à 19 h. Les nouveautés sont vérifiées en arrière-plan quand iOS le permet.")
                }

                Section("À propos") {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    Text("Rose lit Pronote grâce à Pawnote, une bibliothèque open source. Ta connexion est stockée uniquement sur ton iPhone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(RoseBackground())
            .navigationTitle("Réglages")
            .onChange(of: model.evalReminders) { model.settingsChanged() }
            .onChange(of: model.homeworkReminders) { model.settingsChanged() }
            .sheet(isPresented: $showLogin) { LoginView() }
            .confirmationDialog("Se déconnecter de Pronote ?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Se déconnecter", role: .destructive) { model.logout() }
            } message: {
                Text("Tes devoirs et le calendrier Rose seront retirés. Ton carnet est conservé.")
            }
        }
    }
}
