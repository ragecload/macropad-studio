import SwiftUI

/// Dessine le pad selon l'orientation choisie (0 : encodeurs en bas, 1 : à gauche, 2 : en haut, 3 : à droite).
struct PadLayoutView<Cell: View>: View {
    let p: Profile
    let cell: (String, String, Bool) -> Cell

    /// Matrice des touches après rotation (quarts de tour horaires).
    private var matrix: [[Int?]] {
        let C = max(1, p.columns)
        let R = Int((Double(p.buttons) / Double(C)).rounded(.up))
        let old: [[Int?]] = (0..<R).map { r in (0..<C).map { c in r * C + c < p.buttons ? r * C + c : nil } }
        switch p.orientation {
        case 1: return (0..<C).map { r in (0..<R).map { c in old[R - 1 - c][r] } }
        case 2: return (0..<R).map { r in (0..<C).map { c in old[R - 1 - r][C - 1 - c] } }
        case 3: return (0..<C).map { r in (0..<R).map { c in old[c][C - 1 - r] } }
        default: return old
        }
    }

    private var grid: some View {
        VStack(spacing: 8) {
            ForEach(Array(matrix.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, idx in
                        if let i = idx { cell(buttonSlot(i), "\(i + 1)", true).frame(minWidth: 50, maxWidth: 120) }
                        else { Color.clear.frame(minWidth: 50, maxWidth: 120, minHeight: 58) }
                    }
                }
            }
        }
    }

    /// Un encodeur se lit toujours de gauche à droite : rotation ⟲ (−), appui, rotation ⟳ (+).
    private func knobGroup(_ k: Int) -> some View {
        return VStack(alignment: .leading, spacing: 4) {
            Text("Encodeur \(k + 1)").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                ForEach(KnobAction.allCases, id: \.rawValue) { a in
                    cell(knobSlot(k, a), a.title, false)
                        .frame(minWidth: 52, maxWidth: 120)
                }
            }
        }
    }

    @ViewBuilder private var knobs: some View {
        if p.knobs > 0 {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(0..<p.knobs, id: \.self) { knobGroup($0) }
            }
        }
    }

    /// Encodeurs toujours au-dessus ; l'orientation fait pivoter la grille des touches.
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { knobs; grid }
    }
}

enum PadOrientation {
    static let names = ["Grille normale", "Grille tournée de 90°", "Grille tournée de 180°", "Grille tournée de 270°"]
}
