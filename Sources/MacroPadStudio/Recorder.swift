import SwiftUI
import AppKit

/// Capte la prochaine combinaison de touches quand `recording` est vrai.
struct ShortcutRecorder: NSViewRepresentable {
    @Binding var recording: Bool
    var onRecord: (Accord) -> Void

    func makeNSView(context: Context) -> RecorderView {
        let v = RecorderView()
        v.onRecord = { a in onRecord(a); recording = false }
        v.onCancel = { recording = false }
        return v
    }

    func updateNSView(_ v: RecorderView, context: Context) {
        v.onRecord = { a in onRecord(a); recording = false }
        v.onCancel = { recording = false }
        v.active = recording
        if recording {
            DispatchQueue.main.async { v.window?.makeFirstResponder(v) }
        } else if v.window?.firstResponder === v {
            DispatchQueue.main.async { v.window?.makeFirstResponder(nil) }
        }
    }
}

final class RecorderView: NSView {
    var onRecord: ((Accord) -> Void)?
    var onCancel: (() -> Void)?
    var active = false
    private var pending: UInt8 = 0

    override var acceptsFirstResponder: Bool { true }

    override func resignFirstResponder() -> Bool {
        if active { DispatchQueue.main.async { self.onCancel?() } }
        return super.resignFirstResponder()
    }

    private func mods(_ e: NSEvent) -> UInt8 {
        var m: UInt8 = 0
        let f = e.modifierFlags
        if f.contains(.control) { m |= 1 }
        if f.contains(.shift) { m |= 2 }
        if f.contains(.option) { m |= 4 }
        if f.contains(.command) { m |= 8 }
        return m
    }

    private func handle(_ e: NSEvent) {
        let kc = Int(e.keyCode)
        guard let hid = KeyMap.hid[kc] else { NSSound.beep(); return }
        var label = KeyMap.special[kc] ?? (e.charactersIgnoringModifiers ?? "").uppercased()
        if label.isEmpty || label.unicodeScalars.contains(where: { $0.value < 32 }) { label = "<\(hid)>" }
        pending = 0
        onRecord?(Accord(mods: mods(e), code: hid, label: label))
    }

    override func keyDown(with e: NSEvent) { if active { handle(e) } else { super.keyDown(with: e) } }

    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        guard active, window?.firstResponder === self else { return false }
        handle(e)
        return true
    }

    override func flagsChanged(with e: NSEvent) {
        guard active else { return }
        let m = mods(e)
        if m != 0 { pending |= m }
        else if pending != 0 {
            let p = pending; pending = 0
            onRecord?(Accord(mods: p, code: 0, label: ""))
        }
    }
}
