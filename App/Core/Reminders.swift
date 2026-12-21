// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// Maintenance reminders with local alarms. Stored as a JSON file on this device; no cloud sync.

import Foundation
import Observation
import UserNotifications

struct MaintenanceReminder: Codable, Identifiable, Hashable, Sendable {
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case mot, service, oilChange, brakeFluid, coolant, tyreRotation, batteryCheck, custom

        var id: String { rawValue }

        var title: String {
            switch self {
            case .mot: "MOT / inspection"
            case .service: "Service"
            case .oilChange: "Oil change"
            case .brakeFluid: "Brake fluid"
            case .coolant: "Coolant"
            case .tyreRotation: "Tyre rotation"
            case .batteryCheck: "Battery check"
            case .custom: "Other"
            }
        }

        var symbol: String {
            switch self {
            case .mot: "checkmark.seal"
            case .service: "wrench.and.screwdriver"
            case .oilChange: "drop"
            case .brakeFluid: "exclamationmark.brakesignal"
            case .coolant: "thermometer.medium"
            case .tyreRotation: "arrow.triangle.2.circlepath"
            case .batteryCheck: "minus.plus.batteryblock"
            case .custom: "bell"
            }
        }

        /// Typical interval. Always follow your car's service schedule where it differs.
        var defaultIntervalMonths: Int {
            switch self {
            case .mot, .service, .oilChange: 12
            case .brakeFluid: 24
            case .coolant: 48
            case .tyreRotation, .batteryCheck: 6
            case .custom: 12
            }
        }
    }

    enum Status: Equatable, Sendable {
        case overdue(days: Int), dueSoon(days: Int), ok(days: Int)

        var health: Health {
            switch self {
            case .overdue: .critical
            case .dueSoon: .caution
            case .ok: .good
            }
        }

        var text: String {
            switch self {
            case .overdue(let d): d == 1 ? "1 day overdue" : "\(d) days overdue"
            case .dueSoon(let d): d == 0 ? "Due today" : (d == 1 ? "Due tomorrow" : "Due in \(d) days")
            case .ok(let d): "In \(d) days"
            }
        }
    }

    var id = UUID()
    var kind: Kind
    var title: String
    var dueDate: Date
    var intervalMonths: Int
    var alarmEnabled = false
    var leadDays = 7
    var notes = ""
    var lastDone: Date?

    init(kind: Kind, title: String? = nil, dueDate: Date, intervalMonths: Int? = nil, alarmEnabled: Bool = false, leadDays: Int = 7, notes: String = "") {
        self.kind = kind
        self.title = title ?? kind.title
        self.dueDate = dueDate
        self.intervalMonths = intervalMonths ?? kind.defaultIntervalMonths
        self.alarmEnabled = alarmEnabled
        self.leadDays = leadDays
        self.notes = notes
    }

    static let dueSoonDays = 30

    func daysUntilDue(now: Date = Date(), calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: dueDate)).day ?? 0
    }

    func status(now: Date = Date(), calendar: Calendar = .current) -> Status {
        let days = daysUntilDue(now: now, calendar: calendar)
        if days < 0 { return .overdue(days: -days) }
        if days <= Self.dueSoonDays { return .dueSoon(days: days) }
        return .ok(days: days)
    }

    /// Records the job as done and moves the due date on by the interval.
    func markedDone(on date: Date = Date(), calendar: Calendar = .current) -> MaintenanceReminder {
        var copy = self
        copy.lastDone = date
        copy.dueDate = calendar.date(byAdding: .month, value: intervalMonths, to: calendar.startOfDay(for: date)) ?? dueDate
        return copy
    }

    /// When the alarm fires: `leadDays` before the due date, at 9:00.
    func alarmDate(calendar: Calendar = .current) -> Date {
        let day = calendar.date(byAdding: .day, value: -leadDays, to: calendar.startOfDay(for: dueDate)) ?? dueDate
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
    }

    var notificationID: String { "reminder-\(id.uuidString)" }

    static func starterSet(now: Date = Date(), calendar: Calendar = .current) -> [MaintenanceReminder] {
        func inMonths(_ months: Int) -> Date { calendar.date(byAdding: .month, value: months, to: calendar.startOfDay(for: now)) ?? now }
        return [
            MaintenanceReminder(kind: .mot, dueDate: inMonths(5)),
            MaintenanceReminder(kind: .service, dueDate: inMonths(3)),
            MaintenanceReminder(kind: .oilChange, dueDate: inMonths(3)),
            MaintenanceReminder(kind: .brakeFluid, dueDate: inMonths(14)),
            MaintenanceReminder(kind: .coolant, dueDate: inMonths(20)),
            MaintenanceReminder(kind: .tyreRotation, dueDate: inMonths(1)),
            MaintenanceReminder(kind: .batteryCheck, dueDate: inMonths(2)),
        ]
    }
}

