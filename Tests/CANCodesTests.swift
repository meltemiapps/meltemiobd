// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import MeltemiOBD

/// Fault reading with headers on: several control units, multi-frame answers, the warning light and UDS.
final class CANCodesTests: XCTestCase {
    func testTwoUnitsAnswerAtOnce() {
        // Engine with two codes and transmission with none, as a real CAN car answers mode 03.
        let raw = "7E80643020301042000\r7E90243000000000000\r\r>"
        let messages = ELM327.canMessages(raw)
        XCTAssertEqual(messages.map(\.ecu), ["7E8", "7E9"])
        XCTAssertEqual(ELM327.troubleCodes(payload: messages[0].payload, mode: 0x03), ["P0301", "P0420"])
        XCTAssertEqual(ELM327.troubleCodes(payload: messages[1].payload, mode: 0x03), [])
    }

    func testMultiFrameFromOneUnitWhileAnotherAnswers() {
        // Four codes from the engine need a first frame and a consecutive frame; the transmission
        // answers in between. Headers off would have mixed these up.
        let raw = "7E8100A430403010420\r7E90243000000000000\r7E82101710172000000\r>"
        let messages = ELM327.canMessages(raw)
        let engine = messages.first { $0.ecu == "7E8" }!
        XCTAssertEqual(ELM327.troubleCodes(payload: engine.payload, mode: 0x03), ["P0301", "P0420", "P0171", "P0172"])
    }

    func test29BitHeaders() {
        let raw = "18DAF1100443010171000000\r>"
        let messages = ELM327.canMessages(raw)
        XCTAssertEqual(messages.first?.ecu, "18DAF110")
        XCTAssertEqual(ELM327.troubleCodes(payload: messages[0].payload, mode: 0x03), ["P0171"])
        XCTAssertEqual(ELM327.requestHeader(forResponse: "18DAF110"), "18DA10F1")
        XCTAssertEqual(ELM327.requestHeader(forResponse: "7E9"), "7E1")
        XCTAssertNil(ELM327.requestHeader(forResponse: "7E0"))
    }

    func testWarningLightAndCount() {
        let on = ELM327.monitorStatus(payload: [0x41, 0x01, 0x83, 0x07, 0x65, 0x00])
        XCTAssertEqual(on?.milOn, true)
        XCTAssertEqual(on?.count, 3)
        XCTAssertEqual(ELM327.monitorStatus(payload: [0x41, 0x01, 0x00, 0x07, 0x65, 0x00])?.milOn, false)
    }

    func testUDSCodesAndRefusal() {
        // Confirmed P0301, a passed old record that is ignored, and a pending P0171.
        let payload: [UInt8] = [0x59, 0x02, 0xFF, 0x03, 0x01, 0x00, 0x09, 0x04, 0x20, 0x00, 0x00, 0x01, 0x71, 0x00, 0x04]
        let codes = ELM327.udsCodes(payload: payload)
        XCTAssertEqual(codes?.map(\.code), ["P0301", "P0171"])
        XCTAssertEqual(codes?.first?.isConfirmed, true)
        XCTAssertEqual(codes?.last?.isPending, true)
        XCTAssertNil(ELM327.udsCodes(payload: [0x7F, 0x19, 0x11]))
    }

    func testJunkLinesAreSkipped() {
        XCTAssertTrue(ELM327.canMessages("NO DATA\r>").isEmpty)
        XCTAssertTrue(ELM327.canMessages("SEARCHING...\rUNABLE TO CONNECT\r>").isEmpty)
    }

    @MainActor
    func testDemoScanReportsCoverageAndExtendedCode() async {
        let obd = OBDManager()
        obd.pollInterval = .seconds(60)
        await obd.startDemo()
        let scan = obd.codeScan
        XCTAssertNotNil(scan)
        XCTAssertEqual(scan?.problems, [])
        XCTAssertEqual(scan?.milOn, true)
        XCTAssertEqual(scan?.reportedCount, 2)
        XCTAssertEqual(scan?.modules, ["Engine (7E8)"])
        XCTAssertEqual(scan?.extendedModules, ["Engine (7E8)"])
        let extended = obd.activeCodes.filter(\.extended).map(\.code)
        XCTAssertEqual(extended, ["P2563"])
        // Headers are back off, so live data still parses.
        await obd.pollOnce()
        XCTAssertNotNil(obd.live.rpm)
        XCTAssertNil(obd.lastError)
        obd.disconnect()
    }

    @MainActor
    func testCleanCarReportsCompleteCheck() async {
        let obd = OBDManager()
        obd.pollInterval = .seconds(60)
        obd.demoDevice.activeCodes = []
        obd.demoDevice.pendingCodes = []
        obd.demoDevice.extendedCodes = []
        await obd.startDemo()
        XCTAssertEqual(obd.codeScan?.isComplete, true)
        XCTAssertEqual(obd.codeScan?.milOn, false)
        XCTAssertTrue(obd.activeCodes.isEmpty)
        obd.disconnect()
        XCTAssertNil(obd.codeScan)
    }

    @MainActor
    func testGenericClearLeavesUnitMemoryAndIsReported() async throws {
        let obd = OBDManager()
        obd.pollInterval = .seconds(60)
        await obd.startDemo()
        _ = try await obd.command("04")
        await obd.readCodes()
        XCTAssertEqual(obd.activeCodes.map(\.code), ["P2563"])
        XCTAssertTrue(obd.activeCodes[0].extended)
        let result = OBDManager.ClearResult.partlyCleared(remaining: ["P2563"], notes: [])
        XCTAssertTrue(result.message.contains("P2563"))
        XCTAssertFalse(result.isSuccess)
        obd.disconnect()
    }

    func testRefusalReasons() {
        XCTAssertTrue(OBDManager.refusalReason("7F0422").contains("engine is running"))
        XCTAssertTrue(OBDManager.refusalReason("7F1433").contains("security"))
    }

    func testLibraryKnowsCarCodes() {
        XCTAssertEqual(DTCLibrary.info(for: "P252F").title, "Engine oil level too high")
        XCTAssertEqual(DTCLibrary.info(for: "P2783").title, "Torque converter temperature too high")
    }
}
