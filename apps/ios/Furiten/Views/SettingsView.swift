import SwiftUI
import VisionKit

/// Settings: appearance and the review day, with syncing with your computer behind its own screen. The library lives
/// on the phone either way; pairing with your computer keeps it in step with your other devices.
struct SettingsView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    @State private var path = NavigationPath()

    /// The hour the review day rolls over at: what the library says, 4am until it loads, sent back when it changes.
    private var rollover: Binding<Int> {
        Binding(
            get: { library.settings?.rolloverHour ?? 4 },
            set: { hour in Task { await library.setRollover(hour) } }
        )
    }

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Group {
                    Section {
                        NavigationLink(value: SettingsRoute.sync) {
                            Label("Sync", systemImage: "laptopcomputer.and.iphone")
                        }
                    } footer: {
                        syncDetail
                    }
                    Section {
                        NavigationLink(value: SettingsRoute.theme) {
                            Label("Theme", systemImage: "paintpalette")
                        }
                    }
                    Section {
                        Picker("Next day starts at", selection: rollover) {
                            ForEach(0..<24, id: \.self) { hour in
                                Text(String(format: "%02d:00", hour)).tag(hour)
                            }
                        }
                    }
                }
                .listRowBackground(palette.row)
            }
            .listBackground(palette.list)
            .contentMargins(.top, 12, for: .scrollContent)
            .safeAreaInset(edge: .bottom) {
                Text("Version \(version)")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: SettingsRoute.self) { route in
                switch route {
                case .theme: ThemeView()
                case .sync: SyncView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(role: .close) { dismiss() } }
            }
        }
        #if DEBUG
        // `-screen sync` or `-screen theme` opens that screen in the stack, for screenshots of it as pushed from its
        // row.
        .onAppear {
            if Scripted.screen == "theme" { path.append(SettingsRoute.theme) }
            if Scripted.screen == "sync" { path.append(SettingsRoute.sync) }
        }
        #endif
    }

    /// The machine this phone syncs with, under the Sync row: its state and when it last synced, or none at all.
    @ViewBuilder
    private var syncDetail: some View {
        if let sync = library.sync, sync.signedIn {
            HStack(spacing: 5) {
                Circle()
                    .fill(sync.connected == true ? .green : .orange)
                    .frame(width: 6, height: 6)
                Text(sync.connected == true ? "Connected" : "Not connected")
                if let last = sync.lastSync {
                    Text("· synced \(ago(Date(ms: last)))")
                }
            }
        } else {
            Text("Not paired with your computer.")
        }
    }
}

/// The settings screen's pushed pages, for stack navigation from its rows.
private enum SettingsRoute: Hashable {
    case theme
    case sync
}

/// Theme: Mode (System, Light or Dark) and the palette (Furiten or System) side by side, over an example card, so both
/// can be seen as they're picked. The app root applies them, so the page and the card change as a choice lands.
struct ThemeView: View {
    @Environment(\.palette) private var palette
    @AppStorage(Mode.key) private var mode = Mode.system
    @AppStorage(Theme.key) private var theme = Theme.system

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                choice("Mode", options: Mode.allCases, selection: $mode) { $0.name }
                choice("Theme", options: Theme.allCases, selection: $theme) { $0.name }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Preview").font(.headline)
                    PreviewCard()
                }
            }
            .frame(maxWidth: 620)
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)
        }
        .background(palette.page.ignoresSafeArea())
        .navigationTitle("Theme")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func choice<Choice: Hashable>(
        _ title: String, options: [Choice], selection: Binding<Choice>, name: @escaping (Choice) -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            ChoiceRow(options: options, selection: selection, name: name)
        }
    }
}

/// A horizontal row of choices, one picked: a capsule track with the chosen one filled in the accent.
private struct ChoiceRow<Choice: Hashable>: View {
    @Environment(\.palette) private var palette
    let options: [Choice]
    @Binding var selection: Choice
    let name: (Choice) -> String
    @Namespace private var capsule

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                let chosen = option == selection
                Button {
                    guard !chosen else { return }
                    withAnimation(.smooth(duration: 0.22)) { selection = option }
                } label: {
                    Text(name(option))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(chosen ? palette.onAccent : Color.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .contentShape(.capsule)
                        .background {
                            if chosen {
                                Capsule().fill(palette.accent).matchedGeometryEffect(id: "choice", in: capsule)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .padding(4)
        .background(palette.inset, in: .capsule)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// The card a review deals, front and answer and tags, to show the theme's page, card, rule, accent and text together.
private struct PreviewCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label { Text("Japanese / Vocabulary") } icon: { Image.icon("deck", size: 15) }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .labelIconToTitleSpacing(6)
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 0) {
                MarkdownView(text: "What does **旅** mean?")
                    .font(.title2)
                    .lineSpacing(4)
                    .padding(.horizontal, 22)
                    .padding(.top, 24)
                SideRule()
                MarkdownView(text: "A journey — as in **旅行**, travel.")
                    .font(.title2)
                    .lineSpacing(4)
                    .padding(.horizontal, 22)
                FlowLayout { ForEach(["vocab", "kanji"], id: \.self) { TagChip(tag: $0) } }
                    .padding(.horizontal, 22)
                    .padding(.top, 18)
                Color.clear.frame(height: 22)
            }
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .cardSurface(radius: 22, raised: true)
        }
    }
}

/// Syncing with your computer: how the pair is doing, syncing now, unpairing, or pairing in the first place.
struct SyncView: View {
    @Environment(Library.self) private var library
    @Environment(\.palette) private var palette
    @State private var pairing = false
    @State private var confirmDisconnect = false

