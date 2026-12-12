import SwiftUI
import UIKit

enum MarkdownBlock: Equatable {
    case heading(Int, String)
    case paragraph(String)
    case code(String?, String)
    case list([MarkdownItem])
    case quote(String)
    case rule
}

struct MarkdownItem: Equatable {
    let marker: String
    let text: String
    let depth: Int
}

enum MarkdownParser {
    static func parse(_ source: String) -> [MarkdownBlock] {
        let normalized = source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var listItems: [MarkdownItem] = []
        var quoteLines: [String] = []
        var codeLines: [String] = []
        var codeLanguage: String?
        var inCode = false

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            blocks.append(.paragraph(paragraph.joined(separator: " ")))
            paragraph.removeAll()
        }

        func flushList() {
            guard !listItems.isEmpty else { return }
            blocks.append(.list(listItems))
            listItems.removeAll()
        }

        func flushQuote() {
            guard !quoteLines.isEmpty else { return }
            blocks.append(.quote(quoteLines.joined(separator: " ")))
            quoteLines.removeAll()
        }

        func flushAll() {
            flushParagraph()
            flushList()
            flushQuote()
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if inCode {
                if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                    blocks.append(.code(codeLanguage, codeLines.joined(separator: "\n")))
                    codeLines.removeAll()
                    codeLanguage = nil
                    inCode = false
                } else {
                    codeLines.append(line)
                }
                continue
            }

            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                flushAll()
                codeLanguage = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                if codeLanguage?.isEmpty == true { codeLanguage = nil }
                inCode = true
                continue
            }

            if trimmed.isEmpty {
                flushAll()
                continue
            }

            if let heading = heading(from: trimmed) {
                flushAll()
                blocks.append(.heading(heading.0, heading.1))
                continue
            }

            if isRule(trimmed) {
                flushAll()
                blocks.append(.rule)
                continue
            }

            if trimmed.hasPrefix(">") {
                flushParagraph()
                flushList()
                quoteLines.append(String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces))
                continue
            }

            if let item = listItem(from: line) {
                flushParagraph()
                flushQuote()
                listItems.append(item)
                continue
            }

            flushList()
            flushQuote()
            paragraph.append(trimmed)
        }

        if inCode {
            blocks.append(.code(codeLanguage, codeLines.joined(separator: "\n")))
        }
        flushAll()
        return blocks
    }

    private static func heading(from line: String) -> (Int, String)? {
        var level = 0
        for character in line {
            if character == "#" {
                level += 1
            } else {
                break
            }
        }
        guard (1...6).contains(level) else { return nil }
        let rest = line.dropFirst(level)
        guard rest.first == " " else { return nil }
        let text = rest.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (level, text)
    }

    private static func isRule(_ line: String) -> Bool {
        let characters = line.filter { $0 != " " }
        guard characters.count >= 3 else { return false }
        guard let first = characters.first, "-*_".contains(first) else { return false }
        return characters.allSatisfy { $0 == first }
    }

    private static func listItem(from line: String) -> MarkdownItem? {
        let leading = line.prefix { $0 == " " || $0 == "\t" }
        let rest = line.dropFirst(leading.count)
        guard !rest.isEmpty else { return nil }
        let depth = min(2, leading.count / 2)

        if let first = rest.first, "-*+".contains(first) {
            let after = rest.dropFirst()
            guard after.first == " " else { return nil }
            let text = after.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return nil }
            return MarkdownItem(marker: "•", text: text, depth: depth)
        }

        guard let separator = rest.firstIndex(where: { $0 == "." || $0 == ")" }) else { return nil }
        let number = rest[rest.startIndex..<separator]
        guard !number.isEmpty, number.allSatisfy({ $0.isNumber }) else { return nil }
        let after = rest[rest.index(after: separator)...]
        guard after.first == " " else { return nil }
        let text = after.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return MarkdownItem(marker: String(number) + ".", text: text, depth: depth)
    }
}

struct MarkdownView: View {
    let text: String
    private let blocks: [MarkdownBlock]

    init(text: String) {
        self.text = text
        self.blocks = MarkdownParser.parse(text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { item in
                blockView(item.element)
            }
        }
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            inline(text)
                .font(Mono.font(headingSize(level), weight: .medium))
                .foregroundColor(Ink.heading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)

        case .paragraph(let text):
            inline(text)
                .font(Sans.font(15))
                .foregroundColor(Ink.body)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

        case .code(let language, let code):
            codeBlock(language: language, code: code)

        case .list(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Text(item.element.marker)
                            .font(Mono.font(11))
                            .foregroundColor(Ink.dim)
                            .frame(minWidth: 16, alignment: .trailing)
                        inline(item.element.text)
                            .font(Sans.font(15))
                            .foregroundColor(Ink.body)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, CGFloat(item.element.depth) * 14)
                }
            }
            .padding(.leading, 2)

        case .quote(let text):
            HStack(alignment: .top, spacing: 10) {
                Rectangle()
                    .fill(Ink.lineStrong)
                    .frame(width: 2)
                inline(text)
                    .font(Sans.font(14))
                    .foregroundColor(Ink.muted)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

        case .rule:
            Hairline()
                .padding(.vertical, 2)
        }
    }

    private func inline(_ text: String) -> Text {
        var attributed = (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(text)

        let codeRanges = attributed.runs.compactMap { run -> Range<AttributedString.Index>? in
            guard run.inlinePresentationIntent?.contains(.code) == true else { return nil }
            return run.range
        }
        for range in codeRanges {
            attributed[range].font = Mono.font(12)
            attributed[range].foregroundColor = Ink.accent
        }

        let linkRanges = attributed.runs.compactMap { run -> Range<AttributedString.Index>? in
            run.link == nil ? nil : run.range
        }
        for range in linkRanges {
            attributed[range].foregroundColor = Ink.accent
        }

        return Text(attributed)
    }

    private func codeBlock(language: String?, code: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Eyebrow(text: language?.isEmpty == false ? language! : "Code", color: Ink.dim, size: 9)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                } label: {
                    Text("COPY")
                        .font(Mono.font(9, weight: .medium))
                        .tracking(0.8)
                        .foregroundColor(Ink.muted)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Ink.raised)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(Mono.font(11))
                    .foregroundColor(Ink.strong)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(10)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.panel)
        .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
    }

    private func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: return 20
        case 2: return 18
        case 3: return 16
        default: return 14
        }
    }
}
