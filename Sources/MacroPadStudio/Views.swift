import SwiftUI
import Combine

struct ContentView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var pad: PadDevice
    @EnvironmentObject var launcher: AppLauncher
    @State private var showSettings = false
    @State private var showAssign = false

    var body: some View {
        HStack(spacing: 0) {
            PadView()
            Divider()
            EditorView().frame(minWidth: 320, maxWidth: .infinity)
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                HStack(spacing: 6) {
                    Circle().fill(pad.connected ? Color.green : Color.red).frame(width: 9, height: 9)
                    Text(pad.connected ? "USB Composite Device" : "Aucun appareil").font(.callout)
                }
            }
            ToolbarItem {
                if store.profile.layers > 1 {
                    Picker("Couche", selection: $store.layer) {
                        ForEach(0..<store.profile.layers, id: \.self) { Text("Couche \($0 + 1)").tag($0) }
                    }.pickerStyle(.segmented).frame(width: 220)
                }
            }
            ToolbarItem {
                Button { store.profile.orientation = (store.profile.orientation + 1) % 4 } label: { Label("Pivoter le pad", systemImage: "rotate.right") }
                    .help("Tourner l'affichage du pad d'un quart de tour")
            }
            ToolbarItem {
                Button { showAssign = true } label: { Label("Raccourcis d'une application", systemImage: "square.grid.3x3.square") }
            }
            ToolbarItem {
                Menu {
                    Button("Importer un profil…") { store.importProfile() }
                    Button("Exporter le profil…") { store.exportProfile() }
                } label: { Label("Profil", systemImage: "square.and.arrow.up.on.square") }
            }
            ToolbarItem {
                Button { showSettings = true } label: { Label("Réglages", systemImage: "gearshape") }
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack { Text(pad.status).font(.caption).foregroundStyle(.secondary); Spacer() }
                .padding(.horizontal, 12).padding(.vertical, 6).background(.bar)
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showAssign) { AppAssignSheet() }
        .onReceive(store.$profile) { launcher.update($0) }
        .onReceive(store.$profile.dropFirst().debounce(for: .seconds(1), scheduler: DispatchQueue.main)) { _ in autoApply() }
        .onChange(of: pad.connected) { c in if c { autoApply() } }
    }
}

extension ContentView {
    func autoApply() {
        guard pad.connected else { return }
        if pad.busy {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { autoApply() }
            return
        }
        pad.send(PadProtocol.messages(store.profile), fullFrame: store.profile.fullFrame) { pad.status = "Auto : " + $0 }
    }
}

// MARK: - Pad

struct PadView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        PadLayoutView(p: store.profile) { slot, title, tall in
            SlotCell(slot: slot, title: title, tall: tall)
        }
        .padding(20)
        .fixedSize()
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

struct SlotCell: View {
    @EnvironmentObject var store: Store
    let slot: String, title: String, tall: Bool

    var body: some View {
        let b = store.binding(slot)
        let sel = store.selected == slot
        Button { store.selected = slot } label: {
            VStack(spacing: 4) {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                Text(b.summary).font(.system(.callout, design: .rounded).weight(.medium))
                    .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                    .foregroundStyle(b.kind == .none ? .secondary : .primary)
            }
            .frame(maxWidth: .infinity, minHeight: tall ? 56 : 44)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 12).fill(sel ? Color.accentColor.opacity(0.18) : Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(sel ? Color.accentColor : Color.gray.opacity(0.3), lineWidth: sel ? 2 : 1))
        }.buttonStyle(.plain)
    }
}

// MARK: - Éditeur

