import SwiftUI

/// The Otracker mark, drawn from the same dot grid as the app icon.
struct DotMark: View {
    var size: CGFloat = 96
    var ink: Color = Ink.heading
    var accent: Color = Ink.accent

    private static let pattern = [
        "............",
        "...######...",
        "..##....##..",
        ".##......##.",
        ".##......##.",
        ".##..oo..##.",
        ".##..oo..##.",
        ".##......##.",
        ".##......##.",
        "..##....##..",
        "...######...",
        "............",
    ]

    var body: some View {
        let rows = Self.pattern.count
        let cols = Self.pattern.first?.count ?? rows

        Canvas { context, canvasSize in
            let cell = min(canvasSize.width / CGFloat(cols), canvasSize.height / CGFloat(rows))
            let dot = cell * 0.62
            let left = (canvasSize.width - cell * CGFloat(cols)) / 2
            let top = (canvasSize.height - cell * CGFloat(rows)) / 2
            let radius = dot / 2

            for row in 0..<rows {
                for col in 0..<cols {
                    let char = Self.character(row: row, col: col)
                    if char == "." { continue }
                    let center = CGPoint(
                        x: left + cell * CGFloat(col) + cell / 2,
                        y: top + cell * CGFloat(row) + cell / 2
                    )
                    let rect = CGRect(
                        x: center.x - radius,
                        y: center.y - radius,
                        width: dot,
                        height: dot
                    )
                    context.fill(
                        Path(ellipseIn: rect),
                        with: .color(char == "o" ? accent : ink)
                    )
                }
            }
        }
        .frame(width: size, height: size)
    }

    private static func character(row: Int, col: Int) -> Character {
        guard row < pattern.count else { return "." }
        let line = pattern[row]
        guard col < line.count else { return "." }
        let index = line.index(line.startIndex, offsetBy: col)
        return line[index]
    }
}

struct Eyebrow: View {
    let text: String
    var color: Color = Ink.muted
    var size: CGFloat = 10

    var body: some View {
        Text(text.uppercased())
            .font(Mono.font(size, weight: .medium))
            .tracking(1.6)
            .foregroundColor(color)
    }
}

struct Hairline: View {
    var color: Color = Ink.line

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(height: 1)
    }
}

struct StatusDot: View {
    var color: Color = Ink.muted
    var size: CGFloat = 7

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
    }
}

struct PulseDot: View {
    var color: Color = Ink.accent
    @State private var animate = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.35))
                .frame(width: 16, height: 16)
                .scaleEffect(animate ? 1.5 : 0.4)
                .opacity(animate ? 0 : 1)
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
        }
        .frame(width: 16, height: 16)
        .onAppear {
            withAnimation(.easeOut(duration: 1.3).repeatForever(autoreverses: false)) {
                animate = true
            }
        }
    }
}

struct Chip: View {
    let text: String
    var tint: Color = Ink.body
    var border: Color = Ink.line

    var body: some View {
        Text(text.uppercased())
            .font(Mono.font(9, weight: .medium))
            .tracking(1.2)
            .foregroundColor(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .overlay(Rectangle().stroke(border, lineWidth: 1))
    }
}

struct ElapsedText: View {
    let since: Date
    var color: Color = Ink.accent

    var body: some View {
        Text(since, style: .timer)
            .font(Mono.font(12, weight: .medium))
            .monospacedDigit()
            .foregroundColor(color)
    }
}

/// A paperclip made of dots, masked out of the SF Symbol shape.
struct DotPaperclip: View {
    var size: CGFloat = 22
    var color: Color = Ink.body

    var body: some View {
        Canvas { context, canvasSize in
            let spacing: CGFloat = 2.5
            let dot: CGFloat = 1.15
            var x = spacing / 2
            while x < canvasSize.width {
                var y = spacing / 2
                while y < canvasSize.height {
                    let rect = CGRect(x: x - dot / 2, y: y - dot / 2, width: dot, height: dot)
                    context.fill(Path(ellipseIn: rect), with: .color(color))
                    y += spacing
                }
                x += spacing
            }
        }
        .frame(width: size, height: size)
        .mask(
            Image(systemName: "paperclip")
                .font(.system(size: size, weight: .semibold))
        )
    }
}

// MARK: - Buttons

struct InkButtonStyle: ButtonStyle {
    var filled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Mono.font(12, weight: .medium))
            .foregroundColor(filled ? Ink.bg : Ink.heading)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(filled ? (configuration.isPressed ? Ink.strong : Ink.heading) : Ink.panel)
            .overlay(Rectangle().stroke(filled ? Color.clear : Ink.lineStrong, lineWidth: 1))
            .contentShape(Rectangle())
    }
}

struct SmallButtonStyle: ButtonStyle {
    var tint: Color = Ink.heading
    var border: Color = Ink.lineStrong

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Mono.font(10, weight: .medium))
            .foregroundColor(tint)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(configuration.isPressed ? Ink.raised : Color.clear)
            .overlay(Rectangle().stroke(border, lineWidth: 1))
            .contentShape(Rectangle())
    }
}

struct IconButton: View {
    let systemName: String
    var label: String = ""
    var tint: Color = Ink.body
    var size: CGFloat = 32
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(tint)
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .accessibilityLabel(label.isEmpty ? systemName : label)
    }
}

// MARK: - Inputs

struct InkField<Content: View>: View {
    let label: String
    let content: Content

    init(label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Eyebrow(text: label, color: Ink.muted)
            content
                .font(Mono.font(14))
                .foregroundColor(Ink.heading)
                .padding(.horizontal, 12)
                .frame(height: 46)
                .background(Ink.panel)
                .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
        }
    }
}

struct SectionLabel: View {
    let text: String

    var body: some View {
        Eyebrow(text: text, color: Ink.dim)
            .padding(.top, 22)
            .padding(.bottom, 10)
    }
}

struct LoadingBar: View {
    @State private var phase: CGFloat = -0.5

    var body: some View {
        GeometryReader { geo in
            Rectangle()
                .fill(Ink.accent)
                .frame(width: geo.size.width * 0.35, height: 1)
                .offset(x: geo.size.width * phase)
        }
        .frame(height: 1)
        .clipped()
        .onAppear {
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) {
                phase = 1.1
            }
        }
    }
}
