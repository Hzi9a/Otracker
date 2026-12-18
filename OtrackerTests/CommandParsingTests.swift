import XCTest
@testable import Otracker

final class CommandParsingTests: XCTestCase {
    private let commands = [
        CommandInfo(name: "review", description: "Review changes"),
        CommandInfo(name: "team/audit", description: nil),
    ]

    func testParsesKnownCommandAndArguments() {
        XCTAssertEqual(
            parseSlashCommand("/review src/auth.ts", commands: commands),
            SlashCommand(name: "review", arguments: "src/auth.ts")
        )
        XCTAssertEqual(
            parseSlashCommand("  /team/audit\n", commands: commands),
            SlashCommand(name: "team/audit", arguments: "")
        )
    }

    func testIgnoresUnknownOrPlainText() {
        XCTAssertNil(parseSlashCommand("review src/auth.ts", commands: commands))
        XCTAssertNil(parseSlashCommand("/unknown arg", commands: commands))
        XCTAssertNil(parseSlashCommand("/reviewish", commands: commands))
    }

    func testOnlyPrimaryVisibleAgentsAreSelectable() {
        let primary = AgentInfo(id: "build", name: "Build", description: nil, mode: "primary", hidden: false)
        let all = AgentInfo(id: "any", name: "Any", description: nil, mode: "all", hidden: false)
        let subagent = AgentInfo(id: "explore", name: "Explore", description: nil, mode: "subagent", hidden: false)
        let hidden = AgentInfo(id: "title", name: "Title", description: nil, mode: "primary", hidden: true)
        XCTAssertTrue(primary.isSelectable)
        XCTAssertTrue(all.isSelectable)
        XCTAssertFalse(subagent.isSelectable)
        XCTAssertFalse(hidden.isSelectable)
    }
}
