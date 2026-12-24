// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import MeltemiOBD

final class DTCTests: XCTestCase {
    func testDecodeSystems() {
        XCTAssertEqual(DTCDecoder.decode(0x03, 0x01), "P0301")
        XCTAssertEqual(DTCDecoder.decode(0x04, 0x20), "P0420")
        XCTAssertEqual(DTCDecoder.decode(0x41, 0x23), "C0123")
        XCTAssertEqual(DTCDecoder.decode(0x80, 0x01), "B0001")
        XCTAssertEqual(DTCDecoder.decode(0xC1, 0x00), "U0100")
        XCTAssertEqual(DTCDecoder.decode(0x24, 0x2F), "P242F")
        XCTAssertNil(DTCDecoder.decode(0, 0))
    }

    func testEncodeRoundTrip() {
        for code in ["P0301", "P0420", "C0035", "B0001", "U0121", "P242F", "P1234"] {
            let bytes = DTCDecoder.encode(code)!
            XCTAssertEqual(DTCDecoder.decode(bytes.0, bytes.1), code)
        }
        XCTAssertNil(DTCDecoder.encode("X0000"))
    }

    func testCANModeThreeWithCount() throws {
        XCTAssertEqual(try ELM327.troubleCodes("430203010420\r\r>", mode: 3), ["P0301", "P0420"])
    }

    func testLegacyPaddedLines() throws {
        let raw = "43030104200000\r43017100000000\r\r>"
        XCTAssertEqual(try ELM327.troubleCodes(raw, mode: 3), ["P0301", "P0420", "P0171"])
    }

    func testMultiFrameCodes() throws {
        let raw = "00A\r0:4304030104\r1:20017101000000\r\r>"
        XCTAssertEqual(try ELM327.troubleCodes(raw, mode: 3), ["P0301", "P0420", "P0171", "P0100"])
    }

    func testPendingAndNone() throws {
        XCTAssertEqual(try ELM327.troubleCodes("47010171>", mode: 7), ["P0171"])
        XCTAssertEqual(try ELM327.troubleCodes("4300>", mode: 3), [])
        XCTAssertEqual(try ELM327.troubleCodes("NO DATA\r>", mode: 3), [])
    }

    func testLibrary() {
        XCTAssertEqual(DTCLibrary.info(for: "P0301").severity, .high)
        XCTAssertTrue(DTCLibrary.info(for: "P0420").title.contains("Catalytic"))
        XCTAssertTrue(DTCLibrary.info(for: "P0399").title.contains("ignition"))
        XCTAssertTrue(DTCLibrary.info(for: "P1399").title.hasPrefix("Manufacturer-specific"))
        XCTAssertTrue(DTCLibrary.systemName(for: "U0001").contains("Network"))
    }

    @MainActor
    func testDemoSessionReadsAndClears() async {
        let obd = OBDManager()
        obd.pollInterval = .seconds(60)
        await obd.startDemo()
        XCTAssertTrue(obd.state.isConnected)
        XCTAssertEqual(obd.protocolName, "ISO 15765-4 (CAN 11/500)")
        XCTAssertEqual(obd.activeCodes.map(\.code), ["P0301", "P0420", "P2563"])
        XCTAssertEqual(obd.pendingCodes.map(\.code), ["P0171"])
        await obd.pollOnce()
        XCTAssertNotNil(obd.live.rpm)
        XCTAssertNotNil(obd.live.batteryVolts)
        let cleared = await obd.clearCodes()
        XCTAssertEqual(cleared, .cleared)
        XCTAssertTrue(obd.console.contains { $0.text == "14FFFFFF" && $0.direction == .sent })
        XCTAssertTrue(obd.activeCodes.isEmpty)
        XCTAssertTrue(obd.pendingCodes.isEmpty)
        XCTAssertTrue(obd.console.contains { $0.text == "04" && $0.direction == .sent })
        obd.disconnect()
    }

    @MainActor
    func testDemoThrottleRaisesRPM() {
        let car = DemoELM327()
        car.tick(5)
        let idle = (try? PID.rpm.parse(car.respond(to: "010C"))) ?? 0
        car.throttle = 80
        for _ in 0..<20 { car.tick(0.5) }
        let revving = (try? PID.rpm.parse(car.respond(to: "010C"))) ?? 0
        XCTAssertGreaterThan(revving, idle + 2000)
    }
}
