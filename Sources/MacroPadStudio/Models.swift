import Foundation

// MARK: - Modèle

struct Accord: Codable, Hashable, Identifiable {
    var id = UUID()
    var mods: UInt8      // bits HID : 1 ctrl, 2 maj, 4 alt, 8 cmd
    var code: UInt8      // code HID (0 = modificateurs seuls)
    var label: String

    var display: String {
        var s = ""
        if mods & 1 != 0 { s += "⌃" }
        if mods & 4 != 0 { s += "⌥" }
        if mods & 2 != 0 { s += "⇧" }
        if mods & 8 != 0 { s += "⌘" }
        return s + label
    }
}

enum ActionKind: String, Codable, CaseIterable, Identifiable {
    case none, keys, media, mouse, app
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Aucune"
        case .keys: return "Clavier"
        case .media: return "Média"
        case .mouse: return "Souris"
        case .app: return "App"
        }
    }
}

enum MediaCode: UInt16, Codable, CaseIterable, Identifiable {
    case play = 0xcd, next = 0xb5, previous = 0xb6, stop = 0xb7
    case mute = 0xe2, volUp = 0xe9, volDown = 0xea
    case brightUp = 0x6f, brightDown = 0x70
    case calculator = 0x192, lock = 0x19e
    case home = 0x223, back = 0x224, forward = 0x225
    var id: UInt16 { rawValue }
    var title: String {
        switch self {
        case .play: return "Lecture / Pause"
        case .next: return "Piste suivante"
        case .previous: return "Piste précédente"
        case .stop: return "Stop"
        case .mute: return "Muet"
        case .volUp: return "Volume +"
        case .volDown: return "Volume −"
        case .brightUp: return "Luminosité +"
        case .brightDown: return "Luminosité −"
        case .calculator: return "Calculatrice"
        case .lock: return "Verrouiller l'écran"
        case .home: return "Page d'accueil web"
        case .back: return "Page précédente"
        case .forward: return "Page suivante"
        }
    }
}

enum MouseAction: String, Codable, CaseIterable, Identifiable {
    case left, right, middle, wheelUp, wheelDown
    var id: String { rawValue }
    var title: String {
        switch self {
        case .left: return "Clic gauche"
        case .right: return "Clic droit"
        case .middle: return "Clic milieu"
        case .wheelUp: return "Molette haut"
        case .wheelDown: return "Molette bas"
        }
    }
}

struct KeyAction: Codable, Hashable {
    var kind: ActionKind = .none
    var accords: [Accord] = []
    var media: MediaCode = .play
    var mouse: MouseAction = .left
    var appPath: String = ""
    var trigger: Int = 0     // index du déclencheur F13–F20 pour « lancer une app »

