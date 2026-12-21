// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import MeltemiOBD

final class PIDTests: XCTestCase {
    func testRPM() throws {
        XCTAssertEqual(try PID.rpm.parse("410C1AF8\r\r>"), 1726, accuracy: 0.01)   // (0x1A*256+0xF8)/4
        XCTAssertEqual(PID.rpm.value(from: [0x0C, 0x80]), 800)
    }

    func testSpeed() throws {
        XCTAssertEqual(try PID.speed.parse("410D3C>"), 60)
    }

    func testCoolantAndIntake() throws {
        XCTAssertEqual(try PID.coolantTemp.parse("41057B>"), 83)   // 123 − 40
        XCTAssertEqual(try PID.intakeAirTemp.parse("410F28>"), 0)
        XCTAssertEqual(PID.coolantTemp.value(from: [0x00]), -40)
    }

    func testPercentages() throws {
        XCTAssertEqual(try PID.throttle.parse("4111FF>"), 100, accuracy: 0.001)
        XCTAssertEqual(try PID.engineLoad.parse("410480>"), 50.196, accuracy: 0.01)
    }

    func testShortReplyIsRejected() {
        XCTAssertNil(PID.rpm.value(from: [0x1A]))
        XCTAssertThrowsError(try PID.rpm.parse("410C1A>"))
    }

    func testCommands() {
        XCTAssertEqual(PID.allCases.map(\.command), ["0104", "0105", "010C", "010D", "010F", "0111"])
    }

    func testUnits() {
        XCTAssertEqual(Units.speed(100, metric: false), "62")
        XCTAssertEqual(Units.temperature(90, metric: false), "194")
        XCTAssertEqual(Units.temperature(nil, metric: true), "--")
    }
}
