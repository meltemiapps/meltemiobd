// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import MeltemiOBD

final class ExportTests: XCTestCase {
    private func sample() -> DiagnosticReport {
        DiagnosticReport.make(
            source: "Demo", protocolName: "ISO 15765-4 (CAN 11/500)", adapterVersion: "ELM327 v1.5", metric: true,
            live: LiveData(rpm: 812, speedKmh: 0, coolantC: 88, throttlePercent: 12, engineLoadPercent: 20, intakeAirC: 24, batteryVolts: 14.1),
            active: [DTC(code: "P0301", status: .active)], pending: [DTC(code: "P0171", status: .pending)],
            reminders: [MaintenanceReminder(kind: .mot, dueDate: Date(timeIntervalSince1970: 1_800_000_000))],
            now: Date(timeIntervalSince1970: 1_798_000_000), version: "1.0.0"
        )
    }

    func testRoundTrip() throws {
        let report = sample()
        let decoded = try JSONDecoder.report.decode(DiagnosticReport.self, from: report.jsonData())
        XCTAssertEqual(decoded, report)
    }

    func testJSONShape() throws {
        let object = try JSONSerialization.jsonObject(with: sample().jsonData()) as? [String: Any]
        XCTAssertEqual(object?["app"] as? String, "MeltemiOBD")
        XCTAssertEqual(object?["license"] as? String, "GPL-3.0-or-later")
        XCTAssertEqual(object?["units"] as? String, "metric")
        let active = object?["activeCodes"] as? [[String: Any]]
        XCTAssertEqual(active?.first?["code"] as? String, "P0301")
        XCTAssertEqual(active?.first?["severity"] as? String, "high")
        XCTAssertEqual((object?["live"] as? [String: Any])?["rpm"] as? Double, 812)
        XCTAssertTrue((object?["generatedAt"] as? String)?.hasSuffix("Z") ?? false)
    }

    func testWritesFile() throws {
        let url = try sample().writeTemporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(url.pathExtension, "json")
        XCTAssertTrue(url.lastPathComponent.hasPrefix("MeltemiOBD-report-"))
        XCTAssertGreaterThan(try Data(contentsOf: url).count, 100)
    }

    func testWatchSnapshotRoundTripAndHealth() {
        let snap = WatchSnapshot(source: "Demo", isConnected: true, rpm: 900, coolantC: 112, batteryVolts: 12.1, activeDTCs: 2, usesMetric: false, updated: Date())
        XCTAssertEqual(WatchSnapshot.decode(snap.encoded()), snap)
        XCTAssertEqual(snap.coolantHealth, .critical)
        XCTAssertEqual(snap.batteryHealth, .caution)
        XCTAssertEqual(snap.coolantText, "234°F")
    }

    func testPrivacyManifestDeclaresNoCollection() throws {
        let url = try XCTUnwrap(Bundle(for: MeltemiOBD.OBDManager.self).url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any]
        XCTAssertEqual(plist?["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((plist?["NSPrivacyCollectedDataTypes"] as? [Any])?.count, 0)
    }
}
