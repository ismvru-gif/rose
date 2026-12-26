import SwiftUI
import PhotosUI
import VisionKit
import CoreImage

struct LoginView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    enum Mode: String, CaseIterable, Identifiable {
        case qr = "QR code (ENT)", credentials = "Identifiants"
        var id: String { rawValue }
    }

    @State private var mode: Mode = .qr
    @State private var qr: String?
    @State private var pin = ""
    @State private var showScanner = false
    @State private var showTutorial = false
    @State private var photo: PhotosPickerItem?
    @State private var url = ""
    @State private var username = ""
    @State private var password = ""
    @State private var loading = false
    @State private var error: String?

    private var canSubmit: Bool {
        switch mode {
        case .qr: qr != nil && pin.count == 4
        case .credentials: !url.isEmpty && !username.isEmpty && !password.isEmpty
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("Méthode", selection: $mode) {
                        ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if mode == .qr { qrSection } else { credentialsSection }

                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }

                    Button {
                        Task { await submit() }
                    } label: {
                        Group {
                            if loading { ProgressView() } else { Text("Se connecter").font(.headline) }
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(!canSubmit || loading)

                    Label("Ta connexion reste sur ton iPhone (trousseau sécurisé). Rien n'est envoyé ailleurs qu'à Pronote.", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .background(RoseBackground())
            .navigationTitle("Connecter Pronote")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Fermer", systemImage: "xmark") { dismiss() }
                }
            }
            .sheet(isPresented: $showTutorial) { QRTutorialView() }
            .sheet(isPresented: $showScanner) {
                QRScannerSheet { code in
                    showScanner = false
                    accept(code)
                }
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let code = QRDecoder.decode(data) {
                        accept(code)
                    } else {
                        error = "Aucun QR code trouvé sur cette image."
                    }
                    photo = nil
                }
            }
        }
    }

    private var qrSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Step(n: 1, text: "Sur un ordi, ouvre Pronote en passant par ton ENT, comme d'habitude.")
                Step(n: 2, text: "En haut de la page, clique sur l'icône QR code (« Se connecter avec l'application mobile »).")
                Step(n: 3, text: "Choisis un code à 4 chiffres : il te sera redemandé ici.")
                Step(n: 4, text: "Scanne le QR code qui s'affiche (il expire au bout de quelques minutes).")
                Button("Comment faire ? Voir le tuto", systemImage: "questionmark.circle") { showTutorial = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.rose)
                    .padding(.top, 2)
            }
            .glassCard()

            if let qr, !qr.isEmpty {
                Label("QR code lu", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.rose)
                    .font(.headline)
                TextField("Code à 4 chiffres", text: $pin)
                    .keyboardType(.numberPad)
                    .font(.title2.monospacedDigit().weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(14)
                    .glassEffect(.regular, in: .rect(cornerRadius: 18))
                    .onChange(of: pin) { _, v in pin = String(v.filter(\.isNumber).prefix(4)) }
            }

            HStack(spacing: 12) {
                Button {
                    showScanner = true
                } label: {
                    Label(qr == nil ? "Scanner" : "Rescanner", systemImage: "qrcode.viewfinder")
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glass)

                PhotosPicker(selection: $photo, matching: .images) {
                    Label("Capture", systemImage: "photo")
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glass)
            }
        }
    }

    private var credentialsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Seulement si tu te connectes à Pronote **sans** ENT. Sinon, utilise le QR code.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Group {
                TextField("Adresse Pronote (https://…/pronote/)", text: $url)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Identifiant", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Mot de passe", text: $password)
            }
            .padding(14)
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
        }
    }

    private func accept(_ code: String) {
        guard code.contains("jeton"), code.contains("url") else {
            error = "Ce n'est pas un QR code de connexion Pronote."
            return
        }
        error = nil
        qr = code
        Haptics.success()
    }

    private func submit() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            switch mode {
            case .qr:
                try await model.loginQR(qr: qr ?? "", pin: pin)
            case .credentials:
                try await model.loginCredentials(url: url.trimmingCharacters(in: .whitespaces),
                                                 username: username, password: password)
            }
            Haptics.success()
            dismiss()
        } catch {
            self.error = error.localizedDescription
            if mode == .qr { qr = nil; pin = "" } // un QR code ne sert qu'une fois
        }
    }
}

private struct Step: View {
    let n: Int
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)")
                .font(.footnote.weight(.heavy))
                .frame(width: 22, height: 22)
                .background(Color.rose, in: .circle)
                .foregroundStyle(Color.onRose)
            Text(text).font(.subheadline)
        }
    }
}

// MARK: - Scan

enum QRDecoder {
    static func decode(_ data: Data) -> String? {
        guard let image = CIImage(data: data) else { return nil }
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                  options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        return detector?.features(in: image)
            .compactMap { ($0 as? CIQRCodeFeature)?.messageString }
            .first
    }
}

struct QRScannerSheet: View {
    var onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    QRScannerView(onCode: onCode).ignoresSafeArea()
                } else {
                    ContentUnavailableView("Caméra indisponible",
                                           systemImage: "camera.fill",
                                           description: Text("Autorise la caméra dans Réglages > Rose, ou utilise une capture d'écran."))
                }
            }
            .navigationTitle("Scanne le QR code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Fermer", systemImage: "xmark") { dismiss() }
                }
            }
        }
    }
}

struct QRScannerView: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
                                           qualityLevel: .balanced,
                                           recognizesMultipleItems: false,
                                           isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
        if !vc.isScanning { try? vc.startScanning() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var done = false
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for item in addedItems {
                if case .barcode(let code) = item, let text = code.payloadStringValue {
                    done = true
                    dataScanner.stopScanning()
                    onCode(text)
                    return
                }
            }
        }
    }
}
