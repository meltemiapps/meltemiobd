// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// The JSON diagnostic report. It is made on the device and only leaves it if the user shares it.

import Foundation

extension JSONEncoder {
    static var report: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    static var report: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

struct DiagnosticReport: Codable, Equatable, Sendable {
    struct Code: Codable, Equatable, Sendable {
        let code: String
        let status: DTCStatus
        let description: String
        let severity: Severity
    }

    struct Reminder: Codable, Equatable, Sendable {
        let title: String
        let dueDate: Date
        let alarm: Bool
    }

    var app = "MeltemiOBD"
    var appVersion: String
    var generatedAt: Date
    var source: String
    var protocolName: String?
    var adapterVersion: String?
    var units: String
    var live: LiveData
    var activeCodes: [Code]
    var pendingCodes: [Code]
    var reminders: [Reminder]
    var privacy = "Generated on this device by MeltemiOBD. The app collects no data and makes no network connections."
    var license = "GPL-3.0-or-later"

    static func make(
        source: String, protocolName: String?, adapterVersion: String?, metric: Bool, live: LiveData,
        active: [DTC], pending: [DTC], reminders: [MaintenanceReminder], now: Date = Date(),
        version: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    ) -> DiagnosticReport {
        func code(_ dtc: DTC) -> Code { Code(code: dtc.code, status: dtc.status, description: dtc.info.title, severity: dtc.info.severity) }
        return DiagnosticReport(
            appVersion: version, generatedAt: now, source: source, protocolName: protocolName, adapterVersion: adapterVersion,
            units: metric ? "metric" : "imperial", live: live,
            activeCodes: active.map(code), pendingCodes: pending.map(code),
            reminders: reminders.map { Reminder(title: $0.title, dueDate: $0.dueDate, alarm: $0.alarmEnabled) }
        )
    }

    func jsonData() throws -> Data { try JSONEncoder.report.encode(self) }

    /// Writes the report to a temporary file for the share sheet.
    func writeTemporaryFile() throws -> URL {
        let stamp = generatedAt.formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appending(path: "MeltemiOBD-report-\(stamp).json")
        try jsonData().write(to: url, options: .atomic)
        return url
    }
}