/// Schedules local alarms. A protocol so tests can check what would be scheduled without touching the system.
@MainActor
protocol ReminderScheduling: AnyObject {
    func sync(_ reminders: [MaintenanceReminder]) async
}

@MainActor
final class LocalNotificationScheduler: ReminderScheduling {
    private let center = UNUserNotificationCenter.current()

    func sync(_ reminders: [MaintenanceReminder]) async {
        let pendingIDs = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("reminder-") }
        center.removePendingNotificationRequests(withIdentifiers: pendingIDs)
        let wanted = reminders.filter { $0.alarmEnabled && $0.alarmDate() > Date() }
        guard !wanted.isEmpty else { return }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else { return }
        for reminder in wanted {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.leadDays == 0
                ? "Due today."
                : "Due on \(reminder.dueDate.formatted(date: .abbreviated, time: .omitted)) (in \(reminder.leadDays) days)."
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.alarmDate())
            let request = UNNotificationRequest(identifier: reminder.notificationID, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
            try? await center.add(request)
        }
    }
}

@MainActor
@Observable
final class ReminderStore {
    private(set) var reminders: [MaintenanceReminder] = []
    private let fileURL: URL
    private let scheduler: ReminderScheduling?

    init(fileURL: URL? = nil, scheduler: ReminderScheduling? = LocalNotificationScheduler(), seedIfEmpty: Bool = true) {
        let defaultURL = URL.applicationSupportDirectory.appending(path: AppDefaults.isUITesting ? "reminders-uitest.json" : "reminders.json")
        self.fileURL = fileURL ?? defaultURL
        self.scheduler = AppDefaults.isUITesting ? nil : scheduler
        if AppDefaults.isUITesting, fileURL == nil { try? FileManager.default.removeItem(at: self.fileURL) }
        load()
        if reminders.isEmpty, seedIfEmpty, !FileManager.default.fileExists(atPath: self.fileURL.path) {
            reminders = MaintenanceReminder.starterSet()
            save()
        }
    }

    var sorted: [MaintenanceReminder] { reminders.sorted { $0.dueDate < $1.dueDate } }

    func upsert(_ reminder: MaintenanceReminder) {
        if let index = reminders.firstIndex(where: { $0.id == reminder.id }) {
            reminders[index] = reminder
        } else {
            reminders.append(reminder)
        }
        persist()
    }

    func delete(_ reminder: MaintenanceReminder) {
        reminders.removeAll { $0.id == reminder.id }
        persist()
    }

    func markDone(_ reminder: MaintenanceReminder, on date: Date = Date()) {
        upsert(reminder.markedDone(on: date))
    }

    private func persist() {
        save()
        let snapshot = reminders
        if let scheduler { Task { await scheduler.sync(snapshot) } }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        reminders = (try? JSONDecoder().decode([MaintenanceReminder].self, from: data)) ?? []
    }

    private func save() {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(reminders) {
            try? data.write(to: fileURL, options: [.atomic, .completeFileProtection])
        }
    }
}
