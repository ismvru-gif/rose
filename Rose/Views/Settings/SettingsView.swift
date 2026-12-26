import SwiftUI

struct SettingsView: View {
    /// Fourni quand les Réglages sont ouverts par le bouton ⚙️ (bouton « OK »).
    var onClose: (() -> Void)? = nil
    @AppStorage(DailyQuote.settingKey) private var showQuote = true
    @AppStorage(CloudStudy.consentKey) private var cloudAI = false
    @Environment(AppModel.self) private var model
    @State private var showLogin = false
    @State private var confirmLogout = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section {
                    NavigationLink { PersonalizeView() } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Personnalisation").font(.headline)
                                Text("Couleurs, thème, fond, police, logo, matières, onglets").font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: { Image(systemName: "paintbrush.fill").foregroundStyle(Color.rose) }
                        .padding(.vertical, 4)
                    }
                }

                Section("Pronote") {
                    if model.isLoggedIn {
                        LabeledContent("Compte", value: model.studentName ?? "Connecté")
                        if model.needsReconnect {
                            Button("Se reconnecter", systemImage: "qrcode.viewfinder") { showLogin = true }.foregroundStyle(.orange)
                        }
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
                        NavigationLink { ConnectionLogView() } label: { Label("État de la connexion", systemImage: "waveform.path.ecg") }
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
                    Toggle(isOn: $model.newGradeAlerts) {
                        Label("Nouvelles notes", systemImage: "chart.bar.doc.horizontal")
                    }
                    Button("Autoriser les notifications", systemImage: "bell") {
                        Task { await Notifier.shared.requestAccess(); model.settingsChanged() }
                    }
                } header: {
                    Text("Notifications")
                } footer: {
                    Text("Éval : la veille à 18 h et le matin à 7 h. Devoirs : la veille à 19 h. Les nouveautés sont vérifiées en arrière-plan quand iOS le permet.")
                }

                Section {
                    Toggle(isOn: $showQuote) {
                        Label("Phrase du jour", systemImage: "sparkles")
                    }
                } footer: {
                    Text("Une phrase motivante en haut de l'écran à chaque ouverture de Rose. Elle change chaque jour.")
                }

                if CloudStudy.configured {
                    Section {
                        Toggle(isOn: $cloudAI) {
                            Label("IA en ligne pour réviser", systemImage: "sparkles.rectangle.stack")
                        }
                        .onChange(of: cloudAI) { _, allowed in CloudStudy.answer(allowed) }
                    } header: {
                        Text("Réviser")
                    } footer: {
                        Text("Activée, Rose envoie le texte de ton cours à une IA en ligne (Cloudflare) pour préparer fiches, quiz et cartes ; rien n'est gardé. Désactivée, tout est préparé sur ton iPhone par Apple Intelligence.")
                    }
                }

                Section("À propos") {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    Text("Rose lit Pronote grâce à Pawnote, une bibliothèque open source. Ta connexion est stockée uniquement sur ton iPhone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    NavigationLink {
                        AboutLicensesView()
                    } label: {
                        Label("Confidentialité et licences", systemImage: "doc.text")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(RoseBackground())
            .toolbar {
                if let onClose {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("OK") { onClose() }
                    }
                }
            }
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

/// Personnalisation › Onglets : ordre, onglets cachés, noms.
struct TabOrderView: View {
    @AppStorage(RoseTab.storageKey) private var order = RoseTab.defaultOrder
    @State private var look = Appearance.shared

    private var tabs: [RoseTab] { RoseTab.list(from: order) }
    private var shown: Int { tabs.filter { !look.hiddenTabs.contains($0.rawValue) }.count }

    var body: some View {
        List {
            Section {
                ForEach(tabs) { tab in
                    let hidden = look.hiddenTabs.contains(tab.rawValue)
                    HStack {
                        Label(tab.title, systemImage: tab.icon).foregroundStyle(hidden ? .secondary : .primary)
                        Spacer()
                        Button {
                            if hidden { look.hiddenTabs.remove(tab.rawValue) } else { look.hiddenTabs.insert(tab.rawValue) }
                            if !RoseTab.visible.contains(Router.shared.tab) { Router.shared.tab = RoseTab.visible.first ?? .homework }
                            Haptics.tap()
                        } label: { Image(systemName: hidden ? "eye.slash" : "eye.fill").foregroundStyle(hidden ? Color.secondary : Color.rose) }
                        .buttonStyle(.borderless)
                        .disabled(!hidden && shown <= 2)
                        .accessibilityLabel(hidden ? "Afficher \(tab.title)" : "Cacher \(tab.title)")
                    }
                }
                .onMove { from, to in
                    var moved = tabs
                    moved.move(fromOffsets: from, toOffset: to)
                    order = moved.map(\.rawValue).joined(separator: ",")
                }
            } footer: {
                Text("Glisse les onglets avec les trois traits, touche l'œil pour en cacher un (il en reste toujours deux). Le premier s'ouvre au lancement.")
            }
            Section {
                Toggle("Noms sous les icônes", isOn: $look.showsTabNames)
                Toggle("Réduire la barre quand je descends", isOn: $look.shrinksTabBar)
            }
            Section {
                Button("Remettre comme au départ", systemImage: "arrow.counterclockwise") {
                    order = RoseTab.defaultOrder; look.hiddenTabs = []; look.showsTabNames = true; look.shrinksTabBar = false
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(RoseBackground())
        .navigationTitle("Onglets")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Réglages › État de la connexion : ce qui s'est passé avec Pronote, sans clé ni nom. Utile si un souci revient.
struct ConnectionLogView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                Label(model.needsReconnect ? "Pronote demande une reconnexion" : "Tout va bien", systemImage: model.needsReconnect ? "key.horizontal.fill" : "checkmark.seal.fill")
                    .foregroundStyle(model.needsReconnect ? .orange : .green)
            } footer: {
                Text("Pronote change la clé de connexion à chaque visite. Rose l'enregistre tout de suite et ne l'efface jamais toute seule.")
            }
            Section("Journal") {
                if ConnectionLog.lines.isEmpty { Text("Rien pour l'instant").foregroundStyle(.secondary) }
                ForEach(Array(ConnectionLog.lines.enumerated()), id: \.offset) { Text($1).font(.footnote.monospaced()) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(RoseBackground())
        .navigationTitle("Connexion").navigationBarTitleDisplayMode(.inline)
        .toolbar { ShareLink(item: ConnectionLog.lines.joined(separator: "\n")) }
    }
}

/// Réglages › À propos › Confidentialité et licences (texte affiché aussi sur la fiche TestFlight / App Store).
struct AboutLicensesView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                block("Application non officielle",
                      "Rose n'est pas une application officielle de Pronote et n'est pas affiliée à Index Éducation. Pronote est une marque d'Index Éducation.")
                block("Confidentialité",
                      "Rose n'a ni compte, ni publicité, ni suivi. Elle se connecte directement depuis ton iPhone au serveur Pronote de ton établissement. Ta connexion reste dans le trousseau de l'iPhone, et tes devoirs, notes et bulletins sont gardés uniquement sur l'iPhone pour s'afficher hors ligne. Se déconnecter les efface. Les widgets lisent ces données sur l'iPhone et n'affichent jamais tes notes. Un cours que tu ajoutes part vers l'IA en ligne seulement si tu l'as autorisé, et rien n'y est gardé.")
                block("Logiciel libre",
                      "Rose est distribuée sous licence GNU GPL version 3. Son code source est public, ainsi que les modifications apportées à Pawnote.")
                block("Pawnote",
                      "Pawnote (LiterateInk), licence GNU GPL version 3. Bibliothèque qui permet de lire Pronote.")
                block("Papillon",
                      "Les couleurs proposées pour les matières et plusieurs idées de personnalisation viennent de Papillon, une autre app libre (GNU GPL version 3).")
                if let url = URL(string: "https://www.gnu.org/licenses/gpl-3.0.html") {
                    Link(destination: url) {
                        Label("Lire la licence GNU GPL v3", systemImage: "arrow.up.right.square")
                            .font(.callout.weight(.semibold))
                    }
                    .glassCard(radius: 18, padding: 14)
                }
            }
            .padding()
        }
        .background(RoseBackground())
        .navigationTitle("Confidentialité et licences")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func block(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline).foregroundStyle(Color.rose)
            Text(text).font(.callout)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20, padding: 14)
    }
}
