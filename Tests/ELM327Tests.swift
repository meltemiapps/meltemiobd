// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import MeltemiOBD

final class ELM327Tests: XCTestCase {
    func testInitSequenceOrder() {
        XCTAssertEqual(ELM327.initSequence, ["ATZ", "ATE0", "ATL0", "ATS0", "ATH0", "ATSP0"])
    }

    func testLinesDropPromptAndSearching() {
        XCTAssertEqual(ELM327.lines("SEARCHING...\r410C1AF8\r\r>"), ["410C1AF8"])
    }

    func testHexBytes() {
        XCTAssertEqual(ELM327.bytes(fromHex: "41 0C 1A F8"), [0x41, 0x0C, 0x1A, 0xF8])
        XCTAssertNil(ELM327.bytes(fromHex: "41C"))
        XCTAssertNil(ELM327.bytes(fromHex: "ZZ"))
    }

    func testDataBytesWithAndWithoutSpaces() throws {
        XCTAssertEqual(try ELM327.dataBytes("410C1AF8\r\r>", mode: 1, pid: 0x0C), [0x1A, 0xF8])
        XCTAssertEqual(try ELM327.dataBytes("41 0C 1A F8 \r\r>", mode: 1, pid: 0x0C), [0x1A, 0xF8])
    }

    func testEchoedCommandIsIgnored() throws {
        XCTAssertEqual(try ELM327.dataBytes("0105\r417B\r\r>".replacingOccurrences(of: "417B", with: "41057B"), mode: 1, pid: 0x05), [0x7B])
    }

    func testErrors() {
        XCTAssertThrowsError(try ELM327.dataBytes("NO DATA\r\r>", mode: 1, pid: 0x0C)) { XCTAssertEqual($0 as? ELM327.ReplyError, .noData) }
        XCTAssertThrowsError(try ELM327.dataBytes("SEARCHING...\rUNABLE TO CONNECT\r\r>", mode: 1)) { XCTAssertEqual($0 as? ELM327.ReplyError, .unableToConnect) }
        XCTAssertThrowsError(try ELM327.dataBytes("?\r\r>", mode: 1)) { XCTAssertEqual($0 as? ELM327.ReplyError, .unknownCommand) }
        XCTAssertThrowsError(try ELM327.dataBytes("CAN ERROR\r\r>", mode: 1)) { XCTAssertEqual($0 as? ELM327.ReplyError, .busError("CAN ERROR")) }
        XCTAssertThrowsError(try ELM327.dataBytes("4902\r\r>", mode: 1, pid: 0x0C))
    }

    func testVoltage() throws {
        XCTAssertEqual(try ELM327.voltage("12.6V\r\r>"), 12.6, accuracy: 0.001)
        XCTAssertEqual(try ELM327.voltage("14.2V>"), 14.2, accuracy: 0.001)
        XCTAssertThrowsError(try ELM327.voltage("ERR\r>"))
    }

    func testProtocolName() {
        XCTAssertEqual(ELM327.protocolName("AUTO, ISO 15765-4 (CAN 11/500)\r\r>"), "ISO 15765-4 (CAN 11/500)")
        XCTAssertEqual(ELM327.protocolName("ISO 9141-2\r>"), "ISO 9141-2")
    }

    func testOK() {
        XCTAssertTrue(ELM327.isOK("OK\r\r>"))
        XCTAssertTrue(ELM327.isOK("ATE0\rOK\r\r>"))
        XCTAssertFalse(ELM327.isOK("?\r>"))
    }

    func testMultiFrameJoin() {
        let raw = "00A\r0:4305010301\r1:3404200000\r\r>"
        XCTAssertEqual(ELM327.payloadFrames(raw), [[0x43, 0x05, 0x01, 0x03, 0x01, 0x34, 0x04, 0x20, 0x00, 0x00]])
    }
}
