import Foundation
import AppKit
import UniformTypeIdentifiers

final class Store: ObservableObject {
    @Published var profile: Profile { didSet { save() } }
    @Published var layer = 0
    @Published var selected: String? = buttonSlot(0)

    private let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MacroPadStudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("profile.json")
    }()

    init() {
        if let d = try? Data(contentsOf: url), let p = try? JSONDecoder().decode(Profile.self, from: d) {
            profile = p
        } else {
            profile = Profile()
        }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(profile) { try? d.write(to: url, options: .atomic) }
    }

    func binding(_ slot: String) -> KeyAction { profile.data[layer][slot] ?? KeyAction() }
    func set(_ slot: String, _ b: KeyAction) { profile.data[layer][slot] = b }

    /// Premier déclencheur libre (toutes couches confondues).
    func nextTrigger() -> Int {
        let used = Set(profile.data.flatMap { $0.values }.filter { $0.kind == .app }.map(\.trigger))
        return (0..<32).first { !used.contains($0) } ?? 0
    }

    func exportProfile() {
        let p = NSSavePanel()
        p.allowedContentTypes = [.json]
        p.nameFieldStringValue = "macropad-profil.json"
        guard p.runModal() == .OK, let u = p.url else { return }
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? enc.encode(profile) { try? d.write(to: u) }
    }

    func importProfile() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        guard p.runModal() == .OK, let u = p.url,
              let d = try? Data(contentsOf: u),
              let np = try? JSONDecoder().decode(Profile.self, from: d) else { return }
        profile = np
        layer = 0
    }
}
