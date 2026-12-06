import Foundation
import AppKit
import ApplicationServices
import CoreGraphics
import Carbon

// MARK: - Applications installées

struct InstalledApp: Identifiable, Hashable {
    let name: String
    let path: String
    var id: String { path }
}

enum AppCatalog {
    static func scan() -> [InstalledApp] {
        let roots = ["/Applications", "/System/Applications", "/Applications/Utilities",
                     "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
        let fm = FileManager.default
        var seen = Set<String>(), out: [InstalledApp] = []
        func add(_ dir: String, depth: Int) {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { return }
            for f in items where !f.hasPrefix(".") {
                let path = dir + "/" + f
                if f.hasSuffix(".app") {
                    if seen.insert(path).inserted {
                        out.append(InstalledApp(name: String(f.dropLast(4)), path: path))
                    }
                } else if depth == 0 {
                    var isDir: ObjCBool = false
                    if fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue { add(path, depth: 1) }
                }
            }
        }
        for r in roots { add(r, depth: r == "/Applications" || r.hasSuffix("/Applications") ? 0 : 1) }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func icon(_ path: String) -> NSImage {
        let i = NSWorkspace.shared.icon(forFile: path)
        i.size = NSSize(width: 28, height: 28)
        return i
    }
}

// MARK: - Lecture des raccourcis du menu d'une app (Accessibilité)

struct AppShortcut: Identifiable {
    let id = UUID()
    let title: String
    let accord: Accord
}

enum CollectResult {
    case success([AppShortcut])
    case failure(AXError)
}

enum ShortcutReader {
    enum Failure: LocalizedError {
        case notTrusted, launchFailed, none, noMenu(String)
        var errorDescription: String? {
            switch self {
            case .notTrusted: return "Autorisez MacroPad Studio dans Réglages Système → Confidentialité et sécurité → Accessibilité, puis réessayez."
            case .launchFailed: return "Impossible de lancer l'application."
            case .none: return "Le menu de cette application ne contient aucun raccourci clavier."
            case .noMenu(let d): return "Cette application ne donne pas accès à son menu (\(d)). Ouvrez-la, mettez-la au premier plan avec une fenêtre visible, puis relancez la lecture."
            }
        }
    }

    static func trusted(prompt: Bool) -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": prompt] as CFDictionary)
    }

    static func read(appPath: String) async throws -> [AppShortcut] {
        if !trusted(prompt: false) { _ = trusted(prompt: true); throw Failure.notTrusted }
        let url = URL(fileURLWithPath: appPath)
        guard let bid = Bundle(url: url)?.bundleIdentifier else { throw Failure.launchFailed }
        var app = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first
        var attempts = 10
        if app == nil {
            attempts = 45      // démarrage à froid : les grosses apps (Photoshop…) sont longues
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            app = try? await NSWorkspace.shared.openApplication(at: url, configuration: cfg)
            guard app != nil else { throw Failure.launchFailed }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
        let pid = app!.processIdentifier
        var lastError = ""
        for attempt in 0..<attempts {
            if attempt == 2 || attempt % 10 == 9 { app?.activate() }          // certaines apps n'exposent leur menu qu'au premier plan
            let map = await MainActor.run { layoutMap() }   // l'API clavier exige le thread principal
            let r = await Task.detached { collect(pid: pid, map: map) }.value
            switch r {
            case .success(let list):
                if list.count < 5 && attempt < attempts - 1 {
                    try? await Task.sleep(nanoseconds: 1_000_000_000); continue
                }
                if list.isEmpty { throw Failure.none }
                return list
            case .failure(let code):
                if code == .apiDisabled { throw Failure.notTrusted }
                lastError = "code \(code.rawValue)"
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        throw Failure.noMenu(lastError)
    }

    // Caractère → touche physique selon la disposition actuelle du clavier
    private static func layoutMap() -> [String: Int] {
        var m: [String: Int] = [:]
        guard let src = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return m }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        data.withUnsafeBytes { raw in
            let layout = raw.baseAddress!.assumingMemoryBound(to: UCKeyboardLayout.self)
            for kc in KeyMap.hid.keys where KeyMap.special[kc] == nil {
                var dead: UInt32 = 0
                var len = 0
                var buf = [UniChar](repeating: 0, count: 4)
                let r = UCKeyTranslate(layout, UInt16(kc), UInt16(kUCKeyActionDisplay), 0,
                                       UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit),
                                       &dead, 4, &len, &buf)
                guard r == noErr, len > 0 else { continue }
                let s = String(utf16CodeUnits: buf, count: len).uppercased()
                if m[s] == nil { m[s] = kc }
            }
        }
        return m
    }

    private static func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
    }

    private static func collect(pid: pid_t, map: [String: Int]) -> CollectResult {
        let app = AXUIElementCreateApplication(pid)
        // Active l'accessibilité des apps Electron / Chromium
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        var barRef: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &barRef)
        guard err == .success, let bar = barRef else { return .failure(err == .success ? .noValue : err) }
        var out: [AppShortcut] = []

        func walk(_ el: AXUIElement, _ path: [String], _ depth: Int) {
            let kids = attr(el, kAXChildrenAttribute as String) as? [AXUIElement] ?? []
            for c in kids {
                let role = attr(c, kAXRoleAttribute as String) as? String
                let title = attr(c, kAXTitleAttribute as String) as? String ?? ""
                if depth == 0, title == "Apple" { continue }
                if role == (kAXMenuItemRole as String), !title.isEmpty,
                   let a = accord(c, map) {
                    out.append(AppShortcut(title: (path + [title]).joined(separator: " › "), accord: a))
                }
                walk(c, role == (kAXMenuBarItemRole as String) || role == (kAXMenuItemRole as String) ? path + [title] : path, depth + 1)
            }
        }
        walk(bar as! AXUIElement, [], 0)
        return .success(out)
    }

