import SwiftUI

@main
struct MacroPadStudioApp: App {
    @StateObject private var store = Store()
    @StateObject private var pad = PadDevice()
    @StateObject private var launcher = AppLauncher()

    init() {
        if CommandLine.arguments.contains("--axtrust") { print("trusted:", ShortcutReader.trusted(prompt: false)); exit(0) }
        if let i = CommandLine.arguments.firstIndex(of: "--axtest"), i + 1 < CommandLine.arguments.count {
            print("trusted(app):", ShortcutReader.trusted(prompt: false)); fflush(stdout)
            Task {
                do { let r = try await ShortcutReader.read(appPath: CommandLine.arguments[i + 1])
                     print(r.count, "raccourcis"); fflush(stdout); r.prefix(40).forEach { print($0.title, $0.accord.display) } }
                catch { print("erreur:", error.localizedDescription) }
                fflush(stdout); exit(0)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { print("timeout"); exit(1) }
            RunLoop.main.run()
        }
        if CommandLine.arguments.contains("--axtrust") { print("trusted(app):", ShortcutReader.trusted(prompt: false)); fflush(stdout) }
        if CommandLine.arguments.contains("--sendtest") {
            let pad = PadDevice(), store = Store()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                print("connected:", pad.connected); fflush(stdout)
                let n = PadProtocol.messages(store.profile).count
                pad.send(PadProtocol.messages(store.profile), fullFrame: store.profile.fullFrame) { print("\($0) [\(n) trames, fullFrame=\(store.profile.fullFrame)]"); fflush(stdout); exit(0) }
            }
            RunLoop.main.run()
        }
        if CommandLine.arguments.contains("--selftest") {
            var a = KeyAction(); a.kind = .keys
            a.accords = [Accord(mods: 1, code: 0x04, label: "A")]
            for m in PadProtocol.bind(layer: 0, key: 1, a)! { print(m.prefix(14).map { String(format: "%02x", $0) }.joined(separator: " ")) }
            exit(0)
        }
    }

    var body: some Scene {
        WindowGroup("MacroPad Studio") {
            ContentView().environmentObject(store).environmentObject(pad).environmentObject(launcher)
                .frame(minWidth: 760, minHeight: 600)
        }
        .windowResizability(.contentMinSize)
    }
}