struct EditorView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var launcher: AppLauncher
    @State private var recording = false
    @State private var showChooser = false
    @State private var showShortcuts = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let slot = store.selected {
                    let b = store.binding(slot)
                    Text(slotTitle(slot)).font(.title3.bold())

                    Picker("Action", selection: Binding(get: { b.kind }, set: { var n = b; n.kind = $0; store.set(slot, n) })) {
                        ForEach([ActionKind.none, .keys, .media]) { Text($0.title).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden()

                    switch b.kind {
                    case .none:
                        Text("Cette touche n'enverra rien (ou gardera sa programmation d'origine).")
                            .font(.callout).foregroundStyle(.secondary)
                    case .keys: keysEditor(slot, b)
                    case .media:
                        Picker("Fonction", selection: Binding(get: { b.media }, set: { var n = b; n.media = $0; store.set(slot, n) })) {
                            ForEach(MediaCode.allCases) { Text($0.title).tag($0) }
                        }
                    case .app: appEditor(slot, b)
                    case .mouse:
                        Picker("Action", selection: Binding(get: { b.mouse }, set: { var n = b; n.mouse = $0; store.set(slot, n) })) {
                            ForEach(MouseAction.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    Spacer(minLength: 0)
                    if b.kind != .none {
                        Button("Effacer", role: .destructive) { store.set(slot, KeyAction()); recording = false }
                    }
                } else {
                    Text("Sélectionnez une touche").foregroundStyle(.secondary)
                }
            }.padding(20)
        }
        .onChange(of: store.selected) { _ in recording = false }
        .sheet(isPresented: $showChooser) {
            AppChooserSheet { path in
                guard let slot = store.selected else { return }
                var n = store.binding(slot)
                if n.kind != .app || n.appPath.isEmpty { n.trigger = store.nextTrigger() }
                n.kind = .app; n.appPath = path
                store.set(slot, n)
                if !launcher.permitted { launcher.requestPermission() }
            }
        }
        .sheet(isPresented: $showShortcuts) { AppAssignSheet() }
    }

    @ViewBuilder func appEditor(_ slot: String, _ b: KeyAction) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if b.appPath.isEmpty {
                Text("Cette touche ouvrira (ou ramènera au premier plan) l'application choisie.")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                HStack {
                    Image(nsImage: AppCatalog.icon(b.appPath))
                    Text(b.appName).font(.headline)
                }
                Text("Le pad envoie le déclencheur \(PadProtocol.trigger(b.trigger).display) ; MacroPad Studio l'intercepte et ouvre l'app. Envoyez ensuite la programmation au pad.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button(b.appPath.isEmpty ? "Choisir une application…" : "Changer d'application…") { showChooser = true }
                .buttonStyle(.borderedProminent)
            if !b.appPath.isEmpty && !launcher.permitted {
                VStack(alignment: .leading, spacing: 6) {
                    Text("⚠︎ macOS doit autoriser MacroPad Studio à surveiller le clavier (Confidentialité → Surveillance de l'entrée). Gardez l'app ouverte pour que le lancement fonctionne.")
                        .font(.caption).foregroundStyle(.orange)
                    Button("Autoriser…") { launcher.requestPermission() }
                }
            }
        }
    }

    @ViewBuilder func keysEditor(_ slot: String, _ b: KeyAction) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Raccourci / séquence").font(.subheadline).foregroundStyle(.secondary)
            if b.accords.isEmpty {
                Text("Aucune touche enregistrée").foregroundStyle(.secondary).font(.callout)
            }
            FlowLayout(spacing: 6) {
                ForEach(b.accords) { a in
                    HStack(spacing: 4) {
                        Text(a.display).font(.system(.body, design: .monospaced))
                        Button {
                            var n = b; n.accords.removeAll { $0.id == a.id }; store.set(slot, n)
                        } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                }
            }
            HStack {
                Button(recording ? "Appuyez sur une combinaison…" : (b.accords.isEmpty ? "Enregistrer un raccourci" : "Ajouter à la séquence")) {
                    recording.toggle()
                }
                .buttonStyle(.borderedProminent).tint(recording ? .orange : .accentColor)
                .disabled(b.accords.count >= 18)

                Menu("Préréglages") {
                    ForEach(Presets.groups) { g in
                        Menu(g.name) {
                            ForEach(g.items) { it in
                                Button("\(it.name)  (\(it.accord.display))") {
                                    var n = b; n.accords.append(Accord(mods: it.accord.mods, code: it.accord.code, label: it.accord.label)); store.set(slot, n)
                                }
                            }
                        }
                    }
                }.fixedSize()
            }
            Button("Raccourcis d'une application → touches…") { showShortcuts = true }
            Color.clear.frame(height: 0)
            .background(ShortcutRecorder(recording: $recording) { a in
                var n = store.binding(slot); n.kind = .keys; n.accords.append(a); store.set(slot, n)
            }.frame(width: 0, height: 0))

            Text("Astuce : plusieurs entrées = séquence jouée l'une après l'autre (18 max). Un raccourci comme ⌘C est une seule entrée.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    func slotTitle(_ s: String) -> String {
        if s.hasPrefix("b"), let n = Int(s.dropFirst()) { return "Touche \(n + 1)" }
        let parts = s.dropFirst().split(separator: ".")
        if parts.count == 2, let n = Int(parts[0]), let a = KnobAction.allCases.first(where: { $0.name == parts[1] }) {
            return "Encodeur \(n + 1) — \(a.title)"
        }
        return s
    }
}

// Disposition en lignes qui passent à la ligne
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 300
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > w, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
        return CGSize(width: w, height: y + rowH)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = b.minX, y = b.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > b.maxX, x > b.minX { x = b.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}

// MARK: - Réglages

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    static let colors = ["Blanc", "Rouge", "Orange", "Jaune", "Vert", "Cyan", "Bleu", "Violet"]
    static let modes = ["Éteint", "Fixe", "Choc", "Choc 2", "Appui"]

    var body: some View {
        Form {
            Section("Disposition de votre pad") {
                Stepper("Touches : \(store.profile.buttons)", value: $store.profile.buttons, in: 1...15)
                Stepper("Colonnes : \(store.profile.columns)", value: $store.profile.columns, in: 1...6)
                Stepper("Encodeurs : \(store.profile.knobs)", value: $store.profile.knobs, in: 0...3)
                Stepper("Couches : \(store.profile.layers)", value: $store.profile.layers, in: 1...3)
                Picker("Orientation des touches", selection: $store.profile.orientation) {
                    ForEach(0..<4, id: \.self) { Text(PadOrientation.names[$0]).tag($0) }
                }
            }
            Section("Rétroéclairage (couche \(store.layer + 1))") {
                let i = store.layer
                Picker("Mode", selection: $store.profile.led[i].mode) {
                    ForEach(0..<Self.modes.count, id: \.self) { Text(Self.modes[$0]).tag($0) }
                }
                if store.profile.led[i].mode != 0 {
                    Picker("Couleur", selection: $store.profile.led[i].color) {
                        ForEach(store.profile.led[i].mode == 1 ? 0..<8 : 1..<8, id: \.self) { Text(Self.colors[$0]).tag($0) }
                    }
                }
            }
            Section("Avancé") {
                Toggle("Trame de 65 octets (si l'envoi standard n'a aucun effet)", isOn: $store.profile.fullFrame)
            }
            HStack { Spacer(); Button("OK") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .formStyle(.grouped).frame(width: 440).padding(.bottom, 8)
        .onChange(of: store.profile.led[store.layer].mode) { m in
            if m > 1 && store.profile.led[store.layer].color == 0 { store.profile.led[store.layer].color = 1 }
        }
    }
}

// MARK: - Choix d'une application installée

struct AppListView: View {
    @Binding var selection: String
    @State private var apps: [InstalledApp] = []
    @State private var query = ""

    var filtered: [InstalledApp] {
        query.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: 8) {
            TextField("Rechercher une application", text: $query).textFieldStyle(.roundedBorder)
            List(filtered, selection: Binding(get: { selection as String? }, set: { selection = $0 ?? "" })) { a in
                HStack {
                    Image(nsImage: AppCatalog.icon(a.path))
                    Text(a.name)
                }.tag(a.path as String?)
            }
        }
        .onAppear { if apps.isEmpty { apps = AppCatalog.scan() } }
    }
}

/// Feuille « choisir une app » pour la touche (lancement).
struct AppChooserSheet: View {
    @Environment(\.dismiss) var dismiss
    @State private var path = ""
    var onPick: (String) -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text("Choisir une application").font(.headline)
            AppListView(selection: $path).frame(height: 360)
            HStack {
                Button("Annuler") { dismiss() }
                Spacer()
                Button("Choisir") { onPick(path); dismiss() }
                    .buttonStyle(.borderedProminent).disabled(path.isEmpty)
            }
        }.padding(16).frame(width: 380)
    }
}

