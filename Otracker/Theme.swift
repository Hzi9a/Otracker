import SwiftUI

// Palette and type follow the public OpenCode brand guidance (dark theme).
// Otracker is an independent client, not affiliated with Anomaly.

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: 1.0
        )
    }
}

enum Ink {
    static let bg = Color(hex: 0x0C0C0C)
    static let panel = Color(hex: 0x161616)
    static let fill = Color(hex: 0x1A1A1A)
    static let raised = Color(hex: 0x242424)
    static let line = Color(hex: 0x2E2E2E)
    static let lineStrong = Color(hex: 0x4B4B4B)
    static let dim = Color(hex: 0x6A6A6A)
    static let muted = Color(hex: 0x8F8F8F)
    static let body = Color(hex: 0xAEAEAE)
    static let strong = Color(hex: 0xDBDBDB)
    static let heading = Color(hex: 0xFAFAFA)
    static let accent = Color(hex: 0x6B8FFF)
    static let danger = Color(hex: 0xFF6B6B)
}

enum Mono {
    static func font(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

enum Sans {
    static func font(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}

// MARK: - Formatting

func shortAgo(_ date: Date, now: Date = Date()) -> String {
    let seconds = max(0, now.timeIntervalSince(date))
    if seconds < 60 { return "\(Int(seconds))S" }
    if seconds < 3600 { return "\(Int(seconds / 60))M" }
    if seconds < 86400 { return "\(Int(seconds / 3600))H" }
    return "\(Int(seconds / 86400))D"
}

func clockTime(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm"
    return formatter.string(from: date)
}

func elapsedText(since date: Date, now: Date = Date()) -> String {
    let total = max(0, Int(now.timeIntervalSince(date)))
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let seconds = total % 60
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, minutes, seconds)
    }
    return String(format: "%02d:%02d", minutes, seconds)
}

func dateFromMillis(_ millis: Double?) -> Date? {
    guard let millis = millis else { return nil }
    return Date(timeIntervalSince1970: millis / 1000.0)
}
