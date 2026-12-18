import XCTest
@testable import Otracker

@MainActor
final class FormDraftTests: XCTestCase {
    private func form() throws -> FormInfo {
        let json = """
        {
          "id": "frm_1",
          "sessionID": "ses_1",
          "title": "Need details",
          "fields": [
            {"key": "name", "title": "Your name", "type": "string", "required": true},
            {"key": "count", "title": "Count", "type": "integer"},
            {"key": "notify", "title": "Notify", "type": "boolean", "default": true},
            {"key": "color", "title": "Color", "type": "string",
             "options": [{"value": "red", "label": "Red"}, {"value": "blue", "label": "Blue"}]}
          ]
        }
        """
        return try JSONDecoder().decode(FormInfo.self, from: Data(json.utf8))
    }

    func testBuildsAnswer() throws {
        let form = try form()
        let draft = FormDraft(form: form)
        draft.text["name"] = "Test"
        draft.text["count"] = "2"
        draft.bools["notify"] = true
        draft.single["color"] = "blue"

        let result = draft.buildAnswer(for: form)
        XCTAssertNil(result.error)
        let answer = result.answer
        XCTAssertEqual(answer?["name"] as? String, "Test")
        XCTAssertEqual(answer?["count"] as? Int, 2)
        XCTAssertEqual(answer?["notify"] as? Bool, true)
        XCTAssertEqual(answer?["color"] as? String, "blue")
    }

    func testMissingRequiredFieldFails() throws {
        let form = try form()
        let draft = FormDraft(form: form)
        draft.text["name"] = ""

        let result = draft.buildAnswer(for: form)
        XCTAssertNil(result.answer)
        XCTAssertNotNil(result.error)
    }

    func testInvalidNumberFails() throws {
        let form = try form()
        let draft = FormDraft(form: form)
        draft.text["name"] = "Test"
        draft.text["count"] = "two"

        let result = draft.buildAnswer(for: form)
        XCTAssertNil(result.answer)
        XCTAssertNotNil(result.error)
    }

    func testQuestionToolForm() throws {
        let json = """
        {
          "id": "frm_q",
          "sessionID": "ses_1",
          "title": "Questions",
          "metadata": {"kind": "question"},
          "fields": [
            {"key": "q0", "title": "Color", "description": "Pick a color", "type": "string",
             "options": [
               {"value": "Red", "label": "Red", "description": "Red"},
               {"value": "Blue", "label": "Blue", "description": "Blue"}
             ], "custom": true}
          ]
        }
        """
        let form = try JSONDecoder().decode(FormInfo.self, from: Data(json.utf8))

        let picked = FormDraft(form: form)
        picked.single["q0"] = "Blue"
        XCTAssertEqual(picked.buildAnswer(for: form).answer?["q0"] as? String, "Blue")

        let typed = FormDraft(form: form)
        typed.text["q0"] = "Green"
        XCTAssertEqual(typed.buildAnswer(for: form).answer?["q0"] as? String, "Green")
    }
}