    init() {}

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(ActionKind.self, forKey: .kind) ?? .none
        accords = try c.decodeIfPresent([Accord].self, forKey: .accords) ?? []
        media = try c.decodeIfPresent(MediaCode.self, forKey: .media) ?? .play
        mouse = try c.decodeIfPresent(MouseAction.self, forKey: .mouse) ?? .left
        appPath = try c.decodeIfPresent(String.self, forKey: .appPath) ?? ""
        trigger = try c.decodeIfPresent(Int.self, forKey: .trigger) ?? 0
    }

    var appName: String {
        appPath.isEmpty ? "" : ((appPath as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    var summary: String {
        switch kind {
        case .none: return "—"
        case .keys: return accords.isEmpty ? "—" : accords.map(\.display).joined(separator: " ")
        case .media: return media.title
        case .mouse: return mouse.title
        case .app: return appPath.isEmpty ? "—" : "↗ " + appName
        }
    }
}

struct LEDSetting: Codable, Hashable {
    var mode: Int = 1     // 0 off, 1 fixe, 2 choc, 3 choc2, 4 appui
    var color: Int = 0    // 0 blanc (fixe seulement), 1..7
}

struct Profile: Codable {
    var buttons = 12
    var columns = 4
    var knobs = 2
    var layers = 1
    var orientation = 0     // 0 encodeurs en bas, 1 gauche, 2 haut, 3 droite
    var data: [[String: KeyAction]] = [[:], [:], [:]]
    var led: [LEDSetting] = [LEDSetting(), LEDSetting(), LEDSetting()]
    var fullFrame = false   // envoi en 65 octets (ID + 64) au lieu de 64

    init() {}

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        buttons = try c.decodeIfPresent(Int.self, forKey: .buttons) ?? 12
        columns = try c.decodeIfPresent(Int.self, forKey: .columns) ?? 4
        knobs = try c.decodeIfPresent(Int.self, forKey: .knobs) ?? 2
        layers = try c.decodeIfPresent(Int.self, forKey: .layers) ?? 1
        orientation = try c.decodeIfPresent(Int.self, forKey: .orientation) ?? 0
        data = try c.decodeIfPresent([[String: KeyAction]].self, forKey: .data) ?? [[:], [:], [:]]
        led = try c.decodeIfPresent([LEDSetting].self, forKey: .led) ?? [LEDSetting(), LEDSetting(), LEDSetting()]
        fullFrame = try c.decodeIfPresent(Bool.self, forKey: .fullFrame) ?? false
    }
}

// MARK: - Emplacements

enum KnobAction: Int, CaseIterable {
    case ccw = 0, press = 1, cw = 2
    var name: String { ["ccw", "press", "cw"][rawValue] }
    var title: String { ["Rotation ⟲", "Appui", "Rotation ⟳"][rawValue] }
}

func buttonSlot(_ n: Int) -> String { "b\(n)" }
func knobSlot(_ n: Int, _ a: KnobAction) -> String { "k\(n).\(a.name)" }

func keyID(forSlot s: String) -> UInt8? {
    if s.hasPrefix("b"), let n = Int(s.dropFirst()) { return UInt8(n + 1) }
    if s.hasPrefix("k") {
        let parts = s.dropFirst().split(separator: ".")
        if parts.count == 2, let n = Int(parts[0]),
           let a = KnobAction.allCases.first(where: { $0.name == parts[1] }) {
            return UInt8(16 + 3 * n + a.rawValue)
        }
    }
    return nil
}

// MARK: - Protocole (famille CH57x, 0x1189:0x8840)

enum PadProtocol {
    static func frame(_ bytes: [UInt8]) -> [UInt8] {
        var b = bytes
        b += [UInt8](repeating: 0, count: max(0, 64 - b.count))
        return Array(b.prefix(64))
    }

    /// Déclencheur unique (⌃⌥⇧⌘ + F13…F20, puis autres combinaisons) pour lancer une app.
    static func trigger(_ i: Int) -> Accord {
        let mods: [UInt8] = [15, 7, 13, 11]
        let n = max(0, min(31, i))
        return Accord(mods: mods[n / 8], code: UInt8(0x68 + n % 8), label: "F\(13 + n % 8)")
    }

    static func bind(layer: Int, key: UInt8, _ binding: KeyAction) -> [[UInt8]]? {
        var msg: [UInt8] = [0x03, 0xfe, key, UInt8(layer + 1), 0, 0, 0, 0, 0, 0]
        switch binding.kind {
        case .none:
            return nil
        case .keys:
            guard !binding.accords.isEmpty else { return nil }
            msg[4] = 1
            let a = Array(binding.accords.prefix(18))
            msg.append((a.count == 1 && a[0].code == 0) ? 0 : UInt8(a.count))
            for x in a { msg += [x.mods, x.code] }
        case .media:
            msg[4] = 2
            let v = binding.media.rawValue
            msg += [0, UInt8(v & 0xff), UInt8(v >> 8), 0, 0, 0, 0]
        case .app:
            guard !binding.appPath.isEmpty else { return nil }
            let t = trigger(binding.trigger)
            msg[4] = 1
            msg += [1, t.mods, t.code]
        case .mouse:
            msg[4] = 3
            switch binding.mouse {
            case .left:      msg += [0x01, 0, 0x01]
            case .right:     msg += [0x01, 0, 0x02]
            case .middle:    msg += [0x01, 0, 0x04]
            case .wheelUp:   msg += [0x03, 0, 0, 0, 0, 0x01]
            case .wheelDown: msg += [0x03, 0, 0, 0, 0, 0xff]
            }
        }
        return [
            frame(msg),
            frame([0x03, 0xaa, 0xaa]),
            frame([0x03, 0xfd, 0xfe, 0xff]),
            frame([0x03, 0xaa, 0xaa]),
        ]
    }

    static func ledCode(_ l: LEDSetting) -> UInt8 {
        switch l.mode {
        case 0: return 0
        case 1: return l.color == 0 ? 5 : UInt8(l.color << 4 | 1)
        default: return UInt8(max(1, l.color) << 4 | l.mode)
        }
    }

    static func led(layer: Int, _ l: LEDSetting) -> [[UInt8]] {
        [
            frame([0x03, 0xfe, 0xb0, UInt8(layer + 1), 0x08, 0, 0, 0, 0, 0, 0x01, 0x00, ledCode(l)]),
            frame([0x03, 0xfd, 0xfe, 0xff]),
        ]
    }

    static func messages(_ p: Profile) -> [[UInt8]] {
        var out: [[UInt8]] = []
        for layer in 0..<max(1, min(3, p.layers)) {
            for (slot, b) in p.data[layer].sorted(by: { $0.key < $1.key }) {
                guard let id = keyID(forSlot: slot), let m = bind(layer: layer, key: id, b) else { continue }
                out += m
            }
            out += led(layer: layer, p.led[layer])
        }
        return out
    }
}

// MARK: - Table touches Mac → HID

enum KeyMap {
    static let macFromHID: [UInt8: Int] = Dictionary(uniqueKeysWithValues: hid.map { ($0.value, $0.key) })

    static let hid: [Int: UInt8] = {
        var m: [Int: UInt8] = [
            0: 0x04, 1: 0x16, 2: 0x07, 3: 0x09, 4: 0x0B, 5: 0x0A, 6: 0x1D, 7: 0x1B, 8: 0x06, 9: 0x19,
            11: 0x05, 12: 0x14, 13: 0x1A, 14: 0x08, 15: 0x15, 16: 0x1C, 17: 0x17,
            18: 0x1E, 19: 0x1F, 20: 0x20, 21: 0x21, 22: 0x23, 23: 0x22, 24: 0x2E, 25: 0x26,
            26: 0x24, 27: 0x2D, 28: 0x25, 29: 0x27, 30: 0x30, 31: 0x12, 32: 0x18, 33: 0x2F,
            34: 0x0C, 35: 0x13, 36: 0x28, 37: 0x0F, 38: 0x0D, 39: 0x34, 40: 0x0E, 41: 0x33,
            42: 0x31, 43: 0x36, 44: 0x38, 45: 0x11, 46: 0x10, 47: 0x37, 48: 0x2B, 49: 0x2C,
            50: 0x35, 51: 0x2A, 53: 0x29, 10: 0x64,
            115: 0x4A, 116: 0x4B, 117: 0x4C, 119: 0x4D, 121: 0x4E,
            123: 0x50, 124: 0x4F, 125: 0x51, 126: 0x52,
            105: 0x68, 107: 0x69, 113: 0x6A, 106: 0x6B, 64: 0x6C, 79: 0x6D, 80: 0x6E, 90: 0x6F,
        ]
        let f: [Int: UInt8] = [122: 0x3A, 120: 0x3B, 99: 0x3C, 118: 0x3D, 96: 0x3E, 97: 0x3F,
                               98: 0x40, 100: 0x41, 101: 0x42, 109: 0x43, 103: 0x44, 111: 0x45]
        m.merge(f) { a, _ in a }
        return m
    }()

    static let special: [Int: String] = [
        36: "↩", 48: "⇥", 49: "Espace", 51: "⌫", 53: "⎋", 117: "⌦", 115: "↖", 119: "↘",
        116: "⇞", 121: "⇟", 123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
}

// MARK: - Préréglages de raccourcis logiciels

struct Preset: Identifiable {
    let id = UUID()
    let name: String
    let accord: Accord
}

struct PresetGroup: Identifiable {
    let id = UUID()
    let name: String
    let items: [Preset]
}

enum Presets {
    private static func p(_ n: String, _ mods: UInt8, _ code: UInt8, _ label: String) -> Preset {
        Preset(name: n, accord: Accord(mods: mods, code: code, label: label))
    }
    static let cmd: UInt8 = 8, shift: UInt8 = 2, ctrl: UInt8 = 1, alt: UInt8 = 4

    static let groups: [PresetGroup] = [
        PresetGroup(name: "Édition", items: [
            p("Copier", cmd, 0x06, "C"), p("Coller", cmd, 0x19, "V"), p("Couper", cmd, 0x1B, "X"),
            p("Annuler", cmd, 0x1D, "Z"), p("Rétablir", cmd | shift, 0x1D, "Z"),
            p("Tout sélectionner", cmd, 0x04, "A"), p("Enregistrer", cmd, 0x16, "S"),
            p("Rechercher", cmd, 0x09, "F"),
        ]),
        PresetGroup(name: "Système", items: [
            p("Capture d'écran entier", cmd | shift, 0x20, "3"),
            p("Capture d'une zone", cmd | shift, 0x21, "4"),
            p("Spotlight", cmd, 0x2C, "Espace"),
            p("Changer d'application", cmd, 0x2B, "⇥"),
            p("Verrouiller la session", cmd | ctrl, 0x14, "Q"),
            p("Mission Control", ctrl, 0x52, "↑"),
            p("Bureau suivant", ctrl, 0x4F, "→"),
            p("Bureau précédent", ctrl, 0x50, "←"),
            p("Forcer à quitter", cmd | alt, 0x29, "⎋"),
        ]),
        PresetGroup(name: "Navigateur", items: [
            p("Nouvel onglet", cmd, 0x17, "T"), p("Fermer l'onglet", cmd, 0x1A, "W"),
            p("Rouvrir l'onglet", cmd | shift, 0x17, "T"), p("Actualiser", cmd, 0x15, "R"),
            p("Barre d'adresse", cmd, 0x0F, "L"),
        ]),
        PresetGroup(name: "Touches F13–F20 (pour apps tierces)", items: [
            p("F13", 0, 0x68, "F13"), p("F14", 0, 0x69, "F14"), p("F15", 0, 0x6A, "F15"),
            p("F16", 0, 0x6B, "F16"), p("F17", 0, 0x6C, "F17"), p("F18", 0, 0x6D, "F18"),
            p("F19", 0, 0x6E, "F19"), p("F20", 0, 0x6F, "F20"),
        ]),
    ]
}
