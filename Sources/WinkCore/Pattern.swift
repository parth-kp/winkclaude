import Foundation

public enum Mood: Int, Comparable, CaseIterable {
    case idle, done, working, failed, needs
    public static func < (a: Mood, b: Mood) -> Bool { a.rawValue < b.rawValue }
}

/// How bright the light is, from 0 to 1, a given time after a mood began. Every light in the app follows this.
public enum Pattern {
    public static let glow = 2.6

    public static func level(_ m: Mood, _ t: Double) -> Double {
        guard t >= 0 else { return 0 }
        func breath(_ x: Double) -> Double { pow((1 - cos(x * 2 * .pi)) / 2, 1.8) }
        func on(_ u: Double, _ spans: [ClosedRange<Double>]) -> Double { spans.contains { $0.contains(u) } ? 1 : 0 }
        switch m {
        case .idle: return 0
        case .working:
            let u = t.truncatingRemainder(dividingBy: 2.8)
            return u < 2 ? breath(u / 2) : 0
        case .needs: return on(t.truncatingRemainder(dividingBy: 1.5), [0...0.13, 0.28...0.41])
        case .failed: return on(t.truncatingRemainder(dividingBy: 4), [0...0.5, 0.75...0.83, 0.98...1.06])
        case .done:
            guard t < glow else { return 0 }
            return t < 0.3 ? t / 0.3 : t < 1.5 ? 1 : pow(1 - (t - 1.5) / (glow - 1.5), 1.6)
        }
    }
}