func allSlots(_ p: Profile) -> [String] {
    var r = (0..<p.buttons).map { buttonSlot($0) }
    for k in 0..<p.knobs { for a in KnobAction.allCases { r.append(knobSlot(k, a)) } }
    return r
}

func slotName(_ s: String) -> String {
    if s.hasPrefix("b"), let n = Int(s.dropFirst()) { return "Touche \(n + 1)" }
    let parts = s.dropFirst().split(separator: ".")
    if parts.count == 2, let n = Int(parts[0]), let a = KnobAction.allCases.first(where: { $0.name == parts[1] }) {
        return "Encodeur \(n + 1) · \(a.title)"
    }
    return s
}

/// Assistant : choisir une app → voir tous ses raccourcis → les répartir sur les touches.
struct AppAssignSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var path = ""
    @State private var shortcuts: [AppShortcut] = []
    @State private var loading = false
    @State private var error: String?
    @State private var needsAuth = false
    @State private var query = ""
    @State private var target = buttonSlot(0)

    var filtered: [AppShortcut] {
        query.isEmpty ? shortcuts : shortcuts.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    /// raccourci (mods+code) → nom de la touche qui l'utilise sur la couche courante
    var usage: [String: String] {
        var m: [String: String] = [:]
        for (slot, a) in store.profile.data[store.layer] where a.kind == .keys && a.accords.count == 1 {
            m["\(a.accords[0].mods)-\(a.accords[0].code)"] = slotName(slot)
        }
        return m
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Raccourcis d'une application → touches").font(.headline)
                Spacer()
                if store.profile.layers > 1 { Text("Couche \(store.layer + 1)").foregroundStyle(.secondary) }
            }
            HStack(alignment: .top, spacing: 14) {
                // 1. Application
                VStack(alignment: .leading) {
                    Text("1. Application").font(.subheadline).foregroundStyle(.secondary)
                    AppListView(selection: $path)
                    Button(loading ? "Lecture… (jusqu'à 45 s si l'app démarre)" : "Lire tous ses raccourcis") { load() }
                        .buttonStyle(.borderedProminent).disabled(path.isEmpty || loading)
                }.frame(width: 230)

                // 2. Raccourcis
                VStack(alignment: .leading) {
                    Text("2. Cliquez un raccourci → il va sur la touche sélectionnée").font(.subheadline).foregroundStyle(.secondary)
                    TextField("Filtrer (\(shortcuts.count) raccourcis)", text: $query).textFieldStyle(.roundedBorder)
                    if let e = error {
                        Text(e).foregroundStyle(.orange).font(.callout)
                        if needsAuth {
                            Text("Si MacroPad Studio est déjà coché : décochez-le puis recochez-le, ou retirez-le avec « − » et ajoutez-le de nouveau avec « + ». macOS invalide l'autorisation quand l'application a été recompilée.")
                                .font(.callout).foregroundStyle(.secondary)
                            Button("Ouvrir Réglages → Accessibilité") {
                                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                            }
                            Button("Réessayer") { load() }
                        }
                        Spacer()
                    } else {
                        let used = usage
                        List(filtered) { sc in
                            Button { assign(sc.accord) } label: {
                                HStack {
                                    Text(sc.title).lineLimit(1)
                                    Spacer()
                                    if let u = used["\(sc.accord.mods)-\(sc.accord.code)"] {
                                        Text(u).font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Capsule().fill(Color.green.opacity(0.25)))
                                    }
                                    Text(sc.accord.display).font(.system(.body, design: .monospaced)).foregroundStyle(.secondary)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }.frame(minWidth: 330)

                // 3. Pad
                VStack(alignment: .leading, spacing: 8) {
                    Text("3. Touche cible").font(.subheadline).foregroundStyle(.secondary)
                    ScrollView(.vertical) {
                        PadLayoutView(p: store.profile) { slot, title, _ in miniCell(slot, title) }
                    }
                    Text("→ \(slotName(target))").font(.callout.bold())
                }.frame(width: 360)
            }.frame(height: 420)

            HStack {
                Button("Remplir les touches libres avec les premiers raccourcis") { autoFill() }
                    .disabled(shortcuts.isEmpty)
                Button("Vider la touche cible") { store.set(target, KeyAction()) }
                Spacer()
                Button("Terminé") { dismiss() }.buttonStyle(.borderedProminent)
            }
        }
        .padding(16).frame(width: 980)
        .onChange(of: path) { _ in shortcuts = []; error = nil }
        .onAppear { if let s = store.selected { target = s } }
    }

    func miniCell(_ slot: String, _ title: String) -> some View {
        let b = store.binding(slot)
        let sel = target == slot
        return Button { target = slot } label: {
            VStack(spacing: 2) {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                Text(b.summary).font(.caption.weight(.medium)).lineLimit(2).minimumScaleFactor(0.6)
                    .foregroundStyle(b.kind == .none ? .secondary : .primary)
            }
            .frame(maxWidth: .infinity, minHeight: 44).padding(3)
            .background(RoundedRectangle(cornerRadius: 8).fill(sel ? Color.accentColor.opacity(0.2) : Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(sel ? Color.accentColor : Color.gray.opacity(0.3), lineWidth: sel ? 2 : 1))
        }.buttonStyle(.plain)
    }

    func assign(_ a: Accord) {
        var n = KeyAction(); n.kind = .keys
        n.accords = [Accord(mods: a.mods, code: a.code, label: a.label)]
        store.set(target, n)
        store.selected = target
        // passer à la touche suivante
        let slots = allSlots(store.profile)
        if let i = slots.firstIndex(of: target), i + 1 < slots.count { target = slots[i + 1] }
    }

    func autoFill() {
        let free = allSlots(store.profile).filter { store.binding($0).kind == .none }
        let used = Set(usage.keys)
        let candidates = shortcuts.filter { !used.contains("\($0.accord.mods)-\($0.accord.code)") }
        for (slot, sc) in zip(free, candidates) {
            var n = KeyAction(); n.kind = .keys
            n.accords = [Accord(mods: sc.accord.mods, code: sc.accord.code, label: sc.accord.label)]
            store.set(slot, n)
        }
    }

    func load() {
        loading = true; error = nil; needsAuth = false; shortcuts = []
        let p = path
        Task {
            do {
                let r = try await ShortcutReader.read(appPath: p)
                await MainActor.run { shortcuts = r; loading = false }
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
                    if case ShortcutReader.Failure.notTrusted = error { needsAuth = true }
                    loading = false
                }
            }
        }
    }
}
