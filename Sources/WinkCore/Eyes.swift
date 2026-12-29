import CoreGraphics
import Foundation

/// The two eyes, wherever they appear. They share their timing with `Pattern`, so a wink on screen is a wink on the key.
public struct Eyes: Equatable {
    public enum Shape { case open, smile, sleep }
    public var shape = Shape.open, left = 1.0, right = 1.0, tilt = 0.0, x = 0.0, y = 0.0
    public init() {}

    public static let turn = 0.34

    public static func at(_ m: Mood, _ t: Double) -> Eyes {
        var e = Eyes()
        switch m {
        case .idle:
            e.shape = .sleep
            e.y = 0.04 * (1 - cos(t * 2 * .pi / 4.5)) / 2
        case .working:
            let u = max(0, t).truncatingRemainder(dividingBy: 5.6)
            e.x = 0.17 * (-ease((u - 0.3) / 0.4) + 2 * ease((u - 2.65) / 0.4) - ease((u - 5.1) / 0.4))
            e.left = 1 - bump(u, 2.85, 0.13) - bump(u, 4.4, 0.13)
            e.right = e.left
        case .needs:
            let u = t < 0 ? 1 : t.truncatingRemainder(dividingBy: 1.5)
            e.right = 1 - max(bump(u, 0.09, 0.13), bump(u, 0.37, 0.13))
        case .failed:
            let u = max(0, t).truncatingRemainder(dividingBy: 4)
            e.tilt = 0.35; e.left = 0.8; e.right = 0.8
            e.x = u < 0.8 ? 0.1 * sin(u * 5 * .pi) * (1 - u / 0.8) : 0
        case .done:
            e.shape = .smile
            let u = t - turn / 2
            e.y = u < 0 ? 0 : u < 0.45 ? -0.16 * sin(u / 0.45 * .pi) : u < 0.8 ? -0.06 * sin((u - 0.45) / 0.35 * .pi) : 0
        }
        return e
    }

    /// How a mood looks when nothing may move.
    public static func still(_ m: Mood) -> Eyes {
        var e = at(m, m == .failed || m == .done ? 2 : 0)
        if m == .needs { e.right = 0 }
        return e
    }

    /// Awake, with nothing on its mind.
    public static func awake(_ t: Double) -> Eyes {
        var e = Eyes()
        e.left = 1 - bump(max(0, t).truncatingRemainder(dividingBy: 3.8), 2.6, 0.13)
        e.right = e.left
        return e
    }

    /// One look turns into another behind a blink. `k` runs from 0 to 1.
    public static func blink(_ a: Eyes, _ b: Eyes, _ k: Double) -> Eyes {
        guard k < 1 else { return b }
        var e = k < 0.5 ? a : b
        let lid = ease(abs(1 - 2 * max(0, k)))
        e.left *= lid
        e.right *= lid
        return e
    }

    /// Around the middle, one unit tall, with y pointing down.
    public var path: CGPath {
        let all = CGMutablePath()
        for (side, lid, other) in [(-1.0, max(0, left), right), (1.0, max(0, right), left)] {
            // A lone closing eye curls up into a wink. Both together are only a blink.
            let curl = shape == .open && other > 0.5 ? max(0, 1 - lid / 0.3) : 0
            if curl > 0 {
                let wide = 0.3 - 0.11 * curl, half = 0.115 + 0.165 * curl, line = CGMutablePath()
                line.move(to: CGPoint(x: -half, y: 0.1 * curl))
                line.addQuadCurve(to: CGPoint(x: half, y: 0.1 * curl), control: CGPoint(x: 0, y: -0.24 * curl))
                all.addPath(line.copy(strokingWithWidth: wide, lineCap: .round, lineJoin: .round, miterLimit: 1), transform: CGAffineTransform(translationX: side * 0.51 + x, y: y))
            } else if shape == .open {
                let h = max(0.15, lid), w = 0.46 + 0.1 * (1 - min(1, lid)), r = min(w, h) / 2
                let move = CGAffineTransform(translationX: side * 0.51 + x, y: y).rotated(by: -side * tilt)
                all.addPath(CGPath(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil), transform: move)
            } else {
                let smile = shape == .smile, end = (smile ? 0.21 : -0.1) * lid, bend = (smile ? -0.44 : 0.3) * lid, line = CGMutablePath()
                line.move(to: CGPoint(x: -0.34, y: end))
                line.addQuadCurve(to: CGPoint(x: 0.34, y: end), control: CGPoint(x: 0, y: bend))
                all.addPath(line.copy(strokingWithWidth: smile ? 0.21 : 0.18, lineCap: .round, lineJoin: .round, miterLimit: 1), transform: CGAffineTransform(translationX: side * 0.57 + x, y: y))
            }
        }
        return all
    }

    private static func ease(_ x: Double) -> Double { let k = min(1, max(0, x)); return k * k * (3 - 2 * k) }
    private static func bump(_ t: Double, _ at: Double, _ half: Double) -> Double { ease(1 - abs(t - at) / half) }
}