    private static func accord(_ item: AXUIElement, _ map: [String: Int]) -> Accord? {
        let ch = (attr(item, "AXMenuItemCmdChar") as? String) ?? ""
        let vk = (attr(item, "AXMenuItemCmdVirtualKey") as? Int)
        var kc: Int?
        var label = ""
        if !ch.isEmpty, let k = map[ch.uppercased()] { kc = k; label = ch.uppercased() }
        else if ch.isEmpty, let v = vk, KeyMap.hid[v] != nil { kc = v; label = KeyMap.special[v] ?? "" }
        guard let key = kc, let hid = KeyMap.hid[key] else { return nil }
        if label.isEmpty { label = "<\(hid)>" }
        let m = (attr(item, "AXMenuItemCmdModifiers") as? Int) ?? 0
        var mods: UInt8 = 0
        if m & 1 != 0 { mods |= 2 }       // maj
        if m & 2 != 0 { mods |= 4 }       // option
        if m & 4 != 0 { mods |= 1 }       // contrôle
        if m & 8 == 0 { mods |= 8 }       // commande
        return Accord(mods: mods, code: hid, label: label)
    }
}

// MARK: - Lanceur : écoute les déclencheurs envoyés par le pad

final class AppLauncher: ObservableObject {
    @Published var permitted = CGPreflightListenEventAccess()
    private var monitor: Any?
    private var map: [Int: String] = [:]

    init() {
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        install()
    }

    func requestPermission() {
        _ = CGRequestListenEventAccess()
        refresh()
    }

    private func refresh() {
        let p = CGPreflightListenEventAccess()
        if p != permitted || (p && monitor == nil) { permitted = p; install() }
    }

    private func install() {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        guard CGPreflightListenEventAccess() else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return }
            var m = 0
            let f = e.modifierFlags
            if f.contains(.control) { m |= 1 }
            if f.contains(.shift) { m |= 2 }
            if f.contains(.option) { m |= 4 }
            if f.contains(.command) { m |= 8 }
            if let path = self.map[Int(e.keyCode) << 8 | m] {
                NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration())
            }
        }
    }

    func update(_ p: Profile) {
        var m: [Int: String] = [:]
        for layer in p.data {
            for a in layer.values where a.kind == .app && !a.appPath.isEmpty {
                let t = PadProtocol.trigger(a.trigger)
                if let kc = KeyMap.macFromHID[t.code] { m[kc << 8 | Int(t.mods)] = a.appPath }
            }
        }
        map = m
    }
}
