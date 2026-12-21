// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import MeltemiOBD

final class ReminderTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/London")!
        return c
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func testStatus() {
        let now = date(2026, 12, 21)
        XCTAssertEqual(MaintenanceReminder(kind: .mot, dueDate: date(2026, 12, 18)).status(now: now, calendar: calendar), .overdue(days: 3))
        XCTAssertEqual(MaintenanceReminder(kind: .mot, dueDate: date(2026, 12, 21)).status(now: now, calendar: calendar), .dueSoon(days: 0))
        XCTAssertEqual(MaintenanceReminder(kind: .mot, dueDate: date(2027, 1, 10)).status(now: now, calendar: calendar), .dueSoon(days: 20))
        XCTAssertEqual(MaintenanceReminder(kind: .mot, dueDate: date(2027, 6, 1)).status(now: now, calendar: calendar).health, .good)
    }

    func testMarkDoneAdvancesByInterval() {
        let r = MaintenanceReminder(kind: .oilChange, dueDate: date(2026, 12, 1))
        XCTAssertEqual(r.intervalMonths, 12)
        let done = r.markedDone(on: date(2026, 12, 21), calendar: calendar)
        XCTAssertEqual(calendar.dateComponents([.year, .month, .day], from: done.dueDate), DateComponents(year: 2027, month: 12, day: 21))
        XCTAssertNotNil(done.lastDone)
        XCTAssertEqual(done.id, r.id)
    }

    func testAlarmDateIsLeadDaysBeforeAtNine() {
        var r = MaintenanceReminder(kind: .mot, dueDate: date(2027, 3, 15))
        r.leadDays = 7
        let parts = calendar.dateComponents([.month, .day, .hour], from: r.alarmDate(calendar: calendar))
        XCTAssertEqual(parts, DateComponents(month: 3, day: 8, hour: 9))
    }

    func testDefaults() {
        XCTAssertEqual(MaintenanceReminder.Kind.brakeFluid.defaultIntervalMonths, 24)
        XCTAssertEqual(MaintenanceReminder.starterSet().count, 7)
        XCTAssertEqual(Set(MaintenanceReminder.starterSet().map(\.kind)).count, 7)
    }

    @MainActor
    func testStorePersistsAndSchedules() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "reminders-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let scheduler = SpyScheduler()
        let store = ReminderStore(fileURL: url, scheduler: scheduler, seedIfEmpty: false)
        XCTAssertTrue(store.reminders.isEmpty)
        var r = MaintenanceReminder(kind: .service, dueDate: Date().addingTimeInterval(86400 * 40))
        r.alarmEnabled = true
        store.upsert(r)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(scheduler.lastSync?.map(\.id), [r.id])

        let reloaded = ReminderStore(fileURL: url, scheduler: nil, seedIfEmpty: false)
        XCTAssertEqual(reloaded.reminders, [r])
        reloaded.delete(r)
        XCTAssertTrue(ReminderStore(fileURL: url, scheduler: nil, seedIfEmpty: false).reminders.isEmpty)
    }
}

@MainActor
final class SpyScheduler: ReminderScheduling {
    var lastSync: [MaintenanceReminder]?
    func sync(_ reminders: [MaintenanceReminder]) async { lastSync = reminders }
}
