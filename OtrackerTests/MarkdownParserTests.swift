import XCTest
@testable import Otracker

final class MarkdownParserTests: XCTestCase {
    func testHeadingsCodeListsAndRules() {
        let source = """
        # Title

        Some **bold** text with `code`.

        - one
        - two

        ```swift
        let x = 1
        ```

        > a note

        ---
        """

        let blocks = MarkdownParser.parse(source)
        XCTAssertEqual(blocks.first, .heading(1, "Title"))
        XCTAssertTrue(blocks.contains(.paragraph("Some **bold** text with `code`.")))
        XCTAssertTrue(blocks.contains(.list([
            MarkdownItem(marker: "•", text: "one", depth: 0),
            MarkdownItem(marker: "•", text: "two", depth: 0),
        ])))
        XCTAssertTrue(blocks.contains(.code("swift", "let x = 1")))
        XCTAssertTrue(blocks.contains(.quote("a note")))
        XCTAssertTrue(blocks.contains(.rule))
    }

    func testUnclosedFenceAndOrderedList() {
        let blocks = MarkdownParser.parse("""
        1. first
        2. second

        ```
        no close
        """)
        XCTAssertTrue(blocks.contains(.list([
            MarkdownItem(marker: "1.", text: "first", depth: 0),
            MarkdownItem(marker: "2.", text: "second", depth: 0),
        ])))
        XCTAssertTrue(blocks.contains(.code(nil, "no close")))
    }

    func testServerAddressNormalization() {
        XCTAssertEqual(
            APIClient.normalize("example.com:4096")?.absoluteString,
            "http://example.com:4096"
        )
        XCTAssertEqual(
            APIClient.normalize("http://example.com:4096/")?.absoluteString,
            "http://example.com:4096"
        )
        XCTAssertNil(APIClient.normalize("ftp://example.com"))
        XCTAssertNil(APIClient.normalize(""))
    }

    func testElapsedFormatting() {
        let base = Date(timeIntervalSince1970: 1000)
        XCTAssertEqual(elapsedText(since: base, now: base), "00:00")
        XCTAssertEqual(elapsedText(since: base, now: base.addingTimeInterval(65)), "01:05")
        XCTAssertEqual(elapsedText(since: base, now: base.addingTimeInterval(3661)), "1:01:01")
    }

    func testBusyComparison() {
        let busy = SessionInfo(
            id: "busy",
            title: nil,
            time: SessionTime(created: 1, updated: 2, busy: 200, idle: 100),
            location: nil,
            agent: nil,
            model: nil,
            outcome: nil
        )
        let idle = SessionInfo(
            id: "idle",
            title: nil,
            time: SessionTime(created: 1, updated: 2, busy: 100, idle: 200),
            location: nil,
            agent: nil,
            model: nil,
            outcome: nil
        )
        XCTAssertTrue(busy.isBusy)
        XCTAssertFalse(idle.isBusy)
    }
}
