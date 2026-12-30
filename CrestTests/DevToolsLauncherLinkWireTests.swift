import XCTest

@testable import Crest

/// The lines Sliccy Browser and Sliccy, its launcher, send each other over the
/// DevTools link. Sliccy decodes them with types of its own in another
/// repository, which checks the same spelling, so a change here breaks the link.
final class DevToolsLauncherLinkWireTests: XCTestCase {
    func testReportsAreSpelledAsSliccyReadsThem() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        func line(_ report: DevToolsLauncherReport) throws -> String {
            String(decoding: try encoder.encode(report), as: UTF8.self)
        }

        XCTAssertEqual(
            try line(.hello(version: 1, product: "Crest (WebKit)", userAgent: "Crest", protocolVersion: "1.3")),
            #"{"hello":{"product":"Crest (WebKit)","protocolVersion":"1.3","userAgent":"Crest","version":1}}"#)
        XCTAssertEqual(
            try line(.message(channel: 7, text: #"{"id":1}"#)), #"{"message":{"channel":7,"text":"{\"id\":1}"}}"#)
        XCTAssertEqual(try line(.closed(channel: 7)), #"{"closed":{"channel":7}}"#)
    }

    func testCommandsAreReadAsSliccySpellsThem() throws {
        func command(_ line: String) throws -> DevToolsLauncherCommand {
            try JSONDecoder().decode(DevToolsLauncherCommand.self, from: Data(line.utf8))
        }

        guard case .open(let opened) = try command(#"{"open":{"channel":7}}"#) else { return XCTFail("open") }
        XCTAssertEqual(opened, 7)
        guard case .message(let channel, let text) = try command(#"{"message":{"channel":7,"text":"{}"}}"#) else {
            return XCTFail("message")
        }
        XCTAssertEqual(channel, 7)
        XCTAssertEqual(text, "{}")
        guard case .close(let closed) = try command(#"{"close":{"channel":7}}"#) else { return XCTFail("close") }
        XCTAssertEqual(closed, 7)
    }
}