    var body: some View {
        Form {
            if let sync = library.sync, sync.signedIn {
                syncing(sync)
            } else {
                notSyncing
            }
        }
        .listBackground(palette.list)
        .navigationTitle("Sync")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $pairing) { PairView() }
        .confirmationDialog(
            "Stop syncing with your computer?",
            isPresented: $confirmDisconnect, titleVisibility: .visible
        ) {
            Button("Disconnect", role: .destructive) {
                Task { await library.signOut() }
            }
        } message: {
            Text("Your decks stay on this phone. Pair again to sync them.")
        }
    }

    private var notSyncing: some View {
        Group {
            Section {
                VStack(spacing: 12) {
                    Image(systemName: "laptopcomputer.and.iphone")
                        .font(.system(size: 30))
                        .foregroundStyle(palette.accent)
                        .frame(width: 72, height: 72)
                        .background(palette.accent.quaternary, in: .rect(cornerRadius: 18))
                    Text("Your decks live on this phone, so reviewing and editing work anywhere, even offline. Pair it with Furiten on your computer to keep the two in step: they sync whenever both are online, on any network.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
                Button { pairing = true } label: {
                    Label("Pair with your computer", systemImage: "laptopcomputer.and.iphone")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .listRowBackground(Color.clear)
            }
            .listRowSeparator(.hidden)
        }
    }

    private func syncing(_ sync: CoreStatus) -> some View {
        Section {
            LabeledContent("Your computer") {
                HStack(spacing: 6) {
                    Circle().fill(sync.connected == true ? .green : .orange).frame(width: 7, height: 7)
                    Text(sync.connected == true ? "Connected" : "Not connected")
                }
            }
            LabeledContent("Last synced", value: sync.lastSync.map { ago(Date(ms: $0)) } ?? "Not synced yet")
            if let error = sync.syncError {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
            Button("Sync now") { Task { await library.syncNow() } }
            Button("Disconnect", role: .destructive) { confirmDisconnect = true }
        } footer: {
            Text("This phone keeps its own copy of your decks and syncs with Furiten on your computer whenever both are online. Changes made offline sync later.")
        }
    }
}

/// Pairing with a computer: scan the code in Furiten’s Settings there (or from `furiten host pair`), or paste it.
struct PairView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    /// A ticket to pair with straight away, from a `furiten://pair/…` link.
    var ticket: String?
    @State private var code = ""
    @State private var busy = false
    @State private var error: String?
    @State private var scanning = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "laptopcomputer.and.iphone")
                            .font(.system(size: 30))
                            .foregroundStyle(palette.onAccent)
                            .frame(width: 72, height: 72)
                            .background(palette.accent.gradient, in: .rect(cornerRadius: 18))
                        Text("On your computer, open Furiten’s Settings and choose **Pair a phone**. Then scan the code it shows.")
                            .foregroundStyle(.secondary)
                        if QRScanner.available {
                            Button { scanning = true } label: {
                                Label("Scan code", systemImage: "qrcode.viewfinder").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glassProminent)
                            .controlSize(.large)
                            .padding(.top, 8)
                            .disabled(busy)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }

                Section {
                    TextField("rchub1…", text: $code, axis: .vertical)
                        .lineLimit(1...4)
                        .font(.footnote.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    PasteButton(payloadType: String.self) { strings in
                        guard let pasted = strings.first else { return }
                        Task { @MainActor in
                            code = pasted
                            if pairingTicket(pasted) != nil { await pair(pasted) }
                        }
                    }
                    .labelStyle(.titleAndIcon)
                    Button {
                        Task { await pair(code) }
                    } label: {
                        HStack {
                            Text("Pair")
                            if busy {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(busy || pairingTicket(code) == nil)
                } header: {
                    Text("Or paste the code")
                } footer: {
                    if let error {
                        Text(error).foregroundStyle(.red)
                    } else {
                        Text("From a terminal, `furiten host pair` prints one too. Each code works once, for 10 minutes.")
                    }
                }
                .listRowBackground(palette.row)
            }
            .listBackground(palette.list)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Pair with your computer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
            }
            .sheet(isPresented: $scanning) {
                NavigationStack {
                    QRScanner { scanned in
                        scanning = false
                        code = scanned
                        Task { await pair(scanned) }
                    }
                    .ignoresSafeArea()
                    .navigationTitle("Scan the code on your computer")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { scanning = false } }
                    }
                }
            }
            .task {
                if let ticket {
                    code = ticket
                    await pair(ticket)
                }
            }
        }
    }

    private func pair(_ text: String) async {
        guard let ticket = pairingTicket(text) else {
            error = "That isn’t a pairing code. Scan the one in Furiten’s Settings on your computer."
            return
        }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await library.pair(ticket: ticket)
            dismiss()
        } catch let e as CoreError where e.code == "network" {
            error = "Couldn’t reach your computer. Check Furiten is open there and online, then try again."
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// The camera, looking for the pairing code in the computer’s Settings.
struct QRScanner: UIViewControllerRepresentable {
    let found: (String) -> Void

    @MainActor static var available: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        private var done = false

        init(found: @escaping (String) -> Void) { self.found = found }

        func dataScanner(
            _ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]
        ) {
            for item in added {
                guard !done, case .barcode(let code) = item, let value = code.payloadStringValue,
                      pairingTicket(value) != nil
                else { continue }
                done = true
                scanner.stopScanning()
                found(value)
                return
            }
        }
    }
}
